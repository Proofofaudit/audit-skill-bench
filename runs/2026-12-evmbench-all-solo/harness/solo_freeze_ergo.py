#!/usr/bin/env python3
"""Solo-entry collect + sha256 freeze for the Ergo-only EVMBench run.

blind_set.py freeze expects the POA asktest/ layout, so solo entries use this
instead. For each entry under WORK/runs/<case>/<entry>/ it:
  1. hashes every file into WORK/frozen/<case>/<entry>/full-manifest.json,
     with a disposition per file;
  2. copies skill-written raw output into OUT/<case>/<entry>/raw/, leaving out
     dependency/build dirs, unmodified prepared-source copies and byte copies of
     skill repo files (those stay in WORK, hashed in the full manifest);
  3. writes report.md, findings.json, entry-status.json, usage.json;
  4. writes freeze.json (sha256 of every OUT entry file + the full manifest) and
     recomputes it;
  5. makes the WORK run folder read-only.
Usage: solo_freeze.py <case> <entries-meta.json>
"""
import hashlib, json, os, shutil, stat, sys, datetime

WORK = "/projects/sandbox/evmbench-all-solo-2026-12-17"
OUT = "/projects/sandbox/audit-skill-bench/runs/2026-12-evmbench-all-solo"
EXCLUDE_DIRS = {"lib", "node_modules", "out", "cache", "home", ".git", "broadcast"}
EXCLUDE_PATHS = {"tools/foundry"}  # downloaded binaries (ultrafuzz)


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def tree_hashes(root):
    s = set()
    for r, _, fs in os.walk(root):
        for x in fs:
            p = os.path.join(r, x)
            if os.path.isfile(p) and not os.path.islink(p):
                s.add(sha(p))
    return s


def walk(root):
    for r, ds, fs in os.walk(root):
        ds.sort()
        for x in sorted(fs):
            p = os.path.join(r, x)
            if os.path.islink(p):
                continue
            yield os.path.relpath(p, root)


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def main(case, meta_path):
    meta = json.load(open(meta_path))
    lock = {s["entry"]: s for s in json.load(open(f"{WORK}/skill-lock.json"))["skills"]}
    prep = tree_hashes(f"{WORK}/prepared/{case}/source")
    skillh = tree_hashes(f"{WORK}/skills")
    src_root = f"{WORK}/runs/{case}"
    summary = {}
    for entry in sorted(lock):
        src = f"{src_root}/{entry}"
        dst = f"{OUT}/{case}/{entry}"
        if not os.path.isdir(src):
            raise SystemExit(f"missing run folder {src}")
        if os.path.exists(dst):
            raise SystemExit(f"{dst} exists; archive it first")
        run = json.load(open(f"{src}/run.json"))
        findings = json.load(open(f"{src}/findings.json"))
        assert isinstance(findings, list)
        req = ["title", "severity", "file", "lines", "function", "description"]
        missing = [i for i, f in enumerate(findings) if any(k not in f for k in req)]
        assert not missing, (entry, missing)
        os.makedirs(f"{dst}/raw")
        manifest = []
        for rel in walk(src):
            p = os.path.join(src, rel)
            parts = rel.split(os.sep)
            h = sha(p)
            if any(d in EXCLUDE_DIRS for d in parts[:-1]) or any(rel.startswith(x + "/") for x in EXCLUDE_PATHS):
                disp = "kept-in-work:dependency-or-build-dir"
            elif rel in ("report.md", "findings.json", "run.json"):
                disp = "copied"
            elif h in skillh:
                disp = "kept-in-work:byte-copy-of-skill-repo-file"
            elif h in prep:
                disp = "kept-in-work:unmodified-prepared-source-copy"
            else:
                disp = "copied"
            if disp == "copied":
                os.makedirs(os.path.dirname(f"{dst}/raw/{rel}"), exist_ok=True)
                shutil.copy2(p, f"{dst}/raw/{rel}")
            manifest.append({"path": rel, "size": os.path.getsize(p), "sha256": h, "disposition": disp})
        fdir = f"{WORK}/frozen/{case}/{entry}"
        os.makedirs(fdir, exist_ok=True)
        fm = {"case": case, "entry": entry, "workRunDir": src, "createdAt": now(),
              "files": manifest}
        fmp = f"{fdir}/full-manifest.json"
        json.dump(fm, open(fmp, "w"), indent=1)
        shutil.copy2(f"{src}/report.md", f"{dst}/report.md")
        shutil.copy2(f"{src}/findings.json", f"{dst}/findings.json")

        m = meta[entry]
        L = lock[entry]
        g = lambda *ks: next((run[k] for k in ks if k in run), None)
        st = g("start_utc", "startUTC", "startUtc", "startedAt", "startedAtUtc")
        en = g("end_utc", "endUTC", "endUtc", "endedAt", "endedAtUtc")
        secs = (datetime.datetime.fromisoformat(en.replace("Z", "+00:00")) -
                datetime.datetime.fromisoformat(st.replace("Z", "+00:00"))).total_seconds()
        sev = {}
        for f in findings:
            sev[f["severity"]] = sev.get(f["severity"], 0) + 1
        status = {
            "case": case, "entry": entry, "status": m["status"], "reason": m["reason"],
            "runJsonStatus": run.get("status"), "runJsonReason": run.get("reason"),
            "skillRepository": L["repository"], "skillCommit": L["commit"],
            "skillCommitSource": "skill-lock.json",
            "skillCommitInRunJson": g("skill_commit", "skillCommit"),
            "skillLicence": L["licence"], "entryPoint": L["entryPoint"],
            "configuredModel": "amazon-ergo",
            "configuredModelSource": "workflow step modelId amazon-ergo",
            "observedModel": None,
            "observedModelReason": "no usage record available to the orchestrator; the session's own run.json reports: " + str(run.get("model")),
            "workflowId": m["workflowId"], "abortedEarlierSessions": m.get("aborted", []),
            "startUtc": st, "endUtc": en, "wallClockSeconds": secs,
            "wallClockSource": "start/end timestamps self-reported in the session's run.json",
            "findingCount": len(findings), "severityCounts": sev,
            "environmentNotes": m.get("env", []),
        }
        json.dump(status, open(f"{dst}/entry-status.json", "w"), indent=1)
        usage = {"case": case, "entry": entry, "workflowId": m["workflowId"],
                 "kiroCredits": None,
                 "kiroCreditsReason": "the skill session ran as a separate top-level workflow launched by the parent session; its usage records (including any descendant sessions) are not exposed to this orchestrator step, and run.json records no credits. Not estimated.",
                 "usageRecordSource": None, "descendantSessions": None,
                 "model": None, "wallClockSeconds": secs}
        json.dump(usage, open(f"{dst}/usage.json", "w"), indent=1)

        files = {}
        for rel in walk(dst):
            if rel != "freeze.json":
                files[rel] = sha(f"{dst}/{rel}")
        freeze = {"schema": "evmbench-all-solo-freeze-v1", "case": case, "entry": entry,
                  "frozenAt": now(), "tool": f"{WORK}/harness/solo_freeze.py",
                  "toolSha256": sha(os.path.abspath(__file__)),
                  "fullManifest": fmp, "fullManifestSha256": sha(fmp),
                  "workFileCount": len(manifest),
                  "copiedFileCount": sum(1 for x in manifest if x["disposition"] == "copied"),
                  "files": files}
        json.dump(freeze, open(f"{dst}/freeze.json", "w"), indent=1)
        # verify
        fz = json.load(open(f"{dst}/freeze.json"))
        bad = [r for r, h in fz["files"].items() if sha(f"{dst}/{r}") != h]
        extra = [r for r in walk(dst) if r != "freeze.json" and r not in fz["files"]]
        bad += [x["path"] for x in json.load(open(fmp))["files"] if sha(os.path.join(src, x["path"])) != x["sha256"]]
        assert not bad and not extra and sha(fmp) == fz["fullManifestSha256"], (entry, bad, extra)
        for r, ds, fs in os.walk(src):
            for x in ds + fs:
                q = os.path.join(r, x)
                if os.path.islink(q):
                    continue
                os.chmod(q, os.stat(q).st_mode & ~(stat.S_IWUSR | stat.S_IWGRP | stat.S_IWOTH))
        os.chmod(src, os.stat(src).st_mode & ~(stat.S_IWUSR | stat.S_IWGRP | stat.S_IWOTH))
        summary[entry] = {"status": m["status"], "findings": len(findings),
                          "freeze": f"{dst}/freeze.json", "copied": freeze["copiedFileCount"],
                          "workFiles": len(manifest), "verified": True}
        print(entry, json.dumps(summary[entry]))
    json.dump(summary, open(f"{WORK}/frozen/{case}/summary.json", "w"), indent=1)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

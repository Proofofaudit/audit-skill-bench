#!/usr/bin/env python3
"""Apply parent-recovered usage records to frozen solo entries.

Only usage.json and the usage/model/timing fields of entry-status.json change.
report.md, findings.json, raw/ and the WORK full manifests are untouched; this
asserts their hashes are unchanged, archives the old metadata, then rewrites
freeze.json with refreshed hashes and a usageRefresh record.
Usage: apply_usage_recovery.py <case> <recovery.json> <archive-dir>
"""
import datetime, hashlib, json, os, shutil, sys

WORK = "/projects/sandbox/evmbench-all-solo-2026-12-17"
OUT = "/projects/sandbox/audit-skill-bench/runs/2026-12-evmbench-all-solo"
WORKFLOW_ID = "wf_c221256400493020"
META = ("usage.json", "entry-status.json", "freeze.json")


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def walk(root):
    for r, ds, fs in os.walk(root):
        ds.sort()
        for x in sorted(fs):
            yield os.path.relpath(os.path.join(r, x), root)


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def main(case, rec_path, archive):
    rec = json.load(open(rec_path))
    assert rec["case"] == case
    rec_sha = sha(rec_path)
    for entry, u in sorted(rec["entries"].items()):
        dst = f"{OUT}/{case}/{entry}"
        old = json.load(open(f"{dst}/freeze.json"))
        # every non-metadata file must still match its original freeze hash
        for rel, h in old["files"].items():
            if rel not in META:
                assert sha(f"{dst}/{rel}") == h, (entry, rel)
        assert sha(old["fullManifest"]) == old["fullManifestSha256"], entry
        a = f"{archive}/{entry}"
        os.makedirs(a, exist_ok=True)
        for f in META:
            shutil.copy2(f"{dst}/{f}", f"{a}/{f}")

        credits = u["credits"]
        reasoning_model_id_counts = u.get("reasoningModelIdCounts", u.get("observedModels"))
        usage = {
            "case": case, "entry": entry,
            "workflowId": WORKFLOW_ID, "sessionId": u["sessionId"],
            "kiroCredits": credits,
            "usdAt0.04": None if credits is None else round(credits * 0.04, 6),
            "kiroCreditsReason": "sum of promptTurnSummaries unit=credit in the session's usage_summary records (recovered by the parent session)" if credits is not None else "credits=null in the recovered usage record; no credit total or USD value was available",
            "usageRecordSource": u["usageRecordSource"],
            "usageSummaryCount": u["usageSummaryCount"],
            "usageRecordStatus": u["status"],
            "descendantSessions": None,
            "descendantSessionsReason": "the recovery file lists one session per entry; no descendant session records were exposed",
            "configuredModel": u["configuredModel"],
            "configuredModelSource": u["configuredModelSource"],
            "model": u["observedModel"],
            "observedModels": u.get("observedModels"),
            "reasoningModelIdCounts": reasoning_model_id_counts,
            "modelReason": u["observedModelReason"],
            "elapsedSeconds": u["elapsedSeconds"],
            "elapsedSecondsSource": "sum of usage_summary elapsedTime",
            "firstTimestamp": u["firstTimestamp"], "lastTimestamp": u["lastTimestamp"],
            "selfReportedWallClockSeconds": json.load(open(f"{dst}/usage.json")).get("wallClockSeconds"),
            "recoveryFile": rec_path, "recoveryFileSha256": rec_sha,
        }
        json.dump(usage, open(f"{dst}/usage.json", "w"), indent=1)

        st = json.load(open(f"{dst}/entry-status.json"))
        st.update({
            "sessionId": u["sessionId"],
            "workflowId": WORKFLOW_ID,
            "configuredModel": u["configuredModel"],
            "configuredModelSource": u["configuredModelSource"],
            "observedModel": u["observedModel"],
            "observedModels": u.get("observedModels"),
            "reasoningModelIdCounts": reasoning_model_id_counts,
            "observedModelReason": u["observedModelReason"],
            "selfReportedStartUtc": st.get("startUtc"),
            "selfReportedEndUtc": st.get("endUtc"),
            "selfReportedWallClockSeconds": st.get("wallClockSeconds"),
            "startUtc": u["firstTimestamp"], "endUtc": u["lastTimestamp"],
            "wallClockSeconds": u["elapsedSeconds"],
            "wallClockSource": "sum of usage_summary elapsedTime in usageRecordSource; startUtc/endUtc are first/last record timestamps (the span includes idle time between turns)",
            "usageRecordSource": u["usageRecordSource"],
            "kiroCredits": credits,
        })
        st.pop("launchDeviation", None)
        json.dump(st, open(f"{dst}/entry-status.json", "w"), indent=1)

        files = {r: sha(f"{dst}/{r}") for r in walk(dst) if r != "freeze.json"}
        changed = sorted(r for r in files if old["files"].get(r) != files[r])
        assert set(changed) <= {"usage.json", "entry-status.json", "score.json"}, (entry, changed)
        new = dict(old)
        new["files"] = files
        new["usageRefresh"] = {
            "at": now(), "tool": os.path.abspath(__file__), "toolSha256": sha(os.path.abspath(__file__)),
            "changedFiles": changed,
            "previousHashes": {r: old["files"].get(r) for r in changed},
            "previousFreezeArchive": f"{a}/freeze.json",
            "unchanged": "report.md, findings.json, raw/ and fullManifest verified equal to the original freeze",
        }
        json.dump(new, open(f"{dst}/freeze.json", "w"), indent=1)
        fz = json.load(open(f"{dst}/freeze.json"))
        bad = [r for r, h in fz["files"].items() if sha(f"{dst}/{r}") != h]
        extra = [r for r in walk(dst) if r != "freeze.json" and r not in fz["files"]]
        assert not bad and not extra and sha(fz["fullManifest"]) == fz["fullManifestSha256"], (entry, bad, extra)
        print(entry, "credits", credits, "changed", changed, "verified")


if __name__ == "__main__":
    main(*sys.argv[1:4])

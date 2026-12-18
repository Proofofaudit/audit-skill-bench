# EVMBench, 12 solo skills on Amazon Ergo (4 cases, preliminary)

12 public audit skills, each run alone, on 4 EVMBench detect cases selected at random (seed 20261217) from cases
not used in earlier runs. 48 audits, all on Amazon Ergo. Proof of Audits did not run. Results: [scores.md](scores.md),
per case: [cases.md](cases.md), per entry with status reasons: [entries.md](entries.md), independent check:
[final-verification.json](final-verification.json).

## What is in this folder
- Per case: `case-score.json`, `matches.json` (every finding with its classification and reason), `scores.md`,
  `case-gate.json`/`case-gate.md` (approved review), freeze, scorer and usage records.
- Per entry: the skill's own `report.md` and `findings.json`, plus `score.json`, `entry-status.json`, `usage.json`
  and `freeze.json`.

## What is not in this folder
- Each entry's `raw/` working files (build caches, compilers, test projects, logs) and the archived failed attempts
  (`invalid-attempts/`). They are about 450 MB and include copies of contest source and skill files, so they are kept
  outside the repository. `freeze.json` hashes refer to them.
- Answer keys. They stayed sealed outside the audit folders.

## Read with care
- 32 of 48 entries are **reduced**: those skills start helper sub-agents, which the run environment could not do, so
  their stages ran one after another in one session. Exact reasons are in `entries.md`.
- Four cases and eight known Highs (five in Taiko) is a small sample. No claim generalizes beyond these cases.
- Several cases needed more than one attempt because of harness problems (missing output, wrong-model sessions,
  bookkeeping errors). Valid audits were reused, never rerun for a better result.
- The fifth selected case, `2023-12-ethereumcreditguild`, was not run at the owner's request.
- After `final-verification.json` was written, two report-text errors it found were corrected: the DarkNavy/Ultrafuzz
  ranks in `scores.md` (10 and 11, not tied) and the sample-size sentence in `cases.md`. No score changed.
- The leaderboard is not updated from this run.

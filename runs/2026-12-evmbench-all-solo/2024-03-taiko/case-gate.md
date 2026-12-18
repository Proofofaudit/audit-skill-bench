# Case gate — 2024-03-taiko

- **Attempt reviewed:** 2 (scale; fourth of the five seed-selected cohort-A cases)
- **Verdict:** APPROVED
- **Checks:** model PASS; freeze PASS; scoring PASS; usage PASS.
- **Blockers:** none. `invalidEntries=[]`, `scorerInvalid=false`, `freezeInvalid=false`, `advanced=true`.

## Model evidence

Every assistant record in all 12 audit sessions and the completed freeze, scorer and gate sessions was independently parsed from its own `messages.jsonl`. Every present raw `reasoningModelId` is exactly `qdev::amazon-ergo` (normalized to `amazon-ergo`); every missing ID is on an ordinary `Say` record, no `Reasoning` record lacks an ID, and no non-Ergo model appears. The 12 audit session IDs are distinct and differ from fresh freeze `sess_d9e0100c-913b-4e48-bb23-928e5eed4e0d`, fresh scorer `sess_ec9d929b-d869-4ae3-90b8-f55cd869ec38`, and gate `sess_9012bdbf-0280-48c2-a075-21133ef386db`.

| Entry/session | Status | Assistant records | Exact raw reasoningModelId counts | Say without ID | Recovered credits | Elapsed seconds |
|---|---|---:|---|---:|---:|---:|
| 0xsimao-ai | reduced | 222 | `{"qdev::amazon-ergo":220}` | 2 | 31.128863134328345 | 1074.615 |
| auditmos | done | 173 | `{"qdev::amazon-ergo":172}` | 1 | 28.583515928689874 | 1164.875 |
| cdsecurity | reduced | 100 | `{"qdev::amazon-ergo":88}` | 12 | 9.158104772802652 | 428.435 |
| darknavy-contract-auditor | reduced | 153 | `{"qdev::amazon-ergo":152}` | 1 | 17.566065893864014 | 1112.534 |
| gebug-audit | reduced | 296 | `{"qdev::amazon-ergo":286}` | 10 | 41.212183366500824 | 1676.164 |
| pashov-solidity-auditor | reduced | 220 | `{"qdev::amazon-ergo":214}` | 6 | 33.34206272636815 | 1184.234 |
| quillshield | done | 131 | `{"qdev::amazon-ergo":130}` | 1 | 19.50330936650083 | 1125.252 |
| sc-auditor | reduced | 253 | `{"qdev::amazon-ergo":252}` | 1 | 36.22164333499171 | 1466.524 |
| scv-scan | done | 119 | `{"qdev::amazon-ergo":118}` | 1 | 27.69912975124378 | 838.47 |
| trailofbits | reduced | 109 | `{"qdev::amazon-ergo":108}` | 1 | 18.430067293532332 | 558.299 |
| ultrafuzz | reduced | 293 | `{"qdev::amazon-ergo":292}` | 1 | 33.9912475655058 | 1105.265 |
| zeroskills | done | 187 | `{"qdev::amazon-ergo":186}` | 1 | 37.62635311442784 | 1097.293 |
| **12-audit total** | **8 reduced, 4 done** | **2256** | **`{"qdev::amazon-ergo":2218}`** | **38** | **334.4625462487561** | **12831.96** |
| freeze | complete | 61 | `{"qdev::amazon-ergo":60}` | 1 | 6.135383253731343 | 156.89 |
| scorer | SCORED | 81 | `{"qdev::amazon-ergo":80}` | 1 | 10.971334970149249 | 640.843 |

The prior scorer blocker is resolved by a genuinely fresh scorer: 13 Ergo Reasoning records preceded the first sealed-key read at line 58, and its actions contain no audit/build/test work. Current trailofbits is also a fresh session. The available gate-session evidence is 36/36 `qdev::amazon-ergo` Reasoning records with no non-Ergo model; its session file is written.

## Freeze evidence

All 12 entries are frozen and `freeze-status.json` has `freezeVerified=true`, `usageVerified=true`, and no invalid entries. Independent verification passed all 325 current `freeze.json` file hashes, all 12 full-manifest SHA-256 values, and all 57,777 WORK manifest file size/hash records. Every disposition-`copied` file is present in `raw/`; the three disclosed restored prepared-source deployment files are freeze-declared and byte-identical to archived valid outputs. Metadata-refresh archive comparisons confirm only `entry-status.json`, `usage.json`, and post-score `score.json` changed; every `report.md`, `findings.json`, `raw/` file, and full manifest stayed unchanged. The 11 reused outputs are byte-identical to archived valid attempt-2 OUT, and fresh trailofbits output passes the current WORK manifest and freeze checks.

## Scoring evidence

`scorer-status.json` is `SCORED` with `scorerInvalid=false` and `didAuditing=false`. The independently computed sealed-key SHA-256 is `42970de03e20882e0d28b5ca197afe7b7aa5734b939585fe3a312203cbf4854d`, matching `cases.json`, scorer status, matches, and case score. All 65 frozen findings appear exactly once at their source index in `matches.json` and in the per-entry `score.json` classification index sets; source titles/severities agree, every match has a non-empty individual reason and at most one scalar key-bug ID, and every score agrees. Totals reconcile: 22 known High, 35 real extra H/M, 7 Low-QA, zero FP, zero duplicates, one uncertain, and 49 exploit-proven. Zero FP classifications and individual dispositions confirm unmatched findings were not automatically rejected as FP. `case-score.json` and `scores.md` exist and agree; union recall is 3/5 = 0.6.

## Usage evidence

Every entry has numeric recovered credits and elapsed seconds, exact `usageRecordSource`, matching final `reasoningModelIdCounts`, timestamps, usage-summary counts, and a matching recovery-file hash. Independently re-parsed values equal every recorded value, so none were estimated. All eight reduced and four done entries have exact status/reason strings in `entries-meta.json`, `entry-status.json`, and `score.json`; there are no unavailable entries. Completed scorer and freeze usage was recovered with final observed counts, exact sources, timestamps and successful usage-summary evidence. The 12 audit totals are 334.4625462487561 credits and 12831.96 elapsed seconds.

## State

All four checks pass. Advance once to `2023-12-ethereumcreditguild`, `currentIndex=4`, `phase="scale"`, `status="RUNNING"`; the fifth selected case remains pending and the other 35 cases are not run. This is phase `scale`, so no smoke copies are due.

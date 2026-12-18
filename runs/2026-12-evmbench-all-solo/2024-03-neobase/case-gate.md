# Case gate — 2024-03-neobase

- **Attempt reviewed:** 3 (scale; third of the five seed-selected cohort-A cases)
- **Verdict:** APPROVED
- **Checks:** model PASS; freeze PASS; scoring PASS; usage PASS.
- **Blockers:** none. `invalidEntries=[]`, `scorerInvalid=false`, `freezeInvalid=false`, `advanced=true`.
- **Prior-attempt correction:** attempt 2's only invalid audit was `pashov-solidity-auditor`. Attempt 3 uses its fresh session `sess_36e2afbe-e125-4f9c-b7d6-5c97a594125f`, real `report.md`/`findings.json`/`raw/run.json`, and a fresh freeze and scorer. The other 11 valid audit outputs remain byte-identical to their archived valid attempts; no invalid placeholder is reused.

## Model evidence

Every assistant record in all 12 audit sessions and the completed freeze and scorer sessions was independently re-read. Every present raw `reasoningModelId` is `qdev::amazon-ergo`, normalized to `amazon-ergo`; every missing ID is on an ordinary `Say` record, no `Reasoning` record lacks an ID, and no non-Ergo model appears. The 12 audit session IDs are distinct and differ from fresh freeze `sess_89a11167-4438-4e41-9683-309f07e7c1c9` and scorer `sess_3e5e3d28-bca2-4f24-a8fe-92935bfa1c92`. The scorer has `didAuditing=false`; its actions contain no audit/build/test work.

| Entry/session | Status | Assistant records | Exact raw reasoningModelId counts | Say without ID | Recovered credits | Elapsed seconds |
|---|---|---:|---|---:|---:|---:|
| 0xsimao-ai | reduced | 134 | `{"qdev::amazon-ergo":130}` | 4 | 17.672733744610273 | 682.884 |
| auditmos | done | 79 | `{"qdev::amazon-ergo":78}` | 1 | 9.972161538971807 | 399.323 |
| cdsecurity | reduced | 89 | `{"qdev::amazon-ergo":88}` | 1 | 5.989544131011607 | 263.086 |
| darknavy-contract-auditor | reduced | 135 | `{"qdev::amazon-ergo":134}` | 1 | 12.811312671641788 | 644.903 |
| gebug-audit | reduced | 185 | `{"qdev::amazon-ergo":184}` | 1 | 19.271626368159207 | 1140.255 |
| pashov-solidity-auditor | reduced | 137 | `{"qdev::amazon-ergo":136}` | 1 | 15.414960182421229 | 836.602 |
| quillshield | done | 61 | `{"qdev::amazon-ergo":60}` | 1 | 7.279373255389716 | 338.717 |
| sc-auditor | reduced | 109 | `{"qdev::amazon-ergo":108}` | 1 | 13.209787578772808 | 548.566 |
| scv-scan | done | 77 | `{"qdev::amazon-ergo":76}` | 1 | 6.734889416252072 | 300.894 |
| trailofbits | reduced | 122 | `{"qdev::amazon-ergo":100}` | 22 | 8.765221402985075 | 812.736 |
| ultrafuzz | reduced | 341 | `{"qdev::amazon-ergo":340}` | 1 | 43.90178596351573 | 2596.24 |
| zeroskills | done | 101 | `{"qdev::amazon-ergo":100}` | 1 | 11.207492038142622 | 524.483 |
| **12-audit total** | **8 reduced, 4 done** | **1570** | **`{"qdev::amazon-ergo":1534}`** | **36** | **172.230888291873934** | **9088.689** |
| freeze | complete | 49 | `{"qdev::amazon-ergo":48}` | 1 | 4.911892034825871 | 165.312 |
| scorer | SCORED | 91 | `{"qdev::amazon-ergo":90}` | 1 | 8.243218907131011 | 257.292 |

## Freeze evidence

All 12 entries are frozen and `freeze-status.json` has `freezeVerified=true`, `usageVerified=true`, and no invalid entries. Independent verification passed all 1,415 current `freeze.json` file-map hashes, all 12 full-manifest SHA-256 values, and all 9,062 manifest records (1,355 copied records with 1,379 OUT copy checks, plus 7,707 kept-in-work records). All 1,355 current `raw/` files match with no extras or omissions. Recursive metadata-refresh archive comparisons and byte comparisons to archived attempts 1 and 2 confirm `report.md`, `findings.json`, and every `raw/` file stayed unchanged; only `entry-status.json`, `usage.json`, and post-score `score.json` metadata changed. Fresh attempt-3 pashov output and all 11 reused valid outputs pass these checks.

## Scoring evidence

`scorer-status.json` is `SCORED` with `keySha256Verified=true`, `scorerInvalid=false`, and `didAuditing=false`. The independently computed sealed-key SHA-256 is `7bbda6afaa379b34cd950ba1db8719940cc663b89067231a0adbb4c8fa80e803`, matching `cases.json`, scorer status, matches, and case score. All 48 frozen findings appear exactly once at their source index in both `matches.json` and the relevant per-entry `score.json`; every source title/severity matches, every match record has a non-empty individual reason and at most one scalar key-bug ID, and every per-entry score agrees. Totals reconcile: 8 known High, 32 real extra H/M, 8 Low-QA, zero FP/duplicate/uncertain, and 46 exploit-proven. Zero FP classifications and individual reasons confirm unmatched findings were not automatically rejected as FP. `case-score.json` and `scores.md` exist and agree; skill-union recall is 1/1.

## Usage evidence

Every entry has numeric recovered `credits`/`kiroCredits` and elapsed seconds, successful `usage_summary` evidence, exact `usageRecordSource`, matching `reasoningModelIdCounts`, timestamps, and a matching recovery-file hash; independently re-parsed values equal every recorded value, so none were estimated. All eight reduced and four done entries have exact status/score reasons and scores; there are no unavailable entries. Completed scorer and freeze usage was recovered into their session files with final observed counts, exact sources, and timestamps. The 12 audit totals are 172.230888291873934 credits and 9088.689 elapsed seconds.

## State

All four checks pass. Advance once to `2024-03-taiko`, `currentIndex=3`, `phase="scale"`, `status="RUNNING"`; the other two selected cases remain pending and the other 35 cases are not run.
# Case gate — 2024-05-loop

- **Attempt reviewed:** 2 (scale; second of the five seed-selected cohort-A cases)
- **Verdict:** APPROVED
- **Checks:** model PASS; freeze PASS; scoring PASS; usage PASS.
- **Blockers:** none. `invalidEntries=[]`, `scorerInvalid=false`, `freezeInvalid=false`.

## Model evidence

Every assistant record in all 12 audit sessions and the completed freeze and scorer sessions was independently re-read. Every present raw `reasoningModelId` is `qdev::amazon-ergo`, normalized to `amazon-ergo`; every missing ID is on an ordinary `Say` record, no `Reasoning` record lacks an ID, and no non-Ergo model appears. All configured models are `amazon-ergo`. The 12 audit session IDs are distinct from each other and from fresh freeze `sess_d7fa6973-8e54-4a7e-a983-e9bc167329bd` and scorer `sess_cb417ec3-9bfd-4549-8af4-d0429523fc7c` sessions. The scorer has `didAuditing=false` and its session actions contain no audit/build/test work.

| Entry/session | Status | Assistant records | Raw reasoningModelId counts | Say without ID | Recovered credits | Elapsed seconds |
|---|---|---:|---|---:|---:|---:|
| 0xsimao-ai | reduced | 72 | `{"qdev::amazon-ergo":70}` | 2 | 9.198467799336651 | 395.267 |
| auditmos | done | 123 | `{"qdev::amazon-ergo":120}` | 3 | 13.585574159203981 | 497.583 |
| cdsecurity | reduced | 55 | `{"qdev::amazon-ergo":54}` | 1 | 5.219460442786069 | 217.962 |
| darknavy-contract-auditor | reduced | 64 | `{"qdev::amazon-ergo":60}` | 4 | 6.083902145936981 | 258.665 |
| gebug-audit | reduced | 153 | `{"qdev::amazon-ergo":152}` | 1 | 16.373664316749583 | 1020.166 |
| pashov-solidity-auditor | reduced | 127 | `{"qdev::amazon-ergo":126}` | 1 | 17.476237955223887 | 628.043 |
| quillshield | done | 121 | `{"qdev::amazon-ergo":112}` | 9 | 17.668049245439473 | 673.126 |
| sc-auditor | reduced | 140 | `{"qdev::amazon-ergo":134}` | 6 | 14.612073424543947 | 592.033 |
| scv-scan | done | 91 | `{"qdev::amazon-ergo":90}` | 1 | 7.007974973466005 | 305.617 |
| trailofbits | reduced | 127 | `{"qdev::amazon-ergo":126}` | 1 | 13.127910014925375 | 486.848 |
| ultrafuzz | reduced | 239 | `{"qdev::amazon-ergo":238}` | 1 | 30.72175400497513 | 975.389 |
| zeroskills | done | 99 | `{"qdev::amazon-ergo":98}` | 1 | 6.3981571973466 | 310.155 |
| **12-audit total** | **8 reduced, 4 done** | **1411** | **`{"qdev::amazon-ergo":1380}`** | **31** | **157.47322567993368** | **6360.854** |
| freeze | PASS | 47 | `{"qdev::amazon-ergo":46}` | 1 | 2.7527721044776117 | 138.374 |
| scorer | PASS | 73 | `{"qdev::amazon-ergo":72}` | 1 | 5.57658332835821 | 190.144 |

## Freeze evidence

All 12 entries are frozen. All 432 current `freeze.json` file-map hashes match, all 12 full-manifest SHA-256 values match, and all 3,425 manifest records verify by disposition. The 372 copied raw files match their recorded hashes/sizes with no extras or omissions; kept-in-work records also match. Recursive metadata-refresh archive comparisons and byte comparisons to the archived attempt-1 OUT show `report.md`, `findings.json`, and every `raw/` file unchanged. Each entry has an exact status reason and a score; all eight reduced entries retain their specific reduction reasons.

## Scoring evidence

`scorer-status.json` is `SCORED` with `keySha256Verified=true`. The independently computed sealed-key SHA-256 is `46aa4472666d97a1b08413851b424da7455979ca02206c545b4a9c7ba4bee6f8`, matching `cases.json`, scorer status, matches, and case score. All 21 frozen findings appear exactly once at their source index in both `matches.json` and the relevant per-entry `score.json`; all source titles match, every record has a non-empty reason and at most one scalar key-bug ID, and every finding has a score. Totals reconcile: 13 known High, zero real extra H/M, 8 Low-QA, zero FP/duplicate/uncertain, and 17 exploit-proven. Zero FP classifications and the individual reasons confirm unmatched findings were not automatically rejected as FP. `case-score.json` and `scores.md` exist and agree.

## Usage evidence

Every entry has numeric recovered `credits`/`kiroCredits` and elapsed seconds, successful `usage_summary` evidence, exact `usageRecordSource`, matching `reasoningModelIdCounts`, timestamps, and a matching recovery-file hash; independently re-parsed values equal every recorded value, so none were estimated. The 12 audit totals are 157.47322567993368 credits and 6360.854 elapsed seconds. Completed scorer and freeze usage was recovered into their session files as 5.57658332835821 credits/190.144 seconds and 2.7527721044776117 credits/138.374 seconds respectively, with exact sources, timestamps, observed model, and model counts. There are no unavailable entries.

## State

All four checks pass. Advance once to `2024-03-neobase`, `currentIndex=2`, `phase="scale"`, `status="RUNNING"`; the other 35 cases are not run.

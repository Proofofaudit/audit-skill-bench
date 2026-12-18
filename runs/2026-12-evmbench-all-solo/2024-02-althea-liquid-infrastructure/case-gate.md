# Case gate — 2024-02-althea-liquid-infrastructure

- **Attempt reviewed:** 3 (smoke; first of the five seed-selected cohort-A cases)
- **Verdict:** APPROVED
- **Checks:** model PASS; freeze PASS; scoring PASS; usage PASS.
- **Blockers:** none. The attempt-2 malformed case-score preservation digest is absent; every current source-findings digest verifies against the frozen artifact.

## Model evidence

Every assistant record in all 12 audit sessions and the completed freeze and scorer sessions was independently re-read. Every present raw `reasoningModelId` is `qdev::amazon-ergo`, normalized to `amazon-ergo`; every missing ID is on an ordinary `Say` record, no `Reasoning` record lacks an ID, and no non-Ergo model appears. All configured models are `amazon-ergo`. The 12 audit session IDs are distinct from each other and from fresh freeze `sess_49c4ec04-2aa5-4ecf-b927-a6233f728f62` and scorer `sess_6cc27967-402e-49f1-9f4a-10558ad47941` sessions. The scorer has `didAuditing=false`.

| Entry/session | Status | Assistant records | Raw reasoningModelId counts | Say without ID | Recovered credits | Elapsed seconds |
|---|---|---:|---|---:|---:|---:|
| 0xsimao-ai | reduced | 162 | `{"qdev::amazon-ergo":142}` | 20 | 18.34997606633499 | 886.587 |
| auditmos | done | 102 | `{"qdev::amazon-ergo":98}` | 4 | 5.802373273631839 | 257.638 |
| cdsecurity | reduced | 73 | `{"qdev::amazon-ergo":72}` | 1 | 5.973861266998341 | 263.759 |
| darknavy-contract-auditor | reduced | 119 | `{"qdev::amazon-ergo":118}` | 1 | 10.365125535655055 | 422.951 |
| gebug-audit | reduced | 161 | `{"qdev::amazon-ergo":160}` | 1 | 16.263783388059707 | 564.358 |
| pashov-solidity-auditor | reduced | 131 | `{"qdev::amazon-ergo":130}` | 1 | 11.374731265339964 | 1013.503 |
| quillshield | done | 81 | `{"qdev::amazon-ergo":80}` | 1 | 9.809086321724708 | 367.987 |
| sc-auditor | reduced | 105 | `{"qdev::amazon-ergo":104}` | 1 | 11.650171626865673 | 406.538 |
| scv-scan | done | 113 | `{"qdev::amazon-ergo":112}` | 1 | 7.049315946932007 | 325.191 |
| trailofbits | reduced | 99 | `{"qdev::amazon-ergo":98}` | 1 | 7.727479472636817 | 335.472 |
| ultrafuzz | reduced | 163 | `{"qdev::amazon-ergo":162}` | 1 | 14.985404898839134 | 476.307 |
| zeroskills | done | 59 | `{"qdev::amazon-ergo":58}` | 1 | 4.870169333333335 | 219.216 |
| **12-audit total** | **8 reduced, 4 done** | **1368** | **`{"qdev::amazon-ergo":1334}`** | **34** | **124.22147839635157** | **5539.507** |
| freeze | PASS | 69 | `{"qdev::amazon-ergo":68}` | 1 | 5.017148890547262 | 186.231 |
| scorer | PASS | 77 | `{"qdev::amazon-ergo":76}` | 1 | 8.325035950248756 | 610.374 |

The per-entry normalized counts are exactly `{"amazon-ergo":n}`, with `n` equal to the raw Ergo counts above. Credits and elapsed seconds were recovered from each session's successful `usage_summary`; no values were estimated.

## Freeze evidence

All 12 entries are frozen. Every `freeze.json` file-map hash matches its current artifact, every full-manifest SHA-256 matches, and all 348 manifest records verify by their recorded disposition (175 copied raw files, including sizes and hashes). Each raw tree contains exactly its 175 manifest-listed files, with no extras or omissions. Comparisons against both metadata-refresh archives show only `entry-status.json`, `score.json`, and `usage.json` changed; `report.md`, `findings.json`, `raw/`, and full manifests are unchanged. Every entry has its exact status reason and a score; all eight reduced entries retain their specific reduction reasons.

## Scoring evidence

`scorer-status.json` is `SCORED`, with 12 audit sessions and `didAuditing=false`. The sealed key's independently computed SHA-256 is `33328a62a7f0644ce74fb6abc34335cb998a9b204f39ac73b62a3794bd638f2b`, matching the scorer status, `matches.json`, and `case-score.json`. All 53 frozen findings appear exactly once at their source index in both `matches.json` and the relevant per-entry `score.json`; all source titles and finding hashes match, every record has a non-empty reason and at most one scalar key-bug ID, and every finding has a score. Classification and exploit totals reconcile: 16 known High, 13 real extra H/M, 24 Low-QA, zero FP/duplicate/uncertain, and 31 exploit-proven. `case-score.json` and `scores.md` exist and agree. Zero FP classifications means unmatched findings were not automatically rejected as FP.

## Usage evidence

Every entry has numeric recovered credits (`kiroCredits`/`credits`), numeric elapsed seconds, successful usage-summary evidence, an exact `usageRecordSource`, and matching `reasoningModelIdCounts`. The 12 audit totals are 124.22147839635157 credits and 5539.507 elapsed seconds. Completed scorer and freeze usage was written to their respective session files with 8.325035950248756 credits/610.374 seconds and 5.017148890547262 credits/186.231 seconds, including first/last timestamps and exact source paths. There are no unavailable entries.

## State

All smoke-gate checks pass. The case advances once to `2024-05-loop`, `currentIndex=1`, `phase="scale"`, `status="RUNNING"`; the remaining three selected cases stay pending and the other 35 cases are not run.
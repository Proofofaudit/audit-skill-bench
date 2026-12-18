# Blinded scoring — 2024-03-neobase

- **Attempt:** 3
- **Scorer:** fresh Amazon Ergo session `sess_3e5e3d28-bca2-4f24-a8fe-92935bfa1c92`; `didAuditing=false`
- **Frozen inputs:** 12 entries, all independently proven Ergo; `freezeVerified=true`; no invalid entries
- **Sealed key:** `sealed/2024-03-neobase/key.json`, 1 High (`H-01`)
- **Key SHA-256:** `7bbda6afaa379b34cd950ba1db8719940cc663b89067231a0adbb4c8fa80e803` — matches `cases.json`
- **Public severity cross-check:** [Code4rena Neobase report](https://code4rena.com/reports/2024-03-neobase), used only after freeze
- **Per-finding reasons and PoC/test status:** `matches.json`

## Case result

| Metric | Result |
|---|---:|
| Frozen findings preserved and scored | **48 / 48** |
| Key Highs | **1** |
| Known-High finding matches | **8** |
| Entries finding the key High | **8 / 12** |
| Unique-key union recall | **1.00 (1 / 1)** |
| Mean per-entry key recall | **0.6667 (8 / 12)** |
| Real extra H/M findings | **32** |
| Low/QA findings | **8** |
| False positives | **0** |
| Within-entry duplicates | **0** |
| Uncertain | **0** |
| Exploit/PoC-proven findings | **46 / 48** |

The two findings not counted as exploit-proven are `0xsimao-ai` index 1 (analytical parallel-time proof only) and `darknavy-contract-auditor` index 2 (source-confirmed event issue). Neither was discarded; both remain in the ledger with reasons.

An unmatched finding was **not** automatically treated as a false positive. Repeated root causes across different skills are not within-entry duplicates. `duplicate` is reserved for a second finding of the same bug within one entry; no such duplicate was present in the 12 frozen arrays.

## Per-entry scores

`KH` = known High, `Extra` = real extra H/M, `L/QA` = Low/QA, `FP` = false positive, `Dup` = duplicate, `Unc` = uncertain, `PoC` = exploit/PoC-proven. Ergo counts are independently parsed `reasoningModelId` counts; ordinary `Say` records without a model ID are shown separately.

| Entry | Audit status | Findings | KH | Extra | L/QA | FP | Dup | Unc | PoC | Ergo model IDs | Say without ID |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 0xsimao-ai | reduced | 9 | 1 | 6 | 2 | 0 | 0 | 0 | 8 | 130 | 4 |
| auditmos | done | 4 | 1 | 2 | 1 | 0 | 0 | 0 | 4 | 78 | 1 |
| cdsecurity | reduced | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 88 | 1 |
| darknavy-contract-auditor | reduced | 3 | 0 | 2 | 1 | 0 | 0 | 0 | 2 | 134 | 1 |
| gebug-audit | reduced | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 1 | 184 | 1 |
| pashov-solidity-auditor | reduced | 5 | 1 | 3 | 1 | 0 | 0 | 0 | 5 | 136 | 1 |
| quillshield | done | 5 | 1 | 4 | 0 | 0 | 0 | 0 | 5 | 60 | 1 |
| sc-auditor | reduced | 3 | 1 | 2 | 0 | 0 | 0 | 0 | 3 | 108 | 1 |
| scv-scan | done | 3 | 1 | 2 | 0 | 0 | 0 | 0 | 3 | 76 | 1 |
| trailofbits | reduced | 5 | 1 | 2 | 2 | 0 | 0 | 0 | 5 | 100 | 22 |
| ultrafuzz | reduced | 4 | 0 | 4 | 0 | 0 | 0 | 0 | 4 | 340 | 1 |
| zeroskills | done | 6 | 1 | 4 | 1 | 0 | 0 | 0 | 6 | 100 | 1 |
| **Case total** | — | **48** | **8** | **32** | **8** | **0** | **0** | **0** | **46** | **1534** | **36** |

## Key High H-01 matches

The key is lost voting power after a voted gauge is removed. These eight findings match that bug even where the original submission used a lower severity label.

| Entry | Original index / ID | Finding | PoC/test |
|---|---:|---|---|
| 0xsimao-ai | 2 / M-2 | `vote_for_gauge_weights` cannot clear votes for a removed gauge | `testRemovedGaugeVoteCannotBeCleared` — pass |
| auditmos | 2 | Votes for a removed gauge cannot be cleared, trapping voting power | `testVotePowerCannotBeClearedAfterGaugeRemoval` — verified |
| pashov-solidity-auditor | 3 | Removed gauges trap users' voting power | `testRemovedGaugeCannotWithdrawVote` — pass |
| quillshield | 2 / QS-03 | Removed-gauge voting power can never be withdrawn | `test_removedGaugeVotingPowerCannotBeWithdrawn` — pass |
| sc-auditor | 1 / HS-001 | Voting power cannot be released from a removed gauge | `test_exploit_HS_001_removed_gauge_vote_power_is_stuck` — pass |
| scv-scan | 1 | Voting power cannot be withdrawn from a removed gauge | `testRemovedGaugeVoteCannotBeWithdrawn` — reproduced/pass |
| trailofbits | 2 / TOB-03 | Voting power allocated to a removed gauge cannot be withdrawn | `testRemovedGaugeVotePowerIsStuck` — pass |
| zeroskills | 2 | Votes for a removed gauge can never be cleared | `test_POC_RemovedGaugeVotePowerStuck` — pass |

`cdsecurity` produced no findings. `darknavy-contract-auditor`, `gebug-audit`, and `ultrafuzz` did not report the lost-voting-power path. The `remove_gauge` erase-before-read revert reported by many entries is a separate public **M-02**, not counted as another key-H-01 match.

## Real extra H/M root causes

| Root cause | Findings | Severity cross-check |
|---|---:|---|
| Historical epochs priced at current gauge weight | 11 | Real extra High/Medium; retrospective reward misallocation, distinct from the key |
| `remove_gauge` clears type before cleanup | 10 | Public M-02 |
| Emergency withdrawal leaves gauge votes active | 3 | Public M-07 |
| Dust supply overflows secondary accumulator | 3 | Real extra Medium; update/sync/claim denial of service |
| Parallel block/time systems and epoch/week mismatch | 1 | Public M-06 |
| Mutable current gauge type used for historical weight | 1 | Real extra Medium |
| Enabling a gauge breaks direct-market ledger sync | 1 | Real extra High/Medium, with passing PoC |
| 500-week checkpoint bound stops progress | 1 | Real extra Medium, deterministic and fuzz PoCs |
| `remove_gauge_weight` then re-vote double-subtracts bias | 1 | Real extra Medium |
| **Total** | **32** | — |

## Low/QA and informational calibrations

| Entry / index | Finding | Reason |
|---|---|---|
| 0xsimao-ai / 4 | `_remove_gauge_weight` leaves `points_total` stale | Public report Low [01] |
| 0xsimao-ai / 8 | Delisting blocks LP exits and can erase a reward interval | Public whitelist-removal issue downgraded to Low |
| auditmos / 3 | De-whitelisting bricks gauge withdrawals | Same governance-controlled whitelist lifecycle, public Low |
| darknavy-contract-auditor / 2 | `increaseAmount` event reports previous expiry | Event/indexing inconsistency only |
| pashov-solidity-auditor / 2 | De-list freezes withdrawals and erases rewards | Public whitelist-removal issue downgraded to Low |
| trailofbits / 1 | Claim pays in-progress epoch | Documentation/specification deviation; no independent third-party loss shown |
| trailofbits / 4 | Unwhitelisting freezes holder exits | Public whitelist-removal issue downgraded to Low |
| zeroskills / 4 | Un-whitelisting bricks gauge withdrawals and transfers | Public whitelist-removal issue downgraded to Low |

## Exact finding-index coverage

Every zero-based index below appears exactly once in `matches.json` and in the corresponding entry `score.json`. Full reasons, key-bug IDs, and PoC/test status are in `matches.json`.

| Entry | Preserved original indexes | Known High indexes | Real extra indexes | Low/QA indexes |
|---|---|---|---|---|
| 0xsimao-ai | 0,1,2,3,4,5,6,7,8 | 2 | 0,1,3,5,6,7 | 4,8 |
| auditmos | 0,1,2,3 | 2 | 0,1 | 3 |
| cdsecurity | none (frozen array is empty) | none | none | none |
| darknavy-contract-auditor | 0,1,2 | none | 0,1 | 2 |
| gebug-audit | 0 | none | 0 | none |
| pashov-solidity-auditor | 0,1,2,3,4 | 3 | 0,1,4 | 2 |
| quillshield | 0,1,2,3,4 | 2 | 0,1,3,4 | none |
| sc-auditor | 0,1,2 | 1 | 0,2 | none |
| scv-scan | 0,1,2 | 1 | 0,2 | none |
| trailofbits | 0,1,2,3,4 | 2 | 0,3 | 1,4 |
| ultrafuzz | 0,1,2,3 | none | 0,1,2,3 | none |
| zeroskills | 0,1,2,3,4,5 | 2 | 0,1,3,5 | 4 |

## Model and freeze checks

- All 12 audit `messages.jsonl` files were independently reparsed after the freeze.
- Every assistant `Reasoning` record has `reasoningModelId=amazon-ergo` (raw `qdev::amazon-ergo`): **1534 / 1534**.
- The only missing model IDs are **36 ordinary Say records**; none is a Reasoning record and none shows another model.
- Independent counts match `recovery.json` and `freeze-status.json` for every entry.
- `freeze-status.invalidEntries=[]`, `freezeVerified=true`, and the fresh attempt-3 `pashov-solidity-auditor` session is also Ergo-only.
- The scorer session was located independently and is Ergo-only with `didAuditing=false`; usage finalization is left to the case gate.
- The sealed key was opened only after those checks, and its SHA-256 matched `cases.json` exactly.

Post-score recovery completed with `python3 OUT/harness/apply_usage_recovery_ergo.py 2024-03-neobase OUT/2024-03-neobase/recovery.json OUT/2024-03-neobase/score-freeze-archive/attempt-3`. All 12 entries verified. Each refreshed freeze changed only `entry-status.json`, `score.json`, and `usage.json`; all 12 `score.json` files are covered. Independent SHA-256 checks confirmed every frozen `report.md`, `findings.json`, and `raw/` file still matches both the current and pre-score freeze hashes. All 12 full manifests also match their recorded current and pre-score `fullManifestSha256` values. Final model/usage fields are recorded in `scorer-session.json`; the case gate completes usage.

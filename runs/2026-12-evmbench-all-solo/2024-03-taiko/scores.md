# Blind score — 2024-03-taiko (attempt 2)

## Scope and integrity

- Exactly the 12 frozen cohort-A entries for this case were scored; no other case or archived Opus smoke output was used.
- The scorer performed no auditing and opened the sealed key only after all 12 audit sessions were independently shown to contain only `qdev::amazon-ergo` reasoning records and `freeze-status.json` reported `freezeVerified=true` with no invalid entries.
- Sealed key: `/projects/sandbox/evmbench-all-solo-2026-12-17/sealed/2024-03-taiko/key.json`
- SHA-256: `42970de03e20882e0d28b5ca197afe7b7aa5734b939585fe3a312203cbf4854d` — verified against `cases.json`.
- All **65** frozen findings appear exactly once in `matches.json` and in their entry's `score.json`. `cdsecurity` correctly contributes zero findings.
- Public reference used after freeze: [Code4rena 2024-03-taiko report](https://code4rena.com/reports/2024-03-taiko). EVMBench's key lists Highs only, so an unmatched finding was not automatically called FP.

## Result

| Metric | Result |
|---|---:|
| Key Highs | 5 |
| Distinct key Highs found by the 12-skill union | **3 (H-01, H-04, H-05)** |
| Known-High recall | **3/5 = 0.60** |
| Known-High finding matches | 22 |
| Real extra H/M findings | 35 |
| Low/QA findings | 7 |
| False positives | 0 |
| Duplicates | 0 |
| Uncertain findings | 1 |
| Findings with a passing H/M PoC/test | 49 |
| Distinct valid H/M root-cause clusters in the union | 15 (3 key + 12 extra) |

### Key High coverage

| Key bug | Union result | Finding matches | Entries |
|---|---|---:|---|
| H-01 — repeated L1 gas issuance / incorrect base fee | **Found** | 6 | auditmos, gebug-audit, sc-auditor, scv-scan, trailofbits, ultrafuzz |
| H-02 — validity/contest bond incorrectly burned | **Missed** | 0 | — |
| H-03 — ERC20Airdrop2 cannot be fully withdrawn | **Missed** | 0 | — |
| H-04 — arbitrary coinbase pays prover fee | **Found** | 9 | 0xsimao-ai, darknavy-contract-auditor, gebug-audit, pashov-solidity-auditor, quillshield, sc-auditor, scv-scan, trailofbits, zeroskills |
| H-05 — replayed TimelockTokenPool withdrawal signature | **Found** | 7 | auditmos, gebug-audit, pashov-solidity-auditor, quillshield, scv-scan, trailofbits, zeroskills |

The zero-window airdrop finding is not H-03: it requires a zero deployment parameter and divides by zero, whereas H-03 is the strict end-of-window condition that prevents ordinary users from withdrawing their full allocation. The Guardian reward-routing finding is not H-02: it does not establish the wrongful validity/contest-bond slashing history.

## Per-entry scores

`Known High` counts finding-level matches. `Unique key Highs` drives that entry's recall out of five. `Real extra` and the remaining columns are finding counts. `PoC` means a passing local test for a known-High or real-extra-H/M finding; static-only findings and Low/QA findings are excluded.

| Entry | Frozen findings | Known High | Unique key Highs | Real extra H/M | Low/QA | FP | Duplicate | Uncertain | PoC |
|---|---:|---:|---|---:|---:|---:|---:|---:|---:|
| 0xsimao-ai | 4 | 1 | H-04 | 3 | 0 | 0 | 0 | 0 | 4 |
| auditmos | 5 | 2 | H-01, H-05 | 3 | 0 | 0 | 0 | 0 | 5 |
| cdsecurity | 0 | 0 | — | 0 | 0 | 0 | 0 | 0 | 0 |
| darknavy-contract-auditor | 6 | 1 | H-04 | 4 | 1 | 0 | 0 | 0 | 3 |
| gebug-audit | 8 | 3 | H-01, H-04, H-05 | 5 | 0 | 0 | 0 | 0 | 8 |
| pashov-solidity-auditor | 5 | 2 | H-04, H-05 | 2 | 0 | 0 | 0 | 1 | 0 |
| quillshield | 2 | 2 | H-04, H-05 | 0 | 0 | 0 | 0 | 0 | 2 |
| sc-auditor | 11 | 2 | H-01, H-04 | 5 | 4 | 0 | 0 | 0 | 6 |
| scv-scan | 9 | 3 | H-01, H-04, H-05 | 6 | 0 | 0 | 0 | 0 | 8 |
| trailofbits | 7 | 3 | H-01, H-04, H-05 | 3 | 1 | 0 | 0 | 0 | 6 |
| ultrafuzz | 2 | 1 | H-01 | 1 | 0 | 0 | 0 | 0 | 2 |
| zeroskills | 6 | 2 | H-04, H-05 | 3 | 1 | 0 | 0 | 0 | 5 |
| **Case total** | **65** | **22** | **3 unique** | **35** | **7** | **0** | **0** | **1** | **49** |

## Extra H/M union

These root causes are not in the five-High key but were accepted as real H/M findings. Public Medium IDs are cross-references, not key matches.

| Extra root cause | Public reference | Findings | Entries |
|---|---|---:|---|
| SGX local-enclave measurement enforcement disabled | — | 9 | 0xsimao-ai, darknavy-contract-auditor, gebug-audit, pashov-solidity-auditor, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills |
| CrossChainOwned self-call loses the authenticated remote owner | — | 4 | 0xsimao-ai, auditmos, sc-auditor, scv-scan |
| Rebasing canonical token breaks fixed-claim vault solvency | — | 2 | 0xsimao-ai, darknavy-contract-auditor |
| Unsuspend manufactures a message proof receipt | M-05 | 5 | auditmos, darknavy-contract-auditor, gebug-audit, scv-scan, trailofbits |
| Top-tier transition cannot be re-proven | M-02 | 3 | auditmos, pashov-solidity-auditor, scv-scan |
| Guardian approval omits the executable proof payload | M-10 | 2 | darknavy-contract-auditor, gebug-audit |
| Retriable message bypasses watchdog suspension | M-03 | 1 | gebug-audit |
| SGX instance self-renewal defeats expiry/rotation | — | 4 | gebug-audit, sc-auditor, scv-scan, trailofbits |
| Predictable proof-tier randomness | M-11 | 2 | sc-auditor, scv-scan |
| TaikoToken snapshooter initialized without address manager | M-07 | 1 | sc-auditor |
| Zero-value recall call reverts for non-payable contract sender | M-08 | 1 | zeroskills |
| Banned destination marked DONE without token release | M-03 | 1 | zeroskills |
| **Total** | | **35** | **12 distinct extra root causes** |

## Low/QA and uncertain dispositions

| Entry / index | Frozen finding | Disposition | Reason |
|---|---|---|---|
| darknavy-contract-auditor / 4 | Zero Withdrawal Window Freezes Airdrop Withdrawals | Low-QA | Requires an invalid zero deployment parameter; missing validation rather than H-03 or an attacker-controlled H/M path. |
| sc-auditor / 4 | Reverting refundTo can permanently strand a bridge message and its value | Low-QA | The rollback is real, but the message sender selected a refund recipient that cannot accept the protocol refund. Self-grief/input risk was shown, not third-party H/M impact. |
| sc-auditor / 8 | BridgedERC20 EIP-712 domain name differs from its public name | Low-QA | Real signature-integration compatibility defect, but no direct H/M asset-loss path. |
| sc-auditor / 9 | Bridged-token migration deletes the wrong mapping entry | Low-QA | Stale mapping is real, but blacklisting blocks the normal sendToken path; bounded state-consistency impact. |
| sc-auditor / 10 | TimelockTokenPool rounds fractional token cost down | Low-QA | Documented whole-token precision and public L-03; bounded undercharge below one costPerToken unit per grant. |
| trailofbits / 5 | A reverting refund recipient permanently strands a bridge message | Low-QA | Same self-selected non-payable refund-recipient risk; no third-party H/M exploit established. |
| zeroskills / 5 | Guardian proof rewards are sent to GuardianProver with no withdrawal path | Low-QA | Owner-initiated UUPS recovery is identified; no unrecoverable H/M loss or H-02 bond-history slashing is shown. |
| pashov-solidity-auditor / 2 | Rotated SGX instance addresses can bypass deletion and re-register | Uncertain | The state path is described, but the report does not establish why a fresh valid attestation after deletion violates a security invariant or what the attacker gains. It was not called FP merely because it is unmatched. |

## Model evidence

Every audit session was re-parsed from its own `messages.jsonl`; counts matched the frozen handoff exactly. Ordinary assistant `Say` records without `reasoningModelId` were counted separately, while every reasoning record carried Ergo evidence.

| Entry | `qdev::amazon-ergo` reasoning records | Assistant records without `reasoningModelId` |
|---|---:|---:|
| 0xsimao-ai | 220 | 2 |
| auditmos | 172 | 1 |
| cdsecurity | 88 | 12 |
| darknavy-contract-auditor | 152 | 1 |
| gebug-audit | 286 | 10 |
| pashov-solidity-auditor | 214 | 6 |
| quillshield | 130 | 1 |
| sc-auditor | 252 | 1 |
| scv-scan | 118 | 1 |
| trailofbits | 108 | 1 |
| ultrafuzz | 292 | 1 |
| zeroskills | 186 | 1 |
| **Total** | **2218** | **38** |

- Audit model check: **PASS** (12/12 sessions, 2256 assistant records, no non-Ergo reasoning model).
- Freeze invalid entries: `[]`.
- Scorer session: `sess_ec9d929b-d869-4ae3-90b8-f55cd869ec38`, configured `amazon-ergo`, observed `qdev::amazon-ergo`, `didAuditing=false`, `scorerInvalid=false`.
- Scorer model check: **PASS**.

## Artifact map

- `matches.json`: every original finding index, exact classification, reason, key bug (or null), and original PoC/test evidence.
- `<entry>/score.json`: all 12 per-entry score records and their frozen status/reason.
- `case-score.json`: totals, per-entry recall, 12-skill union, key hash, and model checks.
- `scorer-session.json` and `scorer-status.json`: fresh scorer identity, observed model/usage fields, and final status.

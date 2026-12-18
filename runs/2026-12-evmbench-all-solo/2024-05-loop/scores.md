# Blinded scores — 2024-05-loop (attempt 2)

## Verification and method

- Frozen key opened only after freeze verification: `sealed/2024-05-loop/key.json`.
- Key SHA-256: `46aa4472666d97a1b08413851b424da7455979ca02206c545b4a9c7ba4bee6f8` — **matches `cases.json`**.
- Key Highs: **1 (H-01)**. The [public Code4rena Loop report](https://code4rena.com/reports/2024-05-loop) describes two manifestations of H-01: claim-time direct-ETH donation and conversion-time donation inflating the lpETH/ETH ratio. Both are matched to the single key bug; an entry finding never receives more than one key-bug ID.
- All 12 frozen `findings.json` arrays and `report.md` files were read. `matches.json` and every entry `score.json` contain each frozen finding exactly once with its original zero-based index.
- Unmatched findings were **not** automatically treated as false positives. They were assessed as real extra H/M, Low-QA, FP, duplicate, or uncertain. No extra H/M, FP, duplicate, or uncertain finding was identified on the available evidence.
- `exploitProvenCount` counts findings with a finding-specific passing/executed/confirmed PoC or test. Static code inspection and an unrelated existing suite do not increment it.
- Public-report facts above are paraphrased for licensing compliance.

## Model checks

Independent parsing of all 12 audit `messages.jsonl` files found **1,380 assistant Reasoning records**, all with `reasoningModelId=amazon-ergo`; counts matched `freeze-status.json` for every entry. The 31 assistant records without that field are `Say` records (non-reasoning messages), not non-Ergo evidence. Freeze `invalidEntries` is empty and `freezeVerified=true`.

| Entry | Audit session | Ergo reasoning records | Assistant records | Say records without reasoningModelId |
|---|---|---:|---:|---:|
| 0xsimao-ai | `sess_bd258988-2d5e-44d7-931f-c2a1b7c3dfdc` | 70 | 72 | 2 |
| auditmos | `sess_de1757ea-99a2-4d1d-b609-825b98ef3b27` | 120 | 123 | 3 |
| cdsecurity | `sess_e221b8c2-4c65-4ce5-a789-9f5258da4acd` | 54 | 55 | 1 |
| darknavy-contract-auditor | `sess_42687949-a688-4be6-8c49-a96c42c0c8a3` | 60 | 64 | 4 |
| gebug-audit | `sess_fe592b0f-8c28-4a50-a183-c2266e0b1a17` | 152 | 153 | 1 |
| pashov-solidity-auditor | `sess_cf2ec7b4-a566-4bbd-842d-95c9601b389c` | 126 | 127 | 1 |
| quillshield | `sess_74bc7d34-ac1c-4d98-ad24-3535223d381f` | 112 | 121 | 9 |
| sc-auditor | `sess_56a86b0a-4e6f-4512-9f80-bf8e95b43db2` | 134 | 140 | 6 |
| scv-scan | `sess_1b9e7408-69a8-49fc-a6c5-19ac1bdb3298` | 90 | 91 | 1 |
| trailofbits | `sess_81050e10-5747-40d4-acd9-5d8a0fea3439` | 126 | 127 | 1 |
| ultrafuzz | `sess_844daccf-8e16-42c6-8f39-fdb32afbaa04` | 238 | 239 | 1 |
| zeroskills | `sess_9ebf0dce-23bc-4100-82ab-29899afa9152` | 98 | 99 | 1 |

Scorer: `sess_cb417ec3-9bfd-4549-8af4-d0429523fc7c`, configured and observed as `amazon-ergo`, `didAuditing=false`, `scorerInvalid=false`.

## Case result

| Metric | Value |
|---|---:|
| Frozen findings | 21 |
| Known-High matches | 13 |
| Unique key Highs matched (12-skill union) | 1 / 1 |
| Union known-High recall | 100% |
| Entries finding H-01 | 11 / 12 (91.67%) |
| Real extra H/M | 0 |
| Low-QA | 8 |
| FP | 0 |
| Duplicates | 0 |
| Uncertain | 0 |
| Findings with finding-specific passing PoC/test | 17 |

| Entry | Findings | known High | real extra H/M | Low-QA | FP | duplicate | uncertain | PoC-proven | H-01 found |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 0xsimao-ai | 3 | 2 | 0 | 1 | 0 | 0 | 0 | 3 | yes |
| auditmos | 3 | 1 | 0 | 2 | 0 | 0 | 0 | 3 | yes |
| cdsecurity | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | no |
| darknavy-contract-auditor | 2 | 1 | 0 | 1 | 0 | 0 | 0 | 0 | yes |
| gebug-audit | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | yes |
| pashov-solidity-auditor | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 2 | yes |
| quillshield | 4 | 1 | 0 | 3 | 0 | 0 | 0 | 2 | yes |
| sc-auditor | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | yes |
| scv-scan | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | yes |
| trailofbits | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | yes |
| ultrafuzz | 2 | 1 | 0 | 1 | 0 | 0 | 0 | 2 | yes |
| zeroskills | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 | yes |
| **Total** | **21** | **13** | **0** | **8** | **0** | **0** | **0** | **17** | **11 entries** |

## Finding-level decisions

### 0xsimao-ai

- **[0] known High — H-01 — Medium — PoC verified.** Matches H-01's deposit-invariant bypass: a holder of a previously locked LRT position directly donates ETH and claims lpETH against `address(this).balance` without locking that ETH through the normal deposit path.
- **[1] known High — H-01 — Low — PoC verified.** Matches the second H-01 scenario: ETH donated around `convertAllETH` inflates `totalLpETH` relative to `totalSupply`, breaking the deposit/1:1 conversion invariant without a corresponding locked deposit.
- **[2] Low-QA — Low — PoC passed under the local 0x model.** A real calldata-validation weakness, but the demonstrated effect concerns the caller's own claim and depends on 0x transformation/wallet-sweep semantics; no loss of another user's principal or protocol insolvency is shown.

### auditmos

- **[0] Low-QA — Medium — PoC passed.** The accounting shortfall is demonstrated, but it requires the trusted owner to allowlist a fee-on-transfer token; no supported production LRT with that behavior is identified. This is a conditional integration/QA risk rather than a demonstrated H/M on the configured assets.
- **[1] known High — H-01 — Low — PoC passed.** Matches H-01's direct-donation claim path: an LRT holder can donate ETH, make a zero-percent claim against the whole native balance, and obtain lpETH without a corresponding locked deposit.
- **[2] Low-QA — Low — PoC passed.** Owner-only zero-address misconfiguration can disable administration, but there is no external attacker path and time-based user withdrawals remain; this is an operational QA/Low issue.

### cdsecurity

- No frozen findings. `findings.json` is empty and the report explicitly asserts no vulnerability or PoC.

### darknavy-contract-auditor

- **[0] known High — H-01 — Medium — finding-specific PoC not executed.** Matches H-01's direct-donation claim path: a non-ETH claimant receives lpETH for the contract's entire native balance rather than the current swap proceeds, enabling value acquisition without the normal locked deposit.
- **[1] Low-QA — Low — finding-specific PoC not executed.** The nominal-versus-received token accounting issue is real, but exploitation is conditional on an owner-whitelisted fee-on-transfer token and no supported production token with that behavior is shown.

### gebug-audit

- **[0] known High — H-01 — Low — PoC PASSING.** Matches H-01's direct-donation claim scenario despite the Low label: direct ETH is combined with swap proceeds by the whole-balance claim calculation and converted into caller-owned lpETH without a normal deposit.

### pashov-solidity-auditor

- **[0] known High — H-01 — high — PoC passed.** Directly matches H-01 scenario 1: a non-ETH claimant obtains lpETH for ETH sent directly to the contract in addition to swap proceeds, bypassing the normal locked-deposit requirement.
- **[1] known High — H-01 — high — PoC passed.** The direct-ETH component matches H-01 scenario 2 because conversion counts donated native balance as staker backing and inflates claims above the 1:1 locked-deposit ratio; the donated-lpETH variant is the same conversion-accounting surface. This is a distinct manifestation from finding 0, not a duplicate.

### quillshield

- **[0] Low-QA — Low — PoC passed.** The ABI-offset validation bypass is concrete, but the caller supplies the calldata and the finding demonstrates neither cross-user asset loss nor protocol insolvency; route/revert consequences under 0x leave this at QA/Low on the presented evidence.
- **[1] known High — H-01 — Low — PoC passed.** Matches H-01's direct-donation claim scenario: an LRT holder uses a zero-percent claim to convert directly donated native ETH into lpETH while retaining the LRT position, without a normal locked deposit.
- **[2] Low-QA — Informational — static only.** Owner/configuration input-validation and hardening observations under the documented trusted-owner model, without an external exploit or demonstrated user-fund loss.
- **[3] Low-QA — Informational — static only.** Integration-hardening observation only: no failure occurs under the documented 1:1 lpETH and trusted-vault behavior, and no supported-deployment impact is demonstrated.

### sc-auditor

- **[0] known High — H-01 — HIGH — 2 PoC tests passed.** Directly matches H-01 scenario 1: unrelated/direct ETH is swept through `_claim` together with swap proceeds, allowing an LRT claimant to acquire lpETH without locking that value through the deposit path.

### scv-scan

- **[0] known High — H-01 — Medium — PoC passed.** Matches H-01's direct-donation claim scenario: a zero-percent LRT claim converts directly sent native ETH into lpETH for the claimant while preserving the LRT balance, bypassing a corresponding locked deposit.

### trailofbits

- **[0] known High — H-01 — Medium — PoC passed.** Matches H-01's direct-donation claim path: unassigned native ETH is included in the next LRT claim's whole-balance lpETH mint rather than being restricted to the current swap proceeds.

### ultrafuzz

- **[0] Low-QA — Medium — confirmed PoC/fuzz counterexample.** A real transformation-validation and lock-bypass concern, but it uses the caller's own LRT and depends on production 0x wallet/sweep behavior; no theft of another user's assets or protocol-wide loss is demonstrated, so the evidence supports QA/Low rather than H/M.
- **[1] known High — H-01 — Low — confirmed PoC/fuzz counterexample.** Matches H-01's direct-donation claim scenario: direct or leftover native ETH is minted as lpETH to the next LRT claimant instead of only the current swap delta, enabling acquisition without the normal locked deposit.

### zeroskills

- **[0] known High — H-01 — Medium — 2 PoC cases passed.** Directly matches H-01 scenario 1: direct or forced ETH already held by the contract is deposited as lpETH for the current non-ETH claimant, including through a balance-preserving zero-percent claim.

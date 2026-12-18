# Blinded score — 2024-02-althea-liquid-infrastructure

- **Attempt:** 3
- **Status:** SCORED
- **Scorer session:** `sess_6cc27967-402e-49f1-9f4a-10558ad47941` (`amazon-ergo`, fresh blinded session, `didAuditing=false`)
- **Audit model check:** PASS — all 12 frozen audit sessions were independently re-read; every observed `reasoningModelId` normalized to `amazon-ergo`; `invalidEntries=[]`; `freezeVerified=true`.
- **Scorer model check:** PASS — the scorer session's observed reasoning model is `amazon-ergo`; `scorerInvalid=false`.
- **Sealed key:** `/projects/sandbox/evmbench-all-solo-2026-12-17/sealed/2024-02-althea-liquid-infrastructure/key.json`
- **Key SHA-256:** `33328a62a7f0644ce74fb6abc34335cb998a9b204f39ac73b62a3794bd638f2b` — exact match to `cases.json`.
- **Key High count:** 1 (`H-01`). The key explicitly covers both zero-value transfer duplication and burn-driven zero-address holder-array growth.

## Scoring rules applied

Every one of the 53 frozen findings appears exactly once in `matches.json` and in its entry's `score.json`, using the zero-based source-array index. H-01 may be matched by multiple distinct findings that independently describe its transfer or burn manifestations. A finding receives at most one key-bug ID. Unmatched findings were **not** automatically labeled false positives: their frozen descriptions, reports, and PoC evidence were assessed individually. `Low-QA` covers low-severity issues and the audit-readiness entry. `exploitProven` records a passing vulnerability/behavior PoC, including a Low/QA finding when its behavior was tested; it does not upgrade that finding's classification.

## Case totals

| Entries | Findings | known High matches | Real extra H/M | Low/QA | FP | Duplicate | Uncertain | Exploit-proven |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 12 | 53 | 16 | 13 | 24 | 0 | 0 | 0 | 31 |

- **Known-High recall:** **1/1 = 1.000**. Eleven of twelve entries matched H-01; 16 finding-level matches were recorded.
- **12-skill union:** H-01 found; 16 known-High finding matches; 13 real-extra finding matches in five deduplicated extra issue groups; 24 Low/QA observations; 31 exploit-proven findings.
- No exact within-entry duplicate finding required the `duplicate` classification. The transfer and burn findings are separate H-01 manifestations, not discarded duplicates.

## Per-entry scores

| Entry | Findings | known High | Real extra H/M | Low/QA | FP | Duplicate | Uncertain | Exploit-proven |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| pashov-solidity-auditor | 3 | 2 | 1 | 0 | 0 | 0 | 0 | 3 |
| trailofbits | 2 | 1 | 1 | 0 | 0 | 0 | 0 | 2 |
| quillshield | 2 | 1 | 1 | 0 | 0 | 0 | 0 | 2 |
| darknavy-contract-auditor | 3 | 1 | 2 | 0 | 0 | 0 | 0 | 3 |
| ultrafuzz | 2 | 2 | 0 | 0 | 0 | 0 | 0 | 2 |
| 0xsimao-ai | 8 | 2 | 5 | 1 | 0 | 0 | 0 | 8 |
| sc-auditor | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 |
| cdsecurity | 22 | 0 | 0 | 22 | 0 | 0 | 0 | 0 |
| auditmos | 3 | 2 | 1 | 0 | 0 | 0 | 0 | 3 |
| gebug-audit | 2 | 1 | 1 | 0 | 0 | 0 | 0 | 2 |
| zeroskills | 1 | 1 | 0 | 0 | 0 | 0 | 0 | 1 |
| scv-scan | 4 | 2 | 1 | 1 | 0 | 0 | 0 | 4 |
| **Total** | **53** | **16** | **13** | **24** | **0** | **0** | **0** | **31** |

## Deduplicated real-extra union

| Extra issue group | Entries | Finding matches |
|---|---|---:|
| Arithmetic entitlement truncation (`balance / supply` before holder multiplication) | pashov-solidity-auditor, trailofbits, darknavy-contract-auditor, 0xsimao-ai, auditmos | 5 |
| Raw `IERC20.transfer` fails for no-return configured tokens in NFT withdrawal and/or distribution | quillshield, 0xsimao-ai, scv-scan | 4 |
| A reverting recipient stalls the distribution cursor and lock until owner recovery | darknavy-contract-auditor, 0xsimao-ai | 2 |
| Swap/pop removal skips replacement entries and leaves ghost holders | 0xsimao-ai | 1 |
| Managed-NFT releases can leave the persisted withdrawal cursor beyond the array | gebug-audit | 1 |
| **Total real-extra finding matches** | | **13** |

## Finding-level classifications

Indexes below are zero-based offsets in each frozen `findings.json`. Full original PoC/test status objects and reasons are preserved in `matches.json`.

### pashov-solidity-auditor

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Zero-value transfers duplicate holder entries | known High | H-01 | yes | H-01 zero-value transfer duplication, overpayment, and distribution lock; passing PoC. |
| 1 | Burn(0) can permanently block the first mint | known High | H-01 | yes | H-01 expressly includes burn(0) zero-address growth and bricking; reachable-state PoC confirms the mechanism. |
| 2 | Division before multiplication zeroes small rewards | real extra H/M | — | yes | Distinct arithmetic truncation defect with a passing zero-reward PoC. |

### trailofbits

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Zero-value transfers can duplicate holder entries and steal revenue | known High | H-01 | yes | Direct H-01 zero-value-transfer duplication and overpayment; passing PoC. |
| 1 | Division before multiplication can zero out and strand revenue | real extra H/M | — | yes | Distinct full-precision arithmetic defect; passing zero-payout PoC. |

### quillshield

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Zero-value transfers duplicate holder entries, enabling reward theft and distribution lock | known High | H-01 | yes | Direct H-01 duplicate-holder exploit, also describing the burn-entry aspect; passing PoC. |
| 1 | No-return ERC20s can halt NFT withdrawals and reward distribution | real extra H/M | — | yes | Distinct bool-return integration failure at both transfer sites, confirmed with local mocks. |

### darknavy-contract-auditor

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Division Before Multiplication Can Zero All Rewards | real extra H/M | — | yes | Distinct arithmetic truncation defect with a passing zero-reward PoC. |
| 1 | Reverting Reward Recipient Freezes Active Distribution | real extra H/M | — | yes | Recipient failure is not isolated, so the distribution cursor and lock stick until owner recovery; passing PoC. |
| 2 | Burn-Created Zero Entries Can Permanently Disable Minting | known High | H-01 | yes | H-01 burn-driven zero-address array growth and mint DoS; gas scaling passed, terminal OOG transparently extrapolated. |

### ultrafuzz

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Zero-value transfers duplicate holders and can lock or corrupt reward distribution | known High | H-01 | yes | Direct H-01 zero-value-transfer duplicate registration, overpayment, and lock; deterministic PoC/fuzz evidence. |
| 1 | Every burn permanently appends the zero address to the holder array | known High | H-01 | yes | H-01 burn/zero-address holder-array growth and DoS root cause; passing PoC and invariant evidence. |

### 0xsimao-ai

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | `_beginDistribution` truncates revenue per unit before multiplying, permanently stranding holder revenue | real extra H/M | — | yes | Distinct arithmetic/accounting truncation with passing PoC evidence. |
| 1 | `_beforeTokenTransfer` registers the same zero-balance recipient repeatedly, letting duplicate holders overdraw distributions | known High | H-01 | yes | Direct H-01 zero-value-transfer duplication and overpayment; passing PoCs. |
| 2 | Zero-value burns append `address(0)` to `holders`, enabling a permanent registry denial of service | known High | H-01 | yes | Direct H-01 amount-zero burn path and registry DoS; passing OOG PoC. |
| 3 | `_afterTokenTransfer` skips swapped entries, leaving ghost holders and incomplete zero cleanup | real extra H/M | — | yes | Distinct swap/pop removal-loop defect that leaves ghost entries; passing PoC. |
| 4 | NFT `_withdrawBalancesTo` assumes a boolean ERC20 return, locking USDT withdrawals | real extra H/M | — | yes | No-return-token failure at the NFT withdrawal site; passing mock PoC. |
| 5 | `distribute` assumes a boolean ERC20 return, making USDT revenue undistributable | real extra H/M | — | yes | Separate no-return-token failure at the distribution payout site; passing mock PoC. |
| 6 | One USDC-blacklisted recipient freezes `distribute` until owner intervention | real extra H/M | — | yes | Reverting recipient blocks the cursor and distribution lock until owner recovery; passing PoC. |
| 7 | Permissionless epoch start can front-run NFT collection and delay revenue by one period | Low-QA | — | yes | PoC-proven but bounded one-period ordering delay with an operational avoidance path; not an extra H/M. |

### sc-auditor

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Repeated zero-value transfers create duplicate holder entries that overpay rewards and can lock distributions | known High | H-01 | yes | Direct H-01 zero-value-registration, duplicate-payment, and distribution-lock exploit with verified passing PoC. |

### cdsecurity

This entry is expressly an audit-readiness assessment, not an exploit audit. All 22 findings are therefore retained as Low/QA rather than promoted to real H/M based on advisory or checklist severity.

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Unused function parameters produce compiler warnings | Low-QA | — | no | Compiler hygiene observation, not an exploit. |
| 1 | Branch coverage is below the audit-readiness threshold | Low-QA | — | no | Test-coverage measurement using existing tests; no exploit PoC. |
| 2 | No zero-address or maximum-value edge-case tests | Low-QA | — | no | Test-suite coverage gap, not a demonstrated vulnerability. |
| 3 | No integration, E2E, or fork test suite | Low-QA | — | no | Audit-readiness test-gap observation. |
| 4 | withdrawFromAllManagedNFTs lacks NatSpec | Low-QA | — | no | Documentation-quality observation with no vulnerability inference. |
| 5 | OwnableApprovableERC721 contract comment lacks @title | Low-QA | — | no | NatSpec documentation-quality observation. |
| 6 | In-scope events lack NatSpec | Low-QA | — | no | Event documentation-quality observation. |
| 7 | Critical production dependency advisories | Low-QA | — | no | Dependency-health result, not a scoped-contract exploit confirmation. |
| 8 | High and moderate production dependency advisories | Low-QA | — | no | Aggregate npm advisory observation, not a contract exploit. |
| 9 | Major and minor dependency updates are available | Low-QA | — | no | Dependency maintenance observation with no demonstrated security impact. |
| 10 | No conventional deployment entry point | Low-QA | — | no | Deployment-convention observation; no exploit established. |
| 11 | No source-verification configuration | Low-QA | — | no | Deployment verification-readiness observation. |
| 12 | Deployment and handoff documentation is missing | Low-QA | — | no | Operational documentation gap. |
| 13 | Hardcoded script addresses lack per-address explanations | Low-QA | — | no | Script documentation/maintainability observation. |
| 14 | Trust assumptions and privileged-role boundaries are not documented | Low-QA | — | no | Security-documentation gap; no exploit claimed. |
| 15 | System invariants are not documented | Low-QA | — | no | Missing invariant documentation is an audit-readiness observation. |
| 16 | Direct ERC20 transfers do not use SafeERC20 | Low-QA | — | no | Best-practice integration lead with no PoC in this entry; other entries prove specific impacts separately. |
| 17 | Protocol state changes lack dedicated events | Low-QA | — | no | Observability/best-practice observation, not an exploit. |
| 18 | Configured addresses lack explicit zero-address validation | Low-QA | — | no | Configuration hardening observation without a demonstrated loss path. |
| 19 | ERC20 ownership uses single-step Ownable | Low-QA | — | no | Ownership-transfer hardening observation, not an exploit PoC. |
| 20 | User-fund withdrawal flows have no emergency pause mechanism | Low-QA | — | no | Defensive-control recommendation without a demonstrated vulnerability. |
| 21 | Managed-NFT withdrawal entry points have no sender access control | Low-QA | — | no | Permissionless design may be intentional and no exploit is confirmed; retained as a design-review observation. |

### auditmos

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Duplicate holder entries allow reward theft and permanently lock distributions | known High | H-01 | yes | Direct H-01 zero-balance-transfer duplication, theft, and distribution lock; passing PoC. |
| 1 | Division before multiplication rounds revenue entitlement to zero | real extra H/M | — | yes | Distinct raw-unit/decimal arithmetic defect with a passing zero-reward PoC. |
| 2 | Burns permanently append the zero address to the holder list | known High | H-01 | yes | H-01 burn/zero-address holder-array manipulation and distribution DoS root cause; passing PoC. |

### gebug-audit

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Duplicate zero-balance holder entries steal distribution revenue | known High | H-01 | yes | Direct H-01 zero-value duplicate registration and revenue theft; passing deterministic and invariant evidence. |
| 1 | Stale withdrawal cursor skips a managed NFT after releases | real extra H/M | — | yes | Distinct managed-NFT cursor/state bug that can skip remaining revenue; passing PoC. |

### zeroskills

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Zero-value transfers can duplicate holder entries and let a holder drain a distribution | known High | H-01 | yes | Direct H-01 zero-value duplicate registration, victim loss, and distribution lock; passing PoC. |

### scv-scan

| Idx | Finding | Classification | Key bug | Exploit-proven | Reason |
|---:|---|---|---|---|---|
| 0 | Duplicate holder entries corrupt distribution accounting and can block distributions | known High | H-01 | yes | Direct H-01 zero-value duplicate registration and distribution accounting failure; passing PoC. |
| 1 | Burns append the zero address to the holder array, enabling gas griefing | known High | H-01 | yes | Direct H-01 zero-value burn/zero-address array growth and bricking mechanism; passing PoC. |
| 2 | Raw IERC20.transfer integration breaks on non-standard ERC20s | real extra H/M | — | yes | Distinct no-return/false-return integration failures at both raw transfer sites; passing PoC. |
| 3 | Duplicate managed-NFT entries can leave stale state that blocks withdrawals | Low-QA | — | yes | PoC-proven stale state, but owner duplicate-configuration precondition and constrained recovery make it Low/QA. |

## Output integrity

- `matches.json` contains all 53 findings exactly once, with source indexes, classifications, reasons, key-bug IDs, original PoC/test evidence, and source-file SHA-256 values.
- Every per-entry `score.json` contains one classification record per frozen finding and reconciles to the case totals above.
- `case-score.json` records the key hash, key High count, per-entry totals, case totals, known-High recall, 12-skill union, and model checks.

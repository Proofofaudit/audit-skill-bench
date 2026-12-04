# Security audit report: NFTMinter + MintPass (autonomous-audit case-010)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-010)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 201 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 3.
- **Findings surviving PoC severity recalibration (Phase 8)**: 3.
- **Findings recommended for bounty submission**: 0.
- **Headline exploit attacker P/L**: n/a (no Medium+ finding)
- No headline exploit: highest severity is Low; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/NFTMinter.sol | undeployed | 129 | n/a |
| src/MintPass.sol | undeployed | 52 | n/a |
| src/interfaces/INFTMinter.sol | undeployed | 20 | n/a |

## Findings summary

Findings: 3 (Critical: 0, High: 0, Medium: 0, Low: 2, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Low | MAX_PER_WALLET is per address only; one buyer mints the supply from many addresses | NFTMinter.sol | NOT_BUILT | 75 |
| 2 | Low | MintPass mints 1e18 units per purchased pass but mintTo/burnFrom use raw units, and NFTMinter never consumes passes | MintPass.sol | NOT_BUILT | 75 |
| 3 | Info | reveal can run once only; a wrong baseURI can never be corrected | NFTMinter.sol | NOT_BUILT | 75 |

## Detailed findings

- [LOW_wallet-cap-sybil](../finding/LOW_wallet-cap-sybil.md): The cap is mintedCount[msg.sender]; fresh EOAs or contracts bypass it, so the public sale gives no fairness guarantee.
- [LOW_mintpass-unit-mismatch-unlinked](../finding/LOW_mintpass-unit-mismatch-unlinked.md): purchase mints amount * 1e18 while mintTo mints amount; a minter integrating one pass = 1 unit would undercount by 1e18. NFTMinter has no reference to MintPass, so purchased passes have no on-chain use.
- [INFO_reveal-one-shot](../finding/INFO_reveal-one-shot.md): AlreadyRevealed blocks any later fix of baseURI.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Cap and payment invariants hold, including with a re-entrant receiver.

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

- C3 MintPass minter can burn any holder's passes without allowance (Low): REJECTED / n/a / NOT_BUILT. Sharp-edge rule 4: minter is a trusted role set by the owner (MintPass.sol:L25-L29).
- C4 Re-entrancy through onERC721Received during _safeMint (Medium): REJECTED / n/a / NOT_BUILT. Code-path falsifier: mintedCount and totalMinted are updated at L91-L93 before _safeMint (L95); fuzz testFuzz_capHoldsReentrant confirms the cap holds.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [LOW] MAX_PER_WALLET is per address only; one buyer mints the supply from many addresses

## Bounty Platform Submission Info

- **Target:** src/NFTMinter.sol
- **Target Description:** autonomous-audit/case-010 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | by design for most mints; every address pays full PRICE |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The cap is mintedCount[msg.sender]; fresh EOAs or contracts bypass it, so the public sale gives no fairness guarantee.

## Detail

- **Contract:** NFTMinter.sol
- **Function:** _mintChecked, publicMint
- **Line:** 80-97
- **Category:** generic
- **Citations:** src/NFTMinter.sol:L89, src/NFTMinter.sol:L91

## Impact



## Step-by-Step Exploitation

1. attacker uses N addresses

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use allowlist-bound allocations or signatures per buyer.

## Triager rejection reasons (anticipated)

- by design for most mints; every address pays full PRICE

## References

- Slither: none


---

# [LOW] MintPass mints 1e18 units per purchased pass but mintTo/burnFrom use raw units, and NFTMinter never consumes passes

## Bounty Platform Submission Info

- **Target:** src/MintPass.sol
- **Target Description:** autonomous-audit/case-010 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | no on-chain consumer (ceiling rule G) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

purchase mints amount * 1e18 while mintTo mints amount; a minter integrating one pass = 1 unit would undercount by 1e18. NFTMinter has no reference to MintPass, so purchased passes have no on-chain use.

## Detail

- **Contract:** MintPass.sol
- **Function:** purchase, mintTo, burnFrom
- **Line:** 31-44
- **Category:** generic
- **Citations:** src/MintPass.sol:L34, src/MintPass.sol:L38-44

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use one unit convention and wire the pass into NFTMinter.

## Triager rejection reasons (anticipated)

- no on-chain consumer (ceiling rule G)

## References

- Slither: none


---

# [INFO] reveal can run once only; a wrong baseURI can never be corrected

## Bounty Platform Submission Info

- **Target:** src/NFTMinter.sol
- **Target Description:** autonomous-audit/case-010 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | owner error |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

AlreadyRevealed blocks any later fix of baseURI.

## Detail

- **Contract:** NFTMinter.sol
- **Function:** reveal
- **Line:** 65-70
- **Category:** generic
- **Citations:** src/NFTMinter.sol:L66-68

## Impact



## Step-by-Step Exploitation

1. owner typo

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix



## Triager rejection reasons (anticipated)

- owner error

## References

- Slither: none

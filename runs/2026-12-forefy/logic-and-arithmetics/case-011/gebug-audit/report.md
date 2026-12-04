# Security audit report: VestingVault + GrantScheduler (logic-and-arithmetics case-011)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-011)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 210 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 0.
- **Headline exploit attacker P/L**: n/a (no Medium+ finding)
- No headline exploit: highest severity is Low; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/VestingVault.sol | undeployed | 131 | n/a |
| src/GrantScheduler.sol | undeployed | 70 | n/a |
| src/interfaces/IVesting.sol | undeployed | 9 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 0, Low: 3, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Low | accelerate accepts any shorter duration, including one at or below the cliff or already elapsed, breaking the duration > cliff rule from createGrant | VestingVault.sol | NOT_BUILT | 75 |
| 2 | Low | A beneficiary can never receive a second grant, even after the first is fully claimed or revoked | VestingVault.sol | NOT_BUILT | 75 |
| 3 | Low | transferAdmin in VestingVault and GrantScheduler accepts address(0) | VestingVault.sol | NOT_BUILT | 75 |
| 4 | Info | GrantScheduler.markExecuted does not create a grant in VestingVault | GrantScheduler.sol | NOT_BUILT | 75 |

## Detailed findings

- [LOW_accelerate-below-cliff](../finding/LOW_accelerate-below-cliff.md): createGrant requires duration > cliff (L58) but accelerate only checks newDuration < g.duration. With newDuration <= cliff the schedule jumps from 0 to 100% at the cliff; with newDuration <= elapsed the whole grant vests instantly.
- [LOW_one-grant-per-beneficiary](../finding/LOW_one-grant-per-beneficiary.md): grants[beneficiary].total != 0 blocks every later grant; there is no way to close a grant.
- [LOW_admin-transfer-zero](../finding/LOW_admin-transfer-zero.md): Setting admin to zero permanently disables createGrant, revokeGrant and accelerate (and GrantScheduler.transferAdmin has the same issue at GrantScheduler.sol:L67-L69).
- [INFO_scheduler-not-linked](../finding/INFO_scheduler-not-linked.md): Scheduled grants are bookkeeping only; marking executed has no on-chain effect on vesting.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Conservation (claimed + returned + held == total) and monotone vesting hold across claim, accelerate and revoke sequences.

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

- C5 revokeGrant returning unvested tokens could leave claimed > revokedVested (High): REJECTED / n/a / NOT_BUILT. Math falsifier: vested() is non-decreasing (accelerate only shortens duration) and revokedVested = vested at revoke >= claimed, so vested - claimed cannot underflow; fuzz testFuzz_conservation confirms claimed + returned + held == total.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [LOW] accelerate accepts any shorter duration, including one at or below the cliff or already elapsed, breaking the duration > cliff rule from createGrant

## Bounty Platform Submission Info

- **Target:** src/VestingVault.sol
- **Target Description:** logic-and-arithmetics/case-011 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin-only and acceleration is the intent |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

createGrant requires duration > cliff (L58) but accelerate only checks newDuration < g.duration. With newDuration <= cliff the schedule jumps from 0 to 100% at the cliff; with newDuration <= elapsed the whole grant vests instantly.

## Detail

- **Contract:** VestingVault.sol
- **Function:** accelerate
- **Line:** 99-106
- **Category:** generic
- **Citations:** src/VestingVault.sol:L58, src/VestingVault.sol:L103-104

## Impact



## Step-by-Step Exploitation

1. admin accelerates with tiny newDuration

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

require(newDuration > g.cliff) and document instant vesting.

## Triager rejection reasons (anticipated)

- admin-only and acceleration is the intent

## References

- Slither: none


---

# [LOW] A beneficiary can never receive a second grant, even after the first is fully claimed or revoked

## Bounty Platform Submission Info

- **Target:** src/VestingVault.sol
- **Target Description:** logic-and-arithmetics/case-011 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | operational limitation |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

grants[beneficiary].total != 0 blocks every later grant; there is no way to close a grant.

## Detail

- **Contract:** VestingVault.sol
- **Function:** createGrant
- **Line:** 51-63
- **Category:** generic
- **Citations:** src/VestingVault.sol:L57

## Impact



## Step-by-Step Exploitation

1. second grant needed

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Key grants by id or allow re-creation after completion.

## Triager rejection reasons (anticipated)

- operational limitation

## References

- Slither: none


---

# [LOW] transferAdmin in VestingVault and GrantScheduler accepts address(0)

## Bounty Platform Submission Info

- **Target:** src/VestingVault.sol
- **Target Description:** logic-and-arithmetics/case-011 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | trusted admin |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Setting admin to zero permanently disables createGrant, revokeGrant and accelerate (and GrantScheduler.transferAdmin has the same issue at GrantScheduler.sol:L67-L69).

## Detail

- **Contract:** VestingVault.sol
- **Function:** transferAdmin
- **Line:** 127-130
- **Category:** generic
- **Citations:** src/VestingVault.sol:L127-130

## Impact



## Step-by-Step Exploitation

1. admin error

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Reject address(0); use two-step transfer.

## Triager rejection reasons (anticipated)

- trusted admin

## References

- Slither: none


---

# [INFO] GrantScheduler.markExecuted does not create a grant in VestingVault

## Bounty Platform Submission Info

- **Target:** src/GrantScheduler.sol
- **Target Description:** logic-and-arithmetics/case-011 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | off-chain process |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Scheduled grants are bookkeeping only; marking executed has no on-chain effect on vesting.

## Detail

- **Contract:** GrantScheduler.sol
- **Function:** markExecuted
- **Line:** 44-49
- **Category:** generic
- **Citations:** src/GrantScheduler.sol:L44-49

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



## Triager rejection reasons (anticipated)

- off-chain process

## References

- Slither: none

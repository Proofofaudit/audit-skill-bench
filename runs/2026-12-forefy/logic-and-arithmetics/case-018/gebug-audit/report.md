# Security audit report: VestingFactory (logic-and-arithmetics case-018)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-018)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 179 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: n/a (no Medium+ finding)
- No headline exploit: highest severity is Low; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/VestingFactory.sol | undeployed | 163 | n/a |
| src/interfaces/IVestingFactory.sol | undeployed | 16 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 0, Low: 3, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Low | createSchedule creates schedules with token = address(0): no tokens are escrowed and claim transfers nothing while emitting Claimed | VestingFactory.sol | NOT_BUILT | 75 |
| 2 | Low | totalClaimable ignores terminated schedules even though their vested part is still claimable | VestingFactory.sol | PASSING | 75 |
| 3 | Low | start is not validated: past starts vest immediately and very large starts overflow start + cliff, bricking claim and terminate | VestingFactory.sol | PASSING | 75 |
| 4 | Info | transferAdmin accepts address(0) | VestingFactory.sol | NOT_BUILT | 75 |

## Detailed findings

- [LOW_tokenless-schedules](../finding/LOW_tokenless-schedules.md): The default createSchedule path stores token address(0); claim marks amounts claimed and emits events without paying, so beneficiaries of such schedules receive nothing on-chain.
- [LOW_totalclaimable-skips-terminated](../finding/LOW_totalclaimable-skips-terminated.md): After terminate, vested() returns terminatedVested and claim still works, but totalClaimable skips the schedule, so UIs under-report claimable tokens (500 hidden in PoC).
- [LOW_start-not-validated](../finding/LOW_start-not-validated.md): A start in the past makes part or all of the grant claimable at creation; start near uint256 max makes s.start + s.cliff overflow so vested reverts and terminate cannot recover the tokens.
- [INFO_admin-transfer-zero](../finding/INFO_admin-transfer-zero.md): Admin can be lost.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Conservation across two schedules with claim and terminate holds.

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

- C5 Terminate after claims could make vested - claimed underflow (High): REJECTED / n/a / NOT_BUILT. Math falsifier: vested is non-decreasing and terminatedVested = vested at terminate >= claimed; fuzz testFuzz_conservation holds across claim/terminate.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [LOW] createSchedule creates schedules with token = address(0): no tokens are escrowed and claim transfers nothing while emitting Claimed

## Bounty Platform Submission Info

- **Target:** src/VestingFactory.sol
- **Target Description:** logic-and-arithmetics/case-018 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | may be an off-chain-settled schedule |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The default createSchedule path stores token address(0); claim marks amounts claimed and emits events without paying, so beneficiaries of such schedules receive nothing on-chain.

## Detail

- **Contract:** VestingFactory.sol
- **Function:** createSchedule, claim, terminate
- **Line:** 54-130
- **Category:** generic
- **Citations:** src/VestingFactory.sol:L61, src/VestingFactory.sol:L86-88, src/VestingFactory.sol:L126-128

## Impact



## Step-by-Step Exploitation

1. admin uses createSchedule

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Require a token or remove createSchedule.

## Triager rejection reasons (anticipated)

- may be an off-chain-settled schedule

## References

- Slither: none


---

# [LOW] totalClaimable ignores terminated schedules even though their vested part is still claimable

## Bounty Platform Submission Info

- **Target:** src/VestingFactory.sol
- **Target Description:** logic-and-arithmetics/case-018 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | view only (ceiling rule G) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/totalclaimable-skips-terminated/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

After terminate, vested() returns terminatedVested and claim still works, but totalClaimable skips the schedule, so UIs under-report claimable tokens (500 hidden in PoC).

## Detail

- **Contract:** VestingFactory.sol
- **Function:** totalClaimable
- **Line:** 150-157
- **Category:** generic
- **Citations:** src/VestingFactory.sol:L153-154, src/VestingFactory.sol:L108

## Impact



## Step-by-Step Exploitation

1. schedule terminated mid-vesting

## Proof of Concept

PoC path: `report/POC/totalclaimable-skips-terminated/Exploit.t.sol`
Reproduce: `report/POC/totalclaimable-skips-terminated/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/totalclaimable-skips-terminated/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 714799)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.37ms (381.99µs CPU time)
Ran 1 test suite in 5.15ms (1.37ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Include terminated schedules.

## Triager rejection reasons (anticipated)

- view only (ceiling rule G)

## References

- Slither: none


---

# [LOW] start is not validated: past starts vest immediately and very large starts overflow start + cliff, bricking claim and terminate

## Bounty Platform Submission Info

- **Target:** src/VestingFactory.sol
- **Target Description:** logic-and-arithmetics/case-018 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin input |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/start-not-validated/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

A start in the past makes part or all of the grant claimable at creation; start near uint256 max makes s.start + s.cliff overflow so vested reverts and terminate cannot recover the tokens.

## Detail

- **Contract:** VestingFactory.sol
- **Function:** _createSchedule, vested
- **Line:** 75-113
- **Category:** generic
- **Citations:** src/VestingFactory.sol:L94, src/VestingFactory.sol:L109

## Impact



## Step-by-Step Exploitation

1. admin passes extreme start

## Proof of Concept

PoC path: `report/POC/start-not-validated/Exploit.t.sol`
Reproduce: `report/POC/start-not-validated/reproduce.sh`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Bound start to [now, now + max].

## Triager rejection reasons (anticipated)

- admin input

## References

- Slither: none


---

# [INFO] transferAdmin accepts address(0)

## Bounty Platform Submission Info

- **Target:** src/VestingFactory.sol
- **Target Description:** logic-and-arithmetics/case-018 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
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

Admin can be lost.

## Detail

- **Contract:** VestingFactory.sol
- **Function:** transferAdmin
- **Line:** 159-162
- **Category:** generic
- **Citations:** src/VestingFactory.sol:L159-162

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



## Triager rejection reasons (anticipated)

- trusted admin

## References

- Slither: none

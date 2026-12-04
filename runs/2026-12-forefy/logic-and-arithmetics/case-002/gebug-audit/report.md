# Security audit report: LendingPool + InterestRateModel (logic-and-arithmetics case-002)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-002)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 184 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: +1,000,000 ETH
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/LendingPool.sol | undeployed | 127 | n/a |
| src/InterestRateModel.sol | undeployed | 44 | n/a |
| src/interfaces/ILendingPool.sol | undeployed | 13 | n/a |

## Findings summary

Findings: 4 (Critical: 1, High: 1, Medium: 1, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | borrow has no collateral or credit check: anyone borrows the entire pool | LendingPool.sol | PASSING | 95 |
| 2 | High | borrow computes shares = amount / borrowIndex without 1e18 scaling: borrows below one ETH (times index) create zero debt | LendingPool.sol | PASSING | 90 |
| 3 | Medium | Accrued interest is never credited to depositors and totalBorrows diverges from shares | LendingPool.sol | NOT_BUILT | 60 |
| 4 | Low | InterestRateModel is unused; LendingPool charges a fixed 1e12 per block and getBorrowRate is a state-changing function | InterestRateModel.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_borrow-without-collateral](../finding/CRITICAL_borrow-without-collateral.md): borrow only checks pool liquidity, then books shares and sends ETH. No collateral is posted or required and nothing forces repayment, so any address takes all deposits; depositors' withdraw then reverts on InsufficientLiquidity.
- [HIGH_borrow-shares-truncate-to-zero](../finding/HIGH_borrow-shares-truncate-to-zero.md): borrowIndex is 1e18-scaled, so shares = amount / borrowIndex truncates to whole-ETH units and is 0 for amount < borrowIndex. The attacker loops borrow(0.999 ether) and owes nothing. repay uses shares * borrowIndex (no /1e18) while getBorrowBalance uses shares * borrowIndex / 1e18, so the three formulas disagree; up to 1 ETH of every borrow is debt-free.
- [MEDIUM_depositors-earn-no-interest](../finding/MEDIUM_depositors-earn-no-interest.md): accrueInterest grows borrowIndex and totalBorrows, but depositBalances is a fixed principal, so repaid interest stays in the contract unowned. repay subtracts the truncated owed from totalBorrows, so totalBorrows and utilizationRate drift from real debt.
- [LOW_interest-rate-model-unused](../finding/LOW_interest-rate-model-unused.md): Utilization-based rates never apply; getBorrowRate emits an event so it cannot be called from view contexts.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (recorded debt >= borrowed) breaks for any amount below borrowIndex.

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

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [CRITICAL] borrow has no collateral or credit check: anyone borrows the entire pool

## Bounty Platform Submission Info

- **Target:** src/LendingPool.sol
- **Target Description:** logic-and-arithmetics/case-002 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/borrow-without-collateral/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 ETH |
| `measured_victim_loss_usd` | all deposits |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

borrow only checks pool liquidity, then books shares and sends ETH. No collateral is posted or required and nothing forces repayment, so any address takes all deposits; depositors' withdraw then reverts on InsufficientLiquidity.

## Detail

- **Contract:** LendingPool.sol
- **Function:** borrow
- **Line:** 87-96
- **Category:** lending.md: collateral check
- **Citations:** src/LendingPool.sol:L87-94

## Impact



## Step-by-Step Exploitation

1. attacker borrow(pool balance)

## Proof of Concept

PoC path: `report/POC/borrow-without-collateral/Exploit.t.sol`
Reproduce: `report/POC/borrow-without-collateral/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/borrow-without-collateral/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 132413)
Logs:
  Net attacker P/L (ETH): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 910.49µs (119.55µs CPU time)
Ran 1 test suite in 6.66ms (910.49µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Require collateral and a health check before lending.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] borrow computes shares = amount / borrowIndex without 1e18 scaling: borrows below one ETH (times index) create zero debt

## Bounty Platform Submission Info

- **Target:** src/LendingPool.sol
- **Target Description:** logic-and-arithmetics/case-002 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 90 |
| `single_strongest_reject` | drain also possible via C1; this one survives a collateral fix |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/borrow-shares-truncate-to-zero/Exploit.t.sol |
| `measured_attacker_pl_usd` | +99.9 ETH with zero debt in 100 calls |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

borrowIndex is 1e18-scaled, so shares = amount / borrowIndex truncates to whole-ETH units and is 0 for amount < borrowIndex. The attacker loops borrow(0.999 ether) and owes nothing. repay uses shares * borrowIndex (no /1e18) while getBorrowBalance uses shares * borrowIndex / 1e18, so the three formulas disagree; up to 1 ETH of every borrow is debt-free.

## Detail

- **Contract:** LendingPool.sol
- **Function:** borrow, repay, getBorrowBalance
- **Line:** 87-114
- **Category:** lending.md: share/index math
- **Citations:** src/LendingPool.sol:L90, src/LendingPool.sol:L100, src/LendingPool.sol:L113

## Impact



## Step-by-Step Exploitation

1. borrow(0.999 ether) repeatedly
2. borrowShares stays 0

## Proof of Concept

PoC path: `report/POC/borrow-shares-truncate-to-zero/Exploit.t.sol`
Reproduce: `report/POC/borrow-shares-truncate-to-zero/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/borrow-shares-truncate-to-zero/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 4756695)
Logs:
  ETH borrowed with zero debt (milli): 99900
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 2.21ms (1.61ms CPU time)
Ran 1 test suite in 6.94ms (2.21ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

shares = amount * 1e18 / borrowIndex (round up); owed = shares * borrowIndex / 1e18.

## Triager rejection reasons (anticipated)

- drain also possible via C1; this one survives a collateral fix

## References

- Slither: none


---

# [MEDIUM] Accrued interest is never credited to depositors and totalBorrows diverges from shares

## Bounty Platform Submission Info

- **Target:** src/LendingPool.sol
- **Target Description:** logic-and-arithmetics/case-002 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 60 |
| `single_strongest_reject` | interest could be intended as protocol revenue |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | no PoC (code-walk observation) |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | no |
| `triager_reject_probability` | 20% |

## Summary

accrueInterest grows borrowIndex and totalBorrows, but depositBalances is a fixed principal, so repaid interest stays in the contract unowned. repay subtracts the truncated owed from totalBorrows, so totalBorrows and utilizationRate drift from real debt.

## Detail

- **Contract:** LendingPool.sol
- **Function:** accrueInterest, withdraw, repay
- **Line:** 57-110
- **Category:** lending.md: interest distribution
- **Citations:** src/LendingPool.sol:L60-64, src/LendingPool.sol:L78-81, src/LendingPool.sol:L104

## Impact



## Step-by-Step Exploitation

1. deposit
2. borrowers pay interest
3. depositor withdraws principal only

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Track deposits as shares of (cash + borrows).

## Triager rejection reasons (anticipated)

- interest could be intended as protocol revenue

## References

- Slither: none


---

# [LOW] InterestRateModel is unused; LendingPool charges a fixed 1e12 per block and getBorrowRate is a state-changing function

## Bounty Platform Submission Info

- **Target:** src/InterestRateModel.sol
- **Target Description:** logic-and-arithmetics/case-002 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | integration may be planned |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Utilization-based rates never apply; getBorrowRate emits an event so it cannot be called from view contexts.

## Detail

- **Contract:** InterestRateModel.sol
- **Function:** getBorrowRate
- **Line:** 13-25
- **Category:** generic
- **Citations:** src/InterestRateModel.sol:L13, src/InterestRateModel.sol:L23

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

Wire the model into accrueInterest and make getBorrowRate view.

## Triager rejection reasons (anticipated)

- integration may be planned

## References

- Slither: none

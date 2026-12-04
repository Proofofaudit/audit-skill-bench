# Security audit report: LendingCore + PriceAccumulator (logic-and-arithmetics case-001)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-001)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 205 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 5.
- **Findings surviving PoC severity recalibration (Phase 8)**: 5.
- **Findings recommended for bounty submission**: 4.
- **Headline exploit attacker P/L**: +1,000,000 tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/LendingCore.sol | undeployed | 134 | n/a |
| src/PriceAccumulator.sol | undeployed | 62 | n/a |
| src/interfaces/IOracle.sol | undeployed | 9 | n/a |

## Findings summary

Findings: 5 (Critical: 1, High: 2, Medium: 1, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | getPrice returns the running sum of all sampled spot prices divided by a constant 10, not a time-weighted average | PriceAccumulator.sol | PASSING | 95 |
| 2 | High | liquidate pays the liquidator the borrower's entire collateral and erases the debt without the liquidator repaying anything | LendingCore.sol | PASSING | 90 |
| 3 | High | Oracle spot price is the ratio of the oracle contract's own token balances, manipulable by donation | PriceAccumulator.sol | PASSING | 85 |
| 4 | Medium | repay reduces debt without collecting any tokens; borrow likewise transfers nothing | LendingCore.sol | PASSING | 80 |
| 5 | Low | healthFactor uses the 75% collateral factor while liquidation uses 85%, so HF < 1 does not mean liquidatable | LendingCore.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_cumulative-price-not-twap](../finding/CRITICAL_cumulative-price-not-twap.md): update adds one spot sample per block to _cumulativePrice forever and getPrice returns _cumulativePrice / TWAP_WINDOW. With a constant spot, the price is 0.1x spot after one update, 1x after ten, and grows linearly afterwards. Anyone can call update. Right after the first update every borrower is liquidatable at 10% of the real price; later the price inflates without bound.
- [HIGH_liquidate-free-seizure](../finding/HIGH_liquidate-free-seizure.md): Once borrowedAmounts > 85% of collateral value, any caller receives all of collateralBalances[borrower] and the debt is set to 0; no repayment is pulled and seizure is not proportional to debt plus a bonus.
- [HIGH_spot-from-balances-donation](../finding/HIGH_spot-from-balances-donation.md): _spotPrice uses balanceOf(this) of both tokens, so anyone moves the price by transferring tokens to the oracle. Before the first update getPrice returns this spot directly; every update samples it. Donating weth inflates collateral value (borrow 10x in PoC); donating token deflates it and makes positions liquidatable.
- [MEDIUM_repay-without-payment](../finding/MEDIUM_repay-without-payment.md): repay only decrements borrowedAmounts; no transferFrom is made. Borrowers clear debt for free and withdraw collateral. borrow also only books debt, so the market has no asset flow and its accounting does not match balances.
- [LOW_health-factor-uses-collateral-factor](../finding/LOW_health-factor-uses-collateral-factor.md): Off-chain consumers reading healthFactor see positions as unhealthy before they can be liquidated.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (constant spot gives constant TWAP) breaks immediately.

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

# [CRITICAL] getPrice returns the running sum of all sampled spot prices divided by a constant 10, not a time-weighted average

## Bounty Platform Submission Info

- **Target:** src/PriceAccumulator.sol
- **Target Description:** logic-and-arithmetics/case-001 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | none; update is permissionless |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/cumulative-price-not-twap/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 tokens (victim collateral) |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

update adds one spot sample per block to _cumulativePrice forever and getPrice returns _cumulativePrice / TWAP_WINDOW. With a constant spot, the price is 0.1x spot after one update, 1x after ten, and grows linearly afterwards. Anyone can call update. Right after the first update every borrower is liquidatable at 10% of the real price; later the price inflates without bound.

## Detail

- **Contract:** PriceAccumulator.sol
- **Function:** update, getPrice
- **Line:** 48-61
- **Category:** oracle-integration.md: TWAP computation
- **Citations:** src/PriceAccumulator.sol:L50-52, src/PriceAccumulator.sol:L58-60

## Impact



## Step-by-Step Exploitation

1. borrowers healthy at spot
2. attacker calls update() once
3. liquidate(victim) at getPrice = spot / 10

## Proof of Concept

PoC path: `report/POC/cumulative-price-not-twap/Exploit.t.sol`
Reproduce: `report/POC/cumulative-price-not-twap/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/cumulative-price-not-twap/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 1866721)
Logs:
  getPrice after 1 update (1e18 = spot): 100000000000000000
  Attacker seized (tokens): 1001000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 2.96ms (1.56ms CPU time)
Ran 1 test suite in 5.40ms (2.96ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Store (cumulative, timestamp) checkpoints and divide the delta by elapsed time over the window.

## Triager rejection reasons (anticipated)

- none; update is permissionless

## References

- Slither: none


---

# [HIGH] liquidate pays the liquidator the borrower's entire collateral and erases the debt without the liquidator repaying anything

## Bounty Platform Submission Info

- **Target:** src/LendingCore.sol
- **Target Description:** logic-and-arithmetics/case-001 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 90 |
| `single_strongest_reject` | needs an undercollateralized position |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/liquidate-free-seizure/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Once borrowedAmounts > 85% of collateral value, any caller receives all of collateralBalances[borrower] and the debt is set to 0; no repayment is pulled and seizure is not proportional to debt plus a bonus.

## Detail

- **Contract:** LendingCore.sol
- **Function:** liquidate
- **Line:** 100-111
- **Category:** lending.md: liquidation math
- **Citations:** src/LendingCore.sol:L105-109

## Impact



## Step-by-Step Exploitation

1. price drops 13%
2. attacker liquidate(victim)
3. attacker receives 100% of collateral for free

## Proof of Concept

PoC path: `report/POC/liquidate-free-seizure/Exploit.t.sol`
Reproduce: `report/POC/liquidate-free-seizure/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/liquidate-free-seizure/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 306016)
Logs:
  Net attacker P/L (tokens): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.76ms (349.07µs CPU time)
Ran 1 test suite in 5.07ms (1.76ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Require the liquidator to repay debt and seize debt-value times (1 + bonus) of collateral.

## Triager rejection reasons (anticipated)

- needs an undercollateralized position

## References

- Slither: none


---

# [HIGH] Oracle spot price is the ratio of the oracle contract's own token balances, manipulable by donation

## Bounty Platform Submission Info

- **Target:** src/PriceAccumulator.sol
- **Target Description:** logic-and-arithmetics/case-001 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | borrow transfers no asset in this contract, so the borrow-side gain is accounting only; the liquidation side is real |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/spot-from-balances-donation/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

_spotPrice uses balanceOf(this) of both tokens, so anyone moves the price by transferring tokens to the oracle. Before the first update getPrice returns this spot directly; every update samples it. Donating weth inflates collateral value (borrow 10x in PoC); donating token deflates it and makes positions liquidatable.

## Detail

- **Contract:** PriceAccumulator.sol
- **Function:** _spotPrice, getPrice
- **Line:** 41-46
- **Category:** oracle-integration.md: spot price manipulation
- **Citations:** src/PriceAccumulator.sol:L42-45, src/PriceAccumulator.sol:L59

## Impact



## Step-by-Step Exploitation

1. attacker transfers 9,000 weth to the oracle
2. borrow 7,500 against collateral worth 1,000

## Proof of Concept

PoC path: `report/POC/spot-from-balances-donation/Exploit.t.sol`
Reproduce: `report/POC/spot-from-balances-donation/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/spot-from-balances-donation/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 280318)
Logs:
  Borrowed vs honest max: 10
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.28ms (212.03µs CPU time)
Ran 1 test suite in 4.70ms (1.28ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use a real AMM TWAP or Chainlink feed; never read raw balances.

## Triager rejection reasons (anticipated)

- borrow transfers no asset in this contract, so the borrow-side gain is accounting only; the liquidation side is real

## References

- Slither: none


---

# [MEDIUM] repay reduces debt without collecting any tokens; borrow likewise transfers nothing

## Bounty Platform Submission Info

- **Target:** src/LendingCore.sol
- **Target Description:** logic-and-arithmetics/case-001 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | no lent asset exists, so loss is limited to accounting integrity |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/repay-without-payment/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

repay only decrements borrowedAmounts; no transferFrom is made. Borrowers clear debt for free and withdraw collateral. borrow also only books debt, so the market has no asset flow and its accounting does not match balances.

## Detail

- **Contract:** LendingCore.sol
- **Function:** repay, borrow
- **Line:** 71-86
- **Category:** lending.md: repayment accounting
- **Citations:** src/LendingCore.sol:L77, src/LendingCore.sol:L81-85

## Impact



## Step-by-Step Exploitation

1. deposit, borrow
2. repay(all) for free
3. withdrawCollateral(all)

## Proof of Concept

PoC path: `report/POC/repay-without-payment/Exploit.t.sol`
Reproduce: `report/POC/repay-without-payment/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/repay-without-payment/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 345577)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.78ms (343.08µs CPU time)
Ran 1 test suite in 5.28ms (1.78ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Pull the debt asset in repay and transfer it out in borrow.

## Triager rejection reasons (anticipated)

- no lent asset exists, so loss is limited to accounting integrity

## References

- Slither: none


---

# [LOW] healthFactor uses the 75% collateral factor while liquidation uses 85%, so HF < 1 does not mean liquidatable

## Bounty Platform Submission Info

- **Target:** src/LendingCore.sol
- **Target Description:** logic-and-arithmetics/case-001 benchmark source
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
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Off-chain consumers reading healthFactor see positions as unhealthy before they can be liquidated.

## Detail

- **Contract:** LendingCore.sol
- **Function:** healthFactor
- **Line:** 113-119
- **Category:** generic
- **Citations:** src/LendingCore.sol:L104, src/LendingCore.sol:L118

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

Use LIQUIDATION_BPS in healthFactor.

## Triager rejection reasons (anticipated)

- view only (ceiling rule G)

## References

- Slither: none

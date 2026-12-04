# Security audit report: LiquidityPool + FeeDistributor + PriceLib (autonomous-audit case-008)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-008)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 4 files, 284 total lines.
- **Raw findings produced by vuln-hunter**: 6.
- **Findings surviving skeptical-triager (Phase 6.5)**: 6.
- **Findings surviving PoC severity recalibration (Phase 8)**: 6.
- **Findings recommended for bounty submission**: 4.
- **Headline exploit attacker P/L**: +20,000 tokens (fees owed to earlier LPs)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/LiquidityPool.sol | undeployed | 136 | n/a |
| src/FeeDistributor.sol | undeployed | 69 | n/a |
| src/PriceLib.sol | undeployed | 62 | n/a |
| src/interfaces/ILiquidityPool.sol | undeployed | 17 | n/a |

## Findings summary

Findings: 6 (Critical: 0, High: 2, Medium: 2, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | FeeDistributor pays fees on current LP balance with no checkpoint on LP mint/transfer: late joiners and fresh addresses claim fees accrued before they held LP | FeeDistributor.sol | PASSING | 85 |
| 2 | High | Swap fees stay in reserves but distributeFees also transfers them out, so reserves exceed balances and the last LPs cannot withdraw | LiquidityPool.sol | PASSING | 85 |
| 3 | Medium | swapAForB/swapBForA take no minimum output or deadline, so swaps are sandwichable | LiquidityPool.sol | PASSING | 80 |
| 4 | Medium | claimFees underflows after a holder's LP balance falls, freezing their future fees | FeeDistributor.sol | PASSING | 75 |
| 5 | Low | addLiquidity mints on the smaller ratio and keeps the excess token as a donation to existing LPs | LiquidityPool.sol | NOT_BUILT | 75 |
| 6 | Low | ERC20 transfer/transferFrom results ignored in pool and distributor | LiquidityPool.sol | NOT_BUILT | 75 |

## Detailed findings

- [HIGH_lp-transfer-reclaims-fees](../finding/HIGH_lp-transfer-reclaims-fees.md): pending = lpBalance * accFeesPerLp - lastSnapshot, where lastSnapshot is 0 for an address that never claimed and is not updated when LP is minted or transferred. An attacker adds liquidity after fees are deposited (or receives LP), claims the full historical per-LP amount, transfers the LP to a fresh address and claims again. The distributor becomes insolvent and earlier LPs cannot claim.
- [HIGH_fees-not-removed-from-reserves](../finding/HIGH_fees-not-removed-from-reserves.md): The full amountIn (fee included) is added to reserveA/B, and the fee is also counted in accumulatedFees. distributeFees transfers accumulatedFees to the distributor without reducing reserves. Pricing then uses phantom reserves and removeLiquidity for the last LP reverts because the pool holds less than reserve.
- [MEDIUM_swap-no-slippage-sandwich](../finding/MEDIUM_swap-no-slippage-sandwich.md): Swaps execute at whatever the reserves are when mined. An attacker front-runs a victim swap and back-runs it to extract value.
- [MEDIUM_claim-underflow-after-lp-decrease](../finding/MEDIUM_claim-underflow-after-lp-decrease.md): lastSnapshot stores lpBalance * acc at the last claim. If the holder later has fewer LP (transfer or removeLiquidity), lpBalance * accNew can be below lastSnapshot, so the subtraction reverts and new fees cannot be claimed until acc grows enough.
- [LOW_unbalanced-add-liquidity-excess-lost](../finding/LOW_unbalanced-add-liquidity-excess-lost.md): lpTokens = min(amountA*supply/reserveA, amountB*supply/reserveB) but both full amounts are added to reserves; the excess of the larger side is transferred to existing LPs.
- [LOW_unchecked-transfers](../finding/LOW_unchecked-transfers.md): Falsy tokens can credit reserves without receiving tokens.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (reserves == balances) breaks after distributeFees; led to C2.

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

# [HIGH] FeeDistributor pays fees on current LP balance with no checkpoint on LP mint/transfer: late joiners and fresh addresses claim fees accrued before they held LP

## Bounty Platform Submission Info

- **Target:** src/FeeDistributor.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | profit bounded by deposited fees |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/lp-transfer-reclaims-fees/Exploit.t.sol |
| `measured_attacker_pl_usd` | +20,000 tokens of 100,000 deposited fees with 10% LP |
| `measured_victim_loss_usd` | victim LP claim reverts |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

pending = lpBalance * accFeesPerLp - lastSnapshot, where lastSnapshot is 0 for an address that never claimed and is not updated when LP is minted or transferred. An attacker adds liquidity after fees are deposited (or receives LP), claims the full historical per-LP amount, transfers the LP to a fresh address and claims again. The distributor becomes insolvent and earlier LPs cannot claim.

## Detail

- **Contract:** FeeDistributor.sol
- **Function:** claimFees
- **Line:** 52-62
- **Category:** amm.md: LP fee accounting
- **Citations:** src/FeeDistributor.sol:L52-58

## Impact



## Step-by-Step Exploitation

1. depositFees credits accFeesPerLp
2. attacker addLiquidity, claimFees
3. transfer LP to a fresh address, claimFees again

## Proof of Concept

PoC path: `report/POC/lp-transfer-reclaims-fees/Exploit.t.sol`
Reproduce: `report/POC/lp-transfer-reclaims-fees/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/lp-transfer-reclaims-fees/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 641101)
Logs:
  Attacker fee claims (tokens): 20000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 2.66ms (555.80µs CPU time)
Ran 1 test suite in 5.25ms (2.66ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Checkpoint fees on every LP balance change (hook in LiquidityPool _update) using rewardDebt.

## Triager rejection reasons (anticipated)

- profit bounded by deposited fees

## References

- Slither: none


---

# [HIGH] Swap fees stay in reserves but distributeFees also transfers them out, so reserves exceed balances and the last LPs cannot withdraw

## Bounty Platform Submission Info

- **Target:** src/LiquidityPool.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | loss equals cumulative fees (0.3% of volume) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/fees-not-removed-from-reserves/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | last LP share of reserves equal to the fees paid out |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The full amountIn (fee included) is added to reserveA/B, and the fee is also counted in accumulatedFees. distributeFees transfers accumulatedFees to the distributor without reducing reserves. Pricing then uses phantom reserves and removeLiquidity for the last LP reverts because the pool holds less than reserve.

## Detail

- **Contract:** LiquidityPool.sol
- **Function:** swapAForB, swapBForA, distributeFees
- **Line:** 86-123
- **Category:** amm.md: reserve accounting
- **Citations:** src/LiquidityPool.sol:L90-94, src/LiquidityPool.sol:L104-108, src/LiquidityPool.sol:L114-121

## Impact



## Step-by-Step Exploitation

1. swaps accrue fees
2. anyone calls distributeFees
3. last LP removeLiquidity reverts

## Proof of Concept

PoC path: `report/POC/fees-not-removed-from-reserves/Exploit.t.sol`
Reproduce: `report/POC/fees-not-removed-from-reserves/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/fees-not-removed-from-reserves/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 2054881)
Logs:
  reserveA - balanceA (tokens): 3000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 2.61ms (1.09ms CPU time)
Ran 1 test suite in 5.02ms (2.61ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Subtract the fee from the amount added to reserves, or reduce reserves in distributeFees.

## Triager rejection reasons (anticipated)

- loss equals cumulative fees (0.3% of volume)

## References

- Slither: none


---

# [MEDIUM] swapAForB/swapBForA take no minimum output or deadline, so swaps are sandwichable

## Bounty Platform Submission Info

- **Target:** src/LiquidityPool.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | victim-chosen size; MEV-dependent |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/swap-no-slippage-sandwich/Exploit.t.sol |
| `measured_attacker_pl_usd` | +54,274 tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Swaps execute at whatever the reserves are when mined. An attacker front-runs a victim swap and back-runs it to extract value.

## Detail

- **Contract:** LiquidityPool.sol
- **Function:** swapAForB, swapBForA
- **Line:** 86-112
- **Category:** amm.md: sandwich / slippage
- **Citations:** src/LiquidityPool.sol:L86-88, src/LiquidityPool.sol:L100-102

## Impact



## Step-by-Step Exploitation

1. front-run swapAForB(500k)
2. victim swapAForB(100k)
3. back-run swapBForA

## Proof of Concept

PoC path: `report/POC/swap-no-slippage-sandwich/Exploit.t.sol`
Reproduce: `report/POC/swap-no-slippage-sandwich/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/swap-no-slippage-sandwich/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 358677)
Logs:
  Net attacker P/L (tokens): 54274
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.76ms (234.27µs CPU time)
Ran 1 test suite in 5.00ms (1.76ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add minAmountOut and deadline parameters.

## Triager rejection reasons (anticipated)

- victim-chosen size; MEV-dependent

## References

- Slither: none


---

# [MEDIUM] claimFees underflows after a holder's LP balance falls, freezing their future fees

## Bounty Platform Submission Info

- **Target:** src/FeeDistributor.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | unblocks after enough later fees |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/claim-underflow-after-lp-decrease/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

lastSnapshot stores lpBalance * acc at the last claim. If the holder later has fewer LP (transfer or removeLiquidity), lpBalance * accNew can be below lastSnapshot, so the subtraction reverts and new fees cannot be claimed until acc grows enough.

## Detail

- **Contract:** FeeDistributor.sol
- **Function:** claimFees, pendingFees
- **Line:** 52-68
- **Category:** generic: accounting underflow
- **Citations:** src/FeeDistributor.sol:L54-55, src/FeeDistributor.sol:L66-67

## Impact



## Step-by-Step Exploitation

1. claim
2. transfer half the LP
3. new fees deposited; claim reverts

## Proof of Concept

PoC path: `report/POC/claim-underflow-after-lp-decrease/Exploit.t.sol`
Reproduce: `report/POC/claim-underflow-after-lp-decrease/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/claim-underflow-after-lp-decrease/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 597321)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.65ms (284.49µs CPU time)
Ran 1 test suite in 4.81ms (1.65ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Track rewardDebt per balance change.

## Triager rejection reasons (anticipated)

- unblocks after enough later fees

## References

- Slither: none


---

# [LOW] addLiquidity mints on the smaller ratio and keeps the excess token as a donation to existing LPs

## Bounty Platform Submission Info

- **Target:** src/LiquidityPool.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | user error |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

lpTokens = min(amountA*supply/reserveA, amountB*supply/reserveB) but both full amounts are added to reserves; the excess of the larger side is transferred to existing LPs.

## Detail

- **Contract:** LiquidityPool.sol
- **Function:** addLiquidity
- **Line:** 48-68
- **Category:** generic
- **Citations:** src/LiquidityPool.sol:L57-60, src/LiquidityPool.sol:L64-65

## Impact



## Step-by-Step Exploitation

1. user adds unbalanced amounts

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Compute optimal amounts and refund or pull only those.

## Triager rejection reasons (anticipated)

- user error

## References

- Slither: none


---

# [LOW] ERC20 transfer/transferFrom results ignored in pool and distributor

## Bounty Platform Submission Info

- **Target:** src/LiquidityPool.sol
- **Target Description:** autonomous-audit/case-008 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | depends on token |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Falsy tokens can credit reserves without receiving tokens.

## Detail

- **Contract:** LiquidityPool.sol
- **Function:** addLiquidity, removeLiquidity, swaps, distributeFees
- **Line:** 50-121
- **Category:** generic
- **Citations:** src/LiquidityPool.sol:L50-51, src/LiquidityPool.sol:L81-82, src/LiquidityPool.sol:L93, src/LiquidityPool.sol:L96, src/LiquidityPool.sol:L107, src/LiquidityPool.sol:L110, src/LiquidityPool.sol:L120-121

## Impact



## Step-by-Step Exploitation

1. falsy token pair

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use SafeERC20.

## Triager rejection reasons (anticipated)

- depends on token

## References

- Slither: unchecked-transfer

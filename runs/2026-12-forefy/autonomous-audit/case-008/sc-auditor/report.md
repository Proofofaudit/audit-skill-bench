# Security Audit Report: forefy autonomous-audit case-008 (LiquidityPool, FeeDistributor, PriceLib)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (LiquidityPool.sol, FeeDistributor.sol, PriceLib.sol, interfaces/)`.

Summary: 5 proved, 2 confirmed (unproven), 1 detected candidates, 0 design tradeoffs, 0 discarded. Hotspots from HUNT: 8.

## 1. Proved Findings

### [HIGH] FeeDistributor snapshots are per address and not updated on LP transfers, so the same LP tokens can claim fees repeatedly from fresh addresses  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/FeeDistributor.sol` lines 52-62, `claimFees`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

pending = lpBalance * accFeesPerLp - lastSnapshot[msg.sender]. lastSnapshot is only written in claimFees and LiquidityPool has no transfer hook. After claiming, a holder transfers the LP tokens to a new address whose snapshot is 0 and claims the full historical accumulator again. Repeating drains all fees owed to other LPs; also a new LP that buys LP tokens can claim fees accrued before they held them.

**Impact:** Theft of all undistributed fees from other LPs.

**Exploit sketch:**

1. lp1 and eve each add 1000/1000
1. 100A+100B fees deposited
1. eve claims 50A
1. eve transfers LP to eve2, eve2 claims 50A
1. lp1 claim reverts (insufficient balance)

Numeric example: eve takes 100 of 100 fees (test_exploit_HS001).

**Remediation:** Use rewardDebt updated on every LP balance change (hook in LiquidityPool._update) or stake LP into the distributor.

### [HIGH] Swap fees are added to reserves and also tracked in accumulatedFees and sent out by distributeFees, so reserves overstate balances and the last LPs cannot withdraw  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/LiquidityPool.sol` lines 86-123, `swapAForB, swapBForA, distributeFees`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

swapAForB adds the full amountAIn (fee included) to reserveA and also records feeA in accumulatedFeesA. distributeFees transfers accumulatedFees out without reducing reserves. After distribution reserveA > tokenA.balanceOf(pool); removeLiquidity of the remaining supply computes amounts from inflated reserves and the transfer reverts. Fees are effectively paid twice (to reserves and to the distributor) out of LP principal.

**Impact:** Pool insolvency; last LP(s) cannot fully exit; price computed from wrong reserves.

**Exploit sketch:**

1. lp1 adds 1000/1000
1. trader swaps 500A
1. distributeFees sends 1.5A out
1. lp1 removeLiquidity(all) reverts

Numeric example: reserveA 1500 vs balance 1498.5 (test_exploit_HS002).

**Remediation:** Exclude the fee from reserves (reserveA += amountAIn - feeA) or do not forward fees separately.

### [MEDIUM] distributeFees sends tokens to FeeDistributor without updating its accumulators, so swap fees are permanently stuck  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/LiquidityPool.sol` lines 114-123, `LiquidityPool.distributeFees, FeeDistributor.depositFees`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (-1). Both sustained/escalated; proof passed

FeeDistributor only credits LPs through depositFees (which pulls tokens with transferFrom and increases accFeesPerLp). LiquidityPool.distributeFees uses plain transfer, so accFeesPerLp never changes and the tokens cannot be claimed; FeeDistributor has no sweep function.

**Impact:** All swap fees forwarded are lost to LPs.

**Exploit sketch:**

1. swap
1. distributeFees
1. claimFees reverts NothingToClaim

Numeric example: 0.3A stuck in distributor (test_exploit_HS003).

**Remediation:** Have the pool approve and call depositFees, or add a notify function.

### [MEDIUM] claimFees and pendingFees underflow and revert when an LP's balance drops after a claim, locking their remaining fees  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/FeeDistributor.sol` lines 52-68, `claimFees, pendingFees`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

lastSnapshot stores lpBalance*acc at claim time. If the LP later holds fewer tokens (transfer or removeLiquidity), lpBalance*acc can be below the snapshot and the subtraction reverts, so the user cannot claim fees earned afterwards until acc grows enough.

**Impact:** DoS of fee claims for LPs who reduced their position.

**Exploit sketch:**

1. lp1 claims
1. lp1 transfers half LP
1. fees deposited
1. claimFees panics 0x11

Numeric example: test_exploit_HS004.

**Remediation:** Track per-user accrued fees with rewardDebt updated on balance changes.

### [MEDIUM] Swaps and liquidity operations have no slippage (minOut) or deadline parameters, enabling sandwich attacks  (HS-005)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS005` passed)
- **Location:** `src/LiquidityPool.sol` lines 48-112, `swapAForB, swapBForA, addLiquidity, removeLiquidity`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

swapAForB/swapBForA accept only the input amount; output is whatever the reserves give at execution. An MEV searcher front-runs to move the price and back-runs to profit; addLiquidity also uses min() of ratios, so a skewed pool donates the excess of one token.

**Impact:** Traders and LPs lose value to sandwiching.

**Exploit sketch:**

1. eve swaps 500A
1. trader swaps 10A
1. eve swaps back

Numeric example: trader receives < half the quoted output (test_exploit_HS005).

**Remediation:** Add minAmountOut and deadline parameters.

## 2. Confirmed (Unproven)

### [MEDIUM] FeeDistributor uses instantaneous LP balance, so a just-in-time LP can capture fees from a depositFees call  (HS-007)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/FeeDistributor.sol` lines 37-62, `depositFees, claimFees`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

depositFees spreads fees over the current LP totalSupply and claims use the current balance. Anyone can add liquidity right before a deposit (or buy LP tokens afterwards, HS-001), claim and leave, diluting long-term LPs.

**Impact:** Fee dilution for long-term LPs.

**Remediation:** Time-weight or checkpoint LP balances.

### [LOW] Unchecked ERC20 return values and no fee-on-transfer handling  (HS-008)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/LiquidityPool.sol` lines 48-123, `addLiquidity, removeLiquidity, swaps, distributeFees, FeeDistributor.depositFees/claimFees`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

All transfer/transferFrom results are ignored and amounts are credited as sent. A false-returning token lets users mint LP or receive swaps without paying; fee-on-transfer tokens make reserves exceed balances.

**Impact:** Accounting break with non-standard tokens.

**Remediation:** SafeERC20 and balance-delta accounting.

## 3. Detected Candidates

### [LOW] First depositor can inflate LP share price via donation (no minimum liquidity lock)  (HS-006)

- **Status:** candidate | **Confidence:** Likely | **Category:** economic_differential | **Proof:** none
- **Location:** `src/LiquidityPool.sol` lines 48-68, `addLiquidity`
- **DA chain:** ATTACK sustained (-2) / VERIFY degraded (-3). Degraded/mixed DA chain; no proof

addLiquidity uses internal reserves, not balances, so direct donations do not change the price; but the first depositor can mint a tiny supply (sqrt of 1 wei each) and later deposits round down via min(), losing up to one share's worth.

**Impact:** Small rounding loss for later depositors.

**Remediation:** Burn MINIMUM_LIQUIDITY on first mint.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` x14 across LiquidityPool/FeeDistributor: confirmed but low impact for the intended standard tokens (HS-008). Medium `incorrect-equality` in claimFees (pendingA == 0 && pendingB == 0): benign. Medium `reentrancy-no-eth` in swaps: nonReentrant present; false positive. Low `reentrancy-benign`: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `LiquidityPool` (src/LiquidityPool.sol): Constant-product AMM for tokenA/tokenB with 0.3% fee; LP shares are this ERC20; accumulated fees are forwarded to FeeDistributor.
- `FeeDistributor` (src/FeeDistributor.sol): Distributes deposited fees to LP holders pro rata via accFeesPerLp accumulators and per-user snapshots.
- `PriceLib` (src/PriceLib.sol): AMM math helpers (getAmountOut/In, quote, spot price, sqrt, min).

**Key invariants:**

- INV-001: reserveA/B <= actual token balances of the pool.
- INV-002: Each LP's fee claim equals their share of fees during the time they held LP tokens; sum of claims <= fees deposited.
- INV-003: Swap fees reach LPs (either via reserves or via FeeDistributor).
- INV-004: LPs can always remove their liquidity.
- INV-005: Traders receive at least a user-acceptable output.

**Trust assumptions:**

- owner honest (only sets feeDistributor)
- LPs, traders untrusted
- tokens standard ERC20

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | Fee snapshots not updated on LP transfer: claim, transfer LP, claim again |
| HS-002 | accounting_entitlement | high | Swap fee stays in reserves and is also sent to FeeDistributor: reserves exceed balances |
| HS-003 | semantic_consistency | high | distributeFees transfers tokens without calling depositFees: fees stuck |
| HS-004 | callback_liveness | medium | claimFees underflows when LP balance decreased after a claim |
| HS-005 | economic_differential | medium | No minAmountOut/deadline on swaps or liquidity ops: sandwich |
| HS-006 | economic_differential | medium | First depositor / donation share-price manipulation, no minimum liquidity |
| HS-007 | adversarial_deep | medium | Flash-acquired LP captures depositFees (no time weighting) |
| HS-008 | token_oracle_statefulness | low | Unchecked transfer return values; fee-on-transfer tokens break reserves |

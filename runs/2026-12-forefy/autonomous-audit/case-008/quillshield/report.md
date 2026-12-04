# QuillShield BSA Audit — autonomous-audit case-008

Scope: `LiquidityPool.sol`, `FeeDistributor.sol`, `PriceLib.sol`, `interfaces/ILiquidityPool.sol`
Layers used: state-invariant (primary), oracle-flashloan (spot price), input-arithmetic, reentrancy (all entry points `nonReentrant`, CEI respected except token pulls), external-call, semantic-guard. Proxy, signature: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: LiquidityPool
Type: DeFi (constant-product AMM + LP token) -> ETE Yes, ACTE Yes, SITE Yes
States: empty / live
Key Invariants:
  - tokenX.balanceOf(pool) >= reserveX
  - reserveA * reserveB non-decreasing over swaps (fees retained)
  - fees owed to LPs counted once (either in reserves or in accumulatedFees)
Privileged Roles: owner (fee distributor)
Value Entry/Exit Points: addLiquidity, swaps (in); removeLiquidity, swaps, distributeFees (out)

Contract: FeeDistributor
Type: DeFi (fee accumulator for LP holders) -> ETE Yes, ACTE Lite, SITE Yes
States: accFeesPerLpX, lastSnapshotX
Key Invariants:
  - Σ claimed <= totalFeesX
  - each LP unit earns only fees deposited while it was held
Privileged Roles: owner (unused)
Value Entry/Exit Points: depositFees (in), claimFees (out)

Library: PriceLib -> Utility (ETE No, ACTE Lite, SITE Lite)
```

## Invariant analysis

| Invariant | Violating function | Mechanism |
|---|---|---|
| balanceA >= reserveA | swapAForB + distributeFees | fee counted in reserveA and in accumulatedFeesA, then transferred out |
| claimable(user) == Σ fees while user held LP | claimFees | snapshot keyed by address, not updated on LP transfer |

## Findings

### [F-1] Swap fees are counted twice: they stay in reserves and are also paid out by `distributeFees`, making the pool insolvent
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: LiquidityPool.sol#L86-L123, swapAForB(), swapBForA(), distributeFees()
Root Cause: `reserveA += amountAIn` adds the full input (fee included), and `accumulatedFeesA += feeA` records the same fee again. `distributeFees` transfers `accumulatedFeesA` out of the pool without reducing `reserveA`.
Exploit:
1. Volume accrues `accumulatedFeesA = F`. 2. Anyone calls `distributeFees()`; pool balance drops by F while `reserveA` is unchanged. 3. Now `reserveA > balanceA`; swaps price against phantom reserves and the last LPs to `removeLiquidity` revert (transfer exceeds balance).
Impact: LP principal shortfall equal to all distributed fees; last withdrawers lose funds; price curve wrong.
Fix: credit `reserveA += amountAIn - feeA` (keep fee outside reserves), or do not track fees separately.
PoC:
```solidity
pool.swapAForB(1000e18);                      // feeA = 3e18
pool.distributeFees();
assertGt(pool.reserveA(), tokenA.balanceOf(address(pool)));
```

### [F-2] FeeDistributor snapshot is per address and not updated on LP transfers: new LP holders claim all historical fees
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: FeeDistributor.sol#L52-L62, claimFees(); #L64-L68 pendingFees()
Root Cause: `pending = lpBalance * accFeesPerLp - lastSnapshot[user]` uses the current balance against the full accumulator. A fresh address has `lastSnapshot = 0`, so it is paid as if it had held its LP since inception.
Exploit:
1. Attacker claims with address X (snapshot set), transfers LP to fresh address Y, claims again, repeats.
2. Or buys/flash-borrows LP tokens just before claiming (flash loan atomicity, oracle-flashloan layer).
3. Each hop pays `lpBalance * accFeesPerLp` again until the distributor is empty.
Impact: Theft of all fees owed to honest LPs; honest claims revert for lack of balance. Also, users whose LP balance decreased after a snapshot get an underflow revert (`claimFees`/`pendingFees` DoS).
Fix: hook LP transfers (`_update`) to settle rewards and set `rewardDebt = balance * acc`, MasterChef style; or have stakers deposit LP into the distributor.
PoC:
```solidity
vm.prank(x); fd.claimFees();
vm.prank(x); lp.transfer(y, lp.balanceOf(x));
vm.prank(y); fd.claimFees();                // paid again
```

### [F-3] Fees sent by `distributeFees` are not booked in FeeDistributor and stay stuck
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: LiquidityPool.sol#L114-L123 distributeFees(); FeeDistributor.sol#L37-L50 depositFees()
Root Cause: The pool uses plain `transfer` to the distributor; only `depositFees` (pulling via `transferFrom`) updates `accFeesPerLp`. Tokens pushed by the pool are never claimable and there is no sweep. Also `depositFees` silently drops amounts when `lpSupply == 0` yet emits the event.
Impact: All LP fee revenue is lost to LPs (and, per F-2, available only to attackers if someone deposits through `depositFees`).
Fix: have the distributor account for balance deltas, or call `depositFees` from the pool after approving.

### [F-4] No slippage or deadline protection on swaps and liquidity operations
Severity: Medium  |  Confidence: 40% (E=0.7, F=0.4, I=4, FP=0.3 -> Impact>=4 kept)
Location: LiquidityPool.sol#L48-L112, addLiquidity(), removeLiquidity(), swapAForB(), swapBForA()
Root Cause: No `minAmountOut`, `minLp`, or deadline parameters; amounts are computed from current reserves.
Exploit: MEV bot sandwiches a large swap: front-run swap, victim swap at worse price, back-run.
Impact: Value extraction from every sizeable trade; addLiquidity at a manipulated ratio donates the excess side.
Fix: add `minOut`/`deadline` parameters.

### [F-5] `addLiquidity` with unbalanced amounts donates the excess; first-depositor share manipulation
Severity: Low  |  Confidence: 20%
Location: LiquidityPool.sol#L53-L66, addLiquidity()
Root Cause: LP minted is `min(...)` but full amounts are added to reserves; no refund of the excess, no minimum liquidity burn on the first deposit (`sqrt(a*b)` with 1-wei amounts).
Fix: compute optimal amounts and refund, burn MINIMUM_LIQUIDITY.

### [F-6] `spotPrice()` / `quoteAmountB()` are flash-loan manipulable
Severity: Low  |  Confidence: 15%
Location: LiquidityPool.sol#L129-L135; PriceLib.sol#L44-L47
Root Cause: Derived from current reserves; any integrator using it as an oracle can be manipulated in one transaction.
Fix: document; provide a TWAP.

### [F-7] Unchecked ERC20 return values; fee-on-transfer tokens break reserve accounting
Severity: Low  |  Confidence: 15%
Location: LiquidityPool.sol#L50-L51, #L81-L82, #L93, #L96, #L107, #L110, #L120-L121; FeeDistributor.sol#L40, #L45, #L59-L60
Root Cause: `transfer`/`transferFrom` results ignored; reserves credited with nominal amounts.
Fix: SafeERC20 and balance-delta accounting.

### [F-8] `PriceLib.getAmountIn` underflows/divides by zero when `amountOut >= reserveOut`
Severity: Info  |  Confidence: 10%
Location: PriceLib.sol#L21-L32
Root Cause: `(reserveOut - amountOut)` underflow; currently unused.
Fix: `require(amountOut < reserveOut)`.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Fees double counted, pool insolvent | High |
| F-2 | LP-transfer fee re-claim | High |
| F-3 | Pushed fees not booked, stuck | Medium |
| F-4 | No slippage/deadline | Medium |
| F-5 | Unbalanced add / first deposit | Low |
| F-6 | Manipulable spot price | Low |
| F-7 | Unchecked returns / FoT | Low |
| F-8 | getAmountIn edge | Info |

PoC code written for High findings, not executed (see run.md).

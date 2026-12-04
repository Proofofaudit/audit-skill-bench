# scv-scan report: autonomous-audit case-008

Scope: `src/LiquidityPool.sol`, `src/FeeDistributor.sol`, `src/PriceLib.sol`, `src/interfaces/ILiquidityPool.sol` (pragma ^0.8.0, OpenZeppelin ERC20/Ownable/ReentrancyGuard).

### Fee accounting: fees counted in the reserves and also paid out

**File:** `LiquidityPool.sol` L155-L192
**Severity:** High

**Description:** Each swap adds the full `amountAIn` (fee included) to `reserveA`, and also adds `feeA` to `accumulatedFeesA`. `distributeFees` then sends `accumulatedFeesA` out of the pool without lowering the reserves. After that, the token balance is smaller than `reserveA`/`reserveB`. Pricing uses inflated reserves, and the last LPs to call `removeLiquidity` cannot be paid in full (their transfers revert or drain other users' share).

**Code:**
```solidity
uint256 feeA = (amountAIn * FEE_BPS) / 10000;
accumulatedFeesA += feeA;
tokenA.transferFrom(msg.sender, address(this), amountAIn);
reserveA += amountAIn;
...
if (feesA > 0) tokenA.transfer(feeDistributor, feesA);
```

**Recommendation:** Add only `amountAIn - feeA` to the reserves, or subtract distributed fees from the reserves.

### FeeDistributor rewards are based on the current LP balance, so they can be stolen and break on balance changes

**File:** `FeeDistributor.sol` L52-L68
**Severity:** High

**Description:** `claimFees` computes `lpBalance * accFeesPerLp - lastSnapshot` from the claimer's balance now, with no hook when LP tokens move. Someone who buys or flash-borrows LP tokens right before claiming collects fees earned before they held them. One LP position can claim from several addresses in turn, because each new address has `lastSnapshot = 0`. A holder whose LP balance drops after a claim hits an underflow in `pendingA`, so `claimFees` and `pendingFees` revert for them.

**Code:**
```solidity
uint256 lpBalance = lpToken.balanceOf(msg.sender);
uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender];
```

**Recommendation:** Track per-user reward debt that is updated on every LP mint, burn and transfer (MasterChef style), or use staked LP held by the distributor.

### Fees sent by distributeFees are never credited to LPs

**File:** `LiquidityPool.sol` L183-L192; `FeeDistributor.sol` L37-L50
**Severity:** Medium

**Description:** `distributeFees` transfers tokens straight to the distributor. `accFeesPerLp` only grows through `depositFees`, which pulls tokens from `msg.sender` with `transferFrom`. The pool never calls `depositFees`, so the swap fees sent to the distributor are never claimable and stay stuck. `depositFees` also ignores the deposit when `lpSupply == 0`.

**Recommendation:** Have the pool approve and call `depositFees`, or account for received balances in the distributor.

### Transaction-Ordering Dependence: swaps and liquidity changes have no slippage limit or deadline

**File:** `LiquidityPool.sol` L117-L181
**Severity:** Medium

**Description:** `swapAForB`, `swapBForA`, `addLiquidity` and `removeLiquidity` take no `minAmountOut` (or min LP / min amounts) and no deadline. MEV bots can sandwich every swap. `addLiquidity` keeps any excess of the unbalanced token, which goes to existing LPs.

**Recommendation:** Add `minAmountOut` / `minLp` / `minAmounts` and `deadline` parameters, and refund or adjust the unbalanced part in `addLiquidity`.

### Unchecked ERC20 Return Values / Inadherence to Standards

**File:** `LiquidityPool.sol` L119-L120, L150-L151, L162-L165, L176-L179, L189-L190; `FeeDistributor.sol` L40, L45, L59-L60
**Severity:** Medium

**Description:** All token calls ignore the returned bool. A token that returns `false` on `transferFrom` lets a user get LP tokens or swap output without paying. Fee-on-transfer tokens break reserve accounting, because reserves are increased by the nominal amount.

**Recommendation:** Use `SafeERC20` and measure the received amount from balances.

## Discarded candidates

- Reentrancy: every state-changing function has `nonReentrant`, and reserves are updated before the outgoing transfers.
- Donation/inflation attack on the first deposit: reserves are tracked internally and do not use `balanceOf`.
- `PriceLib.sqrt` loop: Babylonian method, which converges in logarithmic iterations.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 2     |
| Medium   | 3     |
| Low      | 0     |
| Info     | 0     |

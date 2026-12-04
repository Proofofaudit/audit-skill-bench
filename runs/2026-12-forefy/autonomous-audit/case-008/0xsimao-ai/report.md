# Security Review — LiquidityPool / FeeDistributor / PriceLib

**Scope:** 3 files, 3 contracts (LiquidityPool.sol, FeeDistributor.sol, PriceLib.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 1 Medium · 1 Low · 1 Info

A constant-product AMM. `LiquidityPool` holds `tokenA`/`tokenB`, tracks `reserveA`/`reserveB` as internal accounting, mints LP tokens to liquidity providers, charges a 30 bps swap fee accumulated in `accumulatedFeesA/B`, and periodically ships those fees to `FeeDistributor`. `FeeDistributor` splits received fees pro-rata to LP holders using an accumulator (`accFeesPerLp`) and a per-user snapshot. Tracked totals: `reserveA/B`, `accumulatedFeesA/B`, `totalFeesA/B`, `accFeesPerLpA/B`, per-user `lastSnapshot`. The party left short by a desync is the last LP to withdraw and the LPs who earned fees before a late entrant.

## Systemic observations

Two independent accounting desyncs: swap fees are double-counted (added to reserves and distributed out of them), and fee entitlement is computed from a live LP balance with a per-user snapshot that starts at zero.

## H-1. `FeeDistributor::claimFees()` lets a newly-acquired LP position claim the entire historical fee accrual

**Description:**

`claimFees` computes `pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender]` using the caller's **current** `lpToken.balanceOf` (FeeDistributor.sol:56) and a per-user snapshot that is only written when the user claims. A user who acquires LP tokens after fees have accrued has `lastSnapshotA == 0`, so their first claim pays `lpBalance * accFeesPerLpA / PRECISION` — the full historical per-LP accrual, as if they had held since inception. Entitlement is never checkpointed when LP tokens are minted or transferred.

Attack path: 1. Fees accrue to `accFeesPerLpA = X` while Alice holds all LP. 2. Bob buys/receives `B` LP tokens. 3. Bob calls `claimFees` and receives `B * X / PRECISION` tokenA he never earned. 4. The fee pool is drained; Alice's later claim reverts for lack of balance.

Impact: theft of accrued fees from existing LPs; fee-pool insolvency. Victim: pre-existing LP holders. High.

**Recommended Mitigation:**

Checkpoint each account's `lastSnapshot` on every LP mint/burn/transfer (e.g. hook the LP token's `_update`), so a new holder's baseline equals the current accumulator at acquisition time.

**Fix review:**

## H-2. Swap fees are added to reserves and then distributed out, making the pool insolvent

**Description:**

In `swapAForB`, the full `amountAIn` (fee included) is added to `reserveA` (LiquidityPool.sol:104) while the fee portion is also tracked in `accumulatedFeesA` (LiquidityPool.sol:99). `distributeFees` later transfers `accumulatedFeesA` tokenA to the distributor (LiquidityPool.sol:122) **without decrementing `reserveA`**. After distribution, `reserveA` overstates the real tokenA balance by the distributed fee amount. Since `removeLiquidity` pays `amountA = lpTokens * reserveA / supply` off the inflated `reserveA`, early removers over-withdraw and the last LP out cannot be paid. `swapBForA`/`accumulatedFeesB` have the identical shape.

Attack path: 1. Swaps accumulate `accumulatedFeesA = F`; `reserveA` includes `F`. 2. `distributeFees` sends `F` away; real balance is now `reserveA - F`. 3. LPs call `removeLiquidity` in sequence; the sum of payouts targets `reserveA`, which exceeds the balance by `F`, so the final remover's `tokenA.transfer` reverts.

Impact: pool insolvency / stuck last-LP funds. High.

**Recommended Mitigation:**

Either exclude the fee from `reserveA` on swap (add only `amountAIn - feeA` to the reserve) or decrement `reserveA`/`reserveB` by the distributed amounts inside `distributeFees`.

**Fix review:**

## M-1. `claimFees`/`pendingFees` underflow when a holder's LP balance decreases

**Description:**

`lastSnapshotA[msg.sender]` is set to `lpBalance * accFeesPerLpA / PRECISION` at claim time (FeeDistributor.sol:60). If the holder later transfers LP tokens away, their `lpBalance` drops, so on the next call `(lpBalance * accFeesPerLpA)/PRECISION - lastSnapshotA[msg.sender]` underflows and reverts (Solidity ≥0.8). `claimFees` and the `pendingFees` view then revert for that account until the accumulator rises enough to cover the gap, stranding their claimable fees.

**Recommended Mitigation:**

Track entitlement on an absolute per-user accrued basis updated on balance changes, not as `balance * accumulator` with a stored product; this is resolved by the H-1 checkpoint fix.

**Fix review:**

## L-1. First liquidity provision has no minimum-liquidity lock

**Description:**

`addLiquidity` mints `sqrt(amountA * amountB)` to the first provider with no `MINIMUM_LIQUIDITY` burn (LiquidityPool.sol:60). Because reserves are internal accounting rather than `balanceOf`, the classic donation-inflation attack is blunted, but the absence still allows a first provider to mint a dust LP supply and skews subsequent proportional mints via `min(...)` truncation.

**Recommended Mitigation:**

Burn a small `MINIMUM_LIQUIDITY` on the first mint, as in Uniswap V2.

**Fix review:**

## I-1. ERC20 transfer return values are unchecked throughout

**Description:**

`LiquidityPool` (add/remove/swap/distribute) and `FeeDistributor` (deposit/claim) call `transfer`/`transferFrom` without checking the boolean or using `SafeERC20`. For no-revert-on-failure or fee-on-transfer tokens the internal reserve/fee accounting diverges from real balances.

**Recommended Mitigation:**

Use `SafeERC20` and measure received amounts for fee-on-transfer tokens.

**Fix review:**

## Unverified leads

- `PriceLib.getAmountIn` — computed with `+1` rounding but never used by the swap paths; dead relative to current flows.

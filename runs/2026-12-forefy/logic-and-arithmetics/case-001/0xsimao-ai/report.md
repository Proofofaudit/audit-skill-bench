# Security Review — LendingCore / PriceAccumulator

**Scope:** 2 files, 2 contracts (LendingCore.sol, PriceAccumulator.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 1 Medium · 1 Info

A collateralized lending core. Users deposit `collateralToken`, borrow against it up to a 75% collateral factor (debt tracked as an abstract `borrowedAmounts`), and are liquidated once debt exceeds 85% of collateral value. All valuations come from `PriceAccumulator.getPrice()`, which is meant to be a block-sampled TWAP of a token/WETH pool. The money model's solvency hinges entirely on that price being correct; the party left short by a wrong price is whoever holds the opposite side of an over-borrow or a dodged liquidation.

## Systemic observations

Both price paths are broken: the "TWAP" divides by a constant rather than the sample count, and the spot read is taken from manipulable live balances.

## H-1. `PriceAccumulator.getPrice()` divides the cumulative price by a constant, not the sample count

**Description:**

`getPrice` returns `_cumulativePrice / TWAP_WINDOW` with `TWAP_WINDOW` hardcoded to 10 (PriceAccumulator.sol:62). `_cumulativePrice` accumulates one `spot` per block each time `update()` runs (PriceAccumulator.sol:53-56), with no bound on the number of samples and no division by the actual number of samples. After `k` updating blocks the reported price is `k * spot / 10`: it reads low for the first 10 blocks and then grows without limit as more updates land. Anyone can call `update()` once per block to drive `getPrice` arbitrarily high (or the protocol simply drifts there over time).

Attack path: 1. Attacker deposits collateral. 2. Over ~N blocks calls `update()` each block so `_cumulativePrice ≈ N * spot`. 3. `getPrice ≈ N*spot/10`, inflating `collateralValue` in `borrow`, so the attacker borrows far beyond the true 75% limit; symmetrically a borrower can dodge `liquidate` by keeping the reported price high.

Impact: over-borrowing / blocked liquidation, i.e. protocol insolvency. High.

**Recommended Mitigation:**

Compute a real time-weighted average: divide the cumulative by the elapsed sample count (or use `(cumulativeNow - cumulativeThen) / (blockNow - blockThen)`), and bound the window.

**Fix review:**

## H-2. Spot price is read from the accumulator's live balances and is donation-manipulable

**Description:**

`_spotPrice` computes `wethBal * 1e18 / tokenBal` from `balanceOf(address(this))` of both tokens (PriceAccumulator.sol:44-49). Anyone can transfer tokens or WETH into the contract to move the ratio within a single transaction. This feeds both `update()` (so the cumulative is poisoned) and `getPrice()` while `_lastUpdateBlock == 0` (which returns `_spotPrice()` directly). A single large donation lets an attacker set the price used by every `LendingCore` valuation.

Attack path: 1. Attacker sends WETH to the accumulator to spike `_spotPrice`. 2. Calls `borrow` while collateral is valued at the manipulated price, or avoids liquidation. 3. Reverses the donation afterward.

Impact: arbitrary collateral mis-valuation → over-borrow / dodged liquidation. High.

**Recommended Mitigation:**

Derive price from a real pool's reserves/observations (e.g. a Uniswap TWAP oracle) rather than this contract's spot `balanceOf`.

**Fix review:**

## M-1. `liquidate` erases debt and hands all collateral to the liquidator without any repayment

**Description:**

`liquidate` (LendingCore.sol:116) seizes the borrower's entire collateral to the liquidator and zeroes both `collateralBalances` and `borrowedAmounts`, but the liquidator pays nothing and the debt is simply deleted rather than repaid. If `borrowedAmounts` corresponds to real lent value (the model tracks it as owed), the lender/protocol absorbs the full cleared debt while the liquidator takes all collateral, which over-rewards liquidation and leaves the debt side short.

**Recommended Mitigation:**

Require the liquidator to repay the outstanding debt (or a close factor) and seize only proportional collateral plus a bounded bonus.

**Fix review:**

## I-1. `borrow`/`repay` move no underlying asset

**Description:**

`borrow` and `repay` only adjust the abstract `borrowedAmounts` counter; no borrow token is transferred. If a borrowable asset is intended, the transfer legs are missing; the review treats debt as abstract accordingly.

**Recommended Mitigation:**

Wire the borrow asset transfers, or document that debt accounting is external.

**Fix review:**

## Unverified leads

- `PriceAccumulator.getPrice` — the broken divisor also means collateral is systematically under-valued for the first 10 update blocks, which could cause spurious liquidations early in a window; exact timeline depends on update cadence.

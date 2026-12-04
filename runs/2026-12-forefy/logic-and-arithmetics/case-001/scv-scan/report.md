# scv-scan report: logic-and-arithmetics case-001

Scope: `src/LendingCore.sol`, `src/PriceAccumulator.sol`, `src/interfaces/IOracle.sol` (pragma ^0.8.0).

### Broken TWAP: price is cumulative sum / fixed 10 and grows with every update

**File:** `PriceAccumulator.sol` L48-L61
**Severity:** Critical

**Description:** `update()` is permissionless and adds the spot price to `_cumulativePrice` once per block. `getPrice()` returns `_cumulativePrice / TWAP_WINDOW` with `TWAP_WINDOW = 10`. That is a sum, not an average over a window, and it never subtracts old values. After N updates, the price is about N/10 times the spot. An attacker calls `update()` in many blocks to inflate the collateral price, then borrows far more than the collateral is worth in `LendingCore`. Before the first update the price is the raw spot price.

**Code:**
```solidity
_cumulativePrice += spot;
...
return _cumulativePrice / TWAP_WINDOW;
```

**Recommendation:** Store cumulative price weighted by elapsed time with timestamped observations, and divide the difference between two observations by the elapsed time (Uniswap V2 style).

### Spot price from balanceOf is manipulable by donation

**File:** `PriceAccumulator.sol` L41-L46, L48-L61
**Severity:** High

**Description:** `_spotPrice` is `wethBal * 1e18 / tokenBal` using the oracle contract's own token balances. Anyone can transfer WETH to the oracle to raise the price, or collateral tokens to lower it. Before the first `update` `getPrice` returns this spot directly. Afterwards a donation followed by `update()` feeds into the cumulative sum. The attacker inflates the price to over-borrow, or deflates it to make healthy borrowers liquidatable.

**Recommendation:** Use a manipulation-resistant oracle (Chainlink, or a time-weighted average from a real AMM), not balances an attacker can change.

### Repay and liquidate move no tokens: debt can be erased for free

**File:** `LendingCore.sol` L71-L86, L100-L111
**Severity:** High

**Description:** `repay` lowers `borrowedAmounts` without collecting any payment, so a borrower can borrow, call `repay(type(uint256).max)` at no cost, and then withdraw all collateral. `liquidate` clears the borrower's debt and gives the liquidator the borrower's entire collateral without the liquidator repaying anything. `borrow` also never transfers a borrowed asset, so the debt accounting has no connection to real funds.

**Code:**
```solidity
function repay(uint256 amount) external nonReentrant {
    ...
    borrowedAmounts[msg.sender] -= repayAmount;
```

**Recommendation:** Transfer the debt asset in `borrow`/`repay`, and require the liquidator to repay the debt.

### Liquidation seizes the full collateral with no close factor

**File:** `LendingCore.sol` L100-L111
**Severity:** Medium

**Description:** Once the debt exceeds 85% of the collateral value, `liquidate` takes all collateral, even if the debt is much smaller (for example a debt of 86 against collateral worth 100). The borrower loses the surplus.

**Recommendation:** Seize only the collateral that covers the repaid debt plus a bounded bonus, and apply a close factor.

### Health factor uses the borrow factor, not the liquidation threshold

**File:** `LendingCore.sol` L113-L119
**Severity:** Low

**Description:** `healthFactor` uses `COLLATERAL_FACTOR_BPS` (75%), while liquidation uses `LIQUIDATION_BPS` (85%). It reports positions as unhealthy (< 1e18) that cannot be liquidated, which misleads integrators and keepers.

**Recommendation:** Compute the health factor with `LIQUIDATION_BPS`.

## Discarded candidates

- Reentrancy: all entry points have `nonReentrant` and token return values are checked.
- Division by zero in `_spotPrice`: guarded by `NoLiquidity`.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 2     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 0     |

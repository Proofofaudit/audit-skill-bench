# scv-scan report: logic-and-arithmetics case-006

Scope: `src/StableLending.sol`, `src/CollateralOracle.sol`, `src/interfaces/IStableLending.sol` (pragma ^0.8.0).

### Collateral is valued without the oracle (1:1 with debt)

**File:** `StableLending.sol` L99-L149; `CollateralOracle.sol` L36-L39
**Severity:** High

**Description:** `StableLending` never reads `CollateralOracle`. `borrow`, `withdrawCollateral`, `liquidate` and `healthFactor` compare ETH collateral wei directly with debt units (`collateral * 100 / 150`). If the debt is meant to be in stable value, a fall in the collateral price never makes a position liquidatable, and bad debt builds up. Since there is no interest and the "price" never moves, the liquidation path is effectively unreachable. The oracle's staleness protection is unused.

**Code:**
```solidity
uint256 maxBorrow = collateral[msg.sender] * 100 / COLLATERAL_FACTOR;
```

**Recommendation:** Value collateral as `collateral * oracle.getPrice() / 1e18` in every solvency check.

### liquidate pays the liquidator the full collateral without repaying the debt

**File:** `StableLending.sol` L127-L138
**Severity:** High

**Description:** `liquidate` is not payable and collects nothing. It clears the user's debt and sends the user's entire collateral to the caller. Anyone who can liquidate takes all the collateral for free, the protocol's lent ETH is never recovered, and the borrower loses all surplus collateral (no close factor or bonus cap).

**Code:**
```solidity
collateral[user] = 0;
debt[user] = 0;
totalDebt -= cleared;
(bool ok,) = msg.sender.call{value: seized}("");
```

**Recommendation:** Make the liquidator repay `cleared` (payable, with `msg.value >= repayAmount`) and seize only debt value plus a bounded bonus.

### Borrowed ETH comes from other users' collateral

**File:** `StableLending.sol` L94-L125
**Severity:** Medium

**Description:** Borrowed ETH is paid from the same balance that holds all users' collateral, and there is no separate lending reserve. When borrowers withdraw or are liquidated, the remaining collateral holders' withdrawals can fail for lack of ETH.

**Recommendation:** Keep a separate debt asset (mint a stablecoin or use a lending reserve) apart from collateral.

### Missing zero-address check in transferOwnership

**File:** `CollateralOracle.sol` L41-L44
**Severity:** Low

**Description:** `transferOwnership(address(0))` locks the oracle forever. `getPrice` then goes stale after one hour, which would block any integration that relies on it.

**Recommendation:** Reject `address(0)`, or use a two-step ownership transfer.

## Discarded candidates

- Reentrancy: every function has `nonReentrant` and state is updated before calls.
- Timestamp dependence in staleness: 1-hour window.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 2     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 0     |

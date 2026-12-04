# scv-scan report: logic-and-arithmetics case-002

Scope: `src/LendingPool.sol`, `src/InterestRateModel.sol`, `src/interfaces/ILendingPool.sol` (pragma ^0.8.0).

### Insufficient Access Control: borrow requires no collateral

**File:** `LendingPool.sol` L131-L140
**Severity:** Critical

**Description:** `borrow` only checks that the pool has enough ETH. It never checks collateral, deposits or any limit, so any address can borrow and keep every depositor's ETH.

**Code:**
```solidity
if (address(this).balance < amount) revert InsufficientLiquidity();
uint256 shares = amount / borrowIndex;
...
(bool ok,) = msg.sender.call{value: amount}("");
```

**Recommendation:** Require collateral and enforce a collateral factor before lending.

### Lack of Precision: borrow shares computed as amount / borrowIndex (missing 1e18 scale)

**File:** `LendingPool.sol` L134-L135
**Severity:** High

**Description:** `borrowIndex` is 1e18-scaled, so `amount / borrowIndex` loses 18 decimals. Any borrow below about 1 ETH (and below `borrowIndex` once interest accrues) records 0 shares. The borrower owes nothing and `repay` has nothing to collect. Larger borrows are rounded down to whole-ETH shares.

**Recommendation:** `shares = amount * 1e18 / borrowIndex`, rounded up.

### repay owed amount is shares * borrowIndex (not divided by 1e18), so repay is impossible and totalBorrows underflows

**File:** `LendingPool.sol` L142-L158
**Severity:** High

**Description:** `owed = borrowShares * borrowIndex` is 1e18 times too large and does not match `getBorrowBalance` (which divides by 1e18). Any borrower with shares > 0 cannot repay, because `msg.value >= owed` is unreachable. `totalBorrows -= owed` also underflows. Debts can never be closed. `repay` also has no `whenNotPaused` check, which is acceptable, but it lets anyone repay any `borrower`.

**Code:**
```solidity
uint256 owed = borrowShares[borrower] * borrowIndex;
require(msg.value >= owed, "insufficient");
...
totalBorrows -= owed;
```

**Recommendation:** `owed = shares * borrowIndex / 1e18` (rounded up), consistent with `getBorrowBalance`.

### Interest accrues to totalBorrows but never to depositors

**File:** `LendingPool.sol` L101-L129, L160-L163
**Severity:** Medium

**Description:** `accrueInterest` grows `totalBorrows` and `borrowIndex`, but `depositBalances`/`totalDeposits` never change, so interest paid by borrowers is never claimable by depositors and stays stuck in the contract. `utilizationRate` can exceed 100% as interest accrues. `InterestRateModel` is never used: the pool applies a fixed `INTEREST_RATE_PER_BLOCK`.

**Recommendation:** Use deposit shares that appreciate with accrued interest, and use the rate model.

### InterestRateModel: getSupplyRate divides before multiplying and has no reserveFactor bound

**File:** `InterestRateModel.sol` L27-L38
**Severity:** Low

**Description:** `borrowRate * utilization / SCALE * (SCALE - reserveFactor) / SCALE` truncates in the middle of the calculation, and `reserveFactor > SCALE` underflows and reverts. `getBorrowRate` is non-view (it emits an event), so view callers cannot use it.

**Recommendation:** `borrowRate * utilization * (SCALE - reserveFactor) / (SCALE * SCALE)`, and require `reserveFactor <= SCALE`.

## Discarded candidates

- Reentrancy: every entry point has `nonReentrant`, and state is updated before the calls.
- Forced ETH via `receive`: no strict balance equality is used.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 2     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 0     |

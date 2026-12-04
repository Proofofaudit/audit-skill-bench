# Security Review — LendingPool / InterestRateModel

**Scope:** 3 files, 2 contracts (LendingPool.sol, InterestRateModel.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 2 Medium · 1 Info

`LendingPool` is an ETH money market. Depositors send ETH; borrowers draw ETH and owe a share-based debt that grows via a per-block `borrowIndex`. Tracked totals: `totalDeposits`, `totalBorrows`, `borrowIndex`, per-user `depositBalances` and `borrowShares`. `InterestRateModel` is a standalone kinked-rate calculator. The pooled ETH backs depositor withdrawals, so the party left short is whoever withdraws last once borrows have drained liquidity.

## Systemic observations

Debt share conversion is mis-scaled, and borrowing is entirely unsecured; together they let the pool be drained for free.

## H-1. `borrow` records `shares = amount / borrowIndex`, mis-scaled so small borrows are free

**Description:**

`borrow` computes `shares = amount / borrowIndex` (LendingPool.sol:95). `borrowIndex` is 1e18-scaled, so the correct conversion is `amount * 1e18 / borrowIndex`; the code omits the `1e18` numerator, truncating shares by a factor of ~1e18. With `borrowIndex == 1e18` (initial), any `amount < 1e18` wei — i.e. under 1 ETH — yields `shares = 0`, so `borrowShares` stays 0 while the caller receives the ETH and `totalBorrows += amount`. The loan is unrepayable-because-unrecorded: `getBorrowBalance` and `repay` owed both read 0. The sub-unit remainder is always lost even for larger borrows.

Attack path: 1. Attacker calls `borrow(0.9 ether)`; `shares = 0.9e18 / 1e18 = 0`. 2. Receives 0.9 ETH; `borrowShares[attacker] = 0`. 3. Repeat to drain the pool with zero recorded debt.

Impact: free loans / pool drained; depositors cannot withdraw. High.

**Recommended Mitigation:**

Use `shares = amount * 1e18 / borrowIndex` and reject borrows that round to 0 shares.

**Fix review:**

## H-2. `borrow` requires no collateral

**Description:**

`borrow` (LendingPool.sol:93) checks only `address(this).balance >= amount` before sending ETH to the caller and recording debt. There is no collateral deposit, no collateral check, and no borrowing cap tied to any asset the borrower has posted. Any address can borrow the full pool liquidity, and (per H-1) record little or no debt. Depositors' ETH is unsecured.

Attack path: 1. Attacker calls `borrow(pool balance)`. 2. Receives all ETH. 3. Never repays (no collateral at risk).

Impact: total loss of deposited ETH. High.

**Recommended Mitigation:**

Require and value collateral before borrowing, capping the borrow at a collateral factor of posted collateral.

**Fix review:**

## M-1. `totalBorrows` desyncs between `borrow` and `repay`

**Description:**

`borrow` does `totalBorrows += amount` (the raw ETH), while `repay` does `totalBorrows -= owed` where `owed = borrowShares[borrower] * borrowIndex` (LendingPool.sol:96 vs 112-116). Because of the H-1 truncation, `owed` does not equal the `amount` originally added, so `totalBorrows` drifts: it can be left permanently positive after all debt is repaid, or `totalBorrows -= owed` can underflow and revert when `owed` exceeds the recorded `totalBorrows` after index growth, bricking repayment.

**Recommended Mitigation:**

Account `totalBorrows` consistently in the same units on both sides (track principal and accrue it with the index, decrementing by the same measure on repay).

**Fix review:**

## M-2. `getBorrowBalance` and `repay` disagree on debt scale by 1e18

**Description:**

`repay` computes `owed = borrowShares[borrower] * borrowIndex` with no `/1e18` (LendingPool.sol:112), while `getBorrowBalance` returns `borrowShares * borrowIndex / 1e18` (LendingPool.sol:120). The two differ by a factor of 1e18, so the public debt view under-reports the amount a borrower must actually send to `repay`, and integrations relying on `getBorrowBalance` will massively underpay and revert.

**Recommended Mitigation:**

Pick one consistent scaling for debt (shares × index / 1e18) and use it in both `repay` and `getBorrowBalance`.

**Fix review:**

## I-1. `InterestRateModel` is never used by `LendingPool`

**Description:**

`LendingPool` accrues at a fixed `INTEREST_RATE_PER_BLOCK` and never calls `InterestRateModel`. The kinked-rate model (and its `getSupplyRate`, which chains `* utilization / SCALE * (SCALE - reserveFactor) / SCALE` with order-dependent truncation) is dead relative to the pool.

**Recommended Mitigation:**

Drive `accrueInterest` from `InterestRateModel.getBorrowRate`, or remove the unused model.

**Fix review:**

## Unverified leads

- `InterestRateModel.getBorrowRate` is declared non-`view`/non-`pure` and emits an event though it only computes a rate; harmless but suggests it was meant to be called on-chain by the pool.

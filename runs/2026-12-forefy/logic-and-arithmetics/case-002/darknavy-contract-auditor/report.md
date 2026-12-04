# 🔐 contract-auditor — case-002

`InterestRateModel.sol` · `LendingPool.sol` · `interfaces/ILendingPool.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Borrow Requires No Collateral, Anyone Drains Pool ETH |
| 2 | Critical | Missing 1e18 Scaling In Borrow Shares Records Zero Debt |
| 3 | Medium | Borrower Interest Never Reaches Depositors |
| 4 | Low | getBorrowBalance Under-Reports Debt By 1e18 |
| 5 | Info | InterestRateModel Is Unused And Has Unsafe Supply Rate Math |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| LendingPool.sol | 7 / 7 | DFS by Agent 1 (pool accounting) |
| InterestRateModel.sol | 1 / 1 | DFS by Agent 1 |

---

## [Critical] 1. Borrow Requires No Collateral, Anyone Drains Pool ETH

> `LendingPool.borrow(address(this).balance)`
>   → `accrueInterest()` → `balance >= amount` check only
>     → `msg.sender.call{value: amount}("")` → **all depositor ETH taken**

`LendingPool.borrow` · guard: **nonReentrant, whenNotPaused**

**Precondition** — any EOA; pool holds deposits

**Impact** — all ETH in the pool is stolen; depositors cannot withdraw

**Description** — `borrow` (L87-96) checks only pool liquidity and never requires collateral, a deposit, or any solvency condition, so any caller borrows the whole balance and never repays.

**Assumptions** — none.

```diff
         if (address(this).balance < amount) revert InsufficientLiquidity();
+        require(getBorrowBalance(msg.sender) + amount <= depositBalances[msg.sender] * LTV / 1e18, "undercollateralized");
```

---

## [Critical] 2. Missing 1e18 Scaling In Borrow Shares Records Zero Debt

> `LendingPool.borrow(0.99 ether)`
>   → `shares = amount / borrowIndex` (= 0 when amount < borrowIndex)
>     → `repay()` → `owed = borrowShares * borrowIndex = 0` → **free ETH, repeatable**

`LendingPool.borrow` · guard: **none**

**Precondition** — any borrower; `borrowIndex` starts at 1e18

**Impact** — every borrow loses up to `borrowIndex - 1` wei of debt (just under 1 ETH, growing with the index); borrowing just under 1 ETH repeatedly records zero debt each time

**Description** — `borrowIndex` is a 1e18-scaled number, but shares are computed as `amount / borrowIndex` (L90) instead of `amount * 1e18 / borrowIndex`, and `owed` as `shares * borrowIndex` (L100) without `/ 1e18`, so debt is truncated to whole multiples of the index.

**Assumptions** — none.

```diff
-        uint256 shares = amount / borrowIndex;
+        uint256 shares = (amount * 1e18 + borrowIndex - 1) / borrowIndex;
...
-        uint256 owed = borrowShares[borrower] * borrowIndex;
+        uint256 owed = (borrowShares[borrower] * borrowIndex + 1e18 - 1) / 1e18;
```

---

## [Medium] 3. Borrower Interest Never Reaches Depositors

> `LendingPool.accrueInterest()` → `totalBorrows` grows
>   → `repay()` pays interest into the pool → `withdraw()` → **depositors limited to principal**

`LendingPool.withdraw` · guard: **nonReentrant**

**Precondition** — normal use

**Impact** — interest paid by borrowers is stuck in the contract with no owner; depositors earn nothing and the ETH is unrecoverable

**Description** — `depositBalances` (L19) is never scaled by interest and no supply index exists, so interest received in `repay` (L98-110) is not attributable to anyone.

**Assumptions** — assumes depositors are meant to earn the borrow interest, as InterestRateModel.getSupplyRate implies.

```diff
+    // track deposits as shares of (cash + totalBorrows) so accrued interest raises depositor balances
```

---

## [Low] 4. getBorrowBalance Under-Reports Debt By 1e18

> `LendingPool.getBorrowBalance(borrower)`
>   → `borrowShares * borrowIndex / 1e18` → **inconsistent with repay's owed**

`LendingPool.getBorrowBalance` · guard: **none**

**Precondition** — none

**Impact** — the view reports debt 1e18 times smaller than `repay` charges (L100), misleading UIs and integrators

**Description** — `getBorrowBalance` (L113) divides by 1e18 while `repay` does not, so the two disagree for every position.

---

## [Informational] 5. InterestRateModel Is Unused And Has Unsafe Supply Rate Math

> `InterestRateModel.getSupplyRate(cash, borrows, reserveFactor > 1e18)`
>   → `(SCALE - reserveFactor)` → **underflow revert**

`InterestRateModel.getSupplyRate` · guard: **none**

**Precondition** — none (code concern)

**Impact** — LendingPool uses a fixed `INTEREST_RATE_PER_BLOCK` (L16) and never queries the model; `getBorrowRate` is state-changing only to emit an event

**Description** — the kinked model (L13-38) is dead code, `getBorrowRate` is not `view`, and `getSupplyRate` does not bound `reserveFactor`.

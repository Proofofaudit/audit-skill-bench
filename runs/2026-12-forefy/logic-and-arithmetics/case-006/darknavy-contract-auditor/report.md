# 🔐 contract-auditor — case-006

`CollateralOracle.sol` · `StableLending.sol` · `interfaces/IStableLending.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Collateral Is Never Priced, Oracle Is Ignored |
| 2 | Medium | Loans Drain Other Users' Collateral Liquidity |
| 3 | Low | Liquidation Seizes All Collateral Without Repayment |
| 4 | Low | Oracle Ownership Can Be Transferred To Zero Address |
| 5 | Info | Debt Ceiling Can Be Set Below Outstanding Debt |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| StableLending.sol | 7 / 7 | DFS by Agent 1 (lending); boundary-check of CollateralOracle |
| CollateralOracle.sol | 2 / 2 | DFS by Agent 2 (oracle) |

---

## [High] 1. Collateral Is Never Priced, Oracle Is Ignored

> `StableLending.borrow(amount)` / `withdrawCollateral()` / `liquidate()`
>   → `collateral[user] * 100 / COLLATERAL_FACTOR` (no price) → **borrow limit and liquidation independent of collateral value**

`StableLending.borrow` · guard: **Undercollateralized**

**Precondition** — normal use

**Impact** — positions are never revalued: liquidation can never trigger (debt cannot exceed 66.7% of collateral in the same unit), the oracle and its staleness check protect nothing, and if debt is meant in a stable unit the borrow limit is off by the ETH price

**Description** — StableLending never references CollateralOracle; the collateral check (L55, L74, L83) compares ETH collateral to debt with no `getPrice()` conversion.

**Assumptions** — assumes the "Stable" lending design intends price-based collateralisation, as the oracle contract indicates.

```diff
-        uint256 maxBorrow = collateral[msg.sender] * 100 / COLLATERAL_FACTOR;
+        uint256 maxBorrow = collateral[msg.sender] * oracle.getPrice() / 1e18 * 100 / COLLATERAL_FACTOR;
```

---

## [Medium] 2. Loans Drain Other Users' Collateral Liquidity

> `StableLending.borrow(amount)` → `msg.sender.call{value: amount}`
>   → depositor `withdrawCollateral(x)` → `call{value: x}` → **reverts: pool lacks ETH**

`StableLending.borrow` · guard: **debtCeiling**

**Precondition** — borrowers have taken ETH out of the shared balance

**Impact** — depositors without debt cannot withdraw their own collateral until borrowers repay; with one large borrower up to 66.7% of all collateral is unavailable

**Description** — borrowed ETH is paid from the same balance that holds everyone's collateral (L60) and there is no separate lending liquidity, so collateral withdrawals (L77) depend on others' repayments.

**Assumptions** — assumes no separate funding via `receive`.

```diff
+    // fund loans from a separate lender pool (or mint a stable token) instead of collateral ETH
```

---

## [Low] 3. Liquidation Seizes All Collateral Without Repayment

> `StableLending.liquidate(user)`
>   → `collateral[user] = 0; debt[user] = 0`
>     → `msg.sender.call{value: seized}` → **liquidator pays nothing**

`StableLending.liquidate` · guard: **NotLiquidatable**

**Precondition** — position under the collateral factor (currently unreachable, see Finding 1)

**Impact** — once pricing is fixed, liquidators take 100% of the collateral without repaying debt; the pool loses the borrowed ETH

**Description** — `liquidate` (L82-93) is not payable, pulls no repayment, and seizes the full collateral rather than debt plus bonus.

---

## [Low] 4. Oracle Ownership Can Be Transferred To Zero Address

> `CollateralOracle.transferOwnership(address(0))`
>   → `setPrice()` unreachable → `getPrice()` → **StalePrice revert after 1 hour, forever**

`CollateralOracle.transferOwnership` · guard: **onlyOwner**

**Precondition** — owner error

**Impact** — the oracle becomes permanently stale and every consumer reverts

**Description** — `transferOwnership` (L41-44) does not reject `address(0)`, and only the owner can refresh `updatedAt`.

---

## [Informational] 5. Debt Ceiling Can Be Set Below Outstanding Debt

> `StableLending.setDebtCeiling(x < totalDebt)`
>   → `borrow()` → **always DebtCeilingExceeded**

`StableLending.setDebtCeiling` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — borrowing halts until debt falls below the new ceiling; no event distinguishes this

**Description** — `setDebtCeiling` (L106-109) accepts any value without comparing to `totalDebt`.

# 🔐 contract-auditor — MinimalLending

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Interest Scaled Down Twice So Debt Never Accrues |
| 2 | Medium | Inverted Liquidation Threshold Only Triggers On Underwater Loans |
| 3 | Medium | Lender Liquidity And Repayments Have No Withdrawal Path |
| 4 | Low | Stray Closing Brace Makes Contract Uncompilable |
| 5 | Low | Zero-Principal Borrow Locks And Overwrites Collateral |
| 6 | Low | Oracle Price Used Without Sanity Or Staleness Checks |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| MinimalLending (Contract.sol) | 4 / 4 | DFS by Agent 1 (all paths incl. getCurrentDebt, isLiquidatable) |

---

## [High] 1. Interest Scaled Down Twice So Debt Never Accrues

> `MinimalLending.repayLoan()` / `liquidate(borrower)`
>   → `getCurrentDebt()`
>     → `x = INTEREST_RATE_PER_SECOND * timeElapsed / 1e18` = 0 → **debt == principal**

`MinimalLending.getCurrentDebt` · guard: **none**

**Precondition** — any borrower

**Impact** — borrowers repay exactly the principal; the lender loses all interest (≈10% APR intended). `x` stays 0 until `timeElapsed ≥ 1e18 / 3170979198 ≈ 3.15e8 s` (≈10 years) and is a few wei afterwards

**Description** — `INTEREST_RATE_PER_SECOND` is already a 1e18-scaled per-second rate, so `rate * t` is already the 1e18-scaled exponent; dividing by `scale` again truncates it to zero.

**Assumptions** — assumes the constant is meant as ≈1e-10·1e18 per second (10% APR); the code has no comment. A Foundry test warping one year would show debt == principal.

```diff
-        uint256 x = (INTEREST_RATE_PER_SECOND * timeElapsed) / scale;
+        uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;  // rate is already 1e18-scaled
```

---

## [Medium] 2. Inverted Liquidation Threshold Only Triggers On Underwater Loans

> `MinimalLending.liquidate(borrower)`
>   → `isLiquidatable`: `debt * 100 >= collateralValue * 110`
>     → liquidator pays `debt` > collateral value → **no rational liquidation, bad debt**

`MinimalLending.isLiquidatable` · guard: **none**

**Precondition** — ETH price falls so a loan drops below the intended 110% collateral ratio

**Impact** — loans become liquidatable only when debt ≥ 1.1 × collateral value, so a liquidator always pays more tokens than the ETH received; positions are never liquidated and the lender absorbs the shortfall

**Description** — the comparison puts the 110 factor on the collateral side, which tests debt/collateral ≥ 110% instead of collateral/debt ≤ 110%.

**Assumptions** — assumes LIQUIDATION_THRESHOLD = 110 means a 110% collateral ratio, consistent with MIN_COLLATERAL_RATIO = 150 on the same side in `borrow` (L50).

```diff
-        return (debt * 100) >= (collateralValue * LIQUIDATION_THRESHOLD);
+        return (collateralValue * 100) < (debt * LIQUIDATION_THRESHOLD);
```

---

## [Medium] 3. Lender Liquidity And Repayments Have No Withdrawal Path

> `MinimalLending.depositLiquidity(amount)` / `repayLoan()` / `liquidate()`
>   → tokens transferred into contract
>     → no owner withdraw function → **lender funds locked**

`MinimalLending.depositLiquidity` · guard: **onlyOwner**

**Precondition** — owner has deposited liquidity; borrowers repay

**Impact** — all deposited liquidity not currently borrowed, plus every repayment, is permanently stuck

**Description** — tokens enter via `depositLiquidity`, `repayLoan` (L85) and `liquidate` (L106) but the only outflow is `borrow`, so the owner can never recover principal or repayments.

**Assumptions** — assumes no external upgrade or rescue mechanism exists; none in scope.

```diff
+    function withdrawLiquidity(uint256 amount) external onlyOwner {
+        require(token.transfer(msg.sender, amount), "Transfer failed");
+    }
```

---

## [Low] 4. Stray Closing Brace Makes Contract Uncompilable

> `Contract.sol` L89 `}`
>   → `isLiquidatable` / `liquidate` declared at file scope with visibility → **compile error, no deployable liquidation**

`MinimalLending.repayLoan` · guard: **none**

**Precondition** — none

**Impact** — the contract cannot compile; removing the functions to compile would leave no liquidation path

**Description** — an extra `}` after `repayLoan` ends the contract body, so the following `public` functions become invalid free functions.

---

## [Low] 5. Zero-Principal Borrow Locks And Overwrites Collateral

> `MinimalLending.borrow{value: c}(0)`
>   → loan stored with `principal = 0`
>     → `repayLoan` requires principal > 0; next `borrow` overwrites `collateral` → **ETH locked**

`MinimalLending.borrow` · guard: **none**

**Precondition** — user calls `borrow` with `borrowAmount = 0`

**Impact** — the user's ETH collateral cannot be withdrawn and is forgotten when they borrow again

**Description** — `borrow` accepts `borrowAmount == 0`, but `repayLoan` treats `principal == 0` as no loan and `borrow`'s existing-loan check passes, so the record is overwritten.

---

## [Low] 6. Oracle Price Used Without Sanity Or Staleness Checks

> `MinimalLending.borrow()` / `isLiquidatable()`
>   → `oracle.getPrice()` used raw → **wrong price drives borrow limits and liquidations**

`MinimalLending.borrow` · guard: **none**

**Precondition** — oracle returns a stale, zero or manipulated value

**Impact** — over-borrowing or wrongful liquidation

**Description** — `getPrice()` is consumed without bounds, freshness or zero checks.

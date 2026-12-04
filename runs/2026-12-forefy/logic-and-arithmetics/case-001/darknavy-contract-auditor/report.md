# 🔐 contract-auditor — case-001

`LendingCore.sol` · `PriceAccumulator.sol` · `interfaces/IOracle.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | TWAP Returns Running Sum Divided By Window, Price Drifts Unbounded |
| 2 | Critical | Liquidation Seizes All Collateral Without Repaying Debt |
| 3 | High | Spot Price From Contract Balances Is Donation-Manipulable |
| 4 | Medium | repay Clears Debt Without Transferring Any Tokens |
| 5 | Info | healthFactor Uses Collateral Factor Instead Of Liquidation Threshold |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| LendingCore.sol | 6 / 6 | DFS by Agent 1 (lending core) |
| PriceAccumulator.sol | 1 / 1 | DFS by Agent 1 (oracle) |

---

## [Critical] 1. TWAP Returns Running Sum Divided By Window, Price Drifts Unbounded

> `PriceAccumulator.update()` (once per block, anyone)
>   → `_cumulativePrice += spot`
>     → `getPrice()` → `_cumulativePrice / TWAP_WINDOW` → **price = (number of updates / 10) × spot**

`PriceAccumulator.getPrice` · guard: **none**

**Precondition** — anyone calls `update()` in different blocks

**Impact** — with fewer than 10 updates collateral is undervalued (healthy positions liquidatable); after more than 10 it is overvalued and grows every block, so borrowers borrow far beyond collateral value

**Description** — `update` adds the spot price to `_cumulativePrice` every block (L50-52) without weighting by elapsed time or subtracting old observations, and `getPrice` divides the lifetime sum by the constant `TWAP_WINDOW` (L60), so the "average" is proportional to the number of updates.

**Assumptions** — any EOA can call `update`; no keeper assumption needed.

```diff
-        return _cumulativePrice / TWAP_WINDOW;
+        // store (cumulative, block) observations; return (cumNow - cumThen) / (blockNow - blockThen) over TWAP_WINDOW
```

---

## [Critical] 2. Liquidation Seizes All Collateral Without Repaying Debt

> `LendingCore.liquidate(borrower)`
>   → `borrowedAmounts[borrower] > collateralValue * 8500 / 10000`
>     → `collateralBalances[borrower] = 0; borrowedAmounts[borrower] = 0; transfer(msg.sender, seized)` → **liquidator gets 100% of collateral for free**

`LendingCore.liquidate` · guard: **nonReentrant**

**Precondition** — borrower's debt exceeds 85% of collateral value (trivially reachable through Finding 1's undervaluation)

**Impact** — borrowers lose their entire collateral; the liquidator pays nothing and the debt is just deleted

**Description** — `liquidate` (L100-111) neither pulls repayment from the liquidator nor caps the seizure to debt plus a bonus; it transfers the whole `collateralBalances[borrower]`.

**Assumptions** — none.

```diff
-        uint256 seized = collateralBalances[borrower];
+        uint256 debt = borrowedAmounts[borrower];
+        // pull `debt` from msg.sender, seize debt * 1e18 / price * (1 + bonus), leave the rest to the borrower
```

---

## [High] 3. Spot Price From Contract Balances Is Donation-Manipulable

> `WETH.transfer(PriceAccumulator, x)` / `token.transfer(PriceAccumulator, y)`
>   → `_spotPrice() = wethBal * 1e18 / tokenBal` → `getPrice()` / `update()` → **attacker-chosen price**

`PriceAccumulator._spotPrice` · guard: **none**

**Precondition** — before the first `update`, `getPrice` returns live spot (L59); afterwards donations before `update` move every accumulated sample

**Impact** — attacker inflates collateral price to borrow beyond backing, or deflates it to liquidate healthy positions (Finding 2)

**Description** — the price is read from `balanceOf(address(this))` of both tokens (L42-45), which anyone can change by sending tokens directly; there is no reserve accounting.

**Assumptions** — donation cost is recoverable only partly; deflation (token donation) is cheap relative to seizable collateral.

```diff
-        uint256 tokenBal = IERC20(token).balanceOf(address(this));
-        uint256 wethBal = IERC20(weth).balanceOf(address(this));
+        // read reserves from a real AMM pair's TWAP, not this contract's balances
```

---

## [Medium] 4. repay Clears Debt Without Transferring Any Tokens

> `LendingCore.repay(type(uint256).max)`
>   → `borrowedAmounts[msg.sender] -= owed` → **debt erased, no payment**

`LendingCore.repay` · guard: **nonReentrant**

**Precondition** — any borrower

**Impact** — debt accounting is meaningless: borrowers reset debt and withdraw all collateral; any off-chain or integrated system relying on `borrowedAmounts` is misled

**Description** — `repay` (L81-86) decrements `borrowedAmounts` without any `transferFrom`, and `borrow` (L71-79) likewise sends nothing, so loans are pure bookkeeping.

**Assumptions** — assumes the borrowed asset is meant to be paid out/collected by this contract.

```diff
         borrowedAmounts[msg.sender] -= repayAmount;
+        if (!debtToken.transferFrom(msg.sender, address(this), repayAmount)) revert TransferFailed();
```

---

## [Informational] 5. healthFactor Uses Collateral Factor Instead Of Liquidation Threshold

> `LendingCore.healthFactor(user)`
>   → `collateralValue * COLLATERAL_FACTOR_BPS * 1e18 / (debt * BASIS_POINTS)` → **< 1e18 does not mean liquidatable**

`LendingCore.healthFactor` · guard: **none**

**Precondition** — none (code concern)

**Impact** — integrators see positions as unhealthy between 75% and 85% LTV although `liquidate` uses 85% (L104)

**Description** — `healthFactor` (L118) uses `COLLATERAL_FACTOR_BPS` while liquidation uses `LIQUIDATION_BPS`.

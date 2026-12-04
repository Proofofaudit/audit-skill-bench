# 🔐 contract-auditor — case-015

`BondingCurve.sol` · `CurveConfig.sol` · `interfaces/IBondingCurve.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Curve Tracks No Holder Balances, Anyone Sells Entire Supply |
| 2 | High | Sqrt Scaling Error Makes Every Later Buy Revert |
| 3 | Low | Buy, Sell And Quote Functions Use Inconsistent Prices |
| 4 | Low | Anyone Can Trigger Another Trader's Cooldown |
| 5 | Low | Unchecked transferFrom In buy Credits Unpaid Supply |
| 6 | Low | Unbounded Constructor feeBps Bricks sell |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| BondingCurve.sol | 4 / 4 | DFS by Agent 1 (curve) |
| CurveConfig.sol | 2 / 2 | DFS by Agent 2 (config) |

---

## [Critical] 1. Curve Tracks No Holder Balances, Anyone Sells Entire Supply

> `BondingCurve.sell(totalSupply, 0)` (caller never bought)
>   → `reserveOut = reserveBalance * tokenAmount / totalSupply`
>     → `reserve.transfer(msg.sender, reserveOut)` → **entire reserve stolen**

`BondingCurve.sell` · guard: **nonReentrant**

**Precondition** — any EOA; reserve is non-zero

**Impact** — all buyers' reserve tokens (minus the fee) go to the attacker

**Description** — `buy` only increments `totalSupply` (L64) and `sell` only checks `tokenAmount <= totalSupply` (L69); no balance mapping or token contract records who owns supply.

**Assumptions** — none.

```diff
+    mapping(address => uint256) public balanceOf;
...
+        balanceOf[msg.sender] -= tokenAmount; // in sell, reverts if caller lacks tokens
```

---

## [High] 2. Sqrt Scaling Error Makes Every Later Buy Revert

> `BondingCurve.buy(amount, min)` with `totalSupply > 0`
>   → `_sqrt(reserveBalance * SCALE / (reserveBalance - amount))` ≈ `1e3 * sqrt(ratio)`
>     → `- SCALE` (1e6) → **underflow revert**

`BondingCurve.buy` · guard: **none**

**Precondition** — after the first purchase

**Impact** — nobody can buy unless one purchase multiplies the reserve by 1e6; the curve has no liquidity beyond the first buyer

**Description** — the ratio is scaled by `SCALE` once before the square root (L60), so its root is scaled by `sqrt(SCALE) = 1e3`, yet `SCALE` (1e6) is subtracted; the argument must be scaled by `SCALE * SCALE`.

**Assumptions** — none; e.g. reserve 1000, buy 100 → `sqrt(1.1e6) = 1048` → `1048 - 1e6` underflows.

```diff
-                _sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE
+                _sqrt(reserveBalance * SCALE * SCALE / (reserveBalance - reserveAmount)) - SCALE
```

---

## [Low] 3. Buy, Sell And Quote Functions Use Inconsistent Prices

> `spotBuyPrice(x)` uses `(reserve + x) / reserve`; `buy` uses `reserveAfter / reserveBefore`; `sell` uses average price `reserve / supply`

`BondingCurve.spotBuyPrice` · guard: **none**

**Precondition** — none

**Impact** — quotes do not match executed amounts; with a fixed sqrt, the sell side (average price) and buy side (curve with 50% reserve ratio, `RESERVE_RATIO` unused) are not inverse, creating round-trip losses or arbitrage

**Description** — `spotBuyPrice` (L86-90) has the same scaling error as `buy`, and `sell` (L70) ignores the curve.

---

## [Low] 4. Anyone Can Trigger Another Trader's Cooldown

> `CurveConfig.checkAndRecordTrade(victim, 0, 0)`
>   → `lastTradeTime[victim] = block.timestamp` → **victim blocked for cooldownPeriod**

`CurveConfig.checkAndRecordTrade` · guard: **none**

**Precondition** — `cooldownPeriod > 0` and the config is wired into a trading path

**Impact** — any account can keep a trader in cooldown indefinitely; currently BondingCurve never calls CurveConfig, so limits are not enforced at all

**Description** — `checkAndRecordTrade` (L33-41) is unrestricted and takes the trader as a parameter.

---

## [Low] 5. Unchecked transferFrom In buy Credits Unpaid Supply

> `BondingCurve.buy(amount, 0)`
>   → `reserve.transferFrom(...)` returns false → `reserveBalance += amount` → **supply without payment**

`BondingCurve.buy` · guard: **none**

**Precondition** — reserve token returns `false` on failure

**Impact** — `reserveBalance` exceeds real balance; later sells fail

**Description** — the return value at L54 is ignored, unlike `sell` and `collectFees`.

---

## [Low] 6. Unbounded Constructor feeBps Bricks sell

> `BondingCurve.constructor(feeBps > 10000)`
>   → `sell()` → `reserveOut -= fee` → **underflow revert**

`BondingCurve.constructor` · guard: **none**

**Precondition** — deployment with a bad value

**Impact** — sells revert until the owner lowers the fee

**Description** — `setFeeBps` caps at 500 (L105) but the constructor (L47-51) does not.

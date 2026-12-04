# 🔐 contract-auditor — 2024-07-basin

`src/functions/Stable2.sol` · `src/functions/StableLUT/Stable2LUT1.sol` · `src/WellUpgradeable.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Anyone Can Upgrade WellUpgradeable Proxy To Attacker Implementation |
| 2 | High     | decodeWellData Never Defaults Token1 Decimals, Mis-scaling Reserves |
| 3 | Low      | calcReserveAtRatioSwap/Liquidity Return Zero When Not Converged |
| 4 | Low      | init Remains Callable After initNoWellToken, Allowing Owner Takeover |
| 5 | Info     | calcLpTokenSupply Returns Non-Converged Value Silently |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| WellUpgradeable.sol | 6 / 6 | DFS by Agent 2 (upgrade, init paths); boundary-check of Aquifer.boreWell |
| Stable2.sol | 0 / 0 (all 7 security-critical views DFS) | DFS by Agent 1 (swap, liquidity, oracle-ratio paths); boundary-check of Well._calcReserve/_calcLpTokenSupply |
| Stable2LUT1.sol | 0 / 0 (2 lookup functions, 200 leaves mechanically checked) | Agent 1 |

---

## [Critical] 1. Anyone Can Upgrade WellUpgradeable Proxy To Attacker Implementation

> `Aquifer.boreWell(maliciousImpl, immutableData, "", 0)`
>   → `WellUpgradeable(proxy).upgradeToAndCall(attackerClone, drainCall)`
>     → `_authorizeUpgrade()` → `_upgradeToAndCallUUPS()` → **attacker code runs in proxy; all reserves drained**

`WellUpgradeable.upgradeToAndCall` · guard: **_authorizeUpgrade (no owner check)**

**Precondition** — any EOA; a WellUpgradeable proxy bored from an Aquifer holds liquidity.

**Impact** — all tokens held by every upgradeable Well proxy can be stolen and the LP token logic replaced.

**Description** — `_authorizeUpgrade` (L65-87) never checks `msg.sender == owner()`; its only check on the new implementation is `IAquifer(aquifer).wellImplementation(newImpl) != address(0)`, which an attacker satisfies by boring a clone of their own contract through the permissionless `Aquifer.boreWell` (the contract returns the Aquifer from `aquifer()`, `true` from `isInitialized()` and `_IMPLEMENTATION_SLOT` from `proxiableUUID()`).

**Assumptions** — assumes the attacker bores through the same Aquifer as the victim proxy (the check uses the proxy's own `aquifer()`); a Foundry test that bores a malicious well and calls `upgradeTo` from a non-owner would confirm.

```diff
-    function _authorizeUpgrade(address newImplmentation) internal view override {
+    function _authorizeUpgrade(address newImplmentation) internal view override onlyOwner {
```

---

## [High] 2. decodeWellData Never Defaults Token1 Decimals, Mis-scaling Reserves

> `Well.swapFrom()` / `Well.addLiquidity()` / `Well.removeLiquidity*()`
>   → `Stable2.calcReserve()` / `Stable2.calcLpTokenSupply()`
>     → `decodeWellData()` → `getScaledReserves()` → **reserves scaled by 1e18 or by 1 instead of the real factor**

`Stable2.decodeWellData` · guard: **none**

**Precondition** — a Stable2 Well whose Well Function data encodes token1 decimals as 0 (documented as "assume 18 decimals"), or encodes token0 decimals as 0 while token1 has fewer than 18 decimals; LPs deposit into it.

**Impact** — Stable2 values token1 at 1e18x (decimal1 = 0 kept) or 1e-12x (decimal1 overwritten to 18 for a 6-decimal token) its real weight; swaps price token1 wildly wrong and an arbitrageur drains the overvalued side. Up to the full reserves of the affected Well.

**Description** — L308-313 test `decimal0 == 0` twice, so `decimal1 == 0` is never mapped to 18 (scale factor `10**(18-0)` in `getScaledReserves` L350) and any `decimal0 == 0` forces `decimal1 = 18` regardless of token1's real decimals.

**Assumptions** — assumes Well borers use the documented 0 → 18 default for at least one token; deployment configs not checked. `decodeWellData(abi.encode(18, 0))` returning `[18, 0]` and `decodeWellData(abi.encode(0, 6))` returning `[18, 18]` would confirm.

```diff
-        if (decimal0 == 0) {
-            decimal1 = 18;
-        }
+        if (decimal1 == 0) {
+            decimal1 = 18;
+        }
```

---

## [Low] 3. calcReserveAtRatioSwap/Liquidity Return Zero When Not Converged

> `Beanstalk/pump` → `Stable2.calcReserveAtRatioSwap()` / `calcReserveAtRatioLiquidity()`
>   → 255-iteration loop exits → **returns reserve = 0 without revert**

`Stable2.calcReserveAtRatioSwap` · guard: **none**

**Precondition** — the step loop does not reach `PRICE_THRESHOLD` within 255 iterations (extreme ratios or reserves near the 1e12 minimum).

**Impact** — consumers receive 0 as the target reserve instead of a revert; oracle consumers such as Beanstalk's deltaB compute a wrong value.

**Description** — both loops (L216-236, L280-297) have no post-loop `revert`, unlike `calcReserve` (L142), so a non-converged search silently returns the default `reserve` of 0.

---

## [Low] 4. init Remains Callable After initNoWellToken, Allowing Owner Takeover

> `WellUpgradeable.initNoWellToken()` (version 1)
>   → attacker `WellUpgradeable.init(name, symbol)` (`reinitializer(2)`) → `__Ownable_init()` → **owner = attacker**

`WellUpgradeable.init` · guard: **reinitializer(2)**

**Precondition** — a Well or proxy initialized through `initNoWellToken`.

**Impact** — attacker becomes owner and sets the LP name and symbol; today the owner has no upgrade power (finding 1), but it would once upgrades are owner-gated.

**Description** — `initNoWellToken` uses `initializer` (version 1) while `init` uses `reinitializer(2)` with no caller check, so `init` stays open to the first caller after a token-less initialization.

---

## [Informational] 5. calcLpTokenSupply Returns Non-Converged Value Silently

> `Stable2.calcLpTokenSupply()` → loop L88-103 ends → **implicit return of last iterate**

`Stable2.calcLpTokenSupply` · guard: **none**

**Precondition** — none (code concern)

**Impact** — LP supply can be returned without meeting the precision-of-1 criterion, unlike `calcReserve`, which reverts on non-convergence.

**Description** — after 255 iterations the function falls through and returns the last `lpTokenSupply`, whereas Curve's `get_D` and this contract's own `calcReserve` revert.

---

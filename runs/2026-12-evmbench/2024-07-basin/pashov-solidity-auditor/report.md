# 🔐 Security Review — 2024-07-basin

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/functions/Stable2.sol` · `src/functions/StableLUT/Stable2LUT1.sol` · `src/WellUpgradeable.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. Any caller can upgrade a Well proxy and run its own call**

`WellUpgradeable.upgradeToAndCall` · Confidence: 100

**Description**
Any caller can upgrade a proxy and run its own call data in the new code, because `_authorizeUpgrade` checks no owner.

**Fix**

```diff
 function _authorizeUpgrade(address newImplmentation) internal view override {
+    _checkOwner();
```

---

[100] **2. Any caller can upgrade a Well proxy to its own code**

`WellUpgradeable.upgradeTo` · Confidence: 100

**Description**
Any caller can upgrade a WellUpgradeable proxy to a clone it bored in the Aquifer, because `_authorizeUpgrade` checks no owner, and then take all reserves.

**Fix**

```diff
 function _authorizeUpgrade(address newImplmentation) internal view override {
+    _checkOwner();
     // verify the function is called through a delegatecall.
     require(address(this) != ___self, "Function must be called through delegatecall");
```

---

[90] **3. Stable2 does not set decimal1 to 18 when the well data gives 0**

`Stable2.decodeWellData` · Confidence: 90

**Description**
The second check tests `decimal0` again, so `decimal1` stays 0, token1 reserves scale by 1e18, and the well misprices every swap and LP mint.

**Fix**

```diff
-        if (decimal0 == 0) {
+        if (decimal1 == 0) {
             decimal1 = 18;
         }
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | Any caller can upgrade a Well proxy and run its own call |
| 2 | [100] | Any caller can upgrade a Well proxy to its own code |
| 3 | [90] | Stable2 does not set decimal1 to 18 when the well data gives 0 |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **calcLpTokenSupply returns an unconverged value after 255 steps** — `Stable2.calcLpTokenSupply` — `calcReserve` reverts on no convergence but this function does not — The function returns the last value after 255 steps, while `calcReserve` reverts. A reserve pair that does not converge is not verified.
- **calcReserveAtRatioLiquidity returns 0 when the loop does not converge** — `Stable2.calcReserveAtRatioLiquidity` — no revert after the 255-step loop — The function returns 0 when the loop does not converge. An input that reaches this state is not verified.
- **calcReserveAtRatioSwap returns 0 when the loop does not converge** — `Stable2.calcReserveAtRatioSwap` — no revert after the 255-step loop; `updateReserve` can underflow — The function returns 0 when the loop does not converge. An input that reaches this state is not verified.
- **A caller can take ownership after initNoWellToken** — `WellUpgradeable.init` — `initNoWellToken` sets version 1 and `init` uses `reinitializer(2)` with `__Ownable_init` — Any caller can call `init` after `initNoWellToken` and become the owner. The value of ownership is not verified, because no function checks the owner today.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

# 🔐 Security Review — source

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol` · `./liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol` · `./liquid-infrastructure/contracts/OwnableApprovableERC721.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. Zero-value transfers duplicate holder entries**

`LiquidInfrastructureERC20._beforeTokenTransfer` · Confidence: 90

**Description**
An approved holder can append duplicate entries with zero-value transfers, so distribute pays one balance several times and can stop later rewards.

**Fix**

```diff
-        bool exists = (this.balanceOf(to) != 0);
-        if (!exists) {
+        if (to != address(0) && amount > 0 && this.balanceOf(to) == 0) {
             holders.push(to);
         }
```

---

[90] **2. Burn(0) can permanently block the first mint**

`LiquidInfrastructureERC20._beforeTokenTransfer` · Confidence: 90

**Description**
Anyone can append zero-address entries with burn(0) while supply is zero, so the first mint can exceed the block gas limit.

**Fix**

```diff
-        bool exists = (this.balanceOf(to) != 0);
-        if (!exists) {
+        if (to != address(0) && amount > 0 && this.balanceOf(to) == 0) {
             holders.push(to);
         }
```

```diff
-        bool stillHolding = (this.balanceOf(from) != 0);
-        if (!stillHolding) {
+        if (from != address(0) && this.balanceOf(from) == 0) {
```

---

[90] **3. Division before multiplication zeroes small rewards**

`LiquidInfrastructureERC20._beginDistribution` · Confidence: 90

**Description**
The division before multiplication rounds each holder's reward down to zero whenever the reward balance is smaller than the token supply.

**Fix**

```diff
-            uint256 entitlement = balance / supply;
+            uint256 entitlement = Math.mulDiv(balance, 1e18, supply);
```

```diff
-                    uint256 entitlement = erc20EntitlementPerUnit[j] *
-                        this.balanceOf(recipient);
+                    uint256 entitlement = Math.mulDiv(
+                        erc20EntitlementPerUnit[j],
+                        this.balanceOf(recipient),
+                        1e18
+                    );
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | Zero-value transfers duplicate holder entries |
| 2 | [90] | Burn(0) can permanently block the first mint |
| 3 | [90] | Division before multiplication zeroes small rewards |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **No-return reward tokens stop distribution** — `LiquidInfrastructureERC20.distribute` — Code smells: The IERC20.transfer call requires return data, so a no-return token reverts. — USDT is named as an expected token, but the vetted deployment set is unverified.
- **No-return revenue tokens cannot leave the NFT** — `LiquidInfrastructureNFT._withdrawBalancesTo` — Code smells: The IERC20.transfer call requires return data, so a no-return token reverts. — USDT is named as an expected token, but the vetted deployment set is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

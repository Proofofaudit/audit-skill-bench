# 🔐 Security Review — logic-and-arithmetics-case-015

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/BondingCurve.sol` · `./src/CurveConfig.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. sell burns curve tokens that the caller does not own**

`BondingCurve.sell` · Confidence: 100

**Description**
Any caller calls sell(totalSupply, 0) and gets the whole reserve, because the curve keeps no per-user token balance.

**Fix**

```diff
+    mapping(address => uint256) public balanceOf;
@@ buy
         totalSupply += tokensOut;
+        balanceOf[msg.sender] += tokensOut;
@@ sell
         if (tokenAmount > totalSupply) revert ExceedsSupply();
+        balanceOf[msg.sender] -= tokenAmount;
```

---

[90] **2. buy takes the square root of a value scaled by SCALE once, so it underflows**

`BondingCurve.buy` · Confidence: 90

**Description**
After the first buy, a buy that doubles the reserve computes sqrt(2e6) - 1e6, which underflows, so every later buy reverts.

**Fix**

```diff
-                _sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE
+                _sqrt(reserveBalance * SCALE * SCALE / (reserveBalance - reserveAmount)) - SCALE
```

---

[75] **3. buy credits reserve without a check of the transferFrom result**

`BondingCurve.buy` · Confidence: 75

**Description**
With a reserve token that returns false, a buyer gets curve tokens for no payment and then sells them for the reserve of other users.

**Fix**

```diff
-        reserve.transferFrom(msg.sender, address(this), reserveAmount);
+        if (!reserve.transferFrom(msg.sender, address(this), reserveAmount)) revert TransferFailed();
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | sell burns curve tokens that the caller does not own |
| 2 | [90] | buy takes the square root of a value scaled by SCALE once, so it underflows |
| 3 | [75] | buy credits reserve without a check of the transferFrom result |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **sell pays the average price while buy uses the curve** — `BondingCurve.sell` — Code smells: buy uses a square-root curve, sell uses reserveBalance * tokenAmount / totalSupply; the first buyer gets tokens 1:1 — A buy then sell round trip can return more reserve than paid when the two formulas disagree. Exact profit values are unverified.
- **Any caller records a trade for any trader** — `CurveConfig.checkAndRecordTrade` — Code smells: checkAndRecordTrade has no caller check; BondingCurve never calls CurveConfig — An attacker resets lastTradeTime of a victim each block, so the victim is in cooldown forever if the curve used this config. The link is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

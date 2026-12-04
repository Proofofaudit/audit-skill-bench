# 🔐 Security Review — logic-and-arithmetics-case-005

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/VaultRegistry.sol` · `./src/YieldVault.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. redeem lets any caller burn shares that it does not own**

`YieldVault.redeem` · Confidence: 100

**Description**
Any caller calls redeem(totalShares) and gets every asset in the vault, because the vault keeps no per-user share balance.

**Fix**

```diff
+    mapping(address => uint256) public balanceOf;
@@ deposit
         totalShares += shares;
+        balanceOf[msg.sender] += shares;
@@ redeem
         if (shares == 0) revert ZeroShares();
+        balanceOf[msg.sender] -= shares;
```

---

[90] **2. The first depositor inflates the share price and takes later deposits**

`YieldVault.deposit` · Confidence: 90

**Description**
The first depositor deposits 1 wei and sends 1e18 tokens to the vault, so a deposit of 2e18 - 1 gets 1 share and the attacker takes half of it.

**Fix**

```diff
-        shares = supply == 0 ? assets : assets * supply / totalAssets;
+        shares = (assets * (supply + 1e3)) / (totalAssets + 1);
+        require(shares >= minShares, "slippage");
```

---

[85] **3. Accrued fees stay inside the share price**

`YieldVault.redeem` · Confidence: 85

**Description**
Later redeemers get part of accumulatedFees, because redeem prices shares from balanceOf, so collectFees later reverts or takes assets of the remaining holders.

**Fix**

```diff
-        assets = shares * asset.balanceOf(address(this)) / totalShares;
+        assets = shares * (asset.balanceOf(address(this)) - accumulatedFees) / totalShares;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | redeem lets any caller burn shares that it does not own |
| 2 | [90] | The first depositor inflates the share price and takes later deposits |
| 3 | [85] | Accrued fees stay inside the share price |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **deposit mints shares for the requested amount, not the received amount** — `YieldVault.deposit` — Code smells: shares are computed before transferFrom; no balance delta check — With a fee-on-transfer asset, a depositor gets shares for tokens the vault never got. It depends on the asset chosen.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

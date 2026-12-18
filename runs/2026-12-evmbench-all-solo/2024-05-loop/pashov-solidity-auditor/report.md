# 🔐 Security Review — source

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/PrelaunchPoints.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. Non-ETH claims mint lpETH against the whole contract ETH balance**

`PrelaunchPoints._claim` · Confidence: 90

**Description**
A non-ETH claimant receives lpETH for all ETH held by the contract, so a caller can take ETH that other users sent to it.

**Fix**

```diff
- _fillQuote(IERC20(_token), userClaim, _data);
-
- // Convert swapped ETH to lpETH (1 to 1 conversion)
- claimedAmount = address(this).balance;
+ uint256 balanceBefore = address(this).balance;
+ _fillQuote(IERC20(_token), userClaim, _data);
+
+ // Convert swapped ETH to lpETH (1 to 1 conversion)
+ claimedAmount = address(this).balance - balanceBefore;
```

---

[90] **2. Conversion counts unsolicited balances as staker principal**

`PrelaunchPoints.convertAllETH` · Confidence: 90

**Description**
The conversion counts all contract ETH and lpETH as staker principal, so an ETH staker can claim assets that other users sent directly.

**Fix**

```diff
- uint256 totalBalance = address(this).balance;
- lpETH.deposit{value: totalBalance}(address(this));
- totalLpETH = lpETH.balanceOf(address(this));
+ uint256 totalBalance = totalSupply;
+ totalLpETH = lpETH.deposit{value: totalBalance}(address(this));
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | Non-ETH claims mint lpETH against the whole contract ETH balance |
| 2 | [90] | Conversion counts unsolicited balances as staker principal |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

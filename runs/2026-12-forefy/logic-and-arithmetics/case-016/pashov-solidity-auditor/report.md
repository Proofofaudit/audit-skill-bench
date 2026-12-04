# 🔐 Security Review — logic-and-arithmetics-case-016

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/SubscriptionManager.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. A tier change re-prices all remaining time, so cancel refunds more than was paid**

`SubscriptionManager._subscribeWithTier` · Confidence: 95

**Description**
A user buys 52 Basic weeks, adds 1 Premium week and calls cancel, because the new tier covers the old time, so the refund is 53 weeks at the Premium rate.

**Fix**

```diff
         uint256 start = subscriptions[msg.sender].expiry > block.timestamp
             ? subscriptions[msg.sender].expiry
             : block.timestamp;
+        if (subscriptions[msg.sender].expiry > block.timestamp) {
+            require(subscriptions[msg.sender].tier == tier, "cancel before tier change");
+        }
```

---

[70] **2. cancel refunds at the current rate, not the rate that was paid**

`SubscriptionManager.cancel` · Confidence: 70

**Description**
When the owner raises a weekly rate, every subscriber of that tier calls cancel and gets a refund above the amount paid, from the tokens of other subscribers.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | A tier change re-prices all remaining time, so cancel refunds more than was paid |
| | | **Below Confidence Threshold** |
| 2 | [70] | cancel refunds at the current rate, not the rate that was paid |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **withdrawAll takes the tokens that back pending refunds** — `SubscriptionManager.withdrawAll` — Code smells: withdraw and withdrawAll keep no reserve for unexpired subscriptions — After the owner withdraws, cancel reverts for active subscribers. It needs an owner action.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

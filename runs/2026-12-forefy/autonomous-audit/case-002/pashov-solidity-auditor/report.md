# 🔐 Security Review — autonomous-audit-case-002

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/ConditionalEscrow.sol` · `./src/EscrowFactory.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. release ignores an open dispute**

`ConditionalEscrow.release` · Confidence: 95

**Description**
Any caller can call release on a disputed escrow after releaseBlock, because release never reads e.disputed, so the recipient gets the funds before the arbitrator decides.

**Fix**

```diff
         if (e.settled) revert AlreadySettled();
+        require(!e.disputed, "disputed");
         require(block.number >= e.releaseBlock, "not ready");
```

---

[90] **2. The depositor can refund at any time, also after release time and during a dispute**

`ConditionalEscrow.refund` · Confidence: 90

**Description**
The depositor calls refund after releaseBlock or during a dispute, because refund checks neither, so the depositor takes back funds the recipient earned.

**Fix**

```diff
         require(!e.settled, "settled");
+        require(!e.disputed, "disputed");
+        require(block.number < e.releaseBlock, "release block passed");
         e.settled = true;
```

---

[65] **3. transfer with a 2300 gas limit blocks payment to contract wallets**

`ConditionalEscrow.release` · Confidence: 65

**Description**
A recipient that is a contract wallet with a receive hook cannot get its funds, because transfer forwards only 2300 gas and release reverts.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | release ignores an open dispute |
| 2 | [90] | The depositor can refund at any time, also after release time and during a dispute |
| | | **Below Confidence Threshold** |
| 3 | [65] | transfer with a 2300 gas limit blocks payment to contract wallets |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **A zero arbitrator leaves disputes with no resolver** — `ConditionalEscrow.setArbitrator` — Code smells: constructor and setArbitrator accept address(0) — A zero arbitrator means no caller can run resolveDispute. Only a deployer error reaches this state, so the impact is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

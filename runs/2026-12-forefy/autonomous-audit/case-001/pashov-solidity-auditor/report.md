# 🔐 Security Review — autonomous-audit-case-001

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/BatchTransfer.sol` · `./src/OperatorRegistry.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. batchSend checks tx.origin, so a phishing contract spends the vault tokens**

`BatchTransfer.batchSend` · Confidence: 90

**Description**
Any contract that an operator calls can call batchSend, because the check reads tx.origin, so the attacker sends all vault tokens to himself.

**Fix**

```diff
-        require(operators[tx.origin], "not operator");
+        if (!operators[msg.sender]) revert NotOperator();
```

---

[70] **2. Batch transfers ignore the token return value**

`BatchTransfer.batchSendToken` · Confidence: 70

**Description**
batchSend, batchSendToken, deposit and withdraw ignore the bool from transfer, so a token that returns false lets the batch emit BatchSent and pay no recipient.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | batchSend checks tx.origin, so a phishing contract spends the vault tokens |
| | | **Below Confidence Threshold** |
| 2 | [70] | Batch transfers ignore the token return value |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **An operator avoids the spending limit with many small batches** — `BatchTransfer.batchSendToken` — Code smells: spendingLimit is checked per call only; no cumulative or per-period counter — An operator splits one large payout into many batches under the limit. The trail is unverified because operators are a trusted role.
- **BatchTransfer never reads OperatorRegistry** — `OperatorRegistry.deregister` — Code smells: BatchTransfer keeps its own operators mapping; isAuthorized is never called — A deregistered operator keeps BatchTransfer access, because the two lists are separate. The intended link between the contracts is unverified.
- **Re-registration pushes a duplicate operator into the list** — `OperatorRegistry.register` — Code smells: deregister never removes the address from _operatorList; register pushes again — The admin registers, deregisters and registers one operator, so operatorCount and getOperators count it twice. No fund loss is proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

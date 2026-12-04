# 🔐 Security Review — autonomous-audit-case-009

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/MultiSigWallet.sol` · `./src/SignatureValidator.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. Approvals of a removed owner still count toward the threshold**

`MultiSigWallet.removeOwner` · Confidence: 75

**Description**
A removed owner keeps the approvals it gave, because removeOwner never clears approved or approvalCount, so a pending transaction runs with fewer approvals from current owners.

**Fix**

```diff
-        if (t.approvalCount < threshold) revert BelowThreshold();
+        uint256 count;
+        for (uint256 i = 0; i < owners.length; i++) {
+            if (approved[txId][owners[i]]) count++;
+        }
+        if (count < threshold) revert BelowThreshold();
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [75] | Approvals of a removed owner still count toward the threshold |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **splitSignature does not check v or the s range** — `SignatureValidator.splitSignature` — Code smells: no v normalisation to 27/28 and no low-s check; the library is not used by MultiSigWallet today; nonce is incremented and never read — A future caller that feeds splitSignature into ecrecover accepts malleable signatures. No current path uses the library, so the impact is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

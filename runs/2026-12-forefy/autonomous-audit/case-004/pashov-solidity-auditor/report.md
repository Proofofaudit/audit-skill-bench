# 🔐 Security Review — autonomous-audit-case-004

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/EscrowVault.sol` · `./src/FeeCollector.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. withdrawTo pays before it clears the deposit, so a caller re-enters and drains the vault**

`EscrowVault.withdrawTo` · Confidence: 95

**Description**
A depositor calls withdrawTo with a contract as to, and its receive hook calls withdrawTo or cancel again, because deposits is cleared after the call and withdrawTo has no lock.

**Fix**

```diff
-    function withdrawTo(address payable to) external {
+    function withdrawTo(address payable to) external nonReentrant {
         uint256 amount = deposits[msg.sender];
         require(amount > 0, "empty");
         uint256 fee = feeCollector.computeFee(msg.sender, amount);
+        deposits[msg.sender] = 0;
         (bool ok,) = to.call{value: amount - fee}("");
         require(ok, "failed");
-        deposits[msg.sender] = 0;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | withdrawTo pays before it clears the deposit, so a caller re-enters and drains the vault |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **withdrawTo and cancel never use the stored recipient** — `EscrowVault.withdrawTo` — Code smells: recipients[msg.sender] is written by deposit and updateRecipient and read by no function — The depositor sends the escrow to any address, so the recipient has no claim. It is unverified whether the escrow must pay only the stored recipient.
- **EscrowVault sends fees without collectFee, so collectedFees stays zero** — `FeeCollector.collectFee` — Code smells: the vault sends the fee by a raw call to receive(); collectFee is never called; any caller can call collectFee and add to collectedFees[msg.sender] — The fee ledger never matches the ETH the collector holds, and any caller writes fake entries. No fund loss through collectedFees is proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

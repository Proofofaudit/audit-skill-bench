# 🔐 Security Review — logic-and-arithmetics-case-013

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/CapitalPool.sol` · `./src/LoanReceiver.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. flashLoan requires only the fee back, so a borrower keeps the loan**

`CapitalPool.flashLoan` · Confidence: 100

**Description**
A borrower contract takes amount and returns only fee, because the check is balanceBefore - amount + fee, so it takes the pool balance up to maxLoanAmount each call.

**Fix**

```diff
-            token.balanceOf(address(this)) >= balanceBefore - amount + fee,
+            token.balanceOf(address(this)) >= balanceBefore + fee,
```

---

[55] **2. flashLoan ignores the result of the loan transfer**

`CapitalPool.flashLoan` · Confidence: 55

**Description**
With a token that returns false, the pool calls onFlashLoan with no loan sent and counts the fee, and LoanReceiver ignores its repayment result.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | flashLoan requires only the fee back, so a borrower keeps the loan |
| | | **Below Confidence Threshold** |
| 2 | [55] | flashLoan ignores the result of the loan transfer |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Depositors get no claim on their deposit** — `CapitalPool.deposit` — Code smells: deposit records no balance; only the owner can withdraw, and any amount — A third-party depositor cannot withdraw and the owner takes the deposit and fees. It is unverified whether outside depositors are expected.
- **onFlashLoan does not check who started the loan** — `LoanReceiver.onFlashLoan` — Code smells: only msg.sender == pool is checked; CapitalPool.flashLoan always calls msg.sender, so today only LoanReceiver itself starts a loan — If a pool called a receiver for another initiator, that caller would make the receiver pay fees. In this pool the path is closed.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

# 🔐 Security Review — case-10 (MinimalLending)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[88] **1. Lending uses a spot oracle price, so a manipulated price drains the pool**

`MinimalLending.borrow` · Confidence: 88

**Description**
borrow values ETH collateral with oracle.getPrice read in the same transaction, so an attacker who raises the reported price borrows almost all tokens against collateral worth far less.

**Fix**

```diff
-        uint256 price = oracle.getPrice();
-        uint256 collateralValue = (msg.value * price) / 1e18;
+        // read a manipulation-resistant price (TWAP or signed feed with
+        // staleness and deviation checks) instead of a single-block spot price
+        uint256 price = oracle.getValidatedPrice();
+        uint256 collateralValue = (msg.value * price) / 1e18;
```

---

[85] **2. Manipulated oracle price prevents or forces liquidation**

`MinimalLending.isLiquidatable` · Confidence: 85

**Description**
isLiquidatable and liquidate read oracle.getPrice live, so an attacker who moves the price keeps an insolvent loan unliquidatable or liquidates a healthy borrower to take the collateral.

**Fix**

```diff
-        uint256 price = oracle.getPrice();
-        uint256 collateralValue = (loan.collateral * price) / 1e18;
+        uint256 price = oracle.getValidatedPrice();
+        uint256 collateralValue = (loan.collateral * price) / 1e18;
```

---

[55] **3. Interest Taylor approximation understates debt and truncates to zero for small loans**

`MinimalLending.getCurrentDebt` · Confidence: 55

**Description**
getCurrentDebt approximates compound interest with a four-term series and integer division, so the debt is understated and rounds down, which lets a borrower repay less than the true accrued interest.

---

### Analysis

- **Economic / periphery:** every value decision reads `oracle.getPrice()` at call time with no staleness, deviation, or TWAP guard. `borrow` lets the attacker over-value collateral and take the pool; `isLiquidatable` / `liquidate` let the attacker suppress a needed liquidation or trigger one against a healthy borrower. This is the single-block spot-price pattern the periphery lens flags, and it clears every gate with an unprivileged trigger.
- **Math:** `getCurrentDebt` uses a truncated exponential series with `/ scale` at each step. It understates true compound interest and rounds down, so repayment is slightly cheap for the borrower. Below threshold, description only.
- **Reentrancy:** `repayLoan` and `liquidate` both `delete loans[...]` before the external ETH `call`, so a reentrant call sees no active loan — no double refund.
- **QA (not a security finding):** the source carries an extra closing brace, so the file as delivered does not compile under solc 0.8.23. The analysis assumes the intended contract where `isLiquidatable` and `liquidate` are members. See the lead below.

---

## Leads

- **Source does not compile as delivered** — `MinimalLending` · Code smells: an extra `}` closes the contract before `isLiquidatable` and `liquidate`, so `forge build` fails with a parse error at the final brace. This blocks deployment of the file exactly as given; the review treats it as a transcription defect and audits the intended logic.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.

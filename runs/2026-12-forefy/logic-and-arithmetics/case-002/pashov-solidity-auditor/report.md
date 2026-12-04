# 🔐 Security Review — logic-and-arithmetics-case-002

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/InterestRateModel.sol` · `./src/LendingPool.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. borrow divides by borrowIndex without the 1e18 scale, so small loans get zero shares**

`LendingPool.borrow` · Confidence: 95

**Description**
A borrower takes 0.99 ETH again and again, because amount / borrowIndex is 0 below 1e18, so the borrower owes nothing and drains the pool.

**Fix**

```diff
-        uint256 shares = amount / borrowIndex;
+        uint256 shares = (amount * 1e18 + borrowIndex - 1) / borrowIndex;
+        require(shares > 0, "zero shares");
```

---

[85] **2. repay prices shares without the 1e18 scale**

`LendingPool.repay` · Confidence: 85

**Description**
A borrower of 1.99 ETH gets 1 share and repays only 1 ETH, because owed is shares * borrowIndex and borrow truncated the shares.

**Fix**

```diff
-        uint256 owed = borrowShares[borrower] * borrowIndex;
+        uint256 owed = (borrowShares[borrower] * borrowIndex + 1e18 - 1) / 1e18;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | borrow divides by borrowIndex without the 1e18 scale, so small loans get zero shares |
| 2 | [85] | repay prices shares without the 1e18 scale |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Depositors never receive the borrow interest** — `LendingPool.accrueInterest` — Code smells: interest grows totalBorrows and borrowIndex only; depositBalances never change; InterestRateModel is never called — Interest that borrowers pay stays in the pool with no owner and no withdraw path. The intended yield model is unverified.
- **getBorrowBalance and repay use different units for the debt** — `LendingPool.getBorrowBalance` — Code smells: view divides by 1e18; repay does not — getBorrowBalance shows 5 wei for a debt that repay prices at 5 ETH, so an integrator reads the wrong debt. No direct loss is proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

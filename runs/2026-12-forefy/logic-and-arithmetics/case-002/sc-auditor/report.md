# Security Audit Report: forefy logic-and-arithmetics case-002 (LendingPool, InterestRateModel)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (LendingPool.sol, InterestRateModel.sol, interfaces/ILendingPool.sol)`.

Summary: 3 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] borrow has no collateral requirement, so anyone can borrow all pool ETH and never repay  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/LendingPool.sol` lines 87-96, `borrow`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

borrow only checks address(this).balance >= amount, records shares and sends ETH. There is no collateral, credit limit or health check anywhere in the contract, so any account can drain the pool; depositors cannot withdraw.

**Impact:** Theft of all deposited ETH.

**Exploit sketch:**

1. Alice deposits 100 ETH
1. Eve borrow(100 ETH)
1. Alice withdraw reverts InsufficientLiquidity

Numeric example: test_exploit_HS001.

**Remediation:** Require collateral and enforce a collateral factor on borrow.

### [HIGH] Borrow shares are computed as amount / borrowIndex (index scaled by 1e18), rounding debt down by up to one index unit per borrow; borrows below ~1 ETH create no debt  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/LendingPool.sol` lines 87-110, `borrow, repay`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

borrowIndex starts at 1e18, so shares = amount / borrowIndex is amount in whole-ETH units, truncated. Borrowing 0.999 ETH mints 0 shares; 1.999 ETH mints 1 share. repay charges shares * borrowIndex. A borrower can split borrows into sub-1-ETH chunks and owe nothing, or keep up to ~1 ETH per borrow. totalBorrows is increased by the full amount, so it also diverges from the sum of debts.

**Impact:** Free borrowing (theft) and broken total-borrow accounting.

**Exploit sketch:**

1. borrow(0.999 ETH): 0 shares
1. borrow(1.999 ETH): 1 share
1. repay ~1 ETH clears all debt

Numeric example: 2.998 ETH borrowed, ~1 ETH repaid (test_exploit_HS002).

**Remediation:** shares = amount * 1e18 / borrowIndex rounded up; owed = shares * borrowIndex / 1e18 rounded up.

### [LOW] getBorrowBalance divides by 1e18 while repay does not, so the reported debt is 1e18 times smaller than what repay charges  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/LendingPool.sol` lines 98-114, `getBorrowBalance, repay`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

getBorrowBalance = shares * borrowIndex / 1e18 (5 for a 5 ETH loan) while repay requires shares * borrowIndex (5e18). Integrators relying on the view underpay and their repay reverts.

**Impact:** Wrong debt views; failed repayments.

**Exploit sketch:**

1. borrow 5 ETH
1. getBorrowBalance = 5 wei

Numeric example: test_exploit_HS003.

**Remediation:** Use one consistent scaling.

## 2. Confirmed (Unproven)

### [MEDIUM] Accrued borrow interest is never credited to depositors  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/LendingPool.sol` lines 57-85, `accrueInterest, withdraw`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

accrueInterest grows borrowIndex and totalBorrows, but depositBalances is a fixed ETH amount; repaid interest stays in the contract with no owner, and depositors can only withdraw principal.

**Impact:** Depositors earn nothing; interest stranded.

**Remediation:** Use deposit shares priced from (cash + totalBorrows) / shares.

### [LOW] InterestRateModel is unused and its supply rate loses precision  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/InterestRateModel.sol` lines 13-38, `getBorrowRate, getSupplyRate`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

LendingPool uses a constant INTEREST_RATE_PER_BLOCK and ignores the kinked model, so utilization never affects rates. getSupplyRate divides before multiplying (line 37). getBorrowRate is non-view because it emits an event.

**Impact:** No utilization-based rate protection.

**Remediation:** Wire the model in; reorder arithmetic.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Reentrancy through ETH transfers  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/LendingPool.sol` lines 76-110, `withdraw, borrow, repay`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

ETH is sent with call in withdraw, borrow and repay.

**Dismissal reason:** All three use nonReentrant and update state before the call.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `divide-before-multiply` x3 in InterestRateModel (supply rate): precision loss, folded into HS-005. Medium `incorrect-equality` (blockDelta == 0): benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `LendingPool` (src/LendingPool.sol): ETH pool: users deposit, withdraw, borrow (tracked as shares of a borrowIndex) and repay; fixed per-block interest.
- `InterestRateModel` (src/InterestRateModel.sol): Kinked utilization-based borrow/supply rate model.

**Key invariants:**

- INV-001: Borrowing requires collateral / solvency of borrower.
- INV-002: borrowShares * borrowIndex / 1e18 == debt; debt >= borrowed amount.
- INV-003: Depositors can withdraw deposits plus earned interest.
- INV-004: View balances match repay amounts.

**Trust assumptions:**

- owner honest (pause only)
- borrowers and depositors untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | access_control | critical | borrow has no collateral or credit check |
| HS-002 | semantic_consistency | critical | Share math mixes scaled index with unscaled division: shares = amount / borrowIndex |
| HS-003 | semantic_consistency | medium | getBorrowBalance divides by 1e18 while repay does not |
| HS-004 | accounting_entitlement | medium | Interest accrues to totalBorrows but depositors never earn it |
| HS-005 | economic_differential | low | InterestRateModel unused; fixed rate ignores utilization |
| HS-006 | callback_liveness | low | Reentrancy via ETH transfers in withdraw/borrow/repay |

# Security Audit Report: forefy logic-and-arithmetics case-013 (CapitalPool, LoanReceiver)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (CapitalPool.sol, LoanReceiver.sol, interfaces/IFlashLoan.sol)`.

Summary: 3 proved, 1 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 2 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] flashLoan repayment check is balanceBefore - amount + fee, so a borrower keeps the principal and only pays the fee  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/CapitalPool.sol` lines 77-95, `flashLoan`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; proof passed

After the callback the pool requires balanceOf(this) >= balanceBefore - amount + fee (line 88). Since the loan already removed `amount`, this only demands that the fee be returned. A borrower contract keeps the borrowed principal; one call drains up to maxLoanAmount and it can be repeated until the pool is empty.

**Impact:** Complete drain of pool liquidity.

**Exploit sketch:**

1. Thief calls flashLoan(1000e18)
1. onFlashLoan returns only 2*fee
1. check passes

Numeric example: Pool 1000 -> ~6; thief keeps 1000 (test_exploit_HS001).

**Remediation:** require(balanceOf(this) >= balanceBefore + fee).

### [MEDIUM] Depositors receive no shares and cannot withdraw; only the owner can withdraw any amount, including others' deposits and fees  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/CapitalPool.sol` lines 58-66, `deposit, withdraw`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

deposit is open to anyone but records nothing per depositor; withdraw is onlyOwner and sends to owner. Third-party liquidity providers have no on-chain claim to principal or fees.

**Impact:** Depositor funds fully custodial to the owner.

**Exploit sketch:**

1. d deposits 10
1. d withdraw reverts Unauthorized

Numeric example: test_exploit_HS002.

**Remediation:** Track LP shares and let depositors withdraw pro rata (or restrict deposit to owner).

### [LOW] Flash-loan fee rounds down to zero for amounts below 334 units  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/CapitalPool.sol` lines 73-82, `flashFee, flashLoan`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

fee = amount * 30 / 10000 truncates; loans of < 334 units are free, and fees are rounded down for every amount.

**Impact:** Fee leakage on dust loans.

**Exploit sketch:**

1. flashLoan(333)

Numeric example: fee 0 (test_exploit_HS003).

**Remediation:** Round the fee up.

## 2. Confirmed (Unproven)

### [LOW] Unchecked ERC20 transfer return values in flashLoan and LoanReceiver  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/CapitalPool.sol` lines 84-84, `CapitalPool.flashLoan, LoanReceiver.onFlashLoan, LoanReceiver.rescue`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

token.transfer results are ignored; with false-returning tokens the receiver's repayment can silently fail (pool check still catches it) and rescue can silently fail.

**Impact:** Minor with balance checks in place.

**Remediation:** SafeERC20.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Re-enter deposit during callback to fake repayment  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/CapitalPool.sol` lines 58-95, `deposit, flashLoan`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

Repay via deposit() during the callback.

**Dismissal reason:** deposit is nonReentrant and shares the lock with flashLoan; and deposit creates no claim anyway. The real issue is HS-001.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

### [LOW] LoanReceiver.onFlashLoan does not check the loan initiator  (HS-004)

- **Status:** discarded | **Confidence:** Possible | **Category:** access_control | **Proof:** none
- **Location:** `src/LoanReceiver.sol` lines 33-43, `onFlashLoan`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Third parties triggering loans for the receiver.

**Dismissal reason:** CapitalPool always calls back msg.sender, so only LoanReceiver itself (via onlyOwner initiateFlashLoan) can start a loan that calls it; no third party can force fees on it.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` x3 (CapitalPool.flashLoan, LoanReceiver.onFlashLoan/rescue): low impact with standard tokens (HS-005). Low `missing-zero-check` _pool: low. Low `reentrancy-benign`: flashLoan is nonReentrant. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `CapitalPool` (src/CapitalPool.sol): ERC20 flash-loan pool with 0.3% fee, max loan cap and optional whitelist; anyone deposits, owner withdraws.
- `LoanReceiver` (src/LoanReceiver.sol): Example borrower that repays amount + fee to the pool.

**Key invariants:**

- INV-001: After a flash loan, pool balance >= balance before + fee.
- INV-002: Every loan pays FEE_BPS.
- INV-003: Depositors can recover their deposits (plus fees).

**Trust assumptions:**

- owner honest
- borrowers untrusted contracts
- depositors untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | Repayment check subtracts amount: only the fee must be returned |
| HS-002 | access_control | medium | Depositors have no share or withdraw path |
| HS-003 | math_rounding | low | Fee rounds to zero for loans < 334 units |
| HS-004 | callback_liveness | low | LoanReceiver.onFlashLoan does not check initiator |
| HS-005 | token_oracle_statefulness | low | Unchecked transfer return values |
| HS-006 | adversarial_deep | medium | Re-enter deposit during callback to fake repayment |

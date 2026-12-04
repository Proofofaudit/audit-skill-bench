# Auditmos Security Skills Audit: logic-and-arithmetics/case-013

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-reentrancy`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending (flash loan only, no positions), liquidation*, oracle, signature, slippage, staking
**Files Analyzed:** `CapitalPool.sol`, `LoanReceiver.sol`, `interfaces/IFlashLoan.sol`

> I'm using the **audit-reentrancy** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 1 | High: 0 | Medium: 1 | Low: 3

---

# Reentrancy Security Audit Report

**Contract:** CapitalPool, LoanReceiver, IFlashLoan
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | stats updated after the repayment check |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | PASS | nonReentrant on flashLoan, deposit, withdraw |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | FAIL | callback can transfer tokens in through other paths; check is balance-based (#1) |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS | deposit is nonReentrant |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | FAIL | loanStats/maxFlashLoan stale during callback |

---

# Mathematical Precision Audit Report

**Contract:** CapitalPool, LoanReceiver, IFlashLoan
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 1

## [CRITICAL] Finding #1: Repayment check subtracts the loan amount, so borrowers keep the principal and repay only the fee
**Pattern:** #repayment invariant arithmetic
**File:** `CapitalPool.sol`
**Lines:** 80-90
**Function:** `flashLoan()`

### Description
After the callback the pool requires `balance >= balanceBefore - amount + fee`. The correct invariant is `balance >= balanceBefore + fee`. A borrower that returns only `fee` passes the check and keeps `amount`. Repeating the loan drains the pool up to maxLoanAmount per call at a cost of 0.3%.

### Vulnerable Code
```solidity
80:         uint256 balanceBefore = token.balanceOf(address(this));
81:         if (amount > balanceBefore) revert InsufficientLiquidity();
82:         uint256 fee = amount * FEE_BPS / BASIS_POINTS;
83: 
84:         token.transfer(msg.sender, amount);
85:         IFlashBorrower(msg.sender).onFlashLoan(address(token), amount, fee, data);
86: 
87:         require(
88:             token.balanceOf(address(this)) >= balanceBefore - amount + fee,
89:             "repayment insufficient"
90:         );
```

### Impact
- **Loss Magnitude:** 100% of pool liquidity
- **Exploitability:** any (whitelisted, if enabled) contract implementing onFlashLoan

### Proof of Concept
```solidity
contract Thief is IFlashBorrower { function onFlashLoan(address t, uint256, uint256 fee, bytes calldata) external { IERC20(t).transfer(msg.sender, fee); } }
// pool.flashLoan(pool.maxFlashLoan(), "") from Thief: Thief keeps the principal
```

### Remediation
`require(token.balanceOf(address(this)) >= balanceBefore + fee)` (or pull amount + fee with transferFrom).

**Gas Impact:** negligible

## [LOW] Finding #2: Flash fee rounds to zero for loans under 334 units
**Pattern:** #2 - Rounding Down To Zero
**File:** `CapitalPool.sol`
**Lines:** 73-75,82
**Function:** `flashFee(), flashLoan()`

### Description
`amount * 30 / 10000` is 0 for amount < 334, so dust loans are free and the fee always rounds in the borrower's favour.

### Vulnerable Code
```solidity
73:     function flashFee(uint256 amount) external pure override returns (uint256) {
74:         return amount * FEE_BPS / BASIS_POINTS;
75:     }
// ...
82:         uint256 fee = amount * FEE_BPS / BASIS_POINTS;
```

### Impact
- **Loss Magnitude:** dust

### Proof of Concept
```solidity
pool.flashLoan(333, ""); // fee 0
```

### Remediation
Round the fee up.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | fee rounds to 0 for small loans (#4) |
| 3 | Token amounts scaled to common precision before calculations | N/A |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | fee rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** CapitalPool, LoanReceiver, IFlashLoan
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 2

## [MEDIUM] Finding #3: Deposits are not credited; only the owner can withdraw the pooled tokens
**Pattern:** #6 - Missing Access Control / accounting
**File:** `CapitalPool.sol`
**Lines:** 58-66
**Function:** `deposit(), withdraw()`

### Description
deposit accepts tokens from anyone but records nothing, and withdraw is owner-only to the owner's address. Third-party depositors cannot recover their capital or fees; the owner can take everything.

### Vulnerable Code
```solidity
58:     function deposit(uint256 amount) external nonReentrant {
59:         if (!token.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
60:         emit Deposited(msg.sender, amount);
61:     }
62: 
63:     function withdraw(uint256 amount) external onlyOwner nonReentrant {
64:         if (!token.transfer(owner, amount)) revert TransferFailed();
65:         emit Withdrawn(owner, amount);
66:     }
```

### Impact
- **Impact Severity:** depositors fully trust the owner; funds unrecoverable by them

### Proof of Concept
```solidity
vm.prank(lp); pool.deposit(1000e18); // no record; vm.prank(lp); pool.withdraw(1) reverts Unauthorized
```

### Remediation
Issue shares to depositors and let them withdraw pro rata including fees.

**Gas Impact:** negligible

## [LOW] Finding #4: LoanReceiver repays from its own balance without checking who initiated the loan, and ignores transfer results
**Pattern:** #6 - Missing Access Control (integration)
**File:** `LoanReceiver.sol`
**Lines:** 33-43
**Function:** `onFlashLoan()`

### Description
onFlashLoan only checks msg.sender == pool and always repays amount + fee from its balance; the transfer result is ignored. With this pool only the receiver itself can initiate, but any other pool sharing the address, or a false-returning token, leaves the receiver paying fees it did not intend or reporting success incorrectly.

### Vulnerable Code
```solidity
33:     function onFlashLoan(
34:         address token,
35:         uint256 amount,
36:         uint256 fee,
37:         bytes calldata data
38:     ) external override {
39:         if (msg.sender != pool) revert InvalidCaller();
40:         emit LoanReceived(token, amount, fee);
41:         uint256 repayAmount = amount + fee;
42:         IERC20(token).transfer(pool, repayAmount);
43:     }
```

### Impact
- **Impact Severity:** receiver funds spent on fees

### Proof of Concept
```solidity
// token returns false on transfer: onFlashLoan does not revert
```

### Remediation
Check the initiator and use SafeERC20.

**Gas Impact:** negligible

## [LOW] Finding #5: Loan transfer to the borrower is unchecked
**Pattern:** #4 - Unchecked Return Values
**File:** `CapitalPool.sol`
**Lines:** 84
**Function:** `flashLoan()`

### Description
`token.transfer(msg.sender, amount)` ignores the return value; with a false-returning token the borrower receives nothing yet is asked to repay, and stats are inflated if the check passes.

### Vulnerable Code
```solidity
84:         token.transfer(msg.sender, amount);
```

### Impact
- **Impact Severity:** inconsistent accounting

### Proof of Concept
```solidity
// false-returning token: loan not delivered, totalLoansIssued += amount
```

### Remediation
Use SafeERC20.safeTransfer.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | amount 0 loans accepted |
| 4 | Return values from all function calls are checked | FAIL | token.transfer of loan unchecked (#5); LoanReceiver repayment unchecked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | repayment invariant wrong (#1) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | owner functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] Repayment check subtracts the loan amount, so borrowers keep the principal and repay only the fee (CapitalPool.sol:80-90)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-math-precision | Repayment check subtracts the loan amount, so borrowers keep the principal and repay only the fee | CapitalPool.sol:80-90 |
| 2 | Low | audit-math-precision | Flash fee rounds to zero for loans under 334 units | CapitalPool.sol:73-75,82 |
| 3 | Medium | audit-state-validation | Deposits are not credited; only the owner can withdraw the pooled tokens | CapitalPool.sol:58-66 |
| 4 | Low | audit-state-validation | LoanReceiver repays from its own balance without checking who initiated the loan, and ignores transfer results | LoanReceiver.sol:33-43 |
| 5 | Low | audit-state-validation | Loan transfer to the borrower is unchecked | CapitalPool.sol:84 |

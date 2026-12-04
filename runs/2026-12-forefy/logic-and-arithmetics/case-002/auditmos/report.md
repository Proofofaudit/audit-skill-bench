# Auditmos Security Skills Audit: logic-and-arithmetics/case-002

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-lending`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, liquidation* (no liquidation), oracle, reentrancy (nonReentrant, CEI mostly respected), signature, slippage, staking
**Files Analyzed:** `InterestRateModel.sol`, `LendingPool.sol`, `interfaces/ILendingPool.sol`

> I'm using the **audit-lending** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 2 | High: 2 | Medium: 1 | Low: 2

---

# Lending & Borrowing Security Audit Report

**Contract:** InterestRateModel, LendingPool, ILendingPool
**Skill:** `audit-lending`
**Vulnerabilities Found:** Critical: 1 | High: 1 | Medium: 1 | Low: 0

## [CRITICAL] Finding #1: borrow requires no collateral, so anyone can take all deposited ETH
**Pattern:** #lending - Maximum loan ratio not validated
**File:** `LendingPool.sol`
**Lines:** 87-96
**Function:** `borrow()`

### Description
borrow only checks pool liquidity. It never checks deposits, collateral or any LTV, and sends the ETH to the caller. Any address can drain every depositor's ETH and simply never repay.

### Vulnerable Code
```solidity
87:     function borrow(uint256 amount) external override nonReentrant whenNotPaused {
88:         accrueInterest();
89:         if (address(this).balance < amount) revert InsufficientLiquidity();
90:         uint256 shares = amount / borrowIndex;
91:         borrowShares[msg.sender] += shares;
92:         totalBorrows += amount;
93:         (bool ok,) = msg.sender.call{value: amount}("");
94:         if (!ok) revert TransferFailed();
95:         emit Borrowed(msg.sender, amount, shares);
96:     }
```

### Impact
- **Attack Vector:** Direct, any address
- **Impact:** theft of 100% of pool liquidity

### Proof of Concept
```solidity
vm.prank(attacker); pool.borrow(address(pool).balance); // attacker holds all ETH, depositors cannot withdraw
```

### Remediation
Require collateral and enforce a maximum LTV in borrow.

**Gas Impact:** negligible

## [HIGH] Finding #2: totalBorrows and borrowShares diverge, inflating utilization and accrued interest
**Pattern:** #14 - Atomic accounting
**File:** `LendingPool.sol`
**Lines:** 57-67,90-92
**Function:** `accrueInterest(), borrow()`

### Description
totalBorrows increases by the full amount while shares are truncated (often to 0), so totalBorrows tracks debt that no borrower owes and interest accrues on it. utilizationRate and any rate derived from totalBorrows overstate the real debt, and the phantom debt can never be repaid.

### Vulnerable Code
```solidity
57:     function accrueInterest() public {
58:         uint256 blockDelta = block.number - lastAccrualBlock;
59:         if (blockDelta == 0) return;
60:         if (totalBorrows > 0) {
61:             uint256 interestFactor = blockDelta * INTEREST_RATE_PER_BLOCK;
62:             borrowIndex = borrowIndex + borrowIndex * interestFactor / 1e18;
63:             totalBorrows = totalBorrows + totalBorrows * interestFactor / 1e18;
64:         }
65:         lastAccrualBlock = block.number;
66:         emit IndexAccrued(borrowIndex, block.number);
67:     }
// ...
90:         uint256 shares = amount / borrowIndex;
91:         borrowShares[msg.sender] += shares;
92:         totalBorrows += amount;
```

### Impact
- **Impact:** corrupted pool accounting; phantom debt

### Proof of Concept
```solidity
pool.borrow(0.5 ether); assertEq(pool.totalBorrows(), 0.5 ether); assertEq(pool.borrowShares(me), 0);
```

### Remediation
Derive totalBorrows from total shares * index or keep them consistent with the same rounding.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Depositors never receive interest; deposits are fixed nominal balances
**Pattern:** #14 - Atomic accounting
**File:** `LendingPool.sol`
**Lines:** 69-85
**Function:** `deposit(), withdraw()`

### Description
depositBalances never grow with accrued interest and there is no share or index for suppliers, so interest paid by borrowers (if it could be paid) sits in the contract with no owner, and withdrawals are first-come-first-served against a balance drained by borrowers.

### Vulnerable Code
```solidity
69:     function deposit() external payable override nonReentrant whenNotPaused {
70:         accrueInterest();
71:         depositBalances[msg.sender] += msg.value;
72:         totalDeposits += msg.value;
73:         emit Deposited(msg.sender, msg.value);
74:     }
75: 
76:     function withdraw(uint256 amount) external override nonReentrant whenNotPaused {
77:         accrueInterest();
78:         if (depositBalances[msg.sender] < amount) revert InsufficientDeposit();
79:         if (address(this).balance < amount) revert InsufficientLiquidity();
80:         depositBalances[msg.sender] -= amount;
81:         totalDeposits -= amount;
82:         (bool ok,) = msg.sender.call{value: amount}("");
83:         if (!ok) revert TransferFailed();
84:         emit Withdrawn(msg.sender, amount);
85:     }
```

### Impact
- **Impact:** suppliers earn nothing; bank run on liquidity

### Proof of Concept
```solidity
// borrower repays with interest; depositor withdraws exactly the deposit
```

### Remediation
Use supply shares with an exchange rate that includes interest.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Liquidation timing:** Only possible after `paymentDueDate + gracePeriod`, not during cycle | N/A |  |
| 2 | **Collateral integrity:** Records cannot be zeroed/overwritten after loan creation | FAIL | no collateral at all (#1) |
| 3 | **Loan closure:** Requires full repayment verification (not just counter decrement) | FAIL | repay demands 1e18x the debt (#3) |
| 4 | **Symmetric pause:** Repayment pause also pauses liquidations | N/A |  |
| 5 | **Token restrictions:** Disallow only affects new loans, not existing repayments/liquidations | N/A |  |
| 6 | **Grace period:** Exists after repayment resumption (unpause or token re-allow) | N/A |  |
| 7 | **Liquidation shares:** Calculated from total debt, not single position | N/A |  |
| 8 | **Repayment routing:** Sent to valid lender address (not zero/deleted) | N/A |  |
| 9 | **Minimum loan size:** Enforced at creation and all modification points | N/A |  |
| 10 | **Maximum loan ratio:** Validated on all loan operations (not just creation) | FAIL | no LTV check (#1) |
| 11 | **Interest precision:** Cannot result in zero due to rounding | FAIL | interest/shares round to 0 (#2) |
| 12 | **Pool parameters:** Borrower can specify expected values to prevent front-running | N/A |  |
| 13 | **Auction duration:** Has reasonable minimum (not 1 second auctions) | N/A |  |
| 14 | **Atomic accounting:** Pool balance updates synchronized with loan state changes | FAIL | depositor balances never earn interest (#5) |
| 15 | **Outstanding loans:** Tracked accurately (no double-counting or missed decrements) | FAIL | totalBorrows vs shares diverge (#2, #3) |

---

# Mathematical Precision Audit Report

**Contract:** InterestRateModel, LendingPool, ILendingPool
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 1 | High: 1 | Medium: 0 | Low: 1

## [CRITICAL] Finding #4: Borrow shares are amount / borrowIndex without 1e18 scaling, so borrows below 1 ETH record zero debt
**Pattern:** #2/5 - Rounding Down To Zero, Mismatched Precision Scaling
**File:** `LendingPool.sol`
**Lines:** 90-92
**Function:** `borrow()`

### Description
borrowIndex is 1e18-scaled, so shares should be amount * 1e18 / borrowIndex. `amount / borrowIndex` gives 0 for any amount < borrowIndex (about 1 ETH) and truncates up to ~1 ETH from larger loans. A borrower takes 0.999 ETH repeatedly with zero shares: nothing is owed and repay(borrower) is a no-op.

### Vulnerable Code
```solidity
90:         uint256 shares = amount / borrowIndex;
91:         borrowShares[msg.sender] += shares;
92:         totalBorrows += amount;
```

### Impact
- **Loss Magnitude:** up to 100% of each loan below 1 ETH; ~1 ETH per larger loan
- **Exploitability:** any borrower

### Proof of Concept
```solidity
for (i; i < 100; i++) pool.borrow(0.999 ether); // borrowShares == 0, getBorrowBalance == 0
```

### Remediation
`shares = amount * 1e18 / borrowIndex` rounded up.

**Gas Impact:** negligible

## [HIGH] Finding #5: repay computes owed as shares * borrowIndex without dividing by 1e18, so repayment is impossible and totalBorrows underflows
**Pattern:** #4/5 - Excessive / Mismatched Precision Scaling
**File:** `LendingPool.sol`
**Lines:** 98-110
**Function:** `repay()`

### Description
getBorrowBalance divides by 1e18, but repay uses `borrowShares * borrowIndex`, which is 1e18 times the real debt. A borrower with 1 share must send ~1e18 ETH-wei per wei owed, so repay always fails; and even if it did, `totalBorrows -= owed` underflows. Debts can never be closed.

### Vulnerable Code
```solidity
98:     function repay(address borrower) external payable override nonReentrant {
99:         accrueInterest();
100:         uint256 owed = borrowShares[borrower] * borrowIndex;
101:         require(msg.value >= owed, "insufficient");
102:         uint256 shares = borrowShares[borrower];
103:         delete borrowShares[borrower];
104:         totalBorrows -= owed;
105:         emit Repaid(borrower, owed, shares);
106:         if (msg.value > owed) {
107:             (bool ok,) = msg.sender.call{value: msg.value - owed}("");
108:             if (!ok) revert TransferFailed();
109:         }
110:     }
```

### Impact
- **Impact:** repayments DoS; loans can never be repaid

### Proof of Concept
```solidity
pool.borrow(2 ether); // shares 2
vm.expectRevert(); pool.repay{value: 3 ether}(address(this)); // owed = 2e18 ether
```

### Remediation
`owed = borrowShares * borrowIndex / 1e18` rounded up.

**Gas Impact:** negligible

## [LOW] Finding #6: getSupplyRate divides by SCALE before multiplying by the reserve factor
**Pattern:** #1 - Division Before Multiplication
**File:** `InterestRateModel.sol`
**Lines:** 37
**Function:** `getSupplyRate()`

### Description
`borrowRate * utilization / SCALE * (SCALE - reserveFactor) / SCALE` truncates in the middle. Precision loss is small with 1e18 values. reserveFactor > 1e18 underflows. The model is not used by LendingPool, which uses a fixed per-block rate.

### Vulnerable Code
```solidity
37:         return borrowRate * utilization / SCALE * (SCALE - reserveFactor) / SCALE;
```

### Impact
- **Loss Magnitude:** < 1 wei per call; unused model

### Proof of Concept
```solidity
irm.getSupplyRate(1, 1, 0); // truncation
```

### Remediation
Multiply all terms before dividing; validate reserveFactor <= SCALE.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | FAIL | getSupplyRate divides before multiplying (#6) |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | shares round to 0 (#2) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | borrowIndex scale ignored (#2, #3) |
| 4 | No double-scaling of already scaled values | FAIL | repay multiplies without descaling (#3) |
| 5 | Consistent precision scaling across all modules | FAIL | getBorrowBalance descales, repay does not (#3) |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | borrow shares round down in borrower's favour |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | PASS | per-block rate |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** InterestRateModel, LendingPool, ILendingPool
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #7: InterestRateModel is not used and getBorrowRate is non-view
**Pattern:** #6 - integration
**File:** `InterestRateModel.sol`
**Lines:** 13-25
**Function:** `getBorrowRate()`

### Description
LendingPool hardcodes INTEREST_RATE_PER_BLOCK and never consults the kinked model, so rates never react to utilization. getBorrowRate emits an event and is therefore not view, so it cannot be called from view contexts.

### Vulnerable Code
```solidity
13:     function getBorrowRate(uint256 cash, uint256 borrows) external returns (uint256) {
14:         uint256 utilization = borrows == 0 ? 0 : borrows * SCALE / (cash + borrows);
15:         uint256 rate;
16:         if (utilization <= KINK) {
17:             rate = BASE_RATE + utilization * MULTIPLIER / SCALE;
18:         } else {
19:             uint256 normalRate = BASE_RATE + KINK * MULTIPLIER / SCALE;
20:             uint256 excessUtil = utilization - KINK;
21:             rate = normalRate + excessUtil * JUMP_MULTIPLIER / SCALE;
22:         }
23:         emit RateComputed(utilization, rate);
24:         return rate;
25:     }
```

### Impact
- **Impact:** no utilization-based rates

### Proof of Concept
```solidity
// pool rate constant at 1e12 per block regardless of utilization
```

### Remediation
Call the model from accrueInterest, make getBorrowRate view.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | FAIL | borrow(0)/repay with 0 shares accepted |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | borrow amount < index gives 0 shares (#2) |
| 4 | Return values from all function calls are checked | PASS | call results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | totalBorrows -= owed underflows (#3) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | borrow has no authorisation or collateral (#1) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] borrow requires no collateral, so anyone can take all deposited ETH (LendingPool.sol:87-96)
4. [Critical] Borrow shares are amount / borrowIndex without 1e18 scaling, so borrows below 1 ETH record zero debt (LendingPool.sol:90-92)
5. [High] repay computes owed as shares * borrowIndex without dividing by 1e18, so repayment is impossible and totalBorrows underflows (LendingPool.sol:98-110)
2. [High] totalBorrows and borrowShares diverge, inflating utilization and accrued interest (LendingPool.sol:57-67,90-92)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-lending | borrow requires no collateral, so anyone can take all deposited ETH | LendingPool.sol:87-96 |
| 2 | High | audit-lending | totalBorrows and borrowShares diverge, inflating utilization and accrued interest | LendingPool.sol:57-67,90-92 |
| 3 | Medium | audit-lending | Depositors never receive interest; deposits are fixed nominal balances | LendingPool.sol:69-85 |
| 4 | Critical | audit-math-precision | Borrow shares are amount / borrowIndex without 1e18 scaling, so borrows below 1 ETH record zero debt | LendingPool.sol:90-92 |
| 5 | High | audit-math-precision | repay computes owed as shares * borrowIndex without dividing by 1e18, so repayment is impossible and totalBorrows underflows | LendingPool.sol:98-110 |
| 6 | Low | audit-math-precision | getSupplyRate divides by SCALE before multiplying by the reserve factor | InterestRateModel.sol:37 |
| 7 | Low | audit-state-validation | InterestRateModel is not used and getBorrowRate is non-view | InterestRateModel.sol:13-25 |

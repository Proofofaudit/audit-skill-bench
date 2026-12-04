# Auditmos Security Audit — case-10

Skills triggered (by code patterns: `borrow`, `repayLoan`, `liquidate`, `isLiquidatable`, collateral ratios, `oracle.getPrice()`, interest math): **audit-lending**, **audit-liquidation**, **audit-liquidation-calculation**, **audit-liquidation-dos**, **audit-unfair-liquidation**, **audit-math-precision**, **audit-oracle**, **audit-reentrancy**, **audit-state-validation**.

> I'm using the **audit-lending** skill to analyze this contract for lending protocol vulnerabilities...
> I'm using the **audit-liquidation** / **audit-liquidation-calculation** / **audit-liquidation-dos** / **audit-unfair-liquidation** skills to analyze the liquidation mechanism...
> I'm using the **audit-math-precision** skill to analyze this contract for arithmetic and precision vulnerabilities...
> I'm using the **audit-oracle** skill to analyze this contract for oracle vulnerabilities...
> I'm using the **audit-reentrancy** and **audit-state-validation** skills...

---

# Liquidation Audit Report

**Contract:** MinimalLending
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 1 | Low: 0

---

## [CRITICAL] Liquidation only possible once the loan is already underwater: liquidators always lose money, bad debt accumulates
**Pattern:** liquidation #1 (no liquidation incentive), #4 (no bad-debt handling); liquidation-calculation #1
**File:** `src/Contract.sol`
**Lines:** 91-109
**Function:** `isLiquidatable()`, `liquidate()`

### Description
`isLiquidatable` returns true when `debt * 100 >= collateralValue * 110`, that is when debt is at least 110% of the collateral value. The liquidator must pay the full debt and receives only the collateral, so every allowed liquidation costs the liquidator at least 10% of the debt. No rational liquidator acts, positions are never closed, and the protocol absorbs the loss. The comparison is inverted; the intended check is `collateralValue * 100 <= debt * LIQUIDATION_THRESHOLD`.

### Vulnerable Code
```solidity
97: return (debt * 100) >= (collateralValue * LIQUIDATION_THRESHOLD);
...
106: require(token.transferFrom(msg.sender, address(this), debt), "Token transfer failed");
107: (bool success, ) = msg.sender.call{value: collateral}("");
```

### Economic Impact Analysis
- Borrow at 150% collateral, e.g. 1.5 ETH collateral worth 150 tokens, debt 100.
- Liquidatable only when collateral value <= 100/1.1 = 90.9 tokens (a ~39% price drop).
- Liquidator pays 100 tokens, receives collateral worth <= 90.9: loss >= 9.1 tokens.
- The loan stays open and the lender's 100 tokens are lost as the price falls further.

### Proof of Concept
```solidity
function testLiquidationUnprofitable() public {
    oracle.setPrice(100e18);                         // 1 ETH = 100 tokens
    vm.prank(bob); lending.borrow{value: 1.5 ether}(100e18);
    oracle.setPrice(66e18);                          // collateral value 99 -> not liquidatable
    assertFalse(lending.isLiquidatable(bob));
    oracle.setPrice(60e18);                          // collateral value 90 -> liquidatable
    assertTrue(lending.isLiquidatable(bob));
    // liquidator pays 100e18 tokens to receive 1.5 ETH worth 90e18 -> -10e18
}
```

### Remediation
```solidity
return collateralValue * 100 <= debt * LIQUIDATION_THRESHOLD;   // collateral below 110% of debt
```
Add a liquidation bonus and a bad-debt path (insurance fund or socialization).

**Gas Impact:** none.

---

## [MEDIUM] Stray closing brace ends the contract early: `isLiquidatable` and `liquidate` are outside the contract and the file does not compile
**Pattern:** liquidation-dos (liquidation unavailable)
**File:** `src/Contract.sol`
**Lines:** 88-89, 91-111
**Function:** `isLiquidatable()`, `liquidate()`

### Description
Line 88 closes `repayLoan` and line 89 closes the contract. The two liquidation functions follow at file level with `public`/`external` visibility and reference contract storage, which is a compile error. As written, the contract cannot be deployed; if the brace is removed carelessly elsewhere, the protocol could ship without a liquidation path. The findings in this report assume the brace is removed so the functions belong to the contract.

### Vulnerable Code
```solidity
88:     }
89:     }
91:     function isLiquidatable(address borrower) public view returns (bool) {
```

### Impact
- **Impact Severity:** Contract not deployable / no liquidation mechanism.

### Proof of Concept
`forge build` fails: free functions cannot have visibility and cannot access `loans`/`oracle`.

### Remediation
Delete line 89.

**Gas Impact:** none.

---

# Mathematical Precision Audit Report

**Contract:** MinimalLending
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 0 | Low: 0

## [HIGH] Interest term divided by 1e18 a second time: debt never grows for ~10 years
**Pattern:** #10 (interest time-unit confusion), #2 (rounding down to zero)
**File:** `src/Contract.sol`
**Lines:** 61-75
**Function:** `getCurrentDebt()`

### Description
`INTEREST_RATE_PER_SECOND = 3170979198` is already a WAD-scaled rate (10% APR / 31,536,000 s * 1e18). `x = rate * timeElapsed / 1e18` divides by the scale again, so `x` is the interest in whole units instead of WAD. After one year `x = 0.0999... -> 0`. `x` reaches 1 (1e-18 interest) only after about 10 years. `getCurrentDebt` returns the principal, so borrowers repay zero interest and lenders earn nothing.

### Vulnerable Code
```solidity
67: uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed / scale;   // left-to-right: same as (rate*t)/1e18; should be rate * timeElapsed
72: uint256 expApprox = scale + x + (x2 / 2) + (x3 / 6);
74: return (loan.principal * expApprox) / scale;
```

### Impact
- **Loss Magnitude:** 100% of interest (10% APR expected).
- **Exploitability:** High - every borrower, no preconditions.
- **Affected Functions:** `repayLoan`, `isLiquidatable`, `liquidate`

### Proof of Concept
```solidity
function testNoInterest() public {
    vm.prank(bob); lending.borrow{value: 2 ether}(100e18);
    vm.warp(block.timestamp + 365 days);
    assertEq(lending.getCurrentDebt(bob), 100e18);   // expected ~110.5e18
}
```

### Remediation
```solidity
uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;   // WAD
```

**Gas Impact:** none.

---

# Lending Audit Report

**Contract:** MinimalLending
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 2 | Low: 1

## [MEDIUM] `borrow(0)` creates a zero-principal loan that locks collateral and can be overwritten
**Pattern:** lending #2 (collateral records overwritten), state-validation #3 (empty inputs)
**File:** `src/Contract.sol`
**Lines:** 44-59, 78-80
**Function:** `borrow()`, `repayLoan()`

### Description
`borrowAmount` may be 0. The loan then has `principal == 0`, so the "existing loan" check does not protect it: a second `borrow` overwrites the record and the first collateral is lost. `repayLoan` requires `principal > 0`, so the collateral of a zero-principal loan can never be withdrawn.

### Vulnerable Code
```solidity
46: require(loans[msg.sender].principal == 0, "Existing loan exists");
52: loans[msg.sender] = Loan({ collateral: msg.value, principal: borrowAmount, ... });
80: require(loan.principal > 0, "No active loan");
```

### Impact
- **Impact Severity:** User ETH permanently locked (self-inflicted, any user).

### Proof of Concept
```solidity
lending.borrow{value: 1 ether}(0);
lending.borrow{value: 1 wei}(10);     // overwrites; the 1 ether is unreachable
```

### Remediation
`require(borrowAmount > 0)`; key "loan exists" on `collateral > 0`.

**Gas Impact:** negligible.

## [MEDIUM] Repaid tokens and liquidity cannot be withdrawn by the lender
**Pattern:** lending #8 (repayment routing)
**File:** `src/Contract.sol`
**Lines:** 40-42, 85, 106
**Function:** `depositLiquidity()`, `repayLoan()`, `liquidate()`

### Description
The owner deposits liquidity and repayments flow into the contract, but no function lets the owner withdraw tokens. Lender capital and any interest are locked permanently.

### Vulnerable Code
```solidity
40: function depositLiquidity(uint256 amount) external onlyOwner {
```

### Impact
- **Funds at Risk:** all deposited liquidity and repayments.

### Proof of Concept
Owner deposits 1000 tokens; no call path returns them.

### Remediation
Add an `onlyOwner` withdrawal limited to tokens not lent out.

**Gas Impact:** n/a.

## [LOW] `require(token.transfer...)` incompatible with tokens that return no bool
**Pattern:** state-validation #4
**File:** `src/Contract.sol`
**Lines:** 41, 58, 85, 106
**Function:** `borrow()`, `repayLoan()`, `liquidate()`

### Description
USDT-style tokens revert on decode; use SafeERC20.

### Remediation
`safeTransfer` / `safeTransferFrom`.

---

# Oracle Audit Report

**Contract:** MinimalLending
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Oracle price used with no staleness, zero or decimal checks
**Pattern:** #1 (stale prices), #4 (assumed precision), #6 (unhandled reverts)
**File:** `src/Contract.sol`
**Lines:** 48-50, 95-96
**Function:** `borrow()`, `isLiquidatable()`

### Description
`getPrice()` returns a bare `uint256` that is assumed fresh and 1e18-scaled (`msg.value * price / 1e18`), and token decimals are assumed to be 18. A stale or inflated price lets a borrower over-borrow and leave bad debt; a reverting oracle blocks borrowing and liquidation.

### Vulnerable Code
```solidity
48: uint256 price = oracle.getPrice();
49: uint256 collateralValue = (msg.value * price) / 1e18;
```

### Price Manipulation Analysis
If the price source lags a 20% drop, a borrower borrows against the old price and the loan starts under the intended ratio.

### Proof of Concept
Mock oracle returns an outdated high price; `borrow` succeeds for an amount that is under-collateralized at the real price.

### Remediation
Use a feed that exposes `updatedAt` and decimals, check `price > 0` and freshness, and scale by token decimals.

---

# Reentrancy Audit Report

**Contract:** MinimalLending
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `repayLoan` and `liquidate` `delete loans[...]` before `transferFrom` and the ETH call; `borrow` writes the loan before `token.transfer`. CEI holds. No findings.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Inverted liquidation threshold - liquidations always unprofitable, bad debt guaranteed.
2. Interest never accrues (double division by 1e18).
3. File does not compile because of the stray brace at line 89.

### Checklist verification
- Liquidation rewards (liquidation): **violated** - no bonus, liquidator loses money.
- Bad-debt handling: **none**.
- Partial liquidation: none (all-or-nothing).
- LTV gap (unfair-liquidation): 150% borrow vs 110% liquidation, gap exists.
- Fee/interest updates before check: `getCurrentDebt` computed on the fly (but returns principal, see math finding).
- Interest precision (lending/math): **violated**.
- Collateral integrity: **violated** for zero-principal loans.
- Oracle staleness/decimals: **violated**.
- Unbounded loops / callbacks (liquidation-dos): none; collateral is sent to the liquidator, not the borrower.
- Pause mechanisms: none present.

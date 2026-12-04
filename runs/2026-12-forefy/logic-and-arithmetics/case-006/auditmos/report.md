# Auditmos Security Skills Audit: logic-and-arithmetics/case-006

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-lending`, `audit-liquidation`, `audit-oracle`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, liquidation-calculation, liquidation-dos, unfair-liquidation, reentrancy (nonReentrant, state before calls), signature, slippage, staking
**Files Analyzed:** `CollateralOracle.sol`, `StableLending.sol`, `interfaces/IStableLending.sol`

> I'm using the **audit-lending** skill to analyze this contract...
> I'm using the **audit-liquidation** skill to analyze this contract...
> I'm using the **audit-oracle** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 3 | Low: 2

---

# Lending & Borrowing Security Audit Report

**Contract:** CollateralOracle, StableLending, IStableLending
**Skill:** `audit-lending`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Finding #1: Loans are paid from other users' collateral, so depositors can be unable to withdraw
**Pattern:** #14 - Atomic accounting
**File:** `StableLending.sol`
**Lines:** 54-63,72-80
**Function:** `borrow(), withdrawCollateral()`

### Description
There is no separate lending liquidity: borrow sends ETH out of the same balance that holds everyone's collateral. When borrowers hold the ETH, other users' withdrawCollateral fails with TransferFailed until borrowers repay, which they never have to.

### Vulnerable Code
```solidity
54:     function borrow(uint256 amount) external override nonReentrant {
55:         uint256 maxBorrow = collateral[msg.sender] * 100 / COLLATERAL_FACTOR;
56:         if (debt[msg.sender] + amount > maxBorrow) revert Undercollateralized();
57:         if (totalDebt + amount > debtCeiling) revert DebtCeilingExceeded();
58:         debt[msg.sender] += amount;
59:         totalDebt += amount;
60:         (bool ok,) = msg.sender.call{value: amount}("");
61:         if (!ok) revert TransferFailed();
62:         emit Borrowed(msg.sender, amount);
63:     }
// ...
72:     function withdrawCollateral(uint256 amount) external override nonReentrant {
73:         uint256 remaining = collateral[msg.sender] - amount;
74:         uint256 maxBorrow = remaining * 100 / COLLATERAL_FACTOR;
75:         if (debt[msg.sender] > maxBorrow) revert WouldUndercollateralize();
76:         collateral[msg.sender] = remaining;
77:         (bool ok,) = msg.sender.call{value: amount}("");
78:         if (!ok) revert TransferFailed();
79:         emit CollateralWithdrawn(msg.sender, amount);
80:     }
```

### Impact
- **Impact:** collateral withdrawals DoS for non-borrowers

### Proof of Concept
```solidity
alice.depositCollateral{value: 10 ether}(); bob.depositCollateral{value: 30 ether}(); bob.borrow(20 ether);
// contract holds 20 ETH; alice + bob's remaining claims fine, but with more borrowers alice cannot withdraw
```

### Remediation
Lend from a dedicated liquidity pool (or mint a debt asset) instead of collateral.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Liquidation timing:** Only possible after `paymentDueDate + gracePeriod`, not during cycle | N/A |  |
| 2 | **Collateral integrity:** Records cannot be zeroed/overwritten after loan creation | PASS |  |
| 3 | **Loan closure:** Requires full repayment verification (not just counter decrement) | PASS | repay takes ETH |
| 4 | **Symmetric pause:** Repayment pause also pauses liquidations | N/A |  |
| 5 | **Token restrictions:** Disallow only affects new loans, not existing repayments/liquidations | N/A |  |
| 6 | **Grace period:** Exists after repayment resumption (unpause or token re-allow) | N/A |  |
| 7 | **Liquidation shares:** Calculated from total debt, not single position | FAIL | liquidator repays nothing (#3) |
| 8 | **Repayment routing:** Sent to valid lender address (not zero/deleted) | N/A |  |
| 9 | **Minimum loan size:** Enforced at creation and all modification points | N/A |  |
| 10 | **Maximum loan ratio:** Validated on all loan operations (not just creation) | PASS |  |
| 11 | **Interest precision:** Cannot result in zero due to rounding | N/A | no interest |
| 12 | **Pool parameters:** Borrower can specify expected values to prevent front-running | N/A |  |
| 13 | **Auction duration:** Has reasonable minimum (not 1 second auctions) | N/A |  |
| 14 | **Atomic accounting:** Pool balance updates synchronized with loan state changes | FAIL | loans paid out of other users' collateral (#2) |
| 15 | **Outstanding loans:** Tracked accurately (no double-counting or missed decrements) | PASS |  |

---

# Liquidation Incentive Security Audit Report

**Contract:** CollateralOracle, StableLending, IStableLending
**Skill:** `audit-liquidation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #2: liquidate hands all collateral to the caller without repaying any debt
**Pattern:** #lending #7 / liquidation #5
**File:** `StableLending.sol`
**Lines:** 82-93
**Function:** `liquidate()`

### Description
If a position ever becomes liquidatable (e.g. once a price is integrated), the liquidator sends no ETH, receives all of the user's collateral, and the debt is erased. With the current 1:1 accounting the condition cannot be reached, so Medium.

### Vulnerable Code
```solidity
82:     function liquidate(address user) external nonReentrant {
83:         uint256 maxBorrow = collateral[user] * 100 / COLLATERAL_FACTOR;
84:         if (debt[user] <= maxBorrow) revert NotLiquidatable();
85:         uint256 seized = collateral[user];
86:         uint256 cleared = debt[user];
87:         collateral[user] = 0;
88:         debt[user] = 0;
89:         totalDebt -= cleared;
90:         (bool ok,) = msg.sender.call{value: seized}("");
91:         if (!ok) revert TransferFailed();
92:         emit Liquidated(user, msg.sender, seized, cleared);
93:     }
```

### Impact
- **Impact:** borrower loses all collateral and the protocol recovers nothing once reachable

### Proof of Concept
```solidity
// with price integration: liquidate(user) -> caller +collateral, debt cleared, 0 paid
```

### Remediation
Require msg.value == debt repaid and seize repaid * (1 + bonus).

**Gas Impact:** negligible

## [LOW] Finding #3: No gap between maximum borrow LTV and liquidation threshold
**Pattern:** #unfair-liquidation LTV gap
**File:** `StableLending.sol`
**Lines:** 55,83
**Function:** `borrow(), liquidate()`

### Description
Both borrow and liquidate use the same 150% factor, so a position borrowed to the maximum becomes liquidatable on the smallest adverse change once prices are used.

### Vulnerable Code
```solidity
55:         uint256 maxBorrow = collateral[msg.sender] * 100 / COLLATERAL_FACTOR;
// ...
83:         uint256 maxBorrow = collateral[user] * 100 / COLLATERAL_FACTOR;
```

### Impact
- **Impact:** instant liquidation of max-borrow positions

### Proof of Concept
```solidity
// borrow to maxBorrow; any price tick down -> liquidatable
```

### Remediation
Use a higher liquidation threshold than the borrow factor.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Liquidation rewards:** Bonus/rewards implemented exceeding typical gas costs for trustless liquidators | FAIL | seize-all with no repayment (#3) |
| 2 | **Minimum position size:** Enforced to ensure all positions profitable to liquidate at typical gas prices | FAIL | no minimum position |
| 3 | **Collateral withdrawal restrictions:** Users cannot withdraw collateral while maintaining positions that could become underwater | PASS |  |
| 4 | **Bad debt handling:** Insurance fund or socialization mechanism exists for insolvent positions | FAIL | no bad debt handling |
| 5 | **Partial liquidation support:** Enabled for positions exceeding reasonable liquidator capacity | FAIL | full liquidation only (#3) |
| 6 | **Bad debt accounting:** Partial liquidations properly account for bad debt, prevent cherry-picking profitable portions | FAIL | debt erased on liquidation |

---

# Oracle Integration Security Audit Report

**Contract:** CollateralOracle, StableLending, IStableLending
**Skill:** `audit-oracle`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 0 | Low: 1

## [HIGH] Finding #4: StableLending never uses CollateralOracle; collateral and debt are compared 1:1
**Pattern:** #oracle not integrated / price direction
**File:** `StableLending.sol`
**Lines:** 54-63,82-84
**Function:** `borrow(), liquidate()`

### Description
A CollateralOracle with a staleness check is deployed, but StableLending computes maxBorrow as `collateral * 100 / 150` with no price. Debt is treated as the same unit as the ETH collateral, so collateral value never changes, liquidations can never trigger from price moves, and if the debt is meant to be a stable unit the borrow limit is wrong by the ETH price.

### Vulnerable Code
```solidity
54:     function borrow(uint256 amount) external override nonReentrant {
55:         uint256 maxBorrow = collateral[msg.sender] * 100 / COLLATERAL_FACTOR;
56:         if (debt[msg.sender] + amount > maxBorrow) revert Undercollateralized();
57:         if (totalDebt + amount > debtCeiling) revert DebtCeilingExceeded();
58:         debt[msg.sender] += amount;
59:         totalDebt += amount;
60:         (bool ok,) = msg.sender.call{value: amount}("");
61:         if (!ok) revert TransferFailed();
62:         emit Borrowed(msg.sender, amount);
63:     }
// ...
82:     function liquidate(address user) external nonReentrant {
83:         uint256 maxBorrow = collateral[user] * 100 / COLLATERAL_FACTOR;
84:         if (debt[user] <= maxBorrow) revert NotLiquidatable();
```

### Impact
- **Direct Impact:** risk engine ignores price entirely
- **Systemic Impact:** liquidate is unreachable; a price drop leaves bad debt

### Proof of Concept
```solidity
oracle.setPrice(1); // price crash
vm.expectRevert(NotLiquidatable.selector); lending.liquidate(borrower);
```

### Remediation
Value collateral as `collateral * oracle.getPrice() / 1e18` in borrow, withdraw and liquidate.

**Gas Impact:** negligible

## [LOW] Finding #5: setPrice has no bounds or deviation check
**Pattern:** #8 - Min/max validation
**File:** `CollateralOracle.sol`
**Lines:** 29-34
**Function:** `setPrice()`

### Description
The owner can set any non-zero price in one transaction. Owner-only, Low.

### Vulnerable Code
```solidity
29:     function setPrice(uint256 _price) external onlyOwner {
30:         if (_price == 0) revert ZeroPrice();
31:         price = _price;
32:         updatedAt = block.timestamp;
33:         emit PriceUpdated(_price, block.timestamp);
34:     }
```

### Impact
- **Impact:** single key controls valuation

### Proof of Concept
```solidity
oracle.setPrice(1);
```

### Remediation
Bound per-update deviation or use Chainlink.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Stale price checks:** updatedAt validated against appropriate heartbeat for each feed | FAIL | oracle exists but is never read (#1) |
| 2 | **L2 sequencer check:** Sequencer uptime verified on L2 deployments before using prices | N/A |  |
| 3 | **Feed-specific heartbeats:** Each feed uses its documented heartbeat interval (not generic timeout) | N/A |  |
| 4 | **Oracle precision:** decimals() method used, no hardcoded decimal assumptions | N/A |  |
| 5 | **Price feed addresses:** Verified correct for specific chain and asset | N/A |  |
| 6 | **Oracle revert handling:** latestRoundData() calls wrapped in try/catch with fallback | N/A |  |
| 7 | **Depeg monitoring:** Wrapped assets have separate feeds or depeg detection (e.g., WBTC/BTC) | N/A |  |
| 8 | **Min/max validation:** Prices checked against circuit breaker bounds (minAnswer/maxAnswer) | FAIL | no bounds on setPrice |
| 9 | **TWAP usage:** Time-weighted average used instead of spot prices where appropriate | N/A |  |
| 10 | **Price direction:** Quote/base token order verified correct (not inverted) | N/A |  |
| 11 | **Circuit breaker checks:** Returned price validated not exactly at min/max bounds | N/A |  |

---

# State Validation Audit Report

**Contract:** CollateralOracle, StableLending, IStableLending
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Finding #6: CollateralOracle.transferOwnership is single-step and accepts address(0)
**Pattern:** #1 - Unchecked Ownership Transfer
**File:** `CollateralOracle.sol`
**Lines:** 41-44
**Function:** `transferOwnership()`

### Description
Ownership moves immediately to any address, including address(0). After a mistaken transfer nobody can call setPrice, and getPrice reverts with StalePrice one hour later, permanently, for every consumer.

### Vulnerable Code
```solidity
41:     function transferOwnership(address newOwner) external onlyOwner {
42:         emit OwnershipTransferred(owner, newOwner);
43:         owner = newOwner;
44:     }
```

### Impact
- **Impact Severity:** oracle bricked; admin action cascades to all users

### Proof of Concept
```solidity
oracle.transferOwnership(address(0)); vm.warp(block.timestamp + 2 hours); vm.expectRevert(); oracle.getPrice();
```

### Remediation
Ownable2Step and a zero check.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | single-step oracle ownership transfer to any address (#4) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | newOwner zero address accepted (#4) |
| 4 | Return values from all function calls are checked | PASS | call results checked |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS |  |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** CollateralOracle, StableLending, IStableLending
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | PASS |  |
| 3 | Token amounts scaled to common precision before calculations | FAIL | collateral and debt compared 1:1 without price (#1) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | maxBorrow rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | FAIL | price direction undefined |

---

## Summary

### Critical Issues Requiring Immediate Attention
4. [High] StableLending never uses CollateralOracle; collateral and debt are compared 1:1 (StableLending.sol:54-63,82-84)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Medium | audit-lending | Loans are paid from other users' collateral, so depositors can be unable to withdraw | StableLending.sol:54-63,72-80 |
| 2 | Medium | audit-liquidation | liquidate hands all collateral to the caller without repaying any debt | StableLending.sol:82-93 |
| 3 | Low | audit-liquidation | No gap between maximum borrow LTV and liquidation threshold | StableLending.sol:55,83 |
| 4 | High | audit-oracle | StableLending never uses CollateralOracle; collateral and debt are compared 1:1 | StableLending.sol:54-63,82-84 |
| 5 | Low | audit-oracle | setPrice has no bounds or deviation check | CollateralOracle.sol:29-34 |
| 6 | Medium | audit-state-validation | CollateralOracle.transferOwnership is single-step and accepts address(0) | CollateralOracle.sol:41-44 |

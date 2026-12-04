# Auditmos Security Skills Audit: logic-and-arithmetics/case-001

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-lending`, `audit-liquidation`, `audit-oracle`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, liquidation-calculation, liquidation-dos, unfair-liquidation (covered by liquidation/lending checks), reentrancy (nonReentrant everywhere, state before transfers), signature, slippage, staking
**Files Analyzed:** `LendingCore.sol`, `PriceAccumulator.sol`, `interfaces/IOracle.sol`

> I'm using the **audit-lending** skill to analyze this contract...
> I'm using the **audit-liquidation** skill to analyze this contract...
> I'm using the **audit-oracle** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 3 | High: 1 | Medium: 2 | Low: 2

---

# Lending & Borrowing Security Audit Report

**Contract:** LendingCore, PriceAccumulator, IOracle
**Skill:** `audit-lending`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 0

## [CRITICAL] Finding #1: repay reduces debt without taking any payment
**Pattern:** #3 - Loan Closure Without Repayment
**File:** `LendingCore.sol`
**Lines:** 81-86
**Function:** `repay()`

### Description
repay subtracts `amount` from borrowedAmounts[msg.sender] but never transfers any token from the caller. A borrower calls repay(type(uint256).max) to erase the debt for free, then withdrawCollateral passes the LTV check. Any value the protocol associates with the debt is lost.

### Vulnerable Code
```solidity
81:     function repay(uint256 amount) external nonReentrant {
82:         uint256 owed = borrowedAmounts[msg.sender];
83:         uint256 repayAmount = amount > owed ? owed : amount;
84:         borrowedAmounts[msg.sender] -= repayAmount;
85:         emit Repaid(msg.sender, repayAmount);
86:     }
```

### Impact
- **Attack Vector:** Direct, any borrower
- **Impact:** debt erased without repayment; protocol debt accounting meaningless

### Proof of Concept
```solidity
core.depositCollateral(100e18); core.borrow(70e18);
core.repay(type(uint256).max); // no tokens moved
core.withdrawCollateral(100e18); // passes
```

### Remediation
Pull the debt asset with transferFrom in repay (and send it in borrow).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Liquidation timing:** Only possible after `paymentDueDate + gracePeriod`, not during cycle | N/A | no payment schedule |
| 2 | **Collateral integrity:** Records cannot be zeroed/overwritten after loan creation | PASS |  |
| 3 | **Loan closure:** Requires full repayment verification (not just counter decrement) | FAIL | repay reduces debt without payment (#1) |
| 4 | **Symmetric pause:** Repayment pause also pauses liquidations | PASS | liquidation also paused |
| 5 | **Token restrictions:** Disallow only affects new loans, not existing repayments/liquidations | N/A |  |
| 6 | **Grace period:** Exists after repayment resumption (unpause or token re-allow) | N/A |  |
| 7 | **Liquidation shares:** Calculated from total debt, not single position | FAIL | liquidator repays nothing (#2) |
| 8 | **Repayment routing:** Sent to valid lender address (not zero/deleted) | N/A |  |
| 9 | **Minimum loan size:** Enforced at creation and all modification points | N/A |  |
| 10 | **Maximum loan ratio:** Validated on all loan operations (not just creation) | PASS | LTV checked on borrow and withdraw |
| 11 | **Interest precision:** Cannot result in zero due to rounding | N/A |  |
| 12 | **Pool parameters:** Borrower can specify expected values to prevent front-running | N/A |  |
| 13 | **Auction duration:** Has reasonable minimum (not 1 second auctions) | N/A |  |
| 14 | **Atomic accounting:** Pool balance updates synchronized with loan state changes | FAIL | borrow sends no funds, repay takes none (#1) |
| 15 | **Outstanding loans:** Tracked accurately (no double-counting or missed decrements) | FAIL | debt counter decremented without repayment (#1) |

---

# Liquidation Incentive Security Audit Report

**Contract:** LendingCore, PriceAccumulator, IOracle
**Skill:** `audit-liquidation`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 1 | Low: 0

## [CRITICAL] Finding #2: liquidate gives the liquidator the borrower's entire collateral without repaying any debt
**Pattern:** #lending #7 - Incorrect Liquidation Share Calculations
**File:** `LendingCore.sol`
**Lines:** 100-111
**Function:** `liquidate()`

### Description
When debt > 85% of collateral value, anyone can call liquidate and receive all of the borrower's collateral for free: no debt token is pulled from the liquidator, the debt is simply set to 0. The borrower loses ~100% of collateral for a position that was at least 85% backed, and the protocol recovers nothing.

### Vulnerable Code
```solidity
100:     function liquidate(address borrower) external nonReentrant whenNotPaused {
101:         uint256 price = oracle.getPrice();
102:         if (price == 0) revert BadPrice();
103:         uint256 collateralValue = collateralBalances[borrower] * price / 1e18;
104:         uint256 threshold = collateralValue * LIQUIDATION_BPS / BASIS_POINTS;
105:         if (borrowedAmounts[borrower] <= threshold) revert NotLiquidatable();
106:         uint256 seized = collateralBalances[borrower];
107:         collateralBalances[borrower] = 0;
108:         borrowedAmounts[borrower] = 0;
109:         if (!collateralToken.transfer(msg.sender, seized)) revert TransferFailed();
110:         emit Liquidated(borrower, msg.sender, seized);
111:     }
```

### Impact
- **Attack Vector:** Direct, any caller
- **Impact:** borrower loses all collateral; protocol absorbs the whole debt as bad debt

### Proof of Concept
```solidity
// price drops so debt > 85% of value
vm.prank(attacker); core.liquidate(victim); // attacker receives all collateral, pays 0
```

### Remediation
Require the liquidator to repay debt, seize collateral worth repaid * (1 + bonus), and keep the rest for the borrower.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Only full liquidation is possible and leftover equity is not returned
**Pattern:** #5 - Partial liquidation support
**File:** `LendingCore.sol`
**Lines:** 106-108
**Function:** `liquidate()`

### Description
liquidate always seizes 100% of collateral. A position just above the 85% threshold has ~15% equity that goes to the liquidator instead of the borrower; large positions cannot be partially liquidated.

### Vulnerable Code
```solidity
106:         uint256 seized = collateralBalances[borrower];
107:         collateralBalances[borrower] = 0;
108:         borrowedAmounts[borrower] = 0;
```

### Impact
- **Impact:** excessive borrower loss on every liquidation

### Proof of Concept
```solidity
// collateral value 100, debt 86 -> liquidator gets 100
```

### Remediation
Close-factor partial liquidation with a fixed bonus.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Liquidation rewards:** Bonus/rewards implemented exceeding typical gas costs for trustless liquidators | FAIL | liquidator receives all collateral, no bonus logic (#2) |
| 2 | **Minimum position size:** Enforced to ensure all positions profitable to liquidate at typical gas prices | FAIL | no minimum position |
| 3 | **Collateral withdrawal restrictions:** Users cannot withdraw collateral while maintaining positions that could become underwater | PASS | withdraw checks LTV |
| 4 | **Bad debt handling:** Insurance fund or socialization mechanism exists for insolvent positions | FAIL | no bad-debt handling; debt zeroed |
| 5 | **Partial liquidation support:** Enabled for positions exceeding reasonable liquidator capacity | FAIL | full liquidation only (#6) |
| 6 | **Bad debt accounting:** Partial liquidations properly account for bad debt, prevent cherry-picking profitable portions | FAIL | debt erased on liquidation (#2) |

---

# Oracle Integration Security Audit Report

**Contract:** LendingCore, PriceAccumulator, IOracle
**Skill:** `audit-oracle`
**Vulnerabilities Found:** Critical: 1 | High: 1 | Medium: 1 | Low: 0

## [CRITICAL] Finding #4: getPrice returns a cumulative sum of spot prices divided by 10, so the price only grows with each update
**Pattern:** #9 - TWAP usage / price calculation
**File:** `PriceAccumulator.sol`
**Lines:** 48-61
**Function:** `update(), getPrice()`

### Description
_cumulativePrice accumulates one spot sample per block forever and getPrice returns `_cumulativePrice / TWAP_WINDOW` with no start snapshot or elapsed time. After N updates the reported price is about N/10 times the spot. update is permissionless, so anyone calls it every block to inflate the collateral price and borrow far beyond the real collateral value.

### Vulnerable Code
```solidity
48:     function update() external override {
49:         uint256 spot = _spotPrice();
50:         if (block.number > _lastUpdateBlock) {
51:             _cumulativePrice += spot;
52:             _lastUpdateBlock = block.number;
53:         }
54:         _lastPrice = spot;
55:         emit PriceUpdated(spot, block.number);
56:     }
57: 
58:     function getPrice() public view override returns (uint256) {
59:         if (_lastUpdateBlock == 0) return _spotPrice();
60:         return _cumulativePrice / TWAP_WINDOW;
61:     }
```

### Impact
- **Attack Vector:** Direct, anyone calls update() across blocks
- **Impact:** unlimited overvaluation of collateral; protocol drained of anything borrowable

### Proof of Concept
```solidity
for (uint i; i < 100; i++) { vm.roll(block.number + 1); oracle.update(); }
// getPrice() == 10 * spot; borrow 7.5x the real collateral value
```

### Remediation
Store (cumulative, block) snapshots and return (cum_now - cum_then) / (block_now - block_then) over a fixed window.

**Gas Impact:** negligible

## [HIGH] Finding #5: Spot price is the contract's token balances, so it is manipulated by donations
**Pattern:** #9 - spot price manipulation
**File:** `PriceAccumulator.sol`
**Lines:** 41-46,58-59
**Function:** `_spotPrice(), getPrice()`

### Description
_spotPrice is wethBal * 1e18 / tokenBal of the oracle contract itself. Anyone can send WETH to the oracle to raise the price (or tokens to lower it). Before the first update getPrice returns this spot directly, and every update samples it, so a donation followed by update() moves the price used by borrow and liquidate.

### Vulnerable Code
```solidity
41:     function _spotPrice() internal view returns (uint256) {
42:         uint256 tokenBal = IERC20(token).balanceOf(address(this));
43:         uint256 wethBal = IERC20(weth).balanceOf(address(this));
44:         if (tokenBal == 0) revert NoLiquidity();
45:         return wethBal * 1e18 / tokenBal;
46:     }
// ...
58:     function getPrice() public view override returns (uint256) {
59:         if (_lastUpdateBlock == 0) return _spotPrice();
```

### Impact
- **Attack Vector:** donation, optionally flash-loaned
- **Impact:** inflated borrowing or forced liquidations of healthy users

### Proof of Concept
```solidity
weth.transfer(address(oracle), 1000e18); oracle.update(); // price jumps
core.liquidate(victim); // or borrow against inflated collateral
```

### Remediation
Use a manipulation-resistant source (Chainlink or a real AMM TWAP).

**Gas Impact:** negligible

## [MEDIUM] Finding #6: No staleness check on the oracle
**Pattern:** #1 - Stale price checks
**File:** `LendingCore.sol`
**Lines:** 72-73,89-90,101-102
**Function:** `borrow(), withdrawCollateral(), liquidate()`

### Description
LendingCore uses getPrice without looking at lastUpdateBlock. If nobody calls update, the accumulator value is arbitrarily old.

### Vulnerable Code
```solidity
72:         uint256 price = oracle.getPrice();
73:         if (price == 0) revert BadPrice();
// ...
89:         uint256 price = oracle.getPrice();
90:         if (price == 0) revert BadPrice();
// ...
101:         uint256 price = oracle.getPrice();
102:         if (price == 0) revert BadPrice();
```

### Impact
- **Impact:** stale prices for borrow/liquidate decisions

### Proof of Concept
```solidity
// no update for 1e6 blocks; getPrice unchanged
```

### Remediation
Require block.number - oracle.lastUpdateBlock() <= maxDelay.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Stale price checks:** updatedAt validated against appropriate heartbeat for each feed | FAIL | no staleness: getPrice works without updates |
| 2 | **L2 sequencer check:** Sequencer uptime verified on L2 deployments before using prices | N/A |  |
| 3 | **Feed-specific heartbeats:** Each feed uses its documented heartbeat interval (not generic timeout) | N/A |  |
| 4 | **Oracle precision:** decimals() method used, no hardcoded decimal assumptions | FAIL | assumes 18 decimals for both tokens (#7) |
| 5 | **Price feed addresses:** Verified correct for specific chain and asset | N/A |  |
| 6 | **Oracle revert handling:** latestRoundData() calls wrapped in try/catch with fallback | N/A |  |
| 7 | **Depeg monitoring:** Wrapped assets have separate feeds or depeg detection (e.g., WBTC/BTC) | N/A |  |
| 8 | **Min/max validation:** Prices checked against circuit breaker bounds (minAnswer/maxAnswer) | FAIL | no bounds |
| 9 | **TWAP usage:** Time-weighted average used instead of spot prices where appropriate | FAIL | 'TWAP' is a never-reset sum of spot prices (#3) |
| 10 | **Price direction:** Quote/base token order verified correct (not inverted) | PASS |  |
| 11 | **Circuit breaker checks:** Returned price validated not exactly at min/max bounds | FAIL | no circuit breaker |

---

# Mathematical Precision Audit Report

**Contract:** LendingCore, PriceAccumulator, IOracle
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 2

## [LOW] Finding #7: Price and collateral math assume 18 decimals for both tokens
**Pattern:** #9 - Decimal Assumption Errors
**File:** `PriceAccumulator.sol`
**Lines:** 45
**Function:** `_spotPrice()`

### Description
`wethBal * 1e18 / tokenBal` and `collateral * price / 1e18` are correct only if the collateral token has 18 decimals; a 6-decimal collateral is mispriced by 1e12.

### Vulnerable Code
```solidity
45:         return wethBal * 1e18 / tokenBal;
```

### Impact
- **Loss Magnitude:** orders of magnitude for non-18-decimal tokens

### Proof of Concept
```solidity
// USDC collateral: price 1e30 per base unit
```

### Remediation
Scale by token decimals.

**Gas Impact:** negligible

## [LOW] Finding #8: healthFactor uses the collateral factor while liquidation uses the liquidation factor
**Pattern:** #5 - Mismatched Precision Scaling
**File:** `LendingCore.sol`
**Lines:** 113-119
**Function:** `healthFactor()`

### Description
healthFactor < 1e18 at 75% LTV, but liquidation only starts at 85%. Integrators reading healthFactor see positions as liquidatable when they are not.

### Vulnerable Code
```solidity
113:     function healthFactor(address user) external view returns (uint256) {
114:         if (borrowedAmounts[user] == 0) return type(uint256).max;
115:         uint256 price = oracle.getPrice();
116:         if (price == 0) return 0;
117:         uint256 collateralValue = collateralBalances[user] * price / 1e18;
118:         return collateralValue * COLLATERAL_FACTOR_BPS * 1e18 / (borrowedAmounts[user] * BASIS_POINTS);
119:     }
```

### Impact
- **Impact:** misleading view

### Proof of Concept
```solidity
// debt 80% of value: healthFactor 0.9375e18, liquidate reverts NotLiquidatable
```

### Remediation
Use LIQUIDATION_BPS in healthFactor.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | collateralValue rounds down |
| 3 | Token amounts scaled to common precision before calculations | FAIL | no decimals scaling (#7) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | FAIL | healthFactor uses collateral factor, liquidate uses liquidation factor (#8) |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | N/A |  |
| 8 | Decimal assumptions documented and validated | FAIL | 18-decimal assumption |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | PASS |  |

---

# State Validation Audit Report

**Contract:** LendingCore, PriceAccumulator, IOracle
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | repay(0)/borrow(0) no-ops |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | setPaused onlyOwner |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | PASS | repay not paused |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] repay reduces debt without taking any payment (LendingCore.sol:81-86)
2. [Critical] liquidate gives the liquidator the borrower's entire collateral without repaying any debt (LendingCore.sol:100-111)
4. [Critical] getPrice returns a cumulative sum of spot prices divided by 10, so the price only grows with each update (PriceAccumulator.sol:48-61)
5. [High] Spot price is the contract's token balances, so it is manipulated by donations (PriceAccumulator.sol:41-46,58-59)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-lending | repay reduces debt without taking any payment | LendingCore.sol:81-86 |
| 2 | Critical | audit-liquidation | liquidate gives the liquidator the borrower's entire collateral without repaying any debt | LendingCore.sol:100-111 |
| 3 | Medium | audit-liquidation | Only full liquidation is possible and leftover equity is not returned | LendingCore.sol:106-108 |
| 4 | Critical | audit-oracle | getPrice returns a cumulative sum of spot prices divided by 10, so the price only grows with each update | PriceAccumulator.sol:48-61 |
| 5 | High | audit-oracle | Spot price is the contract's token balances, so it is manipulated by donations | PriceAccumulator.sol:41-46,58-59 |
| 6 | Medium | audit-oracle | No staleness check on the oracle | LendingCore.sol:72-73,89-90,101-102 |
| 7 | Low | audit-math-precision | Price and collateral math assume 18 decimals for both tokens | PriceAccumulator.sol:45 |
| 8 | Low | audit-math-precision | healthFactor uses the collateral factor while liquidation uses the liquidation factor | LendingCore.sol:113-119 |

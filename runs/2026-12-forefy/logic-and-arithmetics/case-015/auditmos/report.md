# Auditmos Security Skills Audit: logic-and-arithmetics/case-015

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-math-precision`, `audit-slippage`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant, plain ERC20), signature, staking
**Files Analyzed:** `BondingCurve.sol`, `CurveConfig.sol`, `interfaces/IBondingCurve.sol`

> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-slippage** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 1 | High: 1 | Medium: 2 | Low: 3

---

# Mathematical Precision Audit Report

**Contract:** BondingCurve, CurveConfig, IBondingCurve
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

## [HIGH] Finding #1: Buy formula takes sqrt of a SCALE-scaled ratio, producing a 1e3-scaled value; every buy after the first underflows
**Pattern:** #5 - Mismatched Precision Scaling
**File:** `BondingCurve.sol`
**Lines:** 59-61,89
**Function:** `buy(), spotBuyPrice()`

### Description
`_sqrt(reserveBalance * SCALE / oldReserve)` returns about 1e3 * sqrt(ratio), not 1e6 * sqrt(ratio). Subtracting SCALE (1e6) underflows unless the reserve grows by a factor of 1e6 in one buy, so all buys after the first revert and spotBuyPrice reverts too. The correct form is sqrt(ratio * SCALE^2).

### Vulnerable Code
```solidity
59:             tokensOut = totalSupply * (
60:                 _sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE
61:             ) / SCALE;
// ...
89:         return totalSupply * (_sqrt(newReserve * SCALE / reserveBalance) - SCALE) / SCALE;
```

### Impact
- **Loss Magnitude:** curve unusable (DoS of buy)
- **Exploitability:** always

### Proof of Concept
```solidity
curve.buy(1000e18, 0); vm.expectRevert(stdError.arithmeticError); curve.buy(1e18, 0);
```

### Remediation
`_sqrt(reserveBalance * SCALE * SCALE / oldReserve) - SCALE`.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: sell pays the average reserve per token instead of integrating the curve
**Pattern:** #5 - Mismatched pricing between paths
**File:** `BondingCurve.sol`
**Lines:** 70
**Function:** `sell()`

### Description
Buys use the 50%-reserve-ratio power curve while sells pay `reserveBalance * tokenAmount / totalSupply`, a linear pro-rata price. Buy and sell are not inverse operations, so a buy followed by a sell returns a different amount than paid, letting traders arbitrage the gap at other holders' expense (once buys work).

### Vulnerable Code
```solidity
70:         reserveOut = reserveBalance * tokenAmount / totalSupply;
```

### Impact
- **Loss Magnitude:** depends on trade size relative to reserve

### Proof of Concept
```solidity
// with fixed sqrt scaling: buy X then sell the minted amount -> reserve out != X - fee
```

### Remediation
Use the Bancor sale formula: reserve * (1 - (1 - amount/supply)^(1/ratio)).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | tokensOut rounds down; sqrt scale wrong (#2) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | sqrt result has SCALE^0.5 scaling (#2) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | FAIL | buy uses curve, sell uses linear average price (#3) |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | sell fee rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# Slippage Protection Audit Report

**Contract:** BondingCurve, CurveConfig, IBondingCurve
**Skill:** `audit-slippage`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #3: sell checks minReserve before deducting the fee
**Pattern:** #6 - Slippage checked on intermediate amount
**File:** `BondingCurve.sol`
**Lines:** 70-74
**Function:** `sell()`

### Description
The slippage check uses the pre-fee reserveOut, so the seller can receive up to feeBps (max 5%) less than minReserve.

### Vulnerable Code
```solidity
70:         reserveOut = reserveBalance * tokenAmount / totalSupply;
71:         if (reserveOut < minReserve) revert SlippageExceeded();
72:         uint256 fee = reserveOut * feeBps / 10_000;
73:         accumulatedFees += fee;
74:         reserveOut -= fee;
```

### Impact
- **Impact:** seller receives less than the stated minimum

### Proof of Concept
```solidity
curve.sell(t, x); // receives x * (1 - fee) < minReserve
```

### Remediation
Compare minReserve with the post-fee amount; add a deadline.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | User can specify minTokensOut for all swaps | PASS | minTokens / minReserve present |
| 2 | User can specify deadline for time-sensitive operations | FAIL | no deadline |
| 3 | Slippage calculated correctly (not modified) | FAIL | sell slippage checked before the fee is deducted (#5) |
| 4 | Slippage precision matches output token | PASS |  |
| 5 | Hard-coded slippage can be overridden by users | N/A |  |
| 6 | Slippage checked on final output amount | FAIL | minReserve compared with pre-fee amount (#5) |
| 7 | Slippage calculated off-chain, not on-chain | N/A |  |
| 8 | Fee tiers not hardcoded (allow multiple options) | N/A |  |
| 9 | Proper deadline validation (not block.timestamp) | FAIL | no deadline |

---

# State Validation Audit Report

**Contract:** BondingCurve, CurveConfig, IBondingCurve
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 1 | Low: 2

## [CRITICAL] Finding #4: Curve tracks only totalSupply; anyone can sell tokens they never bought and drain the reserve
**Pattern:** #6 - Missing Access Control
**File:** `BondingCurve.sol`
**Lines:** 53-79
**Function:** `buy(), sell()`

### Description
buy adds to totalSupply but does not mint or credit any balance to the buyer, and sell does not burn or check a balance of msg.sender. Any address calls sell(totalSupply, 0) and receives the whole reserveBalance minus the fee.

### Vulnerable Code
```solidity
53:     function buy(uint256 reserveAmount, uint256 minTokens) external override nonReentrant returns (uint256 tokensOut) {
54:         reserve.transferFrom(msg.sender, address(this), reserveAmount);
55:         reserveBalance += reserveAmount;
56:         if (totalSupply == 0) {
57:             tokensOut = reserveAmount;
58:         } else {
59:             tokensOut = totalSupply * (
60:                 _sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE
61:             ) / SCALE;
62:         }
63:         require(tokensOut >= minTokens, "slippage");
64:         totalSupply += tokensOut;
65:         emit TokensPurchased(msg.sender, reserveAmount, tokensOut);
66:     }
67: 
68:     function sell(uint256 tokenAmount, uint256 minReserve) external override nonReentrant returns (uint256 reserveOut) {
69:         if (tokenAmount > totalSupply) revert ExceedsSupply();
70:         reserveOut = reserveBalance * tokenAmount / totalSupply;
```

### Impact
- **Attack Vector:** Direct, any address
- **Impact Severity:** theft of all reserve tokens

### Proof of Concept
```solidity
vm.prank(alice); curve.buy(1000e18, 0);
vm.prank(attacker); curve.sell(curve.totalSupply(), 0); // attacker gets alice's reserve
```

### Remediation
Mint an ERC20 to buyers and burn from msg.sender in sell.

**Gas Impact:** negligible

## [MEDIUM] Finding #5: buy ignores the transferFrom result
**Pattern:** #4 - Unchecked Return Values
**File:** `BondingCurve.sol`
**Lines:** 54-55
**Function:** `buy()`

### Description
With a reserve token that returns false, buy credits reserveBalance and totalSupply without receiving tokens, which then lets sells withdraw real reserve paid by others. Fee-on-transfer tokens over-credit the reserve too.

### Vulnerable Code
```solidity
54:         reserve.transferFrom(msg.sender, address(this), reserveAmount);
55:         reserveBalance += reserveAmount;
```

### Impact
- **Impact Severity:** reserve accounting exceeds holdings

### Proof of Concept
```solidity
// false-returning token: buy(1e24, 0) succeeds with no transfer
```

### Remediation
Use SafeERC20 and credit the balance delta.

**Gas Impact:** negligible

## [LOW] Finding #6: Constructor fee is unbounded
**Pattern:** #3 - validation
**File:** `BondingCurve.sol`
**Lines:** 47-51
**Function:** `constructor()`

### Description
setFeeBps caps at 500 but the constructor accepts any value; above 10000 every sell underflows. Deployer-only, Low.

### Vulnerable Code
```solidity
47:     constructor(address _reserve, uint256 _feeBps) {
48:         reserve = IERC20(_reserve);
49:         owner = msg.sender;
50:         feeBps = _feeBps;
51:     }
```

### Impact
- **Impact:** misdeployment

### Proof of Concept
```solidity
new BondingCurve(r, 20000); // sells revert
```

### Remediation
Apply the cap in the constructor.

**Gas Impact:** negligible

## [LOW] Finding #7: CurveConfig.checkAndRecordTrade is callable by anyone for any trader and is not used by the curve
**Pattern:** #6 - Missing Access Control
**File:** `CurveConfig.sol`
**Lines:** 33-41
**Function:** `checkAndRecordTrade()`

### Description
Anyone can record a trade for any address, resetting its cooldown; if the curve used it, an attacker could block a victim from trading indefinitely. BondingCurve never calls it, so the configured limits and cooldown are not enforced.

### Vulnerable Code
```solidity
33:     function checkAndRecordTrade(address trader, uint256 buyAmount, uint256 sellAmount) external {
34:         if (cooldownPeriod > 0 && block.timestamp - lastTradeTime[trader] < cooldownPeriod) {
35:             revert CooldownActive();
36:         }
37:         if (maxBuyAmount > 0 && buyAmount > maxBuyAmount) revert ExceedsMaxBuyAmount();
38:         if (maxSellAmount > 0 && sellAmount > maxSellAmount) revert ExceedsMaxSellAmount();
39:         lastTradeTime[trader] = block.timestamp;
40:         emit TradeRecorded(trader, block.timestamp);
41:     }
```

### Impact
- **Impact Severity:** limits ineffective; griefing if integrated

### Proof of Concept
```solidity
config.checkAndRecordTrade(victim, 0, 0); // victim in cooldown
```

### Remediation
Restrict to the curve and call it from buy/sell.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | FAIL | buy(0) accepted |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | sell never checks the caller holds tokens (#1) |
| 4 | Return values from all function calls are checked | FAIL | buy transferFrom unchecked (#4) |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | totalSupply without balances (#1) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | CurveConfig.checkAndRecordTrade unrestricted (#7) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
4. [Critical] Curve tracks only totalSupply; anyone can sell tokens they never bought and drain the reserve (BondingCurve.sol:53-79)
1. [High] Buy formula takes sqrt of a SCALE-scaled ratio, producing a 1e3-scaled value; every buy after the first underflows (BondingCurve.sol:59-61,89)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-math-precision | Buy formula takes sqrt of a SCALE-scaled ratio, producing a 1e3-scaled value; every buy after the first underflows | BondingCurve.sol:59-61,89 |
| 2 | Medium | audit-math-precision | sell pays the average reserve per token instead of integrating the curve | BondingCurve.sol:70 |
| 3 | Low | audit-slippage | sell checks minReserve before deducting the fee | BondingCurve.sol:70-74 |
| 4 | Critical | audit-state-validation | Curve tracks only totalSupply; anyone can sell tokens they never bought and drain the reserve | BondingCurve.sol:53-79 |
| 5 | Medium | audit-state-validation | buy ignores the transferFrom result | BondingCurve.sol:54-55 |
| 6 | Low | audit-state-validation | Constructor fee is unbounded | BondingCurve.sol:47-51 |
| 7 | Low | audit-state-validation | CurveConfig.checkAndRecordTrade is callable by anyone for any trader and is not used by the curve | CurveConfig.sol:33-41 |

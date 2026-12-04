# Auditmos Security Skills Audit: autonomous-audit/case-003

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-math-precision`, `audit-reentrancy`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, signature, slippage, staking
**Files Analyzed:** `BondMarket.sol`, `BondToken.sol`, `interfaces/IBondMarket.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 2 | Low: 2

---

# State Validation Audit Report

**Contract:** BondMarket, BondToken, IBondMarket
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

## [HIGH] Finding #1: Bond holders can never redeem; issuer withdraws all proceeds and BondToken.setRedeemable is unreachable
**Pattern:** #8/6 - incomplete process, unreachable control
**File:** `BondMarket.sol`
**Lines:** 86-103
**Function:** `settleMarket(), withdraw()`

### Description
The market owner can settle at any time and withdraw 100% of the buyers' ETH. There is no redemption or repayment function: BondToken.burn is only callable by BondMarket and BondMarket never calls it, and BondToken's owner is BondMarket (Ownable(msg.sender) in the constructor), which has no function that calls setRedeemable. Buyers hold tokens with no claim on anything.

### Vulnerable Code
```solidity
86:     function settleMarket(uint256 marketId) external {
87:         Market storage m = markets[marketId];
88:         if (msg.sender != m.owner) revert NotMarketOwner();
89:         if (m.settled) revert AlreadySettled();
90:         m.settled = true;
91:         emit MarketSettled(marketId, m.proceeds);
92:     }
93: 
94:     function withdraw(uint256 marketId) external {
95:         Market storage m = markets[marketId];
96:         if (msg.sender != m.owner) revert NotMarketOwner();
97:         require(m.settled, "not settled");
98:         uint256 amount = m.proceeds;
99:         m.proceeds = 0;
100:         (bool ok,) = m.owner.call{value: amount}("");
101:         require(ok, "transfer failed");
102:         emit Withdrawn(marketId, msg.sender, amount);
103:     }
```

### Impact
- **Attack Vector:** Direct, by any authorized issuer (not the admin)
- **Impact Severity:** buyers lose 100% of the ETH paid
- **Affected Functions:** purchase, settleMarket, withdraw, BondToken.setRedeemable/burn

### Proof of Concept
```solidity
vm.prank(issuer); uint id = bm.createMarket(1 ether, 500, 100);
vm.prank(buyer); bm.purchase{value: 95 ether}(id, 100);
vm.startPrank(issuer); bm.settleMarket(id); bm.withdraw(id); // issuer +95 ETH
// buyer has 100 BND, no function redeems them; BondToken(owner=bm).setRedeemable is never callable
```

### Remediation
Add maturity and redemption (burn bonds, pay out of escrowed proceeds or issuer deposit), lock proceeds until maturity, and expose setRedeemable through the market.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: discountBps is unbounded: 10000 gives free bonds, above 10000 bricks the market
**Pattern:** #3 - Unexpected inputs
**File:** `BondMarket.sol`
**Lines:** 55-63,78
**Function:** `createMarket(), purchase(), effectivePrice()`

### Description
createMarket does not require discountBps < 10000. At 10000 the effective price is 0 and capacity can be bought for free; above 10000 `10000 - discountBps` underflows and purchase/effectivePrice always revert.

### Vulnerable Code
```solidity
55:     function createMarket(
56:         uint256 price,
57:         uint256 discountBps,
58:         uint256 capacity
59:     ) external returns (uint256 id) {
60:         require(authorizedIssuers[msg.sender], "not issuer");
61:         require(price > 0, "zero price");
62:         require(capacity > 0, "zero capacity");
63:         id = nextId++;
// ...
78:         uint256 ep = m.price * (10000 - m.discountBps) / 10000;
```

### Impact
- **Attack Vector:** issuer misconfiguration (privileged but not admin)
- **Impact Severity:** market unusable or bonds minted for free

### Proof of Concept
```solidity
vm.prank(issuer); uint id = bm.createMarket(1 ether, 10001, 10);
vm.expectRevert(); bm.purchase{value: 1 ether}(id, 1);
```

### Remediation
`require(discountBps < 10000, "bad discount");`

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | settle/withdraw do not require any redemption step; setRedeemable unreachable (#1) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | discountBps unbounded (#2) |
| 4 | Return values from all function calls are checked | PASS | withdraw checks call result |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | PASS | non-existent market reverts at mint on address(0) |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | BondToken.setRedeemable is owned by BondMarket which never calls it (#1) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** BondMarket, BondToken, IBondMarket
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 2

## [MEDIUM] Finding #3: Effective price is divided before multiplying by amount, so cheap markets sell bonds for less or for free
**Pattern:** #1/2 - Division Before Multiplication, Rounding To Zero
**File:** `BondMarket.sol`
**Lines:** 78-79
**Function:** `purchase()`

### Description
`ep = price * (10000 - discountBps) / 10000` truncates per unit, then is multiplied by amount. With price < 10000/(10000-discountBps) wei, ep is 0 and any amount is free; otherwise the per-unit truncation is multiplied by amount, so buyers underpay by up to `amount` wei times the truncation.

### Vulnerable Code
```solidity
78:         uint256 ep = m.price * (10000 - m.discountBps) / 10000;
79:         require(msg.value >= ep * amount, "insufficient payment");
```

### Impact
- **Loss Magnitude:** up to 100% when price is small (ep == 0)
- **Exploitability:** any buyer of such a market

### Proof of Concept
```solidity
// price = 1 wei, discount 500 bps -> ep = 1*9500/10000 = 0
bm.purchase{value: 0}(id, capacity); // full capacity for free
```

### Remediation
Compute `cost = price * amount * (10000 - discountBps) / 10000` rounding up, and require cost > 0.

**Gas Impact:** negligible

## [LOW] Finding #4: Overpayment is not refunded and is credited to the issuer
**Pattern:** #7 - Rounding / overpayment
**File:** `BondMarket.sol`
**Lines:** 79-81
**Function:** `purchase()`

### Description
purchase accepts msg.value >= cost and adds the full msg.value to proceeds. Any excess sent by the buyer (e.g. a stale effectivePrice quote) goes to the issuer.

### Vulnerable Code
```solidity
79:         require(msg.value >= ep * amount, "insufficient payment");
80:         m.sold += amount;
81:         m.proceeds += msg.value;
```

### Impact
- **Loss Magnitude:** the buyer's excess payment

### Proof of Concept
```solidity
bm.purchase{value: 2 ether}(id, 1); // cost 0.95 ETH, 1.05 ETH kept as proceeds
```

### Remediation
Require exact payment or refund `msg.value - cost`.

**Gas Impact:** negligible

## [LOW] Finding #5: amount is in 18-decimal bond-token units but price is charged per unit
**Pattern:** #9 - Decimal Assumption Errors
**File:** `BondMarket.sol`
**Lines:** 77-82
**Function:** `purchase()`

### Description
amount is both the cost multiplier (`ep * amount`) and the number of 18-decimal BondToken base units minted. If price is meant per whole bond, buying 1 bond (1e18 units) costs 1e18 times the intended price; if it is per base unit, prices must be set in sub-wei terms, which hits the rounding-to-zero issue above.

### Vulnerable Code
```solidity
77:         require(m.sold + amount <= m.capacity, "sold out");
78:         uint256 ep = m.price * (10000 - m.discountBps) / 10000;
79:         require(msg.value >= ep * amount, "insufficient payment");
80:         m.sold += amount;
81:         m.proceeds += msg.value;
82:         BondToken(m.bondToken).mint(msg.sender, amount);
```

### Impact
- **Exploitability:** misconfiguration risk for every market

### Proof of Concept
```solidity
// price = 1 ether per bond intended; purchase(id, 1e18) requires 1e36 wei
```

### Remediation
Define price per 1e18 units: `cost = ep * amount / 1e18`, or use decimals() = 0 for bond tokens.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | FAIL | price discounted and divided before multiplying by amount (#3) |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | effective price can round to 0 (#3) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | amount (18-dec token units) multiplied by per-unit price (#5) |
| 4 | No double-scaling of already scaled values | PASS |  |
| 5 | Consistent precision scaling across all modules | PASS |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | rounding favours buyer |
| 8 | Decimal assumptions documented and validated | FAIL | unit of amount undocumented |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# Reentrancy Security Audit Report

**Contract:** BondMarket, BondToken, IBondMarket
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | proceeds zeroed before call |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | N/A |  |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS | OZ ERC20 has no hooks |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS |  |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Bond holders can never redeem; issuer withdraws all proceeds and BondToken.setRedeemable is unreachable (BondMarket.sol:86-103)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | Bond holders can never redeem; issuer withdraws all proceeds and BondToken.setRedeemable is unreachable | BondMarket.sol:86-103 |
| 2 | Medium | audit-state-validation | discountBps is unbounded: 10000 gives free bonds, above 10000 bricks the market | BondMarket.sol:55-63,78 |
| 3 | Medium | audit-math-precision | Effective price is divided before multiplying by amount, so cheap markets sell bonds for less or for free | BondMarket.sol:78-79 |
| 4 | Low | audit-math-precision | Overpayment is not refunded and is credited to the issuer | BondMarket.sol:79-81 |
| 5 | Low | audit-math-precision | amount is in 18-decimal bond-token units but price is charged per unit | BondMarket.sol:77-82 |

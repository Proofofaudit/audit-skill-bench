# Auditmos Security Skills Audit: logic-and-arithmetics/case-016

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant, plain ERC20), signature, slippage, staking
**Files Analyzed:** `SubscriptionManager.sol`, `interfaces/ISubscription.sol`

> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 2 | Low: 2

---

# Mathematical Precision Audit Report

**Contract:** SubscriptionManager, ISubscription
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

## [HIGH] Finding #1: Extending with a different tier re-prices all remaining time; cheap time can be refunded at the premium rate
**Pattern:** #5 - Mismatched accounting
**File:** `SubscriptionManager.sol`
**Lines:** 81-104
**Function:** `_subscribeWithTier(), cancel()`

### Description
An extension keeps the old expiry as the start but overwrites the tier for the whole subscription. cancel refunds `remaining * tierConfigs[sub.tier].weeklyRate / 1 weeks`. A user buys many weeks at the Basic rate, adds one week of Premium, and cancels: every remaining week is refunded at the Premium rate, which drains other subscribers' prepaid funds. The same trick gives months of Premium access for the price of Basic.

### Vulnerable Code
```solidity
81:     function _subscribeWithTier(uint256 numWeeks, Tier tier) internal {
82:         if (numWeeks == 0) revert ZeroWeeks();
83:         TierConfig storage cfg = tierConfigs[tier];
84:         if (!cfg.active) revert TierNotActive();
85:         uint256 cost = cfg.weeklyRate * numWeeks;
86:         if (!paymentToken.transferFrom(msg.sender, address(this), cost)) revert TransferFailed();
87:         uint256 start = subscriptions[msg.sender].expiry > block.timestamp
88:             ? subscriptions[msg.sender].expiry
89:             : block.timestamp;
90:         uint256 newExpiry = start + (1 weeks * numWeeks);
91:         subscriptions[msg.sender] = Subscription(newExpiry, tier);
92:         emit Subscribed(msg.sender, tier, numWeeks, newExpiry);
93:     }
94: 
95:     function cancel() external override nonReentrant {
96:         Subscription storage sub = subscriptions[msg.sender];
97:         if (sub.expiry <= block.timestamp) revert NoActiveSubscription();
98:         uint256 remaining = sub.expiry - block.timestamp;
```

### Impact
- **Loss Magnitude:** (premiumRate - basicRate) per remaining week, unbounded by repetition
- **Exploitability:** any user

### Proof of Concept
```solidity
// basic 1e18/week, premium 10e18/week
sm.subscribe(52); // pays 52e18
sm.subscribeWithTier(1, Tier.Premium); // pays 10e18
sm.cancel(); // refund ~ 53 * 10e18 = 530e18
```

### Remediation
Track the prepaid value (or per-tier time) and refund what was paid; or require cancelling/pro-rating before changing tier.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: Refunds use the current weekly rate, so owner rate changes alter refunds of prepaid time
**Pattern:** #5 - Mismatched accounting
**File:** `SubscriptionManager.sol`
**Lines:** 99-100,124-127
**Function:** `cancel(), setTierConfig()`

### Description
cancel reads the tier rate at cancel time. If the owner raises a rate, existing subscribers can cancel for more than they paid (draining the contract); if it is lowered or set to 0, subscribers lose their refund. Admin action with direct user impact.

### Vulnerable Code
```solidity
99:         uint256 weeklyRate = tierConfigs[sub.tier].weeklyRate;
100:         uint256 refund = (remaining * weeklyRate) / 1 weeks;
// ...
124:     function setTierConfig(Tier tier, uint256 weeklyRate, bool active) external onlyOwner {
125:         tierConfigs[tier] = TierConfig(weeklyRate, active);
126:         emit TierConfigUpdated(tier, weeklyRate, active);
127:     }
```

### Impact
- **Loss Magnitude:** difference between paid and current rate on all remaining time

### Proof of Concept
```solidity
sm.subscribe(10); owner.setTierConfig(Basic, 5e18, true); sm.cancel(); // refund 5x what was paid
```

### Remediation
Store the paid rate in the Subscription.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS | refund multiplies before dividing |
| 2 | Checks for rounding to zero with appropriate reverts | PASS |  |
| 3 | Token amounts scaled to common precision before calculations | N/A |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | FAIL | refund priced at current tier rate, not paid rate (#1, #2) |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | refund rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | PASS | weeks and seconds converted consistently |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** SubscriptionManager, ISubscription
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 2

## [MEDIUM] Finding #3: Owner can withdraw prepaid funds, making cancel refunds fail
**Pattern:** #8 - fund segregation
**File:** `SubscriptionManager.sol`
**Lines:** 129-138
**Function:** `withdraw(), withdrawAll()`

### Description
Prepaid, unearned subscription payments are not segregated, and withdrawAll sends the whole balance to the owner. Subscribers who then cancel get TransferFailed.

### Vulnerable Code
```solidity
129:     function withdraw(uint256 amount) external onlyOwner nonReentrant {
130:         if (!paymentToken.transfer(owner, amount)) revert TransferFailed();
131:         emit Withdrawn(owner, amount);
132:     }
133: 
134:     function withdrawAll() external onlyOwner nonReentrant {
135:         uint256 balance = paymentToken.balanceOf(address(this));
136:         if (!paymentToken.transfer(owner, balance)) revert TransferFailed();
137:         emit Withdrawn(owner, balance);
138:     }
```

### Impact
- **Impact Severity:** refunds DoS after owner withdrawals

### Proof of Concept
```solidity
owner.withdrawAll(); vm.expectRevert(); sm.cancel();
```

### Remediation
Track earned revenue and allow withdrawing only that.

**Gas Impact:** negligible

## [LOW] Finding #4: Single-step ownership transfer accepts address(0)
**Pattern:** #1 - Unchecked Ownership Transfer
**File:** `SubscriptionManager.sol`
**Lines:** 145-148
**Function:** `transferOwnership()`

### Description
A mistaken transfer permanently loses tier configuration, pause and withdrawal control.

### Vulnerable Code
```solidity
145:     function transferOwnership(address newOwner) external onlyOwner {
146:         emit OwnershipTransferred(owner, newOwner);
147:         owner = newOwner;
148:     }
```

### Impact
- **Impact Severity:** admin lock-out

### Proof of Concept
```solidity
sm.transferOwnership(address(0));
```

### Remediation
Two-step transfer with a zero check.

**Gas Impact:** negligible

## [LOW] Finding #5: Tier rates can be zero, giving free subscriptions
**Pattern:** #3 - validation
**File:** `SubscriptionManager.sol`
**Lines:** 65-71,124-127
**Function:** `constructor(), setTierConfig()`

### Description
weeklyRate is not validated; a 0 rate makes subscriptions free and, combined with tier switching, lets users change tier for free. Owner-only, Low.

### Vulnerable Code
```solidity
65:     constructor(address _token, uint256 _basicRate, uint256 _standardRate, uint256 _premiumRate) {
66:         paymentToken = IERC20(_token);
67:         owner = msg.sender;
68:         tierConfigs[Tier.Basic] = TierConfig(_basicRate, true);
69:         tierConfigs[Tier.Standard] = TierConfig(_standardRate, true);
70:         tierConfigs[Tier.Premium] = TierConfig(_premiumRate, true);
71:     }
// ...
124:     function setTierConfig(Tier tier, uint256 weeklyRate, bool active) external onlyOwner {
125:         tierConfigs[tier] = TierConfig(weeklyRate, active);
126:         emit TierConfigUpdated(tier, weeklyRate, active);
127:     }
```

### Impact
- **Impact Severity:** misconfiguration

### Proof of Concept
```solidity
new SubscriptionManager(t, 0, 1e18, 2e18); sm.subscribe(1000); // free
```

### Remediation
Require weeklyRate > 0 for active tiers.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | PASS | zero weeks rejected |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | tier switch on extension re-prices existing time (#1) |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | subscription state does not record amount paid (#1) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | owner functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | FAIL | pause blocks subscribe but owner can withdraw prepaid funds (#3) |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Extending with a different tier re-prices all remaining time; cheap time can be refunded at the premium rate (SubscriptionManager.sol:81-104)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-math-precision | Extending with a different tier re-prices all remaining time; cheap time can be refunded at the premium rate | SubscriptionManager.sol:81-104 |
| 2 | Medium | audit-math-precision | Refunds use the current weekly rate, so owner rate changes alter refunds of prepaid time | SubscriptionManager.sol:99-100,124-127 |
| 3 | Medium | audit-state-validation | Owner can withdraw prepaid funds, making cancel refunds fail | SubscriptionManager.sol:129-138 |
| 4 | Low | audit-state-validation | Single-step ownership transfer accepts address(0) | SubscriptionManager.sol:145-148 |
| 5 | Low | audit-state-validation | Tier rates can be zero, giving free subscriptions | SubscriptionManager.sol:65-71,124-127 |

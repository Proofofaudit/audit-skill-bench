# scv-scan report: logic-and-arithmetics case-016

Scope: `src/SubscriptionManager.sol`, `src/interfaces/ISubscription.sol` (pragma ^0.8.0).

### Tier switch reprices all remaining time: buy Basic, switch to Premium, cancel for a Premium refund

**File:** `SubscriptionManager.sol` L81-L104
**Severity:** Critical

**Description:** `_subscribeWithTier` extends from the existing `expiry` but overwrites `tier` for the whole subscription. `cancel` refunds `remaining * weeklyRate(current tier)`. An attacker buys many weeks at the Basic rate, buys 1 week of Premium (so all remaining time is now counted as Premium), and cancels. The refund is far more than what was paid. Repeating this drains the contract's balance. It also works the other way: users who downgrade lose value, and users get Premium access for Basic prices.

**Code:**
```solidity
uint256 start = subscriptions[msg.sender].expiry > block.timestamp ? subscriptions[msg.sender].expiry : block.timestamp;
subscriptions[msg.sender] = Subscription(newExpiry, tier);
...
uint256 refund = (remaining * weeklyRate) / 1 weeks;
```

**Recommendation:** Track the amount paid (or a credit balance) and refund pro rata from that. Convert the remaining time when the tier changes, or disallow tier changes during an active subscription.

### Refund uses the current owner-set rate, not the rate paid

**File:** `SubscriptionManager.sol` L95-L104, L124-L127
**Severity:** Medium

**Description:** `setTierConfig` changes `weeklyRate` with immediate effect. Refunds of existing subscriptions are computed at the new rate. Raising the rate lets subscribers cancel for more than they paid, and lowering it (or setting it to 0) cuts the refunds users are owed.

**Recommendation:** Store the paid rate in the `Subscription` struct.

### Owner can withdraw funds backing outstanding refunds

**File:** `SubscriptionManager.sol` L129-L138
**Severity:** Low

**Description:** `withdraw`/`withdrawAll` can take the whole balance, including prepaid amounts for unused time. Afterwards `cancel` reverts for lack of funds.

**Recommendation:** Only let the owner withdraw earned (elapsed) revenue.

### Missing zero-address check in transferOwnership

**File:** `SubscriptionManager.sol` L145-L148
**Severity:** Low

**Description:** Ownership can be set to `address(0)` by mistake, which permanently locks configuration and withdrawals.

## Discarded candidates

- Reentrancy: `nonReentrant` is used, and expiry is updated before the transfer.
- Precision in the refund: multiplication happens before division, and the rounding loss is dust.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 0     |
| Medium   | 1     |
| Low      | 2     |
| Info     | 0     |

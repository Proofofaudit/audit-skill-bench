# QuillShield BSA Audit — logic-and-arithmetics case-016

Scope: `SubscriptionManager.sol`, `interfaces/ISubscription.sol`
Layers used: state-invariant (payment conservation), input-arithmetic, semantic-guard, external-call, reentrancy (guarded). Oracle, proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: SubscriptionManager
Type: DeFi-like payments (prepaid subscriptions with refunds) -> ETE Yes, ACTE Yes, SITE Yes
States: per user {none, active(tier), expired}
Key Invariants:
  - refund <= amount paid for the unused time at the rate paid
  - access tier for time T was paid at tier rate for T
  - balance >= Σ outstanding refunds
Privileged Roles: owner (tier rates, withdraw, pause, ownership)
Value Entry/Exit Points: subscribe/subscribeWithTier (in); cancel, withdraw, withdrawAll (out)
```

## Findings

### [F-1] Extending with a different tier re-labels all prepaid time: buy cheap Basic weeks, add 1 Premium week, cancel for a Premium-rate refund
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: SubscriptionManager.sol#L81-L104, _subscribeWithTier(), cancel()
Root Cause: An active subscription is extended from its old expiry, but the whole record is overwritten with the new `tier`. `cancel` refunds `remaining * tierConfigs[currentTier].weeklyRate`, so time bought at the Basic rate is refunded at the Premium rate (and used with Premium access).
Exploit:
1. Rates Basic=1, Premium=10 per week. Attacker `subscribe(52)` (pays 52).
2. `subscribeWithTier(1, Premium)` (pays 10) → 53 weeks labelled Premium.
3. `cancel()` → refund ≈ 53 * 10 = 530. Profit ≈ 468 per cycle, repeat until the contract is empty.
Impact: Drain of all subscription funds.
Fix: store prepaid value (credit) per user and refund from it; or forbid tier change while active / pro-rate the conversion.
PoC:
```solidity
vm.startPrank(att); sm.subscribe(52); sm.subscribeWithTier(1, SubscriptionManager.Tier.Premium); sm.cancel(); vm.stopPrank();
assertGt(token.balanceOf(att), startBal);
```

### [F-2] Refund uses the current tier rate, which the owner can change at any time
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: SubscriptionManager.sol#L99-L100 cancel(); #L124-L127 setTierConfig()
Root Cause: The paid rate is not stored. Raising a rate lets all current subscribers cancel for more than they paid; lowering it (or 0) denies refunds.
Fix: store the paid rate or credit per subscription.

### [F-3] Owner can withdraw funds owed as refunds
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: SubscriptionManager.sol#L129-L138, withdraw(), withdrawAll()
Root Cause: No accounting of unearned (refundable) balance; `withdrawAll` empties the contract and every `cancel` then reverts.
Fix: allow withdrawal only of earned revenue.

### [F-4] Downgrading tier during an active subscription loses value
Severity: Low  |  Confidence: 20%
Location: SubscriptionManager.sol#L87-L91
Root Cause: Inverse of F-1: Premium time re-labelled Basic is refunded at the Basic rate.
Fix: same as F-1.

### [F-5] Refund rounds down; zero-rate tiers allow free subscriptions; `transferOwnership` to zero
Severity: Low  |  Confidence: 10%
Location: SubscriptionManager.sol#L100, #L124, #L145-L148

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Tier relabel refund arbitrage | Critical |
| F-2 | Refund at current mutable rate | Medium |
| F-3 | Owner withdraws refundable funds | Medium |
| F-4 | Downgrade loses value | Low |
| F-5 | Rounding / zero rate / zero owner | Low |

PoC written for Critical finding, not executed (see run.md).

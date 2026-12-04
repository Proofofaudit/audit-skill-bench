# Security Review — SubscriptionManager

**Scope:** 2 files, 1 contract (SubscriptionManager.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 1 Low · 1 Info

Users pay an ERC20 per week for a tiered subscription; `subscribe` extends `expiry` and sets the tier, and `cancel` refunds the unused time pro-rata. The owner configures per-tier weekly rates and withdraws revenue. Tracked state: per-user `expiry`/`tier`, and the pooled `paymentToken` balance that must cover outstanding refunds. The party left short is whoever cancels last if refunds exceed the balance, and the protocol if a user can refund more than they paid.

## Systemic observations

Refunds are computed from the *current* tier rate over *all* remaining time, decoupled from what the user actually paid, and the owner can withdraw the balance that backs refunds.

## H-1. `cancel` refunds at the current tier rate for all remaining time, enabling over-refund

**Description:**

`cancel` computes `refund = (remaining * tierConfigs[sub.tier].weeklyRate) / 1 weeks` (SubscriptionManager.sol:? cancel), using the subscription's current tier rate and its full remaining duration, without recording how much was actually paid for that time. Because `subscribe`/`subscribeWithTier` overwrite `tier` and extend `expiry` from the existing expiry (SubscriptionManager.sol:_subscribeWithTier), a user can accumulate cheap time at a low tier and then buy one week at a high tier, revaluing *all* remaining time at the high rate on cancel. The same over-refund arises if the owner raises a tier's `weeklyRate` after a user subscribes.

Attack path: 1. User subscribes Basic for 10 weeks at rate 1 (pays 10). 2. User subscribes Premium for 1 week at rate 10 (pays 10; expiry now ~11 weeks out, tier Premium). 3. User cancels: `refund = 11 weeks * 10 / 1 week = 110`, versus 20 paid. The 90 surplus is drawn from other subscribers' funds.

Impact: contract drained by over-refund. High. Victim: other subscribers / protocol.

**Recommended Mitigation:**

Track the actual amount paid per remaining period (or refund `min(paid - consumed, computed)`), and never revalue already-paid time at a new rate.

**Fix review:**

## M-1. `withdraw`/`withdrawAll` can strand refunds (no reserve segregation)

**Description:**

`withdrawAll` lets the owner pull the entire `paymentToken` balance (SubscriptionManager.sol:? withdrawAll), including the prepaid amounts that back active subscribers' `cancel` refunds. After a withdrawal, `cancel` reverts on `transfer` for lack of balance, so active subscribers cannot get their refunds. There is no separation between withdrawable revenue and refundable subscription float.

**Recommended Mitigation:**

Track an outstanding-refund liability and only allow the owner to withdraw the balance above it.

**Fix review:**

## L-1. Tier is overwritten for the whole subscription on re-subscribe

**Description:**

`_subscribeWithTier` sets `subscriptions[msg.sender] = Subscription(newExpiry, tier)` (SubscriptionManager.sol:_subscribeWithTier), replacing the tier for all remaining time rather than tracking per-period tiers. This is the mechanism that H-1 exploits and also means a downgrade silently devalues already-paid premium time.

**Recommended Mitigation:**

Model subscription periods per tier, or disallow tier changes while a subscription is active.

**Fix review:**

## I-1. `cancel` refund truncates

**Description:**

`refund = remaining * weeklyRate / 1 weeks` rounds down, so a canceller loses sub-week dust. Minor and in the protocol's favor.

**Recommended Mitigation:**

Acceptable; document the rounding.

**Fix review:**

## Unverified leads

- `subscribe` extends from the existing `expiry`, so stacking many short high-tier subscriptions could be combined with H-1 for larger extraction; exact maximum depends on configured rates.

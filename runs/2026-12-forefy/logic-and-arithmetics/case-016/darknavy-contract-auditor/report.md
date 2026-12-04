# 🔐 contract-auditor — case-016

`SubscriptionManager.sol` · `interfaces/ISubscription.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Tier Switch Then Cancel Refunds More Than Paid |
| 2 | Medium | One Premium Week Upgrades All Remaining Basic Time |
| 3 | Low | Refund Uses Rate At Cancel Time, Not Rate Paid |
| 4 | Low | transferOwnership Accepts Zero Address |
| 5 | Info | withdrawAll Leaves Cancel Refunds Unbacked |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| SubscriptionManager.sol | 8 / 8 | DFS by Agent 1 (subscriptions) |

---

## [Critical] 1. Tier Switch Then Cancel Refunds More Than Paid

> `SubscriptionManager.subscribeWithTier(100, Basic)` → `subscribeWithTier(1, Premium)`
>   → `subscriptions[msg.sender] = Subscription(oldExpiry + 1 week, Premium)`
>     → `cancel()` → `refund = remaining * premiumRate / 1 weeks` → **refund ≫ amount paid**

`SubscriptionManager.cancel` · guard: **nonReentrant**

**Precondition** — Premium rate higher than Basic (normal configuration); contract holds other users' payments

**Impact** — with Basic 1/week and Premium 10/week, paying 110 returns about 1010; repeating drains all subscription revenue

**Description** — extending a subscription keeps the old expiry but overwrites `tier` (L87-91), and `cancel` prices all remaining time at the new tier's rate (L99-100), so cheaply bought weeks are refunded at the premium rate.

**Assumptions** — none.

```diff
+        if (subscriptions[msg.sender].expiry > block.timestamp && subscriptions[msg.sender].tier != tier) revert TierMismatch();
```

---

## [Medium] 2. One Premium Week Upgrades All Remaining Basic Time

> `subscribeWithTier(52, Basic)` → `subscribeWithTier(1, Premium)`
>   → `tier = Premium` for all 53 weeks → **premium access at basic price**

`SubscriptionManager._subscribeWithTier` · guard: **none**

**Precondition** — any subscriber

**Impact** — protocol loses `(premiumRate - basicRate) * remainingWeeks` of revenue per user

**Description** — the tier written at L91 applies to the entire extended period, including time paid at a lower rate.

**Assumptions** — integrators gate features by `tierOf`.

```diff
-        subscriptions[msg.sender] = Subscription(newExpiry, tier);
+        // store per-tier time balances, or charge the rate difference for remaining time on upgrade
```

---

## [Low] 3. Refund Uses Rate At Cancel Time, Not Rate Paid

> `SubscriptionManager.setTierConfig(tier, newRate, active)` → `cancel()`
>   → `refund = remaining * tierConfigs[sub.tier].weeklyRate / 1 weeks` → **refund at new rate**

`SubscriptionManager.cancel` · guard: **onlyOwner (rate change)**

**Precondition** — owner changes a rate while subscriptions are active

**Impact** — rate increases over-refund, rate cuts under-refund existing subscribers

**Description** — the paid rate is not stored in `Subscription` (L25-28); `cancel` reads the live config (L99).

---

## [Low] 4. transferOwnership Accepts Zero Address

> `SubscriptionManager.transferOwnership(address(0))` → **owner functions disabled forever**

`SubscriptionManager.transferOwnership` · guard: **onlyOwner**

**Precondition** — owner error

**Impact** — revenue cannot be withdrawn and tiers cannot be changed

**Description** — no zero-address check at L145-148.

---

## [Informational] 5. withdrawAll Leaves Cancel Refunds Unbacked

> `SubscriptionManager.withdrawAll()` → `cancel()` → **TransferFailed**

`SubscriptionManager.withdrawAll` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — subscribers cannot get refunds after the owner sweeps revenue

**Description** — `withdraw`/`withdrawAll` (L129-138) do not reserve the refundable amount of active subscriptions.

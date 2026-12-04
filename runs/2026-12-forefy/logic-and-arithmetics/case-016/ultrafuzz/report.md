# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Switching tier re-labels all prepaid time, so a Basic subscriber can upgrade for one week and cancel for a Premium-rate refund](#h-01---switching-tier-re-labels-all-prepaid-time-so-a-basic-subscriber-can-upgrade-for-one-week-and-cancel-for-a-premium-rate-refund) |
| M-01 | [[M-01] - Refunds use the current weekly rate, not the rate the subscriber paid](#m-01---refunds-use-the-current-weekly-rate-not-the-rate-the-subscriber-paid) |
| L-01 | [[L-01] - Owner can withdraw prepaid subscription funds, making cancel refunds fail](#l-01---owner-can-withdraw-prepaid-subscription-funds-making-cancel-refunds-fail) |

The report contains 3 issues, with severity distribution 1 high, 1 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-016`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 31s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Switching tier re-labels all prepaid time, so a Basic subscriber can upgrade for one week and cancel for a Premium-rate refund

_subscribeWithTier extends from the current expiry but overwrites `subscriptions[msg.sender].tier` with the new tier for the whole remaining period. cancel refunds `remaining * tierConfigs[sub.tier].weeklyRate / 1 weeks`. A user buys many weeks at the Basic rate, buys one week of Premium (all remaining time is now Premium), and cancels: the refund is computed at the Premium rate on time paid at the Basic rate, extracting other subscribers' payments. The same switch also gives Premium access for time paid at Basic.

### Severity

- **Impact**: High: Contract funds belonging to other subscribers and the owner are stolen through inflated refunds.
- **Likelihood**: High: Any user, three calls.
- **Source nodes**: `dynamic:threat:refund:tier-switch-arbitrage`
- **Location**: `SubscriptionManager.sol` lines 81-104, `_subscribeWithTier, cancel`

### Proof of Concept

1. Rates: Basic 1, Premium 10 tokens per week.
2. Attacker subscribes 52 weeks Basic (pays 52), then subscribeWithTier(1, Premium) (pays 10).
3. Attacker cancels: remaining 53 weeks * 10 = 530 refunded, a profit of 468 taken from the pool.

### Remediation

Store the amount paid (or the remaining prepaid value) per subscription and refund from that, or forbid tier changes while a subscription is active.

## [M-01] - Refunds use the current weekly rate, not the rate the subscriber paid

cancel reads tierConfigs[sub.tier].weeklyRate at cancel time. After the owner changes a rate, cancelling subscribers are refunded at the new rate: a rate increase pays them more than they paid (draining the contract) and a decrease or setting it to 0 refunds less or nothing.

### Severity

- **Impact**: Medium: Subscribers lose prepaid value, or the contract over-refunds.
- **Likelihood**: Medium: Happens whenever rates change while subscriptions are active.
- **Source nodes**: `dynamic:threat:refund:rate-change-after-payment`
- **Location**: `SubscriptionManager.sol` lines 95-104, 124-127, `cancel, setTierConfig`

### Proof of Concept

1. Alice prepays 10 weeks at 5 per week.
2. Owner sets the rate to 0.
3. Alice cancels and is refunded 0.

### Remediation

Record the paid rate or prepaid balance in Subscription and refund from it.

## [L-01] - Owner can withdraw prepaid subscription funds, making cancel refunds fail

withdraw and withdrawAll let the owner take any amount, including the unearned prepaid balance owed back to subscribers on cancel. After withdrawAll, every cancel reverts with TransferFailed or insufficient balance.

### Severity

- **Impact**: Medium: Subscribers cannot get refunds for unused time.
- **Likelihood**: Low: Requires the trusted owner to withdraw unearned funds.
- **Source nodes**: `dynamic:threat:custody:owner-withdraws-prepaid`
- **Location**: `SubscriptionManager.sol` lines 129-138, `withdraw, withdrawAll`

### Proof of Concept

1. Alice prepays 52 weeks.
2. Owner calls withdrawAll.
3. Alice's cancel reverts.

### Remediation

Track earned revenue and allow withdrawals only of earned amounts.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Refund rounds down per second | `defensive-hardening` | Dust loss only; Low at most. |

## Goal search coverage

- `dynamic:threat:refund:tier-switch-arbitrage`: 1 finding (promoted)
- `dynamic:threat:refund:rate-change-after-payment`: 1 finding (promoted)
- `dynamic:threat:custody:owner-withdraws-prepaid`: 1 finding (promoted)
- `dynamic:threat:refund:rounding`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

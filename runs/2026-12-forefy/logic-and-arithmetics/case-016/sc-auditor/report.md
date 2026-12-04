# Security Audit Report: forefy logic-and-arithmetics case-016 (SubscriptionManager)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (SubscriptionManager.sol, interfaces/ISubscription.sol)`.

Summary: 2 proved, 1 confirmed (unproven), 0 detected candidates, 1 design tradeoffs, 1 discarded. Hotspots from HUNT: 5.

## 1. Proved Findings

### [CRITICAL] Extending with another tier re-labels all remaining paid time with the new tier, so a user buys cheap Basic weeks, adds one Premium week and cancels for a Premium-rate refund of the whole period  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/SubscriptionManager.sol` lines 81-104, `_subscribeWithTier, cancel`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

_subscribeWithTier stacks the new weeks onto the existing expiry but overwrites subscriptions[msg.sender].tier with the new tier. cancel refunds remaining * tierConfigs[sub.tier].weeklyRate. Buying N Basic weeks (1 each), then 1 Premium week (10), then cancelling refunds (N+1)*10, paid out of other subscribers' funds. Also gives Premium service for Basic weeks without cancelling.

**Impact:** Theft of contract funds (other users' payments).

**Exploit sketch:**

1. Eve subscribe(50) Basic: pays 50
1. subscribeWithTier(1, Premium): pays 10
1. cancel: refund 51 * 10 = 510

Numeric example: Eve profits 450 (test_exploit_HS001).

**Remediation:** Track paid amount/remaining value separately from tier, or forbid tier change while active (prorate upgrade).

### [MEDIUM] cancel refunds at the current weekly rate instead of the rate the user paid, so rate changes over- or under-refund  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/SubscriptionManager.sol` lines 95-127, `cancel, setTierConfig`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

setTierConfig changes weeklyRate for existing subscribers' refunds. A price cut makes users lose prepaid value on cancel; a price increase lets users refund more than they paid (users can watch for setTierConfig and cancel after).

**Impact:** Refund mismatch; loss to users or the contract.

**Exploit sketch:**

1. Eve pays 10 for 10 weeks
1. owner sets rate 0
1. cancel refunds 0

Numeric example: test_exploit_HS002.

**Remediation:** Store the paid rate (or remaining credit) per subscription.

## 2. Confirmed (Unproven)

### [LOW] transferOwnership lacks zero-address check and two-step acceptance  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/SubscriptionManager.sol` lines 145-148, `transferOwnership`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Mistaken transfer locks revenue and configuration forever.

**Impact:** Loss of admin.

**Remediation:** Zero check, two-step.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### [LOW] Owner can withdraw prepaid funds of active subscriptions, after which cancel refunds revert  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** design_tradeoff | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/SubscriptionManager.sol` lines 129-138, `withdraw, withdrawAll, cancel`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

withdraw/withdrawAll are not limited to earned (elapsed) revenue. After a withdrawal the contract cannot honour cancel refunds.

**Impact:** Refund DoS.

**Exploit sketch:**

1. owner withdrawAll
1. alice cancel reverts

Numeric example: test_exploit_HS003.

**Remediation:** Track earned revenue and only allow withdrawing that.

## 5. Discarded

### [LOW] Deactivated tier keeps active subscribers  (HS-004)

- **Status:** discarded | **Confidence:** Possible | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/SubscriptionManager.sol` lines 124-127, `setTierConfig`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Deactivating a tier does not end subscriptions.

**Dismissal reason:** Expected: deactivation only stops new purchases; paid time remains valid.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Low `missing-zero-check` transferOwnership: low (HS-005). Low `reentrancy-benign`, `timestamp` x4: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `SubscriptionManager` (src/SubscriptionManager.sol): Weekly paid subscriptions in three tiers; extensions stack on the current expiry; cancel refunds remaining time at the tier's weekly rate; owner withdraws revenue.

**Key invariants:**

- INV-001: A refund never exceeds what the user paid for the unused time.
- INV-002: A user's paid time is accounted at the tier and rate they paid.
- INV-003: Contract holds enough to pay refunds of active subscriptions.

**Trust assumptions:**

- owner honest
- subscribers untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | Extension overwrites tier for all stacked time; cancel refunds at new tier rate |
| HS-002 | economic_differential | medium | Refund uses current weeklyRate, not the paid rate |
| HS-003 | callback_liveness | medium | Owner withdrawals not limited to earned revenue; refunds fail |
| HS-004 | semantic_consistency | low | Deactivated tier keeps active subscribers; no ability to downgrade |
| HS-005 | access_control | low | transferOwnership without zero check |

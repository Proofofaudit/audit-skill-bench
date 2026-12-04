# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-016

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | SubscriptionManager.subscribe, subscribeWithTier, cancel |
| Role-restricted | SubscriptionManager.setTierConfig, withdraw, withdrawAll, setPaused, transferOwnership (owner) |
| Restricted (review required) | cancel: refund computed at the current rate of the current tier |
| Contract-only | none |

## Step 1: Slither (8 results, 100 detectors, 3 contracts)

Triage: timestamp comparisons (intended), missing zero-check in transferOwnership (TP, I-02), reentrancy (FP, nonReentrant), solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: one payment ERC20 with checked returns.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: subscriptions[user].tier is overwritten on every subscribe; the price actually paid is not stored.

## Step 4: Security properties

- A refund never exceeds what the user paid for the remaining time: violated (tier overwrite; rate changes).
- Extending a subscription keeps the paid tier for already-paid time: violated (tier overwritten for all remaining time).
- The contract can always pay refunds: violated (owner can withdrawAll).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: users can front-run setTierConfig price increases by cancelling or race decreases. No oracle.

## Dimensional analysis

dimensional-analysis (inline): weeklyRate D?{tok/week}, remaining {s}; refund = remaining * weeklyRate / 1 weeks = {tok} (consistent). The rate used is that of sub.tier at cancel time, not the rate paid for each period.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Upgrading the tier for one week re-prices all remaining time; cancel refunds at the higher rate | src/SubscriptionManager.sol:81-104 (`_subscribeWithTier, cancel`) |
| M-01 | Medium | Refunds use the current tier rate, so owner rate changes alter refunds retroactively | src/SubscriptionManager.sol:95-104, 124-127 (`cancel, setTierConfig`) |
| L-01 | Low | Owner can withdraw funds owed as refunds | src/SubscriptionManager.sol:129-138 (`withdraw, withdrawAll`) |
| I-01 | Informational | Subscribing to a tier with rate 0 or a cancel at a newly inactive tier | src/SubscriptionManager.sol:81-92 (`_subscribeWithTier`) |
| I-02 | Informational | transferOwnership accepts the zero address | src/SubscriptionManager.sol:145-148 (`transferOwnership`) |

### H-01: Upgrading the tier for one week re-prices all remaining time; cancel refunds at the higher rate

Severity: High. Location: src/SubscriptionManager.sol:81-104, `_subscribeWithTier, cancel`.

A new subscription starts at the current expiry and overwrites sub.tier for the whole period. A user buys 52 weeks of Basic, then 1 week of Premium; the tier is now Premium for all 53 weeks. cancel refunds remaining * premiumRate / 1 week, far more than paid, draining other users' funds. Downgrading likewise loses the user money.

Recommendation: Store the amount paid (or per-period rate) and refund pro rata from that; or forbid tier changes while active.

### M-01: Refunds use the current tier rate, so owner rate changes alter refunds retroactively

Severity: Medium. Location: src/SubscriptionManager.sol:95-104, 124-127, `cancel, setTierConfig`.

cancel reads tierConfigs[sub.tier].weeklyRate at cancel time. If the owner raises a rate, existing subscribers can cancel for more than they paid; if it is lowered (or set to 0), subscribers get less or nothing back.

Recommendation: Refund from the amount actually paid.

### L-01: Owner can withdraw funds owed as refunds

Severity: Low. Location: src/SubscriptionManager.sol:129-138, `withdraw, withdrawAll`.

withdrawAll takes the whole balance, including prepaid amounts for unexpired time, so later cancel calls revert.

Recommendation: Only allow withdrawal of earned (elapsed) revenue.

### I-01: Subscribing to a tier with rate 0 or a cancel at a newly inactive tier

Severity: Informational. Location: src/SubscriptionManager.sol:81-92, `_subscribeWithTier`.

A tier configured with weeklyRate 0 gives free subscriptions of any length; cancel does not check that the tier is still active.

Recommendation: Require weeklyRate > 0 when activating a tier.

### I-02: transferOwnership accepts the zero address

Severity: Informational. Location: src/SubscriptionManager.sol:145-148, `transferOwnership`.

Ownership can be lost in one step.

Recommendation: Reject address(0); use two-step ownership.

## fp-check: FALSE POSITIVE

- Refund rounding: truncation favours the contract by under one unit.

## fp-check summary

5 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Store the amount paid (or per-period rate) and refund pro rata from that; or forbid tier changes while active.
2. [Medium] M-01: Refund from the amount actually paid.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

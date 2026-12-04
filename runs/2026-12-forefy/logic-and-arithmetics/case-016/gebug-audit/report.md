# Security audit report: SubscriptionManager (logic-and-arithmetics case-016)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-016)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 158 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 1.
- **Headline exploit attacker P/L**: +19,000 tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/SubscriptionManager.sol | undeployed | 149 | n/a |
| src/interfaces/ISubscription.sol | undeployed | 9 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 1, Medium: 1, Low: 1, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | Extending with a new tier re-labels all remaining time at the new tier; cancel then refunds the whole period at the higher rate | SubscriptionManager.sol | PASSING | 90 |
| 2 | Medium | cancel refunds at the current tier rate, so owner rate changes alter refunds of already-paid time | SubscriptionManager.sol | NOT_BUILT | 70 |
| 3 | Low | withdrawAll lets the owner take prepaid funds, after which cancel refunds revert | SubscriptionManager.sol | NOT_BUILT | 75 |
| 4 | Info | transferOwnership accepts address(0) | SubscriptionManager.sol | NOT_BUILT | 75 |

## Detailed findings

- [HIGH_tier-switch-refund-arbitrage](../finding/HIGH_tier-switch-refund-arbitrage.md): _subscribeWithTier adds the new weeks on top of the existing expiry but overwrites tier. cancel refunds remaining * weeklyRate of the current tier. Buying 1000 weeks of Basic (1/week) then 1 week of Premium (20/week) and cancelling refunds 1001 * 20, paid out of other subscribers' funds. Downgrading has the reverse effect (users lose value).
- [MEDIUM_rate-change-refund-mismatch](../finding/MEDIUM_rate-change-refund-mismatch.md): Refund uses tierConfigs[tier].weeklyRate at cancel time. Raising a rate lets existing subscribers cancel for more than they paid; lowering it (or setting 0) refunds them less or nothing.
- [LOW_owner-withdraws-prepaid-refunds](../finding/LOW_owner-withdraws-prepaid-refunds.md): No reserve is kept for refundable unused time.
- [INFO_ownership-zero](../finding/INFO_ownership-zero.md): Admin functions lost on mistake.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (refund <= paid) breaks on tier upgrade.

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [HIGH] Extending with a new tier re-labels all remaining time at the new tier; cancel then refunds the whole period at the higher rate

## Bounty Platform Submission Info

- **Target:** src/SubscriptionManager.sol
- **Target Description:** logic-and-arithmetics/case-016 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 90 |
| `single_strongest_reject` | bounded by contract balance (other users' payments) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/tier-switch-refund-arbitrage/Exploit.t.sol |
| `measured_attacker_pl_usd` | +19,000 tokens on 1,020 paid |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

_subscribeWithTier adds the new weeks on top of the existing expiry but overwrites tier. cancel refunds remaining * weeklyRate of the current tier. Buying 1000 weeks of Basic (1/week) then 1 week of Premium (20/week) and cancelling refunds 1001 * 20, paid out of other subscribers' funds. Downgrading has the reverse effect (users lose value).

## Detail

- **Contract:** SubscriptionManager.sol
- **Function:** _subscribeWithTier, cancel
- **Line:** 81-104
- **Category:** generic: accounting / pricing logic
- **Citations:** src/SubscriptionManager.sol:L87-91, src/SubscriptionManager.sol:L98-100

## Impact



## Step-by-Step Exploitation

1. subscribe(1000) at Basic
2. subscribeWithTier(1, Premium)
3. cancel()

## Proof of Concept

PoC path: `report/POC/tier-switch-refund-arbitrage/Exploit.t.sol`
Reproduce: `report/POC/tier-switch-refund-arbitrage/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/tier-switch-refund-arbitrage/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 248970)
Logs:
  Net attacker P/L (tokens): 19000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.12ms (180.15µs CPU time)
Ran 1 test suite in 4.17ms (1.12ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Store paid value per subscription (or prorate the old tier into the new one) and refund from paid value.

## Triager rejection reasons (anticipated)

- bounded by contract balance (other users' payments)

## References

- Slither: none


---

# [MEDIUM] cancel refunds at the current tier rate, so owner rate changes alter refunds of already-paid time

## Bounty Platform Submission Info

- **Target:** src/SubscriptionManager.sol
- **Target Description:** logic-and-arithmetics/case-016 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 70 |
| `single_strongest_reject` | owner-triggered |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | no PoC (code-walk observation) |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | no |
| `triager_reject_probability` | 20% |

## Summary

Refund uses tierConfigs[tier].weeklyRate at cancel time. Raising a rate lets existing subscribers cancel for more than they paid; lowering it (or setting 0) refunds them less or nothing.

## Detail

- **Contract:** SubscriptionManager.sol
- **Function:** cancel, setTierConfig
- **Line:** 95-127
- **Category:** generic: accounting
- **Citations:** src/SubscriptionManager.sol:L99-100, src/SubscriptionManager.sol:L124-126

## Impact



## Step-by-Step Exploitation

1. owner changes weeklyRate
2. subscriber cancels

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Record the rate (or amount paid) in the Subscription struct.

## Triager rejection reasons (anticipated)

- owner-triggered

## References

- Slither: none


---

# [LOW] withdrawAll lets the owner take prepaid funds, after which cancel refunds revert

## Bounty Platform Submission Info

- **Target:** src/SubscriptionManager.sol
- **Target Description:** logic-and-arithmetics/case-016 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | trusted owner |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

No reserve is kept for refundable unused time.

## Detail

- **Contract:** SubscriptionManager.sol
- **Function:** withdraw, withdrawAll
- **Line:** 129-138
- **Category:** generic
- **Citations:** src/SubscriptionManager.sol:L134-137, src/SubscriptionManager.sol:L102

## Impact



## Step-by-Step Exploitation

1. owner withdraws

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Track refundable liabilities and keep them in the contract.

## Triager rejection reasons (anticipated)

- trusted owner

## References

- Slither: none


---

# [INFO] transferOwnership accepts address(0)

## Bounty Platform Submission Info

- **Target:** src/SubscriptionManager.sol
- **Target Description:** logic-and-arithmetics/case-016 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | trusted owner |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Admin functions lost on mistake.

## Detail

- **Contract:** SubscriptionManager.sol
- **Function:** transferOwnership
- **Line:** 145-148
- **Category:** generic
- **Citations:** src/SubscriptionManager.sol:L145-148

## Impact



## Step-by-Step Exploitation

1. owner error

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix



## Triager rejection reasons (anticipated)

- trusted owner

## References

- Slither: none

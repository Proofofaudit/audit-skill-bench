# Security audit report: GovernorWithSnapshot (logic-and-arithmetics case-019)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-019)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 147 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/GovernorWithSnapshot.sol | undeployed | 137 | n/a |
| src/interfaces/IGovernor.sol | undeployed | 10 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 2, Low: 1, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | queue can be called again by anyone after a proposal is queued, resetting queuedAt and delaying execution forever | GovernorWithSnapshot.sol | PASSING | 85 |
| 2 | Medium | execute ignores the canceled flag, so a proposal canceled after queueing still executes | GovernorWithSnapshot.sol | PASSING | 80 |
| 3 | Low | snapshotBlock is the proposal block itself: voting power can be acquired in the same block before propose, and votes in that block revert | GovernorWithSnapshot.sol | NOT_BUILT | 75 |
| 4 | Info | Quorum compares votesFor only; against votes do not count toward participation | GovernorWithSnapshot.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_requeue-resets-timelock](../finding/MEDIUM_requeue-resets-timelock.md): queue only checks voting ended, not executed/canceled, quorum and majority; it never checks queuedAt == 0. Any address calls queue just before the timelock expires, resetting queuedAt to now, so execute always reverts TimelockPending. A griefer blocks every passed proposal at gas cost.
- [MEDIUM_canceled-proposal-executes](../finding/MEDIUM_canceled-proposal-executes.md): cancel sets p.canceled but execute only checks executed, quorum, majority and timelock. Canceling after queue has no effect; state() still reports Canceled.
- [LOW_snapshot-at-proposal-block](../finding/LOW_snapshot-at-proposal-block.md): There is no voting delay; with ERC20Votes getPastVotes(current block) reverts, so castVote in the proposal block fails, and a proposer can buy/delegate tokens earlier in the same block for the snapshot.
- [INFO_quorum-counts-for-only](../finding/INFO_quorum-counts-for-only.md): Design choice; noted for clarity.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Single-queue timing holds; re-queue and cancel paths are broken by PoCs.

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

# [MEDIUM] queue can be called again by anyone after a proposal is queued, resetting queuedAt and delaying execution forever

## Bounty Platform Submission Info

- **Target:** src/GovernorWithSnapshot.sol
- **Target Description:** logic-and-arithmetics/case-019 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | griefing only; no theft |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/requeue-resets-timelock/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

queue only checks voting ended, not executed/canceled, quorum and majority; it never checks queuedAt == 0. Any address calls queue just before the timelock expires, resetting queuedAt to now, so execute always reverts TimelockPending. A griefer blocks every passed proposal at gas cost.

## Detail

- **Contract:** GovernorWithSnapshot.sol
- **Function:** queue, execute
- **Line:** 97-118
- **Category:** governance.md: timelock manipulation
- **Citations:** src/GovernorWithSnapshot.sol:L100-103, src/GovernorWithSnapshot.sol:L115

## Impact



## Step-by-Step Exploitation

1. proposal passes and is queued
2. attacker re-calls queue every timelockDelay - 1
3. execute reverts TimelockPending

## Proof of Concept

PoC path: `report/POC/requeue-resets-timelock/Exploit.t.sol`
Reproduce: `report/POC/requeue-resets-timelock/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/requeue-resets-timelock/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLossWithGriefMotive() (gas: 738744)
Logs:
  Days of delay forced by attacker: 20
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.51ms (405.63µs CPU time)
Ran 1 test suite in 6.73ms (1.51ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

if (queuedAt[proposalId] != 0) revert AlreadyQueued();

## Triager rejection reasons (anticipated)

- griefing only; no theft

## References

- Slither: none


---

# [MEDIUM] execute ignores the canceled flag, so a proposal canceled after queueing still executes

## Bounty Platform Submission Info

- **Target:** src/GovernorWithSnapshot.sol
- **Target Description:** logic-and-arithmetics/case-019 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | execute has no on-chain action today |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/canceled-proposal-executes/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

cancel sets p.canceled but execute only checks executed, quorum, majority and timelock. Canceling after queue has no effect; state() still reports Canceled.

## Detail

- **Contract:** GovernorWithSnapshot.sol
- **Function:** execute, cancel
- **Line:** 107-126
- **Category:** governance.md: proposal state machine
- **Citations:** src/GovernorWithSnapshot.sol:L110, src/GovernorWithSnapshot.sol:L120-125

## Impact



## Step-by-Step Exploitation

1. proposal queued
2. proposer cancels
3. anyone executes after the delay

## Proof of Concept

PoC path: `report/POC/canceled-proposal-executes/Exploit.t.sol`
Reproduce: `report/POC/canceled-proposal-executes/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/canceled-proposal-executes/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 409369)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.62ms (263.58µs CPU time)
Ran 1 test suite in 5.21ms (1.62ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

if (p.canceled) revert in execute.

## Triager rejection reasons (anticipated)

- execute has no on-chain action today

## References

- Slither: none


---

# [LOW] snapshotBlock is the proposal block itself: voting power can be acquired in the same block before propose, and votes in that block revert

## Bounty Platform Submission Info

- **Target:** src/GovernorWithSnapshot.sol
- **Target Description:** logic-and-arithmetics/case-019 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | requires buying real tokens (not flash loans) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

There is no voting delay; with ERC20Votes getPastVotes(current block) reverts, so castVote in the proposal block fails, and a proposer can buy/delegate tokens earlier in the same block for the snapshot.

## Detail

- **Contract:** GovernorWithSnapshot.sol
- **Function:** propose, castVote
- **Line:** 66-95
- **Category:** generic
- **Citations:** src/GovernorWithSnapshot.sol:L72, src/GovernorWithSnapshot.sol:L87

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

snapshotBlock = block.number - 1 or add a voting delay.

## Triager rejection reasons (anticipated)

- requires buying real tokens (not flash loans)

## References

- Slither: none


---

# [INFO] Quorum compares votesFor only; against votes do not count toward participation

## Bounty Platform Submission Info

- **Target:** src/GovernorWithSnapshot.sol
- **Target Description:** logic-and-arithmetics/case-019 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | design |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Design choice; noted for clarity.

## Detail

- **Contract:** GovernorWithSnapshot.sol
- **Function:** queue, execute
- **Line:** 101, 111
- **Category:** generic
- **Citations:** src/GovernorWithSnapshot.sol:L101, src/GovernorWithSnapshot.sol:L111

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix



## Triager rejection reasons (anticipated)

- design

## References

- Slither: none

# Security audit report: Governance (logic-and-arithmetics case-014)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-014)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 150 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: governance takeover with 1/6 of the voting tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/Governance.sol | undeployed | 141 | n/a |
| src/interfaces/IGovernance.sol | undeployed | 9 | n/a |

## Findings summary

Findings: 4 (Critical: 1, High: 1, Medium: 0, Low: 1, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | castVote weighs votes by current balance instead of the snapshot, so the same tokens vote many times | Governance.sol | PASSING | 95 |
| 2 | High | execute bypasses the timelock when queue was never called and executes canceled proposals | Governance.sol | PASSING | 85 |
| 3 | Low | castVote has no votingStart check and accepts votes on proposals that do not exist | Governance.sol | NOT_BUILT | 75 |
| 4 | Info | Proposer can cancel after the vote passed, and owner can cancel any proposal | Governance.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_vote-weight-current-balance-double-vote](../finding/CRITICAL_vote-weight-current-balance-double-vote.md): snapshotBlock is stored but never used; weight = token.balanceOf(msg.sender) at vote time and hasVoted is per address. Voting, moving the tokens to a fresh address and voting again multiplies voting power; flash-borrowed tokens also vote. A 1,000-token holder outvoted a 5,000-token holder in the PoC.
- [HIGH_execute-skips-timelock-and-cancel](../finding/HIGH_execute-skips-timelock-and-cancel.md): execute does not require the proposal to be queued: the timelock check runs only if executionTime > 0, so skipping queue skips the 2-day delay. execute also ignores p.canceled, so a proposal canceled by the proposer or owner still executes.
- [LOW_vote-on-pending-and-nonexistent](../finding/LOW_vote-on-pending-and-nonexistent.md): VOTING_DELAY is not enforced; votes can be cast in the proposal block. For unknown ids votingEnd is 0, so votes revert only after block 0; state is meaningless.
- [INFO_cancel-after-queue](../finding/INFO_cancel-after-queue.md): Centralized veto by owner.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (votes <= supply) breaks by moving tokens between voters.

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

# [CRITICAL] castVote weighs votes by current balance instead of the snapshot, so the same tokens vote many times

## Bounty Platform Submission Info

- **Target:** src/Governance.sol
- **Target Description:** logic-and-arithmetics/case-014 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/vote-weight-current-balance-double-vote/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

snapshotBlock is stored but never used; weight = token.balanceOf(msg.sender) at vote time and hasVoted is per address. Voting, moving the tokens to a fresh address and voting again multiplies voting power; flash-borrowed tokens also vote. A 1,000-token holder outvoted a 5,000-token holder in the PoC.

## Detail

- **Contract:** Governance.sol
- **Function:** castVote
- **Line:** 79-91
- **Category:** governance.md: flash-loan votes / snapshot
- **Citations:** src/Governance.sol:L73, src/Governance.sol:L82-84

## Impact



## Step-by-Step Exploitation

1. attacker votes with 1,000 tokens
2. transfers them to a new address and votes again, 6 times
3. proposal passes against a 5,000-token majority

## Proof of Concept

PoC path: `report/POC/vote-weight-current-balance-double-vote/Exploit.t.sol`
Reproduce: `report/POC/vote-weight-current-balance-double-vote/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/vote-weight-current-balance-double-vote/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 1043023)
Logs:
  for votes from 1000 tokens: 6000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.98ms (849.12µs CPU time)
Ran 1 test suite in 4.33ms (1.98ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use getPastVotes(voter, snapshotBlock) from an ERC20Votes token.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] execute bypasses the timelock when queue was never called and executes canceled proposals

## Bounty Platform Submission Info

- **Target:** src/Governance.sol
- **Target Description:** logic-and-arithmetics/case-014 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | execute has no on-chain action today |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/execute-skips-timelock-and-cancel/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

execute does not require the proposal to be queued: the timelock check runs only if executionTime > 0, so skipping queue skips the 2-day delay. execute also ignores p.canceled, so a proposal canceled by the proposer or owner still executes.

## Detail

- **Contract:** Governance.sol
- **Function:** execute, cancel
- **Line:** 103-122
- **Category:** governance.md: timelock bypass
- **Citations:** src/Governance.sol:L109-111, src/Governance.sol:L116-121

## Impact



## Step-by-Step Exploitation

1. proposal succeeds
2. call execute directly without queue
3. or: owner cancels, anyone still executes

## Proof of Concept

PoC path: `report/POC/execute-skips-timelock-and-cancel/Exploit.t.sol`
Reproduce: `report/POC/execute-skips-timelock-and-cancel/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/execute-skips-timelock-and-cancel/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 655685)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.15ms (341.13µs CPU time)
Ran 1 test suite in 5.27ms (1.15ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(executionTime > 0 && block.timestamp >= executionTime && !p.canceled).

## Triager rejection reasons (anticipated)

- execute has no on-chain action today

## References

- Slither: none


---

# [LOW] castVote has no votingStart check and accepts votes on proposals that do not exist

## Bounty Platform Submission Info

- **Target:** src/Governance.sol
- **Target Description:** logic-and-arithmetics/case-014 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | low impact |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

VOTING_DELAY is not enforced; votes can be cast in the proposal block. For unknown ids votingEnd is 0, so votes revert only after block 0; state is meaningless.

## Detail

- **Contract:** Governance.sol
- **Function:** castVote
- **Line:** 79-82
- **Category:** generic
- **Citations:** src/Governance.sol:L74, src/Governance.sol:L81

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

require(block.number >= p.votingStart && p.proposer != address(0)).

## Triager rejection reasons (anticipated)

- low impact

## References

- Slither: none


---

# [INFO] Proposer can cancel after the vote passed, and owner can cancel any proposal

## Bounty Platform Submission Info

- **Target:** src/Governance.sol
- **Target Description:** logic-and-arithmetics/case-014 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | design choice |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Centralized veto by owner.

## Detail

- **Contract:** Governance.sol
- **Function:** cancel
- **Line:** 116-122
- **Category:** generic
- **Citations:** src/Governance.sol:L118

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

- design choice

## References

- Slither: none

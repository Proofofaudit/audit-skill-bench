# QuillShield BSA Audit — logic-and-arithmetics case-014

Scope: `Governance.sol`, `interfaces/IGovernance.sol`
Layers used: oracle-flashloan (governance flash-loan vector), semantic-guard (state checks across lifecycle functions), state-invariant, input-arithmetic. Proxy, signature, reentrancy, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: Governance
Type: Governance/DAO -> ETE Lite, ACTE Yes, SITE Yes
States: Pending -> Active -> Succeeded/Defeated -> Queued -> Executed; Canceled
Key Invariants:
  - vote weight = balance at snapshotBlock; each token votes once per proposal
  - votes only during [votingStart, votingEnd]
  - execution only after queue + TIMELOCK_DELAY; never after cancel
Privileged Roles: owner (threshold, cancel any)
Value Entry/Exit Points: none (execution is a flag)
```

## Guard matrix (lifecycle)

| Function | votingStart | votingEnd | canceled | queued/timelock | id exists |
|---|---|---|---|---|---|
| castVote | **no** | yes | **no** | - | **no** |
| queue | - | yes | yes | sets | no |
| execute | - | yes | **no** | **optional** | no |
| cancel | - | - | - | - | no |

## Findings

### [F-1] Vote weight uses the current balance, not the snapshot: tokens can be moved and re-voted, and flash-loaned
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: Governance.sol#L79-L91, castVote()
Root Cause: `weight = token.balanceOf(msg.sender)` at vote time; `snapshotBlock` is stored but never used. `hasVoted` is per address, not per token.
Exploit: 1. Attacker votes with 1000 tokens from A. 2. Transfers them to B, votes again, then C... 3. Or flash-borrows a large balance, votes, repays in the same tx. Quorum (1000e18) and majority are reached by a single holder.
Impact: Any proposal can be passed or defeated by one actor; governance capture.
Fix: use checkpointed `getPastVotes(voter, p.snapshotBlock)` (ERC20Votes).
PoC:
```solidity
vm.prank(a); gov.castVote(id, true); vm.prank(a); token.transfer(b, 1000e18);
vm.prank(b); gov.castVote(id, true);
assertEq(gov.proposals(id).forVotes, 2000e18);
```

### [F-2] `execute` skips the timelock when a proposal was never queued
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: Governance.sol#L103-L114, execute()
Root Cause: `if (executionTime[id] > 0)` makes the delay optional; `execute` repeats queue's checks so a passing proposal executes immediately after `votingEnd`.
Exploit: right after voting ends, call `execute(id)` without `queue`; users have no 2-day exit window.
Fix: `require(executionTime[id] != 0 && block.timestamp >= executionTime[id])`.

### [F-3] Canceled proposals can still be executed (and voted on)
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: Governance.sol#L103-L122, execute(), cancel(), castVote()
Root Cause: `cancel` sets `canceled`, which only `queue` and `state` read; `execute` and `castVote` ignore it.
Exploit: owner/proposer cancels a malicious proposal; anyone calls `execute` (unqueued path, F-2) and it executes.
Fix: check `!p.canceled` in `execute` and `castVote`.

### [F-4] Voting is open before `votingStart` and on non-existent proposals
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: Governance.sol#L79-L82
Root Cause: No `block.number >= p.votingStart` check (votes in the proposal block); for unknown ids `votingEnd == 0` so votes revert, but `queue` on id >= proposalCount... `execute` on an unknown id fails quorum. Same-block voting combined with F-1 enables atomic propose+vote.
Fix: require `votingStart <= block.number <= votingEnd` and `proposalId < proposalCount`.

### [F-5] `queue` can be called repeatedly, pushing back the timelock; cancel allowed after queue window by proposer
Severity: Low  |  Confidence: 15%
Location: Governance.sol#L93-L101
Root Cause: No "already queued" check; anyone can re-queue to reset `executionTime` (griefing delay of execution).
Fix: require `executionTime[id] == 0`.

### [F-6] Proposal threshold checked on current balance only; owner can set it to 0
Severity: Low  |  Confidence: 10%
Location: Governance.sol#L67-L68, #L137-L140
Root Cause: Flash-loaned balance passes the threshold; no bounds.
Fix: use past votes; bound threshold.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Current-balance voting, double voting / flash loans | Critical |
| F-2 | Timelock optional in execute | High |
| F-3 | Canceled proposals executable | High |
| F-4 | Voting before start | Medium |
| F-5 | Re-queue resets timelock | Low |
| F-6 | Threshold on current balance | Low |

PoC written for Critical finding, not executed (see run.md).

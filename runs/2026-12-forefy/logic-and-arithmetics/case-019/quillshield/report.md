# QuillShield BSA Audit — logic-and-arithmetics case-019

Scope: `GovernorWithSnapshot.sol`, `interfaces/IGovernor.sol`
Layers used: semantic-guard (lifecycle guards), oracle-flashloan (governance flash-loan vector), state-invariant, input-arithmetic. Proxy, signature, reentrancy, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: GovernorWithSnapshot
Type: Governance/DAO -> ETE Lite, ACTE Yes, SITE Yes
States: Active -> Succeeded/Defeated -> Queued -> Executed; Canceled
Key Invariants:
  - weight = past votes at a snapshot strictly before voting opens
  - canceled proposals never execute
  - execution only after queue + timelockDelay, ETA fixed once queued
Privileged Roles: proposer (cancel)
Value Entry/Exit Points: none
```

## Guard matrix (canceled flag)

| Function | checks canceled |
|---|---|
| queue | yes |
| **execute** | **no** |
| **castVote** | **no** |

## Findings

### [F-1] Canceled proposals can still be executed once queued
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: GovernorWithSnapshot.sol#L107-L126, execute(), cancel()
Root Cause: `cancel` sets `canceled` but `execute` checks only `executed`, quorum, majority and timelock. Cancel after `queue` has no effect.
Exploit: 1. Proposal passes and is queued. 2. Proposer cancels (e.g. a discovered malicious payload). 3. After the timelock anyone calls `execute`; it succeeds.
Impact: Cancellation, the only emergency brake, does not work.
Fix: `if (p.canceled) revert ...;` in `execute` (and `castVote`).
PoC:
```solidity
gov.queue(id); vm.prank(proposer); gov.cancel(id);
vm.warp(block.timestamp + delay); gov.execute(id);   // succeeds
```

### [F-2] `queue` can be called again at any time, resetting the timelock (execution DoS)
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: GovernorWithSnapshot.sol#L97-L105, queue()
Root Cause: No "already queued" check; `queuedAt = block.timestamp` is overwritten.
Exploit: a griefer calls `queue(id)` just before each ETA; the proposal never becomes executable.
Fix: `require(queuedAt[id] == 0)`.

### [F-3] Snapshot is the proposal block with no voting delay: proposer-side vote acquisition in the same block
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.5)
Location: GovernorWithSnapshot.sol#L66-L80 propose(); #L87 castVote()
Root Cause: `snapshotBlock = block.number` and voting opens immediately. Voters cannot react before the snapshot; anyone who accumulated/delegated votes earlier in the same block (bundled) has them counted, and `getPastVotes(account, block.number)` reverts in standard ERC20Votes during the proposal block (votes in that block fail).
Fix: `snapshotBlock = block.number - 1` or add a voting delay; start voting after the snapshot.

### [F-4] Proposal threshold uses current votes (`getVotes`), flash-loanable
Severity: Low  |  Confidence: 20%
Location: GovernorWithSnapshot.sol#L67
Root Cause: Borrow and delegate in one tx to pass the threshold, then return.
Fix: use `getPastVotes(msg.sender, block.number - 1)`.

### [F-5] Quorum counts only `votesFor`; `state()` does not distinguish queued/executable
Severity: Low  |  Confidence: 15%
Location: GovernorWithSnapshot.sol#L101, #L111, #L128-L136
Root Cause: Against votes do not help reach quorum (design choice, undocumented); `state` returns 2 in both queued and unqueued cases and ignores canceled-after-queue execution.
Fix: document or align with OZ Governor counting.

### [F-6] Proposer can cancel a passed proposal at any time; no guardian; votes accepted on canceled proposals
Severity: Info  |  Confidence: 10%
Location: GovernorWithSnapshot.sol#L82-L95, #L120-L126

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Canceled proposals executable | High |
| F-2 | Re-queue resets timelock | Medium |
| F-3 | Same-block snapshot / no voting delay | Medium |
| F-4 | Threshold on current votes | Low |
| F-5 | Quorum / state semantics | Low |
| F-6 | Cancel powers / votes on canceled | Info |

PoC written for High finding, not executed (see run.md).

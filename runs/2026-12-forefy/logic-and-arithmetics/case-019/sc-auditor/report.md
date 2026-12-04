# Security Audit Report: forefy logic-and-arithmetics case-019 (GovernorWithSnapshot)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (GovernorWithSnapshot.sol, interfaces/IGovernor.sol)`.

Summary: 3 proved, 1 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 5.

## 1. Proved Findings

### [HIGH] execute does not check the canceled flag, so a queued proposal can still be executed after the proposer cancels it  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/GovernorWithSnapshot.sol` lines 107-126, `execute, cancel`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

queue rejects canceled proposals, but execute only checks voteEnd, executed, quorum, majority and the timelock. A proposal canceled after being queued (e.g. because a vulnerability in its payload was found) remains executable by anyone once the timelock elapses.

**Impact:** Cancellation cannot stop a queued proposal.

**Exploit sketch:**

1. propose, vote, queue
1. proposer cancel
1. after timelock anyone execute

Numeric example: executed && canceled both true (test_exploit_HS001).

**Remediation:** if (p.canceled) revert in execute.

### [MEDIUM] queue can be called again by anyone and resets queuedAt, so execution can be delayed indefinitely  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/GovernorWithSnapshot.sol` lines 97-105, `queue`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

queue has no 'already queued' check and overwrites queuedAt[proposalId] = block.timestamp. An opponent re-queues just before the eta each time, so the proposal never passes the timelock check.

**Impact:** Griefing DoS of every passed proposal.

**Exploit sketch:**

1. queue at t
1. eve queue at t+2d-1
1. execute at t+2d reverts TimelockPending

Numeric example: test_exploit_HS002.

**Remediation:** Revert if queuedAt[id] != 0.

### [MEDIUM] Snapshot is the proposal block with no voting delay, so voting power bought or borrowed in the proposal block counts  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/GovernorWithSnapshot.sol` lines 66-95, `propose, castVote`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; proof passed

snapshotBlock = block.number and voting starts immediately. A proposer (or allies) can acquire and delegate tokens in the same block right before proposing (only selling in a later block), and other holders cannot react before the snapshot is fixed. Standard governors snapshot after a voting delay.

**Impact:** Vote-power manipulation around proposal creation.

**Exploit sketch:**

1. Eve acquires 1000 votes in block N
1. Eve proposes in block N
1. Eve votes with 1000 at snapshot N

Numeric example: test_exploit_HS003.

**Remediation:** snapshotBlock = block.number + votingDelay (>= 1) and start voting after it.

## 2. Confirmed (Unproven)

### [LOW] state() never distinguishes Queued/executable and reports Canceled for executed proposals  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/GovernorWithSnapshot.sol` lines 128-136, `state`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

Both branches after the defeat check return 2 (queuedAt is checked but ignored), and canceled is checked before executed, so a canceled-then-executed proposal (HS-001) reports 5.

**Impact:** Off-chain tooling misreads proposal status.

**Remediation:** Return distinct Queued state; check executed first.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Quorum counts only for-votes  (HS-005)

- **Status:** discarded | **Confidence:** Possible | **Category:** economic_differential | **Proof:** none
- **Location:** `src/GovernorWithSnapshot.sol` lines 101-111, `queue, execute`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Quorum checked against votesFor only.

**Dismissal reason:** For-votes quorum is a common, stricter design (OZ GovernorCountingSimple counts for+abstain); no exploit.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `incorrect-equality` x2 (queued == 0): benign. Low `timestamp` x2: timelock comparisons, benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `GovernorWithSnapshot` (src/GovernorWithSnapshot.sol): Governor using getPastVotes at the proposal block, quorum on for-votes, queue + timelock, proposer cancel.

**Key invariants:**

- INV-001: Canceled proposals can never execute.
- INV-002: Once queued, the eta is fixed; execution possible after timelock.
- INV-003: Voting power is fixed before the proposal is known (snapshot strictly before proposal / voting delay).
- INV-004: state() reflects the real lifecycle.

**Trust assumptions:**

- token holders/proposers untrusted
- tokens tradeable/borrowable

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | state_machine | high | execute does not check canceled |
| HS-002 | callback_liveness | medium | queue re-callable by anyone resets timelock |
| HS-003 | token_oracle_statefulness | medium | Snapshot at proposal block, no voting delay |
| HS-004 | semantic_consistency | low | state() never returns queued/executable; canceled shown even after execution |
| HS-005 | economic_differential | low | Quorum counts only for-votes |

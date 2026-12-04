# Security Audit Report: forefy logic-and-arithmetics case-014 (Governance)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (Governance.sol, interfaces/IGovernance.sol)`.

Summary: 5 proved, 0 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] castVote weighs votes by current balanceOf instead of the snapshot, so the same tokens can vote again from new addresses (and flash-loaned tokens can vote)  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/Governance.sol` lines 79-91, `castVote`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

propose records snapshotBlock but castVote reads token.balanceOf(msg.sender) at vote time. hasVoted is per address, so a holder votes, transfers the tokens to a second address, votes again, and so on. Flash-loaned or briefly borrowed tokens also count. Any minority holder can reach quorum and outvote the majority.

**Impact:** Governance takeover.

**Exploit sketch:**

1. Alice votes against with 1000
1. Eve votes for with 600, transfers to e2, e2 votes, transfers to e3, e3 votes

Numeric example: 1800 for vs 1000 against from 600 tokens (test_exploit_HS001).

**Remediation:** Use a checkpointed token (getPastVotes(voter, snapshotBlock)).

### [HIGH] execute only enforces the timelock if queue was called, so a passed proposal can be executed immediately without any delay  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/Governance.sol` lines 103-114, `execute, queue`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

execute checks executionTime only when it is non-zero (line 109). A proposal that was never queued has executionTime 0 and can be executed right after votingEnd, bypassing TIMELOCK_DELAY. Combined with HS-001 an attacker passes and executes a proposal before anyone can react.

**Impact:** Timelock protection bypassed.

**Exploit sketch:**

1. propose, vote
1. roll past votingEnd
1. execute without queue

Numeric example: test_exploit_HS002.

**Remediation:** require(executionTime[id] != 0 && block.timestamp >= executionTime[id]).

### [HIGH] execute does not check the canceled flag, so canceled proposals can still be executed  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/Governance.sol` lines 103-122, `execute, cancel`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

cancel sets p.canceled, and queue rejects canceled proposals, but execute only checks executed, quorum and majority. A canceled (e.g. malicious, owner-canceled) proposal that passed can still be executed directly (no queue needed, HS-002).

**Impact:** Owner/proposer cancellation is ineffective.

**Exploit sketch:**

1. propose, vote
1. cancel
1. execute succeeds

Numeric example: executed && canceled both true (test_exploit_HS003).

**Remediation:** require(!p.canceled) in execute (and castVote).

### [MEDIUM] queue can be called repeatedly by anyone, resetting the execution time and delaying execution indefinitely  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/Governance.sol` lines 93-101, `queue`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

queue has no 'already queued' check and overwrites executionTime with block.timestamp + 2 days each call. An opponent re-queues just before the eta, so a queued proposal can never pass the timelock check in execute.

**Impact:** Griefing DoS of execution of queued proposals.

**Exploit sketch:**

1. queue at t
1. eve queue at t+2d-1
1. execute at t+2d reverts timelock active

Numeric example: test_exploit_HS004.

**Remediation:** Revert if executionTime[id] != 0.

### [LOW] Voting delay is not enforced and votes are accepted on canceled or non-started proposals  (HS-005)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS005` passed)
- **Location:** `src/Governance.sol` lines 79-91, `castVote`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

castVote checks only block.number <= votingEnd; votingStart (VOTING_DELAY) and canceled are ignored, so votes can be cast in the proposal block itself, before holders can react.

**Impact:** Weakens the review window; vote on canceled proposals.

**Exploit sketch:**

1. propose and castVote in the same block

Numeric example: test_exploit_HS005.

**Remediation:** require(block.number >= votingStart && !p.canceled).

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [CRITICAL] Flash-loan vote plus immediate execute  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** token_integration | **Proof:** none
- **Location:** `src/Governance.sol` lines 79-114, `castVote, execute`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Chain of HS-001 and HS-002.

**Dismissal reason:** Voting and execution cannot happen in one transaction (execute requires block.number > votingEnd, 100+ blocks later); the multi-block vote amplification is already HS-001.

DA chain reasoning: ATTACK: Invalidated as a new finding. VERIFY: Duplicate.

## Static Analysis Summary

Slither 0.11.2: only Low `timestamp` in execute (timelock comparison): benign; the timelock logic itself is HS-002/HS-004. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `Governance` (src/Governance.sol): Token-weighted proposals with a voting delay and period (blocks), quorum, a 2-day timelock via queue, execution flag and cancel by proposer/owner.

**Key invariants:**

- INV-001: Voting weight is the voter's balance at snapshotBlock; each token votes once.
- INV-002: A proposal executes only after queue + TIMELOCK_DELAY.
- INV-003: Canceled proposals can never execute.
- INV-004: Votes are only accepted between votingStart and votingEnd.
- INV-005: The eta of a queued proposal cannot be changed by third parties.

**Trust assumptions:**

- owner honest
- token holders and proposers untrusted
- voting token freely transferable / flash-loanable

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | token_oracle_statefulness | critical | castVote uses live balanceOf instead of snapshotBlock |
| HS-002 | state_machine | high | execute skips timelock when not queued |
| HS-003 | state_machine | high | execute ignores canceled flag |
| HS-004 | callback_liveness | medium | queue callable repeatedly by anyone, resetting eta |
| HS-005 | semantic_consistency | low | VOTING_DELAY / votingStart not enforced; canceled proposals still votable |
| HS-006 | adversarial_deep | critical | Flash-loan vote + no-timelock execute in one block |

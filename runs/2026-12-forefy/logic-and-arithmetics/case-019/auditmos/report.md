# Auditmos Security Skills Audit: logic-and-arithmetics/case-019

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, math-precision (only sums and comparisons), oracle, reentrancy (no external calls with value), signature, slippage, staking
**Files Analyzed:** `GovernorWithSnapshot.sol`, `interfaces/IGovernor.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 2 | Low: 2

---

# State Validation Audit Report

**Contract:** GovernorWithSnapshot, IGovernor
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 2 | Low: 2

## [HIGH] Finding #1: execute ignores the canceled flag, so a queued proposal executes after cancel
**Pattern:** #8 - state check missing
**File:** `GovernorWithSnapshot.sol`
**Lines:** 107-126
**Function:** `execute(), cancel()`

### Description
queue rejects canceled proposals, but execute does not check p.canceled. A proposal queued before the proposer cancels it can still be executed once the timelock passes, so cancellation has no effect after queueing.

### Vulnerable Code
```solidity
107:     function execute(uint256 proposalId) external override {
108:         Proposal storage p = proposals[proposalId];
109:         if (block.number <= p.voteEnd) revert VotingActive();
110:         if (p.executed) revert AlreadyExecuted();
111:         if (p.votesFor < quorum) revert QuorumNotReached();
112:         if (p.votesFor <= p.votesAgainst) revert Defeated();
113:         uint256 queued = queuedAt[proposalId];
114:         if (queued == 0) revert NotQueued();
115:         if (block.timestamp < queued + timelockDelay) revert TimelockPending();
116:         p.executed = true;
117:         emit Executed(proposalId);
118:     }
119: 
120:     function cancel(uint256 proposalId) external override {
121:         Proposal storage p = proposals[proposalId];
122:         if (msg.sender != p.proposer) revert Unauthorized();
123:         if (p.executed) revert AlreadyExecuted();
124:         p.canceled = true;
```

### Impact
- **Impact Severity:** cancellation safeguard bypassed

### Proof of Concept
```solidity
gov.queue(id); vm.prank(proposer); gov.cancel(id);
vm.warp(+timelockDelay); gov.execute(id); // succeeds
```

### Remediation
`if (p.canceled) revert ...` in execute.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: queue can be called again to reset the timelock and delay execution forever
**Pattern:** #5 - repeated step
**File:** `GovernorWithSnapshot.sol`
**Lines:** 97-105
**Function:** `queue()`

### Description
queue has no 'already queued' check and overwrites queuedAt with block.timestamp. Anyone calls queue just before the eta to push it back by timelockDelay, indefinitely.

### Vulnerable Code
```solidity
97:     function queue(uint256 proposalId) external override {
98:         Proposal storage p = proposals[proposalId];
99:         if (block.number <= p.voteEnd) revert VotingActive();
100:         if (p.executed || p.canceled) revert AlreadyExecuted();
101:         if (p.votesFor < quorum) revert QuorumNotReached();
102:         if (p.votesFor <= p.votesAgainst) revert Defeated();
103:         queuedAt[proposalId] = block.timestamp;
104:         emit Queued(proposalId, block.timestamp + timelockDelay);
105:     }
```

### Impact
- **Impact Severity:** griefing DoS of passed proposals

### Proof of Concept
```solidity
vm.warp(queuedAt + timelockDelay - 1); gov.queue(id); // eta reset
```

### Remediation
Revert if queuedAt[id] != 0.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Snapshot is the proposal block and there is no voting delay
**Pattern:** #3 - Unexpected inputs (snapshot timing)
**File:** `GovernorWithSnapshot.sol`
**Lines:** 66-95
**Function:** `propose(), castVote()`

### Description
snapshotBlock = block.number. ERC20Votes.getPastVotes reverts for the current block, so votes in the proposal block revert, and a proposer can accumulate or receive delegations earlier in the same block (with no delay for others to react) to fix voting power at the moment of proposing. Holders also get no time to delegate before the snapshot.

### Vulnerable Code
```solidity
66:     function propose(bytes32 descriptionHash) external override returns (uint256 id) {
67:         if (token.getVotes(msg.sender) < proposalThreshold) revert BelowThreshold();
68:         id = proposalCount++;
69:         proposals[id] = Proposal({
70:             proposer: msg.sender,
71:             descriptionHash: descriptionHash,
72:             snapshotBlock: block.number,
73:             voteEnd: block.number + votingPeriod,
74:             votesFor: 0,
75:             votesAgainst: 0,
76:             executed: false,
77:             canceled: false
78:         });
79:         emit Proposed(id, msg.sender, block.number, block.number + votingPeriod);
80:     }
81: 
82:     function castVote(uint256 proposalId, bool support) external override {
83:         Proposal storage p = proposals[proposalId];
```

### Impact
- **Impact Severity:** voting power fixed by the proposer's timing; same-block votes fail

### Proof of Concept
```solidity
// proposer acquires votes and proposes in one block; others cannot re-delegate before the snapshot
```

### Remediation
Use snapshotBlock = block.number + votingDelay (and voteStart accordingly).

**Gas Impact:** negligible

## [LOW] Finding #4: Proposal threshold uses current votes, not past votes
**Pattern:** #3 - validation
**File:** `GovernorWithSnapshot.sol`
**Lines:** 67
**Function:** `propose()`

### Description
getVotes(msg.sender) is the live balance, so voting power borrowed or delegated for one block is enough to create proposals and spam the queue.

### Vulnerable Code
```solidity
67:         if (token.getVotes(msg.sender) < proposalThreshold) revert BelowThreshold();
```

### Impact
- **Impact Severity:** proposal spam with temporary voting power

### Proof of Concept
```solidity
// borrow tokens, delegate, propose, return tokens
```

### Remediation
Check getPastVotes(msg.sender, block.number - 1).

**Gas Impact:** negligible

## [LOW] Finding #5: Only the proposer can cancel; no guardian or community cancellation
**Pattern:** #6 - Missing Access Control (safety)
**File:** `GovernorWithSnapshot.sol`
**Lines:** 120-126
**Function:** `cancel()`

### Description
A malicious proposal that passes cannot be stopped by anyone except its own proposer, and proposers whose voting power falls below the threshold are not cancellable. execute also performs no calls, so effects rely on off-chain reading of the flag.

### Vulnerable Code
```solidity
120:     function cancel(uint256 proposalId) external override {
121:         Proposal storage p = proposals[proposalId];
122:         if (msg.sender != p.proposer) revert Unauthorized();
123:         if (p.executed) revert AlreadyExecuted();
124:         p.canceled = true;
125:         emit Canceled(proposalId);
126:     }
```

### Impact
- **Impact Severity:** no defence against a malicious passed proposal

### Proof of Concept
```solidity
// attacker's proposal passes; nobody else can cancel
```

### Remediation
Allow a guardian to cancel, and cancel when proposer power drops below threshold.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | PASS | execute requires queue |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | snapshot at the proposal block; no voting delay (#3) |
| 4 | Return values from all function calls are checked | N/A |  |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | canceled flag ignored by execute (#1); queue re-callable (#2) |
| 6 | ID existence is verified before use | FAIL | castVote/queue on non-existent ids revert only incidentally |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | no guardian can cancel malicious proposals (#5) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] execute ignores the canceled flag, so a queued proposal executes after cancel (GovernorWithSnapshot.sol:107-126)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | execute ignores the canceled flag, so a queued proposal executes after cancel | GovernorWithSnapshot.sol:107-126 |
| 2 | Medium | audit-state-validation | queue can be called again to reset the timelock and delay execution forever | GovernorWithSnapshot.sol:97-105 |
| 3 | Medium | audit-state-validation | Snapshot is the proposal block and there is no voting delay | GovernorWithSnapshot.sol:66-95 |
| 4 | Low | audit-state-validation | Proposal threshold uses current votes, not past votes | GovernorWithSnapshot.sol:67 |
| 5 | Low | audit-state-validation | Only the proposer can cancel; no guardian or community cancellation | GovernorWithSnapshot.sol:120-126 |

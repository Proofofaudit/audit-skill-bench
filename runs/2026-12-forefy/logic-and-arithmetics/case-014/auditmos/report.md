# Auditmos Security Skills Audit: logic-and-arithmetics/case-014

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-signature`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, math-precision (only sums and comparisons), oracle, reentrancy (no external calls with value), slippage, staking
**Files Analyzed:** `Governance.sol`, `interfaces/IGovernance.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-signature** skill to analyze this contract...

**Overall:** Critical: 1 | High: 2 | Medium: 1 | Low: 2

---

# State Validation Audit Report

**Contract:** Governance, IGovernance
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 2 | Medium: 1 | Low: 2

## [HIGH] Finding #1: execute skips the timelock when the proposal was never queued
**Pattern:** #1 - Unchecked multi-step process
**File:** `Governance.sol`
**Lines:** 103-114
**Function:** `execute()`

### Description
The timelock is enforced only `if (executionTime[id] > 0)`. Calling execute directly after voting ends, without queue, bypasses the 2-day delay entirely.

### Vulnerable Code
```solidity
103:     function execute(uint256 proposalId) external override {
104:         Proposal storage p = proposals[proposalId];
105:         require(block.number > p.votingEnd, "not ended");
106:         require(!p.executed, "already executed");
107:         require(p.forVotes + p.againstVotes >= QUORUM, "quorum not met");
108:         require(p.forVotes > p.againstVotes, "defeated");
109:         if (executionTime[proposalId] > 0) {
110:             require(block.timestamp >= executionTime[proposalId], "timelock active");
111:         }
112:         p.executed = true;
113:         emit ProposalExecuted(proposalId);
114:     }
```

### Impact
- **Impact Severity:** users get no exit window before execution

### Proof of Concept
```solidity
vm.roll(p.votingEnd + 1); gov.execute(id); // executionTime == 0, no delay
```

### Remediation
Require executionTime[id] != 0 && block.timestamp >= executionTime[id].

**Gas Impact:** negligible

## [HIGH] Finding #2: Canceled proposals can still be executed
**Pattern:** #8 - state check missing
**File:** `Governance.sol`
**Lines:** 103-122
**Function:** `execute(), cancel()`

### Description
cancel sets p.canceled, but execute never checks it. The owner's or proposer's cancellation of a malicious proposal has no effect.

### Vulnerable Code
```solidity
103:     function execute(uint256 proposalId) external override {
104:         Proposal storage p = proposals[proposalId];
105:         require(block.number > p.votingEnd, "not ended");
106:         require(!p.executed, "already executed");
107:         require(p.forVotes + p.againstVotes >= QUORUM, "quorum not met");
108:         require(p.forVotes > p.againstVotes, "defeated");
109:         if (executionTime[proposalId] > 0) {
110:             require(block.timestamp >= executionTime[proposalId], "timelock active");
111:         }
112:         p.executed = true;
113:         emit ProposalExecuted(proposalId);
114:     }
115: 
116:     function cancel(uint256 proposalId) external override {
117:         Proposal storage p = proposals[proposalId];
118:         if (msg.sender != p.proposer && msg.sender != owner) revert Unauthorized();
119:         if (p.executed) revert AlreadyExecuted();
120:         p.canceled = true;
```

### Impact
- **Impact Severity:** cancellation safeguard ineffective

### Proof of Concept
```solidity
gov.cancel(id); vm.roll(end + 1); gov.execute(id); // succeeds
```

### Remediation
`require(!p.canceled)` in execute.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: queue can be called repeatedly, letting anyone push the execution time back forever
**Pattern:** #5 - state re-entry / repeated step
**File:** `Governance.sol`
**Lines:** 93-101
**Function:** `queue()`

### Description
queue has no 'already queued' check and overwrites executionTime with now + 2 days. Anyone can call it just before the eta to postpone execution indefinitely (if execution goes through the timelock).

### Vulnerable Code
```solidity
93:     function queue(uint256 proposalId) external {
94:         Proposal storage p = proposals[proposalId];
95:         if (block.number <= p.votingEnd) revert VotingNotEnded();
96:         if (p.executed || p.canceled) revert AlreadyExecuted();
97:         if (p.forVotes + p.againstVotes < QUORUM) revert QuorumNotMet();
98:         if (p.forVotes <= p.againstVotes) revert ProposalDefeated();
99:         executionTime[proposalId] = block.timestamp + TIMELOCK_DELAY;
100:         emit ProposalQueued(proposalId, executionTime[proposalId]);
101:     }
```

### Impact
- **Impact Severity:** griefing DoS of queued proposals

### Proof of Concept
```solidity
vm.warp(eta - 1); gov.queue(id); // eta moves 2 days later
```

### Remediation
Revert if executionTime[id] != 0.

**Gas Impact:** negligible

## [LOW] Finding #4: Votes are accepted before votingStart and on non-existent proposals
**Pattern:** #3 - validation
**File:** `Governance.sol`
**Lines:** 79-82
**Function:** `castVote()`

### Description
castVote checks only block.number <= votingEnd, so VOTING_DELAY is not enforced and votes can be cast in the proposal block. For ids >= proposalCount votingEnd is 0, so the call reverts only by accident of block numbers.

### Vulnerable Code
```solidity
79:     function castVote(uint256 proposalId, bool support) external override {
80:         Proposal storage p = proposals[proposalId];
81:         require(block.number <= p.votingEnd, "voting ended");
82:         require(!p.hasVoted[msg.sender], "already voted");
```

### Impact
- **Impact Severity:** voting delay ineffective

### Proof of Concept
```solidity
uint id = gov.propose("x"); gov.castVote(id, true); // same block, before votingStart
```

### Remediation
Require votingStart <= block.number <= votingEnd and id < proposalCount.

**Gas Impact:** negligible

## [LOW] Finding #5: execute performs no action
**Pattern:** #6 - no effect
**File:** `Governance.sol`
**Lines:** 103-114
**Function:** `execute()`

### Description
Proposals have only a description; execute just sets a flag. Any on-chain effect relies on off-chain trust in the flag.

### Vulnerable Code
```solidity
103:     function execute(uint256 proposalId) external override {
104:         Proposal storage p = proposals[proposalId];
105:         require(block.number > p.votingEnd, "not ended");
106:         require(!p.executed, "already executed");
107:         require(p.forVotes + p.againstVotes >= QUORUM, "quorum not met");
108:         require(p.forVotes > p.againstVotes, "defeated");
109:         if (executionTime[proposalId] > 0) {
110:             require(block.timestamp >= executionTime[proposalId], "timelock active");
111:         }
112:         p.executed = true;
113:         emit ProposalExecuted(proposalId);
114:     }
```

### Impact
- **Impact Severity:** design limitation

### Proof of Concept
```solidity
// no targets/calldata in Proposal
```

### Remediation
Store targets, values and calldata and execute them.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | execute does not require queue; timelock skipped (#2) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | votes accepted before votingStart (#5) |
| 4 | Return values from all function calls are checked | N/A |  |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | canceled flag ignored by execute (#3); queue re-callable (#4) |
| 6 | ID existence is verified before use | FAIL | castVote/queue accept non-existent ids |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | setProposalThreshold onlyOwner |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Signature Security Audit Report

**Contract:** Governance, IGovernance
**Skill:** `audit-signature`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 0

## [CRITICAL] Finding #6: Vote weight is the current token balance, so the same tokens vote many times
**Pattern:** #1 - replay of voting power (no snapshot)
**File:** `Governance.sol`
**Lines:** 79-91
**Function:** `castVote()`

### Description
snapshotBlock is stored but castVote uses token.balanceOf(msg.sender) at vote time. hasVoted is per address, so a holder votes, transfers the tokens to a second address, votes again, and repeats. Flash-borrowed tokens can also vote. Any minority holder can reach quorum and pass any proposal.

### Vulnerable Code
```solidity
79:     function castVote(uint256 proposalId, bool support) external override {
80:         Proposal storage p = proposals[proposalId];
81:         require(block.number <= p.votingEnd, "voting ended");
82:         require(!p.hasVoted[msg.sender], "already voted");
83:         p.hasVoted[msg.sender] = true;
84:         uint256 weight = token.balanceOf(msg.sender);
85:         if (support) {
86:             p.forVotes += weight;
87:         } else {
88:             p.againstVotes += weight;
89:         }
90:         emit VoteCast(proposalId, msg.sender, support, weight);
91:     }
```

### Impact
- **Attack Vector:** Direct, any token holder
- **Impact Severity:** governance takeover

### Proof of Concept
```solidity
gov.castVote(id, true); token.transfer(alt1, bal);
vm.prank(alt1); gov.castVote(id, true); // weight counted twice; repeat until forVotes >= QUORUM
```

### Remediation
Use ERC20Votes getPastVotes(voter, snapshotBlock).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All signatures include and verify nonces | FAIL | vote weight not snapshotted, same tokens vote repeatedly (#1) |
| 2 | Nonces properly incremented after signature consumption | N/A |  |
| 3 | chain_id is included in EIP-712 domain separator | N/A |  |
| 4 | All relevant parameters are included in signed messages | FAIL | snapshotBlock recorded but unused |
| 5 | Signatures have expiration timestamps (deadline) | N/A |  |
| 6 | Deadline validation implemented (block.timestamp <= deadline) | N/A |  |
| 7 | ecrecover() return values are checked for address(0) | N/A |  |
| 8 | Using OpenZeppelin's ECDSA library to prevent malleability | N/A |  |
| 9 | Signature verification happens before state changes (CEI pattern) | N/A |  |
| 10 | No signature reuse possible after revocation/state change | FAIL | vote reuse via token transfer (#1) |

---

## Summary

### Critical Issues Requiring Immediate Attention
6. [Critical] Vote weight is the current token balance, so the same tokens vote many times (Governance.sol:79-91)
1. [High] execute skips the timelock when the proposal was never queued (Governance.sol:103-114)
2. [High] Canceled proposals can still be executed (Governance.sol:103-122)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | execute skips the timelock when the proposal was never queued | Governance.sol:103-114 |
| 2 | High | audit-state-validation | Canceled proposals can still be executed | Governance.sol:103-122 |
| 3 | Medium | audit-state-validation | queue can be called repeatedly, letting anyone push the execution time back forever | Governance.sol:93-101 |
| 4 | Low | audit-state-validation | Votes are accepted before votingStart and on non-existent proposals | Governance.sol:79-82 |
| 5 | Low | audit-state-validation | execute performs no action | Governance.sol:103-114 |
| 6 | Critical | audit-signature | Vote weight is the current token balance, so the same tokens vote many times | Governance.sol:79-91 |

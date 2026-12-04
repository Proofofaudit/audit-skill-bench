# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Votes are weighted by current balance instead of the snapshot, so the same tokens can vote many times](#h-01---votes-are-weighted-by-current-balance-instead-of-the-snapshot-so-the-same-tokens-can-vote-many-times) |
| M-01 | [[M-01] - execute skips the timelock when a proposal was never queued](#m-01---execute-skips-the-timelock-when-a-proposal-was-never-queued) |
| M-02 | [[M-02] - Canceled proposals can still be executed](#m-02---canceled-proposals-can-still-be-executed) |
| M-03 | [[M-03] - queue can be called repeatedly by anyone, resetting the timelock and delaying execution indefinitely](#m-03---queue-can-be-called-repeatedly-by-anyone-resetting-the-timelock-and-delaying-execution-indefinitely) |
| L-01 | [[L-01] - castVote does not check votingStart, so votes are accepted in the proposal block and for canceled proposals](#l-01---castvote-does-not-check-votingstart-so-votes-are-accepted-in-the-proposal-block-and-for-canceled-proposals) |

The report contains 5 issues, with severity distribution 1 high, 3 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-014`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 46s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Votes are weighted by current balance instead of the snapshot, so the same tokens can vote many times

propose records snapshotBlock, but castVote uses `token.balanceOf(msg.sender)` at vote time. hasVoted is per address, so a holder can vote, transfer the tokens to a second address, vote again, and repeat, multiplying its voting power. Flash-loaned or briefly borrowed tokens also count in full.

### Severity

- **Impact**: High: Any proposal outcome and the quorum can be forced, so governance is captured.
- **Likelihood**: High: Requires only token transfers between attacker addresses.
- **Source nodes**: `dynamic:threat:voting:balance-not-snapshot`
- **Location**: `Governance.sol` lines 79-91, `castVote`

### Proof of Concept

1. Attacker holds 200e18 tokens (quorum 1000e18).
2. Attacker votes for from A, transfers to B, votes, and repeats over 5 addresses.
3. forVotes = 1000e18; quorum is met and the proposal passes.

### Remediation

Use a checkpointed token (ERC20Votes) and `getPastVotes(voter, p.snapshotBlock)`.

## [M-01] - execute skips the timelock when a proposal was never queued

execute only enforces the timelock `if (executionTime[proposalId] > 0)`. A succeeded proposal that is never queued has executionTime 0 and can be executed right after voting ends, bypassing the 2-day TIMELOCK_DELAY that queue sets.

### Severity

- **Impact**: Medium: The timelock that lets users react to passed proposals is optional.
- **Likelihood**: High: Anyone can call execute without queue.
- **Source nodes**: `dynamic:threat:timelock:execute-without-queue`
- **Location**: `Governance.sol` lines 103-114, `execute`

### Proof of Concept

1. Proposal passes at votingEnd.
2. Anyone calls execute(id) in the next block; it succeeds without queue.

### Remediation

Require `executionTime[proposalId] != 0 && block.timestamp >= executionTime[proposalId]`.

## [M-02] - Canceled proposals can still be executed

cancel sets `p.canceled`, but execute never checks it. A proposal canceled by its proposer or the owner (for example because it is malicious) can still be executed by anyone once it meets quorum and majority.

### Severity

- **Impact**: Medium: Cancellation, the owner's emergency control, has no effect.
- **Likelihood**: High: Any caller after voting ends.
- **Source nodes**: `dynamic:threat:lifecycle:canceled-executable`
- **Location**: `Governance.sol` lines 103-122, `execute, cancel`

### Proof of Concept

1. Owner cancels proposal 3 during voting.
2. Voting ends with a majority for; anyone calls execute(3) and it is marked executed.

### Remediation

Add `require(!p.canceled)` to execute.

## [M-03] - queue can be called repeatedly by anyone, resetting the timelock and delaying execution indefinitely

queue has no check that the proposal is already queued and overwrites executionTime with `block.timestamp + 2 days` each time. Any account can call queue again before the eta to push execution back, blocking a passed proposal forever.

### Severity

- **Impact**: Medium: Passed proposals can be blocked indefinitely.
- **Likelihood**: High: Any account, one cheap call every two days.
- **Source nodes**: `dynamic:threat:timelock:requeue-delay`
- **Location**: `Governance.sol` lines 93-101, `queue`

### Proof of Concept

1. Proposal is queued with eta T.
2. Just before T, Griefer calls queue(id): eta becomes now + 2 days; repeat.

### Remediation

Revert in queue if executionTime[proposalId] != 0.

## [L-01] - castVote does not check votingStart, so votes are accepted in the proposal block and for canceled proposals

castVote only checks `block.number <= p.votingEnd`. Voting is possible in the creation block, before the VOTING_DELAY, and on canceled proposals, contrary to the Pending state that ProposalState defines.

### Severity

- **Impact**: Low: Lifecycle rule mismatch.
- **Likelihood**: High: Any voter.
- **Source nodes**: `dynamic:threat:voting:before-start`
- **Location**: `Governance.sol` lines 79-83, `castVote`

### Proof of Concept

1. Proposer creates a proposal and votes in the same block; the vote counts.

### Remediation

Require `block.number >= p.votingStart` and `!p.canceled` in castVote.

## Non-production outcomes

None.

## Goal search coverage

- `dynamic:threat:voting:balance-not-snapshot`: 1 finding (promoted)
- `dynamic:threat:timelock:execute-without-queue`: 1 finding (promoted)
- `dynamic:threat:lifecycle:canceled-executable`: 1 finding (promoted)
- `dynamic:threat:timelock:requeue-delay`: 1 finding (promoted)
- `dynamic:threat:voting:before-start`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

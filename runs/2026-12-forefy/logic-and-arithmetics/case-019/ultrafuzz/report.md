# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - queue can be called repeatedly by anyone, resetting queuedAt and delaying execution forever](#m-01---queue-can-be-called-repeatedly-by-anyone-resetting-queuedat-and-delaying-execution-forever) |
| M-02 | [[M-02] - execute does not check canceled, so a proposal canceled after queueing can still be executed](#m-02---execute-does-not-check-canceled-so-a-proposal-canceled-after-queueing-can-still-be-executed) |
| L-01 | [[L-01] - Proposal threshold uses current votes, so it can be met with temporarily borrowed voting power](#l-01---proposal-threshold-uses-current-votes-so-it-can-be-met-with-temporarily-borrowed-voting-power) |
| L-02 | [[L-02] - Snapshot is the proposal block with no voting delay, so votes in that block revert and holders cannot delegate in time](#l-02---snapshot-is-the-proposal-block-with-no-voting-delay-so-votes-in-that-block-revert-and-holders-cannot-delegate-in-time) |

The report contains 4 issues, with severity distribution 0 high, 2 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-019`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 19s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [M-01] - queue can be called repeatedly by anyone, resetting queuedAt and delaying execution forever

queue does not check whether the proposal is already queued and overwrites `queuedAt` with the current timestamp. Any account can call queue again before `queuedAt + timelockDelay` to restart the timelock, so a passed proposal can be blocked indefinitely.

### Severity

- **Impact**: Medium: Passed proposals can be prevented from executing.
- **Likelihood**: High: Any account; one cheap call per timelock period.
- **Source nodes**: `dynamic:threat:timelock:requeue-delay`
- **Location**: `GovernorWithSnapshot.sol` lines 97-105, `queue`

### Proof of Concept

1. Proposal passes and is queued at T.
2. At T + delay - 1, Griefer calls queue again; execute keeps reverting with TimelockPending.

### Remediation

Revert in queue when queuedAt[proposalId] != 0.

## [M-02] - execute does not check canceled, so a proposal canceled after queueing can still be executed

queue rejects canceled proposals, but execute never checks `p.canceled`. If the proposer cancels a proposal after it was queued, anyone can still execute it when the timelock ends, so cancellation is ineffective.

### Severity

- **Impact**: Medium: A withdrawn proposal still takes effect.
- **Likelihood**: Medium: Requires a cancel after queueing.
- **Source nodes**: `dynamic:threat:lifecycle:canceled-executable`
- **Location**: `GovernorWithSnapshot.sol` lines 107-126, `execute, cancel`

### Proof of Concept

1. Proposal is queued.
2. Proposer calls cancel.
3. After the timelock anyone calls execute and it succeeds.

### Remediation

Add `if (p.canceled) revert` to execute.

## [L-01] - Proposal threshold uses current votes, so it can be met with temporarily borrowed voting power

propose checks `token.getVotes(msg.sender)`, the current voting power, instead of past votes. An account can borrow or flash-loan tokens, delegate to itself, propose and return the tokens in the same transaction, bypassing the threshold meant to limit spam proposals.

### Severity

- **Impact**: Low: Proposal spam; voting still uses the snapshot.
- **Likelihood**: Medium: Needs a lending source for the voting token.
- **Source nodes**: `dynamic:threat:proposal:threshold-current-votes`
- **Location**: `GovernorWithSnapshot.sol` lines 66-67, `propose`

### Proof of Concept

1. Attacker flash-borrows threshold tokens, delegates, calls propose, repays in one transaction.

### Remediation

Use `getPastVotes(msg.sender, block.number - 1)` for the threshold.

## [L-02] - Snapshot is the proposal block with no voting delay, so votes in that block revert and holders cannot delegate in time

snapshotBlock is set to the current block and voting starts immediately. ERC20Votes getPastVotes reverts for the current block, so castVote reverts in the proposal block, and holders who have not delegated before the proposal lands have no voting power, while the proposer can time the proposal right after accumulating delegated votes.

### Severity

- **Impact**: Low: Unfair voting conditions; no direct loss.
- **Likelihood**: Medium: Every proposal.
- **Source nodes**: `dynamic:threat:voting:snapshot-current-block`
- **Location**: `GovernorWithSnapshot.sol` lines 66-95, `propose, castVote`

### Proof of Concept

1. Proposer proposes and votes in the same block: getPastVotes reverts (future lookup).

### Remediation

Add a voting delay and set snapshotBlock = block.number + votingDelay (and start voting after it).

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Quorum counts only for-votes | `spec-gated` | Counting only support votes for quorum is a valid design (OZ GovernorCountingSimple counts for and abstain); no spec states otherwise. |

## Goal search coverage

- `dynamic:threat:timelock:requeue-delay`: 1 finding (promoted)
- `dynamic:threat:lifecycle:canceled-executable`: 1 finding (promoted)
- `dynamic:threat:proposal:threshold-current-votes`: 1 finding (promoted)
- `dynamic:threat:voting:snapshot-current-block`: 1 finding (promoted)
- `dynamic:threat:quorum:for-votes-only`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

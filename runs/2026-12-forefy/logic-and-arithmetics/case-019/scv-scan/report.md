# scv-scan report: logic-and-arithmetics case-019

Scope: `src/GovernorWithSnapshot.sol`, `src/interfaces/IGovernor.sol` (pragma ^0.8.0).

### Canceled proposals can still be executed

**File:** `GovernorWithSnapshot.sol` L107-L126
**Severity:** High

**Description:** `execute` checks `executed`, quorum, majority and the timelock, but never `p.canceled`. A proposal that was queued and then canceled during the timelock (the normal way to stop a malicious proposal) can still be executed by anyone once the delay has passed.

**Code:**
```solidity
if (p.executed) revert AlreadyExecuted();
...
p.executed = true;
```

**Recommendation:** `if (p.canceled) revert ...` in `execute`.

### Anyone can re-queue and reset the timelock indefinitely

**File:** `GovernorWithSnapshot.sol` L97-L105
**Severity:** Medium

**Description:** `queue` is permissionless and does not check whether the proposal is already queued. Each call sets `queuedAt = block.timestamp`, so a griefer can call it before the delay runs out and push execution back forever.

**Recommendation:** Revert if `queuedAt[proposalId] != 0`.

### Snapshot at the proposal block with no voting delay

**File:** `GovernorWithSnapshot.sol` L66-L95
**Severity:** Medium

**Description:** `snapshotBlock = block.number` and voting starts at once. The snapshot includes transfers and delegations made in the proposal's own block, so a proposer (or a searcher who sees the proposal in the mempool) can buy or borrow tokens in that block and vote with them, then sell later. With OpenZeppelin `ERC20Votes`, `getPastVotes(account, block.number)` also reverts during the proposal block ("future lookup"), so votes in that block fail.

**Recommendation:** Use `snapshotBlock = block.number - 1` or add a voting delay (`snapshot = block.number + votingDelay`, with voting only after it).

### Proposer can cancel a passed proposal at any time

**File:** `GovernorWithSnapshot.sol` L120-L126
**Severity:** Low

**Description:** Only the proposer can cancel. There is no guardian or threshold-based cancel when the proposer's voting power drops below `proposalThreshold`. A proposer can also cancel a proposal that the community has approved.

**Recommendation:** Allow cancellation when the proposer's votes fall below the threshold, and restrict proposer cancellation after the vote succeeds.

## Discarded candidates

- Double voting: weight comes from `getPastVotes` at the snapshot, and `hasVoted` is per proposal.
- Votes on nonexistent proposals: `voteEnd == 0` reverts with `VotingEnded`.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 0     |

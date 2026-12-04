# scv-scan report: logic-and-arithmetics case-014

Scope: `src/Governance.sol`, `src/interfaces/IGovernance.sol` (pragma ^0.8.0).

### Vote weight uses the current balance, not the snapshot: double voting and flash-loan voting

**File:** `Governance.sol` L79-L91
**Severity:** Critical

**Description:** `castVote` records `snapshotBlock` but weighs each vote by `token.balanceOf(msg.sender)` at vote time. `hasVoted` is per address, so a holder votes, transfers the tokens to a fresh address, and votes again, repeating until the outcome and quorum are whatever they want. Flash-loaned or briefly bought tokens also count in full.

**Code:**
```solidity
uint256 weight = token.balanceOf(msg.sender);
```

**Recommendation:** Use a checkpointed token (`getPastVotes(voter, p.snapshotBlock)`, ERC20Votes).

### Timelock bypass: execute works without queue

**File:** `Governance.sol` L103-L114
**Severity:** High

**Description:** `execute` only enforces the timelock `if (executionTime[proposalId] > 0)`. A passing proposal that was never queued can be executed right after voting ends, skipping the 2-day `TIMELOCK_DELAY`.

**Code:**
```solidity
if (executionTime[proposalId] > 0) {
    require(block.timestamp >= executionTime[proposalId], "timelock active");
}
```

**Recommendation:** Require `executionTime[proposalId] != 0 && block.timestamp >= executionTime[proposalId]`.

### Canceled proposals can still be executed

**File:** `Governance.sol` L103-L122
**Severity:** High

**Description:** `execute` never checks `p.canceled`. A proposal canceled by the owner or proposer, for example because it was malicious, can still be executed by anyone if it reached quorum and a majority. (`queue` checks `canceled`, but `execute` does not need a queue; see above.)

**Recommendation:** `require(!p.canceled)` in `execute`.

### Anyone can re-queue a proposal and push its timelock back indefinitely

**File:** `Governance.sol` L93-L101
**Severity:** Medium

**Description:** `queue` can be called again and again. Each call resets `executionTime` to `block.timestamp + 2 days`, so a griefer can keep delaying execution of a queued proposal.

**Recommendation:** Revert if `executionTime[proposalId] != 0`.

### Votes accepted before votingStart and for nonexistent proposals' bounds

**File:** `Governance.sol` L79-L83
**Severity:** Low

**Description:** `castVote` does not check `block.number >= p.votingStart`, so `VOTING_DELAY` has no effect and votes can be cast in the proposal's own block. It also does not check that the proposal exists or is not canceled.

**Recommendation:** Require `votingStart <= block.number <= votingEnd`, `!p.canceled`, and `proposalId < proposalCount`.

## Discarded candidates

- Off-by-one at `votingEnd`: `<=` for voting and `>` for queue/execute are consistent.
- Execution performs no external call: there is no reentrancy surface.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 2     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 0     |

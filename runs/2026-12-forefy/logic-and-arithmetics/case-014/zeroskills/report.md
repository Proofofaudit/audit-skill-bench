# ZeroSkills report: logic-and-arithmetics case-014

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/Governance.sol`, `src/interfaces/IGovernance.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Proposal` struct with nested mapping, `executionTime` mapping. |
| symmetry-sniper | PASS | Pairs: `queue`/`execute` (same success checks), `propose`/`cancel`, `snapshotBlock` written/never read. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] Votes use the current balance, not the snapshot, so tokens can vote many times (slot-sleuth phase 5, stored-but-unused snapshot / symmetry-sniper)

- File: `Governance.sol`, lines 67-91, functions `propose`, `castVote`
- `propose` records `snapshotBlock`, but `castVote` weighs votes by `token.balanceOf(msg.sender)` at vote time. `hasVoted` is per address.
- Exploit: holder A votes with balance B, transfers B to a fresh address, which votes again, and so on. A flash loan of the voting token also yields arbitrary voting power inside one transaction.
- Impact: any proposal can be passed or defeated with a small token balance; full governance takeover.
- Fix: use checkpointed voting power at `snapshotBlock` (`getPastVotes`).

### [H-2] `execute` skips the timelock when the proposal was never queued (symmetry-sniper, queue/execute diff)

- File: `Governance.sol`, lines 103-114, function `execute`
- The timelock is enforced only `if (executionTime[proposalId] > 0)`. If nobody calls `queue`, `executionTime` is 0 and the proposal executes in the first block after voting ends.
- Impact: the 2-day `TIMELOCK_DELAY` is optional; users have no window to react to a malicious proposal.
- Fix: require `executionTime[proposalId] != 0` in `execute`.

### [H-3] `execute` does not check `canceled` (symmetry-sniper, queue/execute diff)

- File: `Governance.sol`, lines 103-122, functions `execute`, `cancel`
- `queue` rejects canceled proposals, but `execute` checks only `executed`. A canceled proposal that met quorum can still be executed, especially combined with H-2.
- Impact: the owner's and proposer's cancel power has no effect.
- Fix: `require(!p.canceled)` in `execute`.

### [M-1] `queue` is permissionless and repeatable, so anyone can push back the execution time indefinitely

- File: `Governance.sol`, lines 93-101, function `queue`
- Each call overwrites `executionTime` with `now + 2 days`. A griefer re-queues a successful proposal every block before it becomes executable, so `execute` always reverts with "timelock active".
- Fix: allow queueing once.

### [L-1] `castVote` accepts votes before `votingStart`

- File: `Governance.sol`, lines 79-81
- Only `votingEnd` is checked; the `VOTING_DELAY` is never enforced.

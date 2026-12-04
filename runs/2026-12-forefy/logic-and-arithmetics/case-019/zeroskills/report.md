# ZeroSkills report: logic-and-arithmetics case-019

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/GovernorWithSnapshot.sol`, `src/interfaces/IGovernor.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Proposal` struct mapping, `hasVoted`, `queuedAt`. |
| symmetry-sniper | PASS | Pairs: `queue`/`execute` (same success checks), `propose`/`cancel`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `execute` does not check `canceled`, so a canceled proposal can still be executed (symmetry-sniper, queue/execute diff)

- File: `GovernorWithSnapshot.sol`, lines 97-126, functions `queue`, `execute`, `cancel`
- `queue` rejects `p.canceled`; `execute` checks only `p.executed`. A proposal queued and then canceled keeps its `queuedAt` and passes every check in `execute`.
- Exploit: a proposal passes and is queued. The proposer cancels it (for example after a flaw is found). Anyone calls `execute` after the timelock and it executes anyway.
- Impact: cancellation gives no protection.
- Fix: `if (p.canceled) revert` in `execute`.

### [M-1] `queue` is permissionless and repeatable, so anyone can reset the timelock forever (symmetry-sniper)

- File: `GovernorWithSnapshot.sol`, lines 97-105, function `queue`
- Each call sets `queuedAt = block.timestamp`, with no check that it was already queued. A griefer calls `queue` again before `queuedAt + timelockDelay` and `execute` keeps reverting with `TimelockPending`.
- Impact: any successful proposal can be blocked indefinitely at gas cost only.
- Fix: revert if `queuedAt[proposalId] != 0`.

### [M-2] Snapshot is the proposal block with no voting delay (slot-sleuth phase 5 / symmetry-sniper)

- File: `GovernorWithSnapshot.sol`, lines 66-95, functions `propose`, `castVote`
- `snapshotBlock = block.number`, so voting power includes tokens acquired and delegated earlier in the same block, and voting opens immediately. A proposer can buy or borrow votes in the proposal block (held to the end of that block), propose and fix the snapshot before other holders can react or delegate. Also, `getPastVotes(account, block.number)` reverts on standard ERC20Votes tokens for the current block, so votes cast in the proposal block fail.
- Fix: `snapshotBlock = block.number + votingDelay` (or at least `block.number - 1`).

### [L-1] `state` does not distinguish queued from succeeded

- File: `GovernorWithSnapshot.sol`, lines 128-136
- Both branches return 2; the `queuedAt` check is dead code, so integrations cannot read the queued state.

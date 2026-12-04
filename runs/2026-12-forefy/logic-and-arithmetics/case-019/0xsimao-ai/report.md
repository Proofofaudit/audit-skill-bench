# Security Review — GovernorWithSnapshot

**Scope:** 2 files, 1 contract (GovernorWithSnapshot.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 1 Medium · 2 Low · 1 Info

A snapshot-based token governor: votes are weighted by `getPastVotes` at the proposal's `snapshotBlock`, a quorum of `for` votes plus a majority is required, and execution is gated behind a `queue` + `timelockDelay`. The snapshot and timelock wiring are mostly correct (a notable improvement over a live-balance governor); the defect is that cancellation is not honored at execution.

## Systemic observations

`execute` re-checks quorum, majority, and the timelock, but never re-reads the `canceled` flag.

## M-1. `execute` ignores the `canceled` flag, so a canceled proposal can still execute

**Description:**

`queue` blocks already-canceled proposals (`p.executed || p.canceled`), but `execute` (GovernorWithSnapshot.sol:? execute) checks only `p.executed`, not `p.canceled`. The sequence queue → cancel → execute therefore succeeds: `queue` sets `queuedAt`, the proposer's `cancel` sets `canceled = true`, and `execute` passes all its checks (quorum, majority, `queuedAt != 0`, timelock) with no `canceled` test. Cancellation after queuing is thus ineffective.

Attack path: 1. Proposal reaches quorum and is `queue`d. 2. Proposer calls `cancel` to withdraw it. 3. After the timelock, anyone calls `execute`; the proposal executes despite being canceled.

Impact: a canceled proposal cannot actually be stopped once queued, defeating the cancel safety mechanism. Medium (bounded here because `execute` performs no on-chain action — see I-1).

**Recommended Mitigation:**

Add `if (p.canceled) revert` (and ideally re-check `canceled` in `state`) in `execute`.

**Fix review:**

## L-1. No voting delay; snapshot is the proposal block

**Description:**

`propose` sets `snapshotBlock = block.number` (GovernorWithSnapshot.sol:? propose) with no voting delay, so there is no gap between proposal creation and the snapshot for holders to react, and a vote attempted in the same block as the proposal calls `getPastVotes(snapshotBlock)` for the current block, which reverts as a future lookup. A capitalized actor can also time token acquisition around the proposal block.

**Recommended Mitigation:**

Introduce a `votingDelay` and snapshot at `block.number + votingDelay` (or a past block).

**Fix review:**

## L-2. `state` cannot distinguish queued from succeeded

**Description:**

`state` returns `2` in both of its final branches (GovernorWithSnapshot.sol:? state) regardless of whether `queuedAt == 0`, so callers cannot tell a succeeded-but-unqueued proposal from a queued one.

**Recommended Mitigation:**

Return distinct codes for Succeeded and Queued.

**Fix review:**

## I-1. `execute` performs no on-chain action

**Description:**

Proposals store only a `descriptionHash`; `execute` sets the `executed` flag with no call/targets, so governance has no direct on-chain effect, bounding the practical impact of M-1.

**Recommended Mitigation:**

Add `targets`/`calldatas` and perform the calls if real actions are intended.

**Fix review:**

## Unverified leads

- Quorum is measured on `votesFor` only (not `votesFor + votesAgainst`); consistent internally but worth confirming against intended quorum semantics.

# Security Review — Governance

**Scope:** 2 files, 1 contract (Governance.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 2 Low · 1 Info

On-chain token governance: holders above `proposalThreshold` propose, token holders vote `for`/`against` over a block window, and a proposal that meets `QUORUM` and has more `for` than `against` can be queued behind a 2-day timelock and executed. The security model rests on voting power being measured at a fixed snapshot and on the timelock gating execution. The contract records `snapshotBlock` but the vote-counting logic is where it goes wrong.

## Systemic observations

The recorded `snapshotBlock` is never used for weighting, and the timelock is only enforced when an optional step ran.

## H-1. Vote weight is read live at vote time, not at the snapshot block

**Description:**

`castVote` sets `weight = token.balanceOf(msg.sender)` at the moment of voting (Governance.sol:? castVote) and adds it to `forVotes`/`againstVotes`. The proposal's `snapshotBlock` is recorded at `propose` but never consulted. Voting power is therefore spot balance, so an attacker can flash-borrow or buy tokens, vote, and return them, or move the same tokens through a chain of addresses and vote once per address — multiplying their effective weight at no lasting cost.

Attack path: 1. Attacker flash-borrows 1,000e18 governance tokens. 2. Calls `castVote(id, true)`; `forVotes += 1000e18`. 3. Returns the tokens in the same transaction. The vote stands with zero net token holding.

Impact: governance capture / quorum manipulation with borrowed or recycled tokens. High.

**Recommended Mitigation:**

Use a snapshot/checkpointed balance at `snapshotBlock` (ERC20Votes `getPastVotes`) for `weight`, not live `balanceOf`.

**Fix review:**

## M-1. Timelock is bypassable because `queue` is optional

**Description:**

`execute` enforces the 2-day `TIMELOCK_DELAY` only inside `if (executionTime[proposalId] > 0)` (Governance.sol:? execute), and `executionTime` is set only by `queue`. Since `execute` does not require the proposal to have been queued, calling `execute` directly after `votingEnd` (with quorum and majority met) skips the timelock entirely.

**Recommended Mitigation:**

Require `executionTime[proposalId] != 0 && block.timestamp >= executionTime[proposalId]` in `execute`, so execution is impossible without a completed timelock.

**Fix review:**

## L-1. `castVote` does not enforce `votingStart`, nullifying `VOTING_DELAY`

**Description:**

`castVote` only checks `block.number <= p.votingEnd` (Governance.sol:? castVote), not `block.number >= p.votingStart`, so votes are accepted immediately at proposal creation and the `VOTING_DELAY` window has no effect.

**Recommended Mitigation:**

Add `require(block.number >= p.votingStart)`.

**Fix review:**

## L-2. `cancel` is broad

**Description:**

`cancel` lets the `owner` cancel any non-executed proposal and lets the `proposer` cancel even a succeeded/queued one (Governance.sol:? cancel), giving the owner unilateral veto and a proposer a late abort.

**Recommended Mitigation:**

Restrict cancellation to before voting starts, or to the proposer when their balance drops below threshold.

**Fix review:**

## I-1. `execute` performs no action

**Description:**

Proposals carry only a `description`; `execute` sets the `executed` flag and emits an event but makes no call, so governance has no on-chain effect. This bounds the practical impact of the timelock bypass but means the module is non-executing as written.

**Recommended Mitigation:**

Add `targets`/`values`/`calldatas` and perform the calls on `execute` if real governance actions are intended.

**Fix review:**

## Unverified leads

- `QUORUM` counts `forVotes + againstVotes`; a proposal can be pushed to quorum purely with `against` votes and still fail the majority check — consistent, but worth confirming against intended quorum semantics.

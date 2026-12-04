# Security Review — Voting (case-06)

**Scope:** 1 file, 1 contract (`Voting`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 1 Medium · 0 Low · 1 Info

A quorum-gated proposal executor. Each voter's weight is read live from an external `IVotingPower` contract; once `totalVotes >= quorumVotes`, anyone may call `executeProposal`, which makes a single `call` to a fixed `proposalTarget` with fixed `proposalData`. No value is custodied, so the money map is empty; the risk is whether quorum can be reached cheaply by an attacker, because reaching it triggers an arbitrary external call.

## Money map (summary)

- Assets: none held; the risk is whatever `proposalTarget.call(proposalData)` does elsewhere.
- Tracked totals: `totalVotes` (+ power per voter), `hasVoted[addr]` (set-once), `executed` (one-shot).
- Invariant intended: a voter's weight reflects a genuine, non-reusable stake at the time it is counted.
- Lifecycle: `vote (accumulate) → executeProposal (once quorum reached)`.
- Cohorts: honest token holders vs. an attacker able to inflate or recycle voting power.

## Findings

### M-1. `vote()` counts live voting power with no snapshot or lock, so transferable power can be recycled across addresses to reach quorum

**Description:**

`Voting::vote()` reads `votingPowerContract.votingPower(msg.sender)` at call time and permanently adds it to `totalVotes`. `hasVoted` only prevents the same address from voting twice; it does not prevent the underlying power from being reused. If `votingPower` is derived from a transferable token balance (the usual case), an attacker votes from address A, moves the tokens to address B, votes again, and so on — each hop adds the same economic weight to `totalVotes`. If the power source is flash-loanable, quorum can be reached in a single transaction at near-zero cost. Reaching quorum lets anyone fire `proposalTarget.call(proposalData)`, so a cheaply-forged quorum is as powerful as a legitimate one. Exploitability depends on the external power contract (a non-transferable or snapshot-based source blocks it), which is why this is Medium.

**Recommended Mitigation:**

Count voting power from a snapshot taken at proposal creation (checkpoint/`ERC20Votes`-style `getPastVotes`) rather than a live balance, so the same tokens cannot be counted from multiple addresses or via a flash loan.

**Fix review:**

### I-1. `executeProposal` is permissionless once quorum is met

**Description:**

Any address can trigger execution after quorum, with no proposer/queue/timelock. This is by design for a single-shot executor but removes any window to react to a quorum reached through M-1. Reported as a design note.

**Recommended Mitigation:**

Consider a short timelock between reaching quorum and execution.

**Fix review:**

## Unverified leads

- `Voting::vote` — `totalVotes += power` could in principle overflow for a maliciously huge reported power, but Solidity ≥0.8 reverts on overflow, so this only causes a revert, not a miscount. Not a finding.

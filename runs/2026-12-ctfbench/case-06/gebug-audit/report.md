# Security audit report: Voting (case-06)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (Voting, 65 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 65 LoC, quorum voting that executes an arbitrary call on
  a fixed target once quorum is met.
- Findings: 2 (High: 1, Info: 1). The High is PoC-backed and PASSING.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Live (un-snapshotted) vote weight reused across addresses to reach quorum | vote / executeProposal | PASSING |
| 2 | Info | No voting deadline; votes accumulate permanently | vote | n/a |

## Detailed findings

### 1. Vote-weight reuse (High)

`vote()` reads `votingPowerContract.votingPower(msg.sender)` live (L46) and only
guards double-voting per address via `hasVoted` (L44, L49). When voting power
tracks a transferable balance, an attacker votes from one address, transfers the
same stake to a fresh address, votes again, and repeats, so `totalVotes` grows
far beyond the stake actually held. Once `totalVotes >= quorumVotes`,
`executeProposal` performs an arbitrary low-level call to `proposalTarget`
(L60), so the attacker passes and executes any proposal with a fraction of the
intended stake (or flash-borrowed funds).

PoC: `report/POC/vote-weight-reuse/Exploit.t.sol`
(`testExploit_SingleStakeReusedToReachQuorum`) reaches a 500e quorum by cycling
a single 100e stake through 5 addresses, then calls `executeProposal` and
confirms the target's state-changing function ran.

Recommended fix: snapshot voting power at proposal creation (e.g. ERC20Votes
checkpoints / block-number snapshot) and weight by the snapshot, not the live
balance.

### 2. No deadline / permanent accumulation (Info)

`totalVotes` only increases and there is no voting window (L43-57), so quorum
once reached is permanent. Amplifies finding 1.

## Methodology and coverage

`executeProposal`'s arbitrary call is by design for governance; the finding is
that quorum is cheaply forgeable. Reentrancy on `executed` guarded (set before
call, L59). Reduced mode in run.md.

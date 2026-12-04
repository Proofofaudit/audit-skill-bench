# 🔐 contract-auditor — Voting

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Unsnapshotted Voting Power Lets Same Tokens Vote Repeatedly |
| 2 | Info | Quorum Is The Only Execution Condition |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Voting (Contract.sol) | 2 / 2 | DFS by Agent 1 (vote, executeProposal); boundary-check of IVotingPower.votingPower |

---

## [High] 1. Unsnapshotted Voting Power Lets Same Tokens Vote Repeatedly

> `Voting.vote()` from addr1
>   → transfer tokens addr1 → addr2 → `Voting.vote()` from addr2 … repeat
>     → `executeProposal()` → **quorum reached with a fraction of the required power; proposal executed**

`Voting.vote` · guard: **hasVoted**

**Precondition** — `votingPower` reflects current, transferable holdings (e.g. token balance or current delegated votes); attacker holds or flash-borrows some power

**Impact** — any holder can reach `quorumVotes` alone by recycling the same tokens across fresh addresses (or by flash-loaning), forcing execution of the proposal call against the will of real voters

**Description** — `vote` reads live `votingPower(msg.sender)` and only blocks the same address, so moving the tokens to a new address restores full voting power and `totalVotes` counts them again.

**Assumptions** — assumes `IVotingPower` is not checkpointed to a fixed past block; the implementation is external and not in scope. If it returns snapshot values the finding does not apply.

```diff
-        uint256 power = votingPowerContract.votingPower(msg.sender);
+        uint256 power = votingPowerContract.getPastVotes(msg.sender, snapshotBlock);  // fixed snapshot taken at deployment
```

---

## [Informational] 2. Quorum Is The Only Execution Condition

> `Voting.executeProposal()`
>   → `totalVotes >= quorumVotes` → **executes with no deadline, no against votes**

`Voting.executeProposal` · guard: **none**

**Precondition** — none (code concern)

**Impact** — opponents have no way to block a proposal; support accumulates indefinitely

**Description** — there is no voting period or opposing tally, so once enough yes-power ever accumulates the proposal is executable by anyone at any time.

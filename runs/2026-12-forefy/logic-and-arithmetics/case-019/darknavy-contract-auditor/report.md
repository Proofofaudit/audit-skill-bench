# 🔐 contract-auditor — case-019

`GovernorWithSnapshot.sol` · `interfaces/IGovernor.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Canceled Queued Proposals Can Still Be Executed |
| 2 | Medium | Re-Queuing Resets Timelock And Postpones Execution Forever |
| 3 | Medium | Snapshot At Proposal Block Without Voting Delay |
| 4 | Low | Proposal Threshold Uses Live, Flash-Loanable Votes |
| 5 | Info | state Does Not Distinguish Queued Proposals |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| GovernorWithSnapshot.sol | 5 / 5 | DFS by Agent 1 (governor lifecycle); boundary-check of IVotingToken |

---

## [Medium] 1. Canceled Queued Proposals Can Still Be Executed

> `GovernorWithSnapshot.queue(id)` → `cancel(id)` → `execute(id)`
>   → no `p.canceled` check → **canceled proposal executed**

`GovernorWithSnapshot.execute` · guard: **none**

**Precondition** — a passed proposal is queued before the proposer cancels it

**Impact** — cancellation does not stop execution of a queued proposal

**Description** — `queue` checks `p.canceled` (L100) but `execute` (L107-118) checks only `executed`, quorum, majority and the timelock.

**Assumptions** — none.

```diff
         if (p.executed) revert AlreadyExecuted();
+        if (p.canceled) revert AlreadyExecuted();
```

---

## [Medium] 2. Re-Queuing Resets Timelock And Postpones Execution Forever

> `GovernorWithSnapshot.queue(id)` (anyone, repeatedly)
>   → `queuedAt[id] = block.timestamp` → `execute()` → **TimelockPending forever**

`GovernorWithSnapshot.queue` · guard: **none**

**Precondition** — a passed proposal

**Impact** — any account blocks execution of passed proposals at gas cost only

**Description** — `queue` (L97-105) does not check whether `queuedAt[proposalId]` is already set and overwrites it.

**Assumptions** — none.

```diff
+        if (queuedAt[proposalId] != 0) revert AlreadyExecuted();
         queuedAt[proposalId] = block.timestamp;
```

---

## [Medium] 3. Snapshot At Proposal Block Without Voting Delay

> `GovernorWithSnapshot.propose(hash)` → `snapshotBlock = block.number`
>   → `castVote()` → `getPastVotes(voter, snapshotBlock)` → **power bought earlier in the same block counts; votes in that block revert**

`GovernorWithSnapshot.propose` · guard: **none**

**Precondition** — attacker can acquire and delegate tokens in the proposal's block (e.g. by proposing itself after buying in the same transaction bundle)

**Impact** — voting power acquired just before the proposal (with no warning period for other holders) decides the vote; with OZ ERC20Votes, `castVote` in the proposal block reverts because the lookup is not in the past

**Description** — the snapshot is the creation block (L72) and voting opens immediately, so there is no voting delay between announcement and snapshot.

**Assumptions** — assumes an OZ-style `getPastVotes` that requires `blockNumber < block.number`.

```diff
-            snapshotBlock: block.number,
-            voteEnd: block.number + votingPeriod,
+            snapshotBlock: block.number + votingDelay,
+            voteEnd: block.number + votingDelay + votingPeriod,
```

---

## [Low] 4. Proposal Threshold Uses Live, Flash-Loanable Votes

> `GovernorWithSnapshot.propose(hash)`
>   → `token.getVotes(msg.sender) >= proposalThreshold` → **flash-borrowed votes pass**

`GovernorWithSnapshot.propose` · guard: **BelowThreshold**

**Precondition** — voting token can be flash-borrowed and self-delegated

**Impact** — anyone can create proposals (spam) without holding the threshold

**Description** — the threshold check (L67) uses current votes instead of `getPastVotes(msg.sender, block.number - 1)`.

---

## [Informational] 5. state Does Not Distinguish Queued Proposals

> `GovernorWithSnapshot.state(id)`
>   → `queuedAt == 0` → 2 / else → 2 → **same value**

`GovernorWithSnapshot.state` · guard: **none**

**Precondition** — none (code concern)

**Impact** — integrators cannot tell queued from unqueued proposals

**Description** — both branches at L134-135 return 2.

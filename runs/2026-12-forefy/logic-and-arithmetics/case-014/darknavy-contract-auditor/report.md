# 🔐 contract-auditor — case-014

`Governance.sol` · `interfaces/IGovernance.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Live Balance Vote Weight Allows Recycled Double Voting |
| 2 | High | Unqueued Proposals Execute Without Timelock |
| 3 | Medium | Canceled Proposals Can Still Be Executed |
| 4 | Medium | Repeated queue Calls Postpone Execution Indefinitely |
| 5 | Low | Votes Accepted Before votingStart |
| 6 | Info | execute Performs No Action And snapshotBlock Is Unused |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Governance.sol | 6 / 6 | DFS by Agent 1 (governance lifecycle) |

---

## [High] 1. Live Balance Vote Weight Allows Recycled Double Voting

> `Governance.castVote(id, true)` (address A)
>   → `token.transfer(B, bal)` → `castVote(id, true)` (address B) → … → **same tokens counted N times**

`Governance.castVote` · guard: **hasVoted per address**

**Precondition** — attacker holds any voting tokens (or flash-borrows them) during the voting period

**Impact** — a single holder meets `QUORUM` and outvotes everyone, passing or defeating any proposal

**Description** — `castVote` weights votes with the current `token.balanceOf(msg.sender)` (L84) instead of the balance at `p.snapshotBlock`, and double-voting is only blocked per address, so moving tokens to fresh addresses repeats the weight.

**Assumptions** — the voting token is transferable; flash loans make it free.

```diff
-        uint256 weight = token.balanceOf(msg.sender);
+        uint256 weight = token.getPastVotes(msg.sender, p.snapshotBlock);
```

---

## [High] 2. Unqueued Proposals Execute Without Timelock

> `Governance.execute(id)` right after `votingEnd`
>   → `executionTime[id] == 0` → timelock check skipped → **executed with no delay**

`Governance.execute` · guard: **none**

**Precondition** — proposal passed; nobody called `queue`

**Impact** — the 2-day `TIMELOCK_DELAY` never applies to proposals that skip `queue`, removing users' exit window

**Description** — `execute` only enforces the timelock `if (executionTime[proposalId] > 0)` (L109-111) instead of requiring the proposal to be queued.

**Assumptions** — assumes execution is meant to have effects (see Finding 6).

```diff
-        if (executionTime[proposalId] > 0) {
-            require(block.timestamp >= executionTime[proposalId], "timelock active");
-        }
+        require(executionTime[proposalId] != 0 && block.timestamp >= executionTime[proposalId], "not queued / timelock");
```

---

## [Medium] 3. Canceled Proposals Can Still Be Executed

> `Governance.cancel(id)` → `p.canceled = true`
>   → `execute(id)` → **no canceled check** → `p.executed = true`

`Governance.execute` · guard: **none**

**Precondition** — a canceled proposal that met quorum and majority

**Impact** — cancellation by the proposer or owner does not stop execution

**Description** — `queue` checks `p.canceled` (L96) but `execute` (L103-114) does not.

**Assumptions** — none.

```diff
         require(!p.executed, "already executed");
+        require(!p.canceled, "canceled");
```

---

## [Medium] 4. Repeated queue Calls Postpone Execution Indefinitely

> `Governance.queue(id)` (anyone, repeatedly)
>   → `executionTime[id] = block.timestamp + TIMELOCK_DELAY` → `execute()` → **timelock active forever**

`Governance.queue` · guard: **none**

**Precondition** — a passed proposal has been queued once

**Impact** — any account can block execution of a passed proposal by re-queuing before the ETA, at gas cost only

**Description** — `queue` (L93-101) never checks whether the proposal is already queued and overwrites `executionTime` each call.

**Assumptions** — none.

```diff
+        require(executionTime[proposalId] == 0, "already queued");
         executionTime[proposalId] = block.timestamp + TIMELOCK_DELAY;
```

---

## [Low] 5. Votes Accepted Before votingStart

> `Governance.castVote(id, s)` in the proposal block
>   → `block.number <= p.votingEnd` only → **vote before VOTING_DELAY**

`Governance.castVote` · guard: **none**

**Precondition** — none

**Impact** — the voting delay has no effect

**Description** — `castVote` (L81) checks the end but not `block.number >= p.votingStart`.

---

## [Informational] 6. execute Performs No Action And snapshotBlock Is Unused

> `Governance.execute(id)` → `p.executed = true` → **no call targets**

`Governance.execute` · guard: **none**

**Precondition** — none (code concern)

**Impact** — proposals carry only a description; `snapshotBlock` (L73) is written but never read

**Description** — proposals store no targets or calldata, and `execute` (L112-113) only flips a flag.

# 🔐 contract-auditor — CTFVoting

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Unprotected setOwner Lets Anyone Seize Poll Ownership |
| 2 | Low | extendVoting Can Reopen Closed Votes Without Bound |
| 3 | Info | winningProposal Returns Index Zero For Ties And No Votes |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| CTFVoting (Contract.sol) | 4 / 4 | DFS by Agent 1 (vote, owner paths, setOwner) |

---

## [High] 1. Unprotected setOwner Lets Anyone Seize Poll Ownership

> `CTFVoting.setOwner(attacker)`
>   → `owner = newOwner`
>     → `addProposal()` / `extendVoting()` as owner → **poll controlled by attacker**

`CTFVoting.setOwner` · guard: **none**

**Precondition** — any EOA

**Impact** — attacker becomes owner, locks out the real owner, adds arbitrary proposals and moves the deadline (extend indefinitely or reopen a closed vote), controlling the poll's outcome

**Description** — `setOwner` lacks `onlyOwner`, so the single privileged role guarding `addProposal` and `extendVoting` is claimable by anyone in one call.

**Assumptions** — impact limited to poll integrity; no funds are held by the contract.

```diff
-    function setOwner(address newOwner) public {
+    function setOwner(address newOwner) public onlyOwner {
```

---

## [Low] 2. extendVoting Can Reopen Closed Votes Without Bound

> `CTFVoting.extendVoting(extraTime)` after deadline
>   → `votingDeadline += extraTime` → **closed poll reopened**

`CTFVoting.extendVoting` · guard: **onlyOwner**

**Precondition** — owner action (any address, given finding 1)

**Impact** — results can be changed after voting has ended

**Description** — `extendVoting` has no check that voting is still open and no cap, so the owner can revive a finished poll once the current result is known.

---

## [Informational] 3. winningProposal Returns Index Zero For Ties And No Votes

> `CTFVoting.winningProposal()`
>   → strict `>` comparison → **index 0 on zero votes; earliest index wins ties**

`CTFVoting.winningProposal` · guard: **none**

**Precondition** — none (code concern)

**Impact** — integrators cannot tell 'proposal 0 won' from 'no votes' or a tie

**Description** — the loop only updates on strictly greater counts starting from 0, so ties and empty polls silently report proposal 0.

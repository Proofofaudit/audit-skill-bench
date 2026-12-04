# Security Review — CTFVoting (case-05)

**Scope:** 1 file, 1 contract (`CTFVoting`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 1 High · 0 Medium · 1 Low · 1 Info

A simple one-address-one-vote poll with an owner who can add proposals and extend the deadline. There is no value custody, so the money map is empty; the attack surface is access control and vote integrity. One function breaks the whole ownership model.

## Money map (summary)

- Assets: none.
- Tracked totals: `proposals[].voteCount` (+1 per voter), `hasVoted[addr]` (set-once), `owner`, `votingDeadline`.
- Invariant intended: `owner` changes only by the current owner; each address votes once before the deadline.
- Lifecycle: `constructor → vote (until deadline) → winningProposal`.
- Cohorts: voters, owner.

## Findings

### H-1. `setOwner()` has no access control — anyone can seize ownership

**Description:**

`CTFVoting::setOwner(address newOwner)` is `public` with no `onlyOwner` modifier and no check of any kind, so any account can set itself as `owner`. Once owner, the attacker gains every privileged capability: `addProposal` (inject arbitrary proposals during voting) and `extendVoting` (push `votingDeadline` out indefinitely to keep a poll open or re-open influence). This is a total compromise of the contract's ownership model and, by extension, of the integrity of the vote the contract exists to run. Preconditions: none.

**Recommended Mitigation:**

Add the `onlyOwner` modifier to `setOwner` (and consider a two-step ownership transfer):

```solidity
function setOwner(address newOwner) public onlyOwner {
    require(newOwner != address(0), "zero owner");
    owner = newOwner;
}
```

**Fix review:**

### L-1. `extendVoting` can extend the deadline without bound

**Description:**

`extendVoting(uint256 extraTime)` adds to `votingDeadline` with no cap. Even for a legitimate owner this allows a poll to be kept open indefinitely, and combined with H-1 any attacker can do it. On its own (legitimate owner) it is a governance-design concern.

**Recommended Mitigation:**

Bound the maximum extension or disallow extension once voting has begun.

**Fix review:**

### I-1. `winningProposal` returns index 0 on an empty/all-zero tie

**Description:**

With no votes cast (or an exact tie), `winningProposal` returns `0` because `voteCount > winningVoteCount` never fires for the first element. Callers must not treat a returned `0` as a genuine winner without checking `voteCount`.

**Recommended Mitigation:**

Return the winning vote count alongside the index, or revert when no votes exist.

**Fix review:**

## Unverified leads

None beyond the above.

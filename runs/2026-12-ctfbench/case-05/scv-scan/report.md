# SCV Scan report: case-05

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### setOwner has no access control: anyone can take ownership

**File:** `src/Contract.sol` L45-47
**Severity:** High
**Class:** Insufficient Access Control

**Description:** setOwner is public with no onlyOwner modifier. Any account can make itself owner and then call extendVoting (keep voting open indefinitely or push the deadline to overflow-revert) and addProposal, manipulating the vote outcome or locking out the real owner.

**Code:**
```solidity
function setOwner(address newOwner) public {
    owner = newOwner;
}
```

**Recommendation:** Add `onlyOwner` to setOwner (and reject address(0)).

### winningProposal returns index 0 when there are no votes or a tie

**File:** `src/Contract.sol` L49-57
**Severity:** Low
**Class:** Requirement Violation

**Description:** With no votes cast, or with proposals tied, the function returns index 0 (or the earliest tied index) as the winner without signalling that there is no clear winner, and it does not check that voting has ended.

**Code:**
```solidity
if (proposals[i].voteCount > winningVoteCount) {
```

**Recommendation:** Revert or return a flag when winningVoteCount is 0 or tied, and require block.timestamp >= votingDeadline.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 0 |
| Low | 1 |
| Info | 0 |

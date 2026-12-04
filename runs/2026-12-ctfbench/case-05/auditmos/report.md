# Auditmos Security Audit — case-05

Skills triggered (by code patterns: `owner`, `onlyOwner`, ownership setter, loop over array): **audit-state-validation**, **audit-liquidation-dos** (unbounded-loop pattern), **audit-reentrancy**.

> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-liquidation-dos** skill to analyze this contract for unbounded-loop DoS...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# State Validation Audit Report

**Contract:** CTFVoting
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 2

---

## [CRITICAL] `setOwner` has no access control: anyone takes ownership
**Pattern:** #6 (Missing Access Control)
**File:** `src/Contract.sol`
**Lines:** 45-47
**Function:** `setOwner()`

### Description
`setOwner` is public with no `onlyOwner` modifier. Any account can make itself owner and then call `addProposal` and `extendVoting`, or set the owner to `address(0)` to brick admin functions.

### Vulnerable Code
```solidity
45: function setOwner(address newOwner) public {
46:     owner = newOwner;
47: }
```

### Impact
- **Attack Vector:** Direct - one call from any EOA.
- **Impact Severity:** Unauthorized access; the attacker controls the proposal list and the deadline (can extend voting indefinitely so the vote never ends, or add proposals late), or bricks ownership.
- **Affected Functions:** `addProposal`, `extendVoting`

### Proof of Concept
```solidity
function testTakeover() public {
    vm.prank(attacker);
    voting.setOwner(attacker);
    vm.prank(attacker);
    voting.extendVoting(type(uint256).max - voting.votingDeadline()); // voting never ends
    assertEq(voting.owner(), attacker);
}
```

### Remediation
```solidity
function setOwner(address newOwner) public onlyOwner {
    require(newOwner != address(0), "zero owner");
    owner = newOwner;
}
```
Prefer a two-step transfer (Ownable2Step).

**Gas Impact:** +~2.1k gas per call.

---

## [LOW] `extendVoting` lets the owner extend voting without bound, even after it ended
**Pattern:** #6 / admin parameter validation
**File:** `src/Contract.sol`
**Lines:** 41-43
**Function:** `extendVoting()`

### Description
There is no cap and no check that voting is still open. The owner can reopen a finished vote and change the outcome by adding proposals. Admin-only, so Low by itself; it becomes reachable by anyone through the `setOwner` finding.

### Vulnerable Code
```solidity
42: votingDeadline += extraTime;
```

### Impact
- **Impact Severity:** Result of a finished vote can be changed.

### Proof of Concept
After the deadline, owner calls `extendVoting(1 days)`, then `addProposal`, and new votes are accepted.

### Remediation
`require(block.timestamp < votingDeadline)` and a maximum extension.

**Gas Impact:** negligible.

---

## [LOW] `winningProposal` returns index 0 on ties or with no votes
**Pattern:** #5 (default values)
**File:** `src/Contract.sol`
**Lines:** 49-57
**Function:** `winningProposal()`

### Description
With zero votes, or when proposal 0 has zero votes and others tie, the function returns 0 as if proposal 0 won. Ties go to the lowest index. View function, so Low.

### Vulnerable Code
```solidity
52: if (proposals[i].voteCount > winningVoteCount) {
```

### Impact
- **Impact Severity:** Misreported winner for integrators.

### Proof of Concept
No votes cast: `winningProposal()` returns 0.

### Remediation
Return a flag for "no winner" and handle ties explicitly.

**Gas Impact:** negligible.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. `setOwner` missing access control - full admin takeover.

### Checklist verification
- Access control on admin functions: **violated** (`setOwner`).
- Edge-case inputs: `vote` checks index bounds; `setOwner` accepts `address(0)`.
- Unbounded loops (liquidation-dos): `winningProposal` loops over `proposals`, but only the owner can grow it and it is a view function; no finding.
- Reentrancy: no external calls; no findings.
- Note: one vote per address with no weight; Sybil voting with many addresses is a design property, not reported.

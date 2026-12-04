# Auditmos Security Audit — case-06

Skills triggered (by code patterns: external voting-power source read at call time, arbitrary `.call` execution, quorum logic): **audit-oracle** (spot value read from an external source, flash-loan manipulation pattern #9), **audit-state-validation**, **audit-reentrancy**.

> I'm using the **audit-oracle** skill to analyze this contract for manipulable external-value dependencies...
> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# Oracle / External Value Audit Report

**Contract:** Voting
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 0

---

## [CRITICAL] Voting power read live with no snapshot: the same tokens vote many times
**Pattern:** #9 (spot value instead of time-weighted / snapshotted value)
**File:** `src/Contract.sol`
**Lines:** 43-53
**Function:** `vote()`

### Description
`vote()` reads `votingPower(msg.sender)` at the moment of the call and only marks the address as having voted. If voting power follows a transferable balance (the normal case for token voting), a holder votes, moves the tokens to a fresh address, and votes again. The same capital, or a flash loan, can reach any quorum and then `executeProposal()` runs the proposal call.

### Vulnerable Code
```solidity
44: require(!hasVoted[msg.sender], "You have already voted");
46: uint256 power = votingPowerContract.votingPower(msg.sender);   // current balance, no snapshot
49: hasVoted[msg.sender] = true;
50: totalVotes += power;
```

### Impact
- **Attack Vector:** Direct - token recycling across addresses or a flash loan in one transaction.
- **Impact Severity:** Governance takeover: quorum reached without real support and the proposal executed.
- **Funds at Risk:** whatever `proposalTarget.call(proposalData)` controls.

### Proof of Concept
```solidity
function testRecycleVotes() public {
    // votingPower(a) == token.balanceOf(a); attacker holds 100, quorum is 1000
    for (uint i; i < 10; i++) {
        address sock = address(uint160(0x1000 + i));
        token.transfer(sock, 100);         // move the same 100 tokens
        vm.prank(sock); voting.vote();     // +100 each time
        vm.prank(sock); token.transfer(address(this), 100);
    }
    assertGe(voting.totalVotes(), voting.quorumVotes());
    voting.executeProposal();
}
```

### Remediation
Read voting power at a fixed past block (`getPastVotes(account, snapshotBlock)` as in ERC20Votes) and set the snapshot at proposal creation.

**Gas Impact:** +~2-5k gas per vote.

---

# State Validation Audit Report

**Contract:** Voting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] No voting period: proposal executes the moment quorum is met, with no time for opposition
**Pattern:** #3 (missing validation of timing)
**File:** `src/Contract.sol`
**Lines:** 43-64
**Function:** `vote()`, `executeProposal()`

### Description
There is no start, end or delay. Votes can only add support (no "against" votes), and anyone can execute as soon as `totalVotes >= quorumVotes`. Combined with the snapshot issue this allows same-transaction execution.

### Vulnerable Code
```solidity
57: require(totalVotes >= quorumVotes, "Quorum not reached");
59: executed = true;
60: (bool success, bytes memory returnData) = proposalTarget.call(proposalData);
```

### Impact
- **Impact Severity:** No chance for holders to react before execution.

### Proof of Concept
Flash-loan voting power, call `vote()` and `executeProposal()` in one transaction.

### Remediation
Add a voting window, against-votes, and a timelock between success and execution.

**Gas Impact:** small.

## [LOW] `quorumVotes` not validated in the constructor
**Pattern:** #3 (unexpected zero values)
**File:** `src/Contract.sol`
**Lines:** 27-40
**Function:** `constructor`

### Description
`_quorumVotes == 0` lets anyone execute the proposal immediately with no votes.

### Vulnerable Code
```solidity
37: quorumVotes = _quorumVotes;
```

### Impact
- **Impact Severity:** Misconfiguration bypasses voting entirely (deployer-only).

### Proof of Concept
Deploy with quorum 0; `executeProposal()` succeeds with `totalVotes == 0`.

### Remediation
`require(_quorumVotes > 0)`.

**Gas Impact:** negligible.

---

# Reentrancy Audit Report

**Contract:** Voting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `executed = true` is set before the external call (line 59-60), so reentry cannot execute twice. `vote()` calls a view function on a trusted immutable contract before writing state; reentry would hit `hasVoted` only after the write, but `votingPower` is a `view` call, so no state-changing reentry. No findings.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Live voting-power reads allow vote recycling and flash-loan governance.

### Checklist verification
- Oracle TWAP / snapshot (oracle pattern #9): **violated**.
- Oracle revert handling: a reverting `votingPower` only blocks the caller's own vote; no finding.
- Access control: `executeProposal` permissionless by design.
- Edge-case inputs: quorum 0 (Low).
- Return values: `.call` success checked.
- CEI: holds.

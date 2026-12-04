# QuillShield BSA Audit: case-06 (Voting with external voting power)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: Voting
Type: Governance
States: Voting -> Quorum reached -> Executed
Key Invariants:
  - totalVotes == Σ distinct voting power, each unit counted once
  - proposal executes once, only after quorum
Privileged Roles: none
Value Entry/Exit Points: executeProposal() arbitrary call to fixed target
```

Engines: ETE Lite, ACTE Yes, SITE Yes. Layers: Oracle & Flash Loan (voting power source, governance flash-loan pattern), State Invariant, External Call, Reentrancy. Proxy, Signature, DoS: N/A.

## Phase 2: Threat Modeling

- Oracle source: `votingPowerContract.votingPower(msg.sender)` read live at vote time (custom getter, no snapshot/block reference). If power follows transferable balances, it can be moved and re-counted, or flash-borrowed (F-1).
- Invariant `totalVotes == Σ distinct power`: `vote` dedups by address, not by power unit, so it breaks.
- SITE: no voting window or end; `executed` set before the call and reverted on failure (OK).
- Reentrancy: `vote` calls a view getter before writing; no state is at risk.

## Findings

### [F-1] Voting power read live without snapshot: the same tokens vote many times (and flash loans work)
Severity: High  |  Confidence: 70%
Location: src/Contract.sol#L43-L53, vote()
Root Cause: `vote` reads current `votingPower(msg.sender)` and only blocks repeat votes per address. Power that follows a transferable balance can be voted, moved to a new address and voted again; it can also be flash-borrowed for one block.
Exploit:
1. Attacker with P power votes from address A.
2. Transfers the tokens to B, votes again; repeats N times → totalVotes = N·P.
3. Once `totalVotes >= quorumVotes`, calls `executeProposal()`.
Impact: Quorum reachable by a single small holder (or with zero capital via flash loan); the proposal call executes without real support.
Fix: Use snapshot voting power at a fixed past block (e.g., `getPastVotes(account, snapshotBlock)` from ERC20Votes) and a voting window.
PoC (Foundry, PASS, power = token balance):
```solidity
function test_sameTokensVoteManyTimes() public {
    PowerToken p = new PowerToken();
    Target tg = new Target();
    Voting v = new Voting(address(p), 1000, address(tg), abi.encodeCall(Target.hit, ()));
    p.mint(address(0x100), 100);
    address cur = address(0x100);
    for (uint160 i = 1; i <= 10; i++) {
        vm.prank(cur); v.vote();
        address next = address(0x100 + i);
        vm.prank(cur); p.transfer(next, 100);
        cur = next;
    }
    assertEq(v.totalVotes(), 1000);
    v.executeProposal();
    assertEq(tg.hits(), 1);
}
```

### [F-2] No voting period, no opposing votes, quorum can be zero
Severity: Low  |  Confidence: 20%
Location: src/Contract.sol#L27-L40, L55-L64, constructor / executeProposal()
Root Cause: There is no deadline or "against" option; votes accumulate forever and execution happens as soon as the threshold is crossed. `quorumVotes` is not validated, so 0 allows immediate execution by anyone.

### [F-3] Return data from proposal target copied to memory and emitted
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L60-L63, executeProposal()
Root Cause: Unbounded return data is copied and logged; a large return can make execution costly (target is fixed at deploy, so limited impact).

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | High | 70% | confirmed |
| F-2 | Low | 20% | n/a |
| F-3 | Low | 10% | n/a |

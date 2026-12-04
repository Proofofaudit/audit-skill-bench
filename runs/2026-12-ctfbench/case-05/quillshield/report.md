# QuillShield BSA Audit: case-05 (CTFVoting)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: CTFVoting
Type: Governance
States: Voting (t < deadline) -> Ended
Key Invariants:
  - only owner adds proposals / extends voting
  - one vote per address, only before deadline
  - deadline set once voting ended stays ended
Privileged Roles: owner
Value Entry/Exit Points: none
```

Engines: ETE Lite, ACTE Yes, SITE Yes. Layers: Semantic Guard (Layer 1), Input, DoS (proposal loop). Reentrancy, Oracle, Proxy, Signature, External Call: N/A.

## Phase 2: Threat Modeling

Semantic Guard state matrix for `owner`:

```
State Variable: owner
├─ constructor()  → [WRITE] (init, legitimate)
└─ setOwner()     → [WRITE] + Guards: [] ⚠️
Functions guarded by owner: addProposal, extendVoting (2/2 privileged functions use onlyOwner)
```

`setOwner` writes the access-control variable with no guard while every other privileged function applies `onlyOwner` (F-1).

- ACTE: User → `setOwner(self)` → Owner. Direct escalation.
- SITE: `extendVoting` has no `block.timestamp < votingDeadline` check while `vote`/`addProposal` do (F-2).

## Findings

### [F-1] Unprotected setOwner(): anyone can take ownership
Severity: Critical  |  Confidence: 99%
Location: src/Contract.sol#L45-L47, setOwner()
Root Cause: `setOwner` lacks `onlyOwner`, so any caller can overwrite `owner`.
Exploit:
1. Attacker calls `setOwner(attacker)`.
2. Calls `addProposal` and `extendVoting` at will (including after the vote ended), votes for their own proposal, and keeps the vote open until it wins.
Impact: Full governance takeover; vote outcome is attacker-controlled. Also allows setting owner to address(0) to brick admin functions.
Fix: Add `onlyOwner` and a zero-address check.
PoC (Foundry, PASS):
```solidity
function test_anyoneTakesOwnership() public {
    string[] memory d = new string[](2); d[0] = "a"; d[1] = "b";
    CTFVoting v = new CTFVoting(1 days, d);
    address eve = address(0xE5E);
    vm.startPrank(eve);
    v.setOwner(eve);
    v.addProposal("eve");
    vm.warp(block.timestamp + 2 days);
    v.extendVoting(10 days);
    v.vote(2);
    vm.stopPrank();
    assertEq(v.owner(), eve);
    assertEq(v.winningProposal(), 2);
}
```

### [F-2] extendVoting can reopen a finished vote
Severity: Medium  |  Confidence: 40%
Location: src/Contract.sol#L41-L43, extendVoting()
Root Cause: Unlike `vote`/`addProposal`, `extendVoting` does not require `block.timestamp < votingDeadline`; the owner can revive an ended vote after seeing the result and add proposals.
Fix: Require voting still active and cap total extension.

### [F-3] winningProposal tie and no-vote handling
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L49-L57, winningProposal()
Root Cause: Ties resolve to the lowest index; with no votes (or no proposals) it returns 0, indistinguishable from a real winner at index 0.

### [F-4] Unbounded proposals array iterated in winningProposal
Severity: Low  |  Confidence: 10%
Location: src/Contract.sol#L36-L39, L51, addProposal() / winningProposal()
Root Cause: No cap on proposals; with F-1 anyone can add enough to make `winningProposal` exceed gas limits for on-chain callers.

### [F-5] One vote per address (Sybil)
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L28-L34, vote()
Root Cause: No voter registry or weight; any number of fresh addresses can vote.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | Critical | 99% | confirmed |
| F-2 | Medium | 40% | covered by F-1 PoC |
| F-3 | Low | 15% | n/a |
| F-4 | Low | 10% | n/a |
| F-5 | Low | 10% | n/a |

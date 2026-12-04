# QuillShield BSA Audit: case-03 (Airdrop)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: Airdrop
Type: Token distribution (Utility / DeFi-lite)
States: Registration (t <= deadline) -> Distribution (t > deadline, once) -> Distributed
Key Invariants:
  - every registered participant receives balance / n exactly once
  - only eligible addresses register, once each
  - tokens held by the contract are distributable
Privileged Roles: none (deployer auto-registered in constructor)
Value Entry/Exit Points: direct token transfers in; distribute() out (push loop)
```

Engines: ETE Yes, ACTE Lite, SITE Yes. Layers: DoS & Griefing (loop, push payments), External Call Safety (token return values, blacklists), Semantic Guard, Input. Oracle, Proxy, Signature: N/A. Reentrancy: `distributed` set before the loop; no reentrancy path.

## Phase 2: Threat Modeling

- ETE: single exit `distribute()`, push pattern over `participants`, one-shot (`distributed = true`), no recovery function.
- ACTE (lite): no privileged functions; `distribute` callable by anyone after the deadline (F-2).
- SITE: one-shot flag is set from a balance snapshot; tokens arriving later are stranded.
- DoS: loop bound is `participants.length`, which grows with registrations; each iteration is an external call that must succeed (F-1, F-3).

## Findings

### [F-1] One failing transfer reverts distribute() and locks all airdrop tokens
Severity: High  |  Confidence: 70%
Location: src/Contract.sol#L36-L50, distribute()
Root Cause: Push payments in a loop with `require(token.transfer(...))`. If any participant cannot receive (blacklisted by USDC/USDT, token-level receive restriction, or a token returning false), the whole transaction reverts. There is no skip, pull path or rescue function.
Exploit:
1. A participant becomes un-transferable (e.g., blacklisted) after registering.
2. Every `distribute()` call reverts.
3. All tokens stay in the contract forever.
Impact: 100% of airdrop tokens permanently locked.
Fix: Pull-based `claim()` per participant, or try/catch-and-skip with a later claim path.
PoC (Foundry, PASS):
```solidity
function test_oneFailingRecipientLocksAllTokens() public {
    BlacklistToken t = new BlacklistToken();
    AllEligible e = new AllEligible();
    Airdrop a = new Airdrop(address(t), block.timestamp + 1 days, address(e));
    address bad = address(0xBAD);
    for (uint160 i = 1; i <= 3; i++) { vm.prank(address(i * 1000)); a.register(); }
    vm.prank(bad); a.register();
    t.transfer(address(a), 1e21);
    t.block_(bad);
    vm.warp(block.timestamp + 2 days);
    vm.expectRevert(bytes("blacklisted"));
    a.distribute();
    assertEq(t.balanceOf(address(a)), 1e21);
}
```

### [F-2] Anyone can trigger the one-shot distribute() before the contract is funded
Severity: Medium  |  Confidence: 40%
Location: src/Contract.sol#L36-L50, distribute()
Root Cause: `distribute` uses the current `balanceOf(this)` and then sets `distributed = true` with no minimum-balance check and no access control. If called after the deadline but before (or partway through) funding, participants get 0 (or a partial share) and every later token is stuck.
Exploit:
1. Deadline passes before the sponsor transfers tokens.
2. Attacker calls `distribute()`; balance 0, `distributed = true`.
3. Sponsor's tokens arrive and can never leave.
Impact: Airdrop funds locked; griefing at the cost of one transaction. (Confirmed in `test_distributeBeforeFundingLocksLaterTokens`.)
Fix: Require `balance > 0` / an expected amount, restrict to an operator, or switch to pull claims.

### [F-3] Unbounded participants loop can exceed the block gas limit
Severity: Medium  |  Confidence: 30%
Location: src/Contract.sol#L27-L33, L47-L49, register() / distribute()
Root Cause: `participants` grows by one per eligible registration with no cap; `distribute` iterates all entries with one external transfer each in a single transaction. With enough registrations (e.g., a permissive or Sybil-able eligibility oracle) distribute runs out of gas and, since there is no batching, funds are locked.
Fix: Paginated distribution or pull-based claims.

### [F-4] token.transfer return-value handling breaks for non-standard ERC20s
Severity: Low  |  Confidence: 20%
Location: src/Contract.sol#L48, distribute()
Root Cause: `require(token.transfer(...))` through `IERC20` reverts for tokens that return no value (USDT-style). Use SafeERC20.

### [F-5] Rounding dust and late donations are stranded
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L42-L45, distribute()
Root Cause: `balance % totalParticipants` and any tokens received after distribution stay in the contract with no sweep function.

### [F-6] Constructor reads immutables and auto-registers the deployer
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L20-L25, constructor
Root Cause: `register()` in the constructor reads immutables (needs solc >= 0.8.21 even though pragma is ^0.8.0), makes an external eligibility call, and reverts the deployment if the deployer is not eligible; the deployer always takes a share.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | High | 70% | confirmed |
| F-2 | Medium | 40% | test confirmed |
| F-3 | Medium | 30% | n/a |
| F-4 | Low | 20% | n/a |
| F-5 | Low | 15% | n/a |
| F-6 | Low | 10% | n/a |

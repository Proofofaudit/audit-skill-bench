# QuillShield BSA Audit: case-01 (SimpleToken)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis (orchestrator) + layers selected for the contract type.

## Phase 1: Behavioral Decomposition

```
Contract: SimpleToken
Type: Token (ERC20)
States: balances, allowances, totalSupply (fixed at deploy)
Key Invariants:
  - totalSupply == Σ balanceOf[i]
  - transfer conserves Σ balanceOf
  - allowance only decreases via transferFrom
Privileged Roles: none
Value Entry/Exit Points: none (no ETH); token movement via transfer/transferFrom
```

Engines: ETE Yes, ACTE Lite, SITE Lite. Layers applied: State Invariant Detection (Layer 2), Semantic Guard (Layer 1), Input & Arithmetic, External Call (approve pattern). Reentrancy, Oracle, Proxy, Signature, DoS: N/A (no external calls, no oracle, no proxy, no signatures, no loops).

## Phase 2: Threat Modeling

- ETE: no value flows besides token transfers. Conservation of Σbalances tested against every writer.
- ACTE (lite): no privileged functions. N/A.
- SITE (lite): no external calls. N/A.
- Layer 2 invariant `totalSupply == Σ balanceOf`: writers = constructor, `_transfer`. `_transfer` breaks it when `_from == _to` (F-1).
- Layer 1 guards: `balanceOf` guarded by `balanceOf[_from] >= _value` in its only writer; no anomalies.

## Findings

### [F-1] Self-transfer mints tokens: cached balances overwrite each other in `_transfer`
Severity: Critical  |  Confidence: 99%
Location: src/Contract.sol#L35-L48, _transfer() (reached from transfer() L51 and transferFrom() L64)
Root Cause: `_transfer` caches `balance_from` and `balance_to` before writing. When `_from == _to`, the second write `balanceOf[_to] = balance_to + _value` overwrites the first, so the sender ends with `balance + _value`.
Exploit:
1. Holder with balance B calls `transfer(self, B)`.
2. Balance becomes 2B; repeat to grow exponentially.
3. Dump the unbacked tokens on any market or use them in integrations.
Impact: Unlimited minting by any holder; `totalSupply == Σbalances` invariant broken; token value goes to zero.
Fix: Write directly: `balanceOf[_from] -= _value; balanceOf[_to] += _value;` (or reject `_from == _to`).
PoC (Foundry, PASS):
```solidity
function test_selfTransferMints() public {
    address alice = address(0xA11CE);
    SimpleToken t = new SimpleToken("T", "T", 18, 1000);
    t.transfer(alice, 100);
    vm.startPrank(alice);
    for (uint256 i; i < 5; i++) t.transfer(alice, t.balanceOf(alice));
    vm.stopPrank();
    assertEq(t.balanceOf(alice), 3200); // 100 * 2^5
    assertEq(t.totalSupply(), 1000);
}
```

### [F-2] approve() allowance race (front-running of allowance changes)
Severity: Low  |  Confidence: 12%
Location: src/Contract.sol#L57-L61, approve()
Root Cause: `approve` overwrites the allowance; no increase/decrease helpers. A spender can front-run a change from N to M and spend N + M.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | Critical | 99% | confirmed |
| F-2 | Low | 12% | n/a |

# Auditmos Security Audit — case-04

Skills triggered (by code patterns: hash-based authorization with `keccak256(abi.encodePacked(...))` and proofs, `onlyOwner` setter, token payouts): **audit-signature** (message-hash / authorization-proof patterns), **audit-state-validation**, **audit-reentrancy**.

> I'm using the **audit-signature** skill to analyze this contract for authorization-hash and replay vulnerabilities...
> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# Signature / Authorization Audit Report

**Contract:** MerkleAirdrop
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 0 | Low: 1

---

## [HIGH] 64-byte leaf preimage allows Merkle second-preimage: internal nodes can be claimed as leaves
**Pattern:** #3 (missing parameter / ambiguous signed message)
**File:** `src/Contract.sol`
**Lines:** 37-46, 51-66
**Function:** `claim()`, `verifyProof()`

### Description
The leaf is `keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount))`, a 12 + 20 + 32 = 64-byte preimage. Internal nodes are `keccak256(left || right)`, also 64 bytes, and leaves are not double-hashed or domain-separated. Anyone who knows one internal node's children `(L, R)` (they are public in any published tree or proof) can set `nonce‖receiver = L` and `amount = uint256(R)`. The resulting "leaf" equals that internal node and the remaining proof verifies. Because `amount` is a 256-bit hash value, the `payout <= amount` cap is meaningless, and the full contract balance can be sent to `receiver = address(bytes20(L[12:]))`.

### Vulnerable Code
```solidity
37: bytes32 leaf = keccak256(abi.encodePacked(nonce, receiver, amount)); // 64-byte preimage
39: require(payouts[leaf] + payout <= amount, "Not enough eligible amount");
42: require(verifyProof(proof, merkleRoot, leaf), "Invalid proof");
...
60: computedHash = keccak256(abi.encodePacked(computedHash, proofElement));
```

### Impact
- **Attack Vector:** Direct - no privileges, only public tree data.
- **Impact Severity:** All airdrop tokens can be moved to an address derived from a hash (nobody holds its key); legitimate claimants get nothing.
- **Funds at Risk:** 100% of the contract's token balance.

### Proof of Concept
```solidity
function testSecondPreimage() public {
    // tree: leaves a, b, c, d ; n1 = H(sort(a,b)), n2 = H(sort(c,d)), root = H(sort(n1,n2))
    (bytes32 L, bytes32 R) = a <= b ? (a, b) : (b, a);       // children of n1
    uint96 nonce = uint96(uint256(L) >> 160);
    address receiver = address(uint160(uint256(L)));
    uint256 amount = uint256(R);
    bytes32[] memory proof = new bytes32[](1);
    proof[0] = n2;
    uint256 bal = token.balanceOf(address(airdrop));
    airdrop.claim(nonce, receiver, amount, bal, proof);    // leaf == n1, proof verifies
    assertEq(token.balanceOf(address(airdrop)), 0);
}
```

### Remediation
```solidity
bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(nonce, receiver, amount))));
```
Double-hash leaves (OpenZeppelin `MerkleProof` convention) and use `abi.encode`.

**Gas Impact:** +~100 gas per claim.

---

## [LOW] Claims have no expiration and the root can be swapped at any time
**Pattern:** #4 (no expiration)
**File:** `src/Contract.sol`
**Lines:** 23-25
**Function:** `setMerkleRoot()`

### Description
There is no claim deadline and no way to recover unclaimed tokens; the owner can replace the root at any moment, invalidating pending claims. Admin-only, so Low per skill criteria.

### Vulnerable Code
```solidity
23: function setMerkleRoot(bytes32 _merkleRoot) external onlyOwner {
24:     merkleRoot = _merkleRoot;
```

### Impact
- **Impact Severity:** Trusted-admin risk; claimants depend on the owner not changing the root.

### Proof of Concept
Owner calls `setMerkleRoot(bytes32(0))`: every later `claim` reverts "Invalid proof".

### Remediation
Emit an event, add a timelock, and define a claim window with a sweep afterwards.

**Gas Impact:** negligible.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Merkle second-preimage via 64-byte leaves - full drain.

### Checklist verification (audit-signature/checklist.md)
- Nonces: `nonce` is part of the leaf; per-leaf accounting in `payouts` prevents over-claiming a real leaf.
- chain id / EIP-712: not applicable (Merkle proof, no signatures).
- All parameters included: receiver and amount included, `payout` is bounded by `amount`.
- Expiration: **none** (Low).
- ecrecover / malleability: n/a.
- Verification before state changes: yes.

---

# State Validation Audit Report

**Contract:** MerkleAirdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `safeTransfer` used (return values handled); `onlyOwner` on the only admin function; state (`payouts`) updated before the transfer. No additional findings.

---

# Reentrancy Audit Report

**Contract:** MerkleAirdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `payouts[leaf]` updated (line 44) before `safeTransfer` (line 46); CEI holds. No findings.

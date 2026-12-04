# Auditmos Security Audit — case-11

Skills triggered (by code patterns: hash-based authorization with `keccak256(abi.encodePacked(...))` and proofs, `onlyOwner` setter, token payouts): **audit-signature** (message-hash / authorization-proof patterns), **audit-state-validation**, **audit-reentrancy**.

> I'm using the **audit-signature** skill to analyze this contract for authorization-hash and replay vulnerabilities...
> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# Signature / Authorization Audit Report

**Contract:** MerkleAirdrop
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 2

---

## [LOW] Claims have no expiration and the root can be swapped at any time
**Pattern:** #4 (no expiration)
**File:** `src/Contract.sol`
**Lines:** 23-25
**Function:** `setMerkleRoot()`

### Description
There is no claim deadline and no recovery of unclaimed tokens. The owner can replace the root at any moment and invalidate pending claims, with no event emitted. Admin-only, so Low per skill criteria.

### Vulnerable Code
```solidity
23: function setMerkleRoot(bytes32 _merkleRoot) external onlyOwner {
24:     merkleRoot = _merkleRoot;
```

### Impact
- **Impact Severity:** Trusted-admin risk only.

### Proof of Concept
Owner calls `setMerkleRoot(bytes32(0))`; every later `claim` reverts "Invalid proof".

### Remediation
Emit an event, use a timelock, and define a claim window with a sweep afterwards.

**Gas Impact:** negligible.

---

## [LOW] Leaves are single-hashed with `abi.encodePacked` (no leaf/node domain separation)
**Pattern:** #3 (ambiguous signed message)
**File:** `src/Contract.sol`
**Lines:** 33, 45-60
**Function:** `claim()`, `verifyProof()`

### Description
Leaves are `keccak256(abi.encodePacked(uint256, address, uint256))` and are not double-hashed. The preimage is 84 bytes, so it cannot equal a 64-byte internal node and the classic second-preimage attack does not apply here. It still departs from the OpenZeppelin convention, and any future change of field types that makes the preimage 64 bytes would make internal nodes claimable.

### Vulnerable Code
```solidity
33: bytes32 leaf = keccak256(abi.encodePacked(nonce, receiver, amount));
```

### Impact
- **Impact Severity:** No current exploit; hardening.

### Proof of Concept
n/a (84-byte preimage cannot collide with a 64-byte node hash input).

### Remediation
`keccak256(bytes.concat(keccak256(abi.encode(nonce, receiver, amount))))` with OpenZeppelin `MerkleProof`.

**Gas Impact:** +~100 gas per claim.

---

## Summary

No Critical/High/Medium issues found.

### Checklist verification (audit-signature/checklist.md)
- Nonces / replay: `paid[leaf]` prevents claiming the same leaf twice; `nonce` lets the tree hold repeated (receiver, amount) pairs.
- chain id / EIP-712 / ecrecover / malleability: n/a (Merkle proof).
- All parameters included: receiver and amount are in the leaf; anyone may submit, but funds always go to `receiver`.
- Expiration: none (Low).
- Verification before state change: yes.

---

# State Validation Audit Report

**Contract:** MerkleAirdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `safeTransfer` used; `onlyOwner` on the only admin function; `paid[leaf]` set before the transfer. No findings.

---

# Reentrancy Audit Report

**Contract:** MerkleAirdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: CEI holds (line 38 before line 40). No findings.

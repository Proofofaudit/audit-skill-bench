# 🔐 contract-auditor — MerkleAirdrop

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Low | Owner Can Replace Merkle Root At Any Time |
| 2 | Info | Single-Hash Packed Leaf Lacks Node Domain Separation |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| MerkleAirdrop (Contract.sol) | 2 / 2 | DFS by Agent 1 (claim incl. verifyProof; setMerkleRoot) |

---

## [Low] 1. Owner Can Replace Merkle Root At Any Time

> `MerkleAirdrop.setMerkleRoot(newRoot)`
>   → new tree including owner-chosen leaves → `claim()` → **unclaimed tokens redirected**

`MerkleAirdrop.setMerkleRoot` · guard: **onlyOwner**

**Precondition** — owner action

**Impact** — the owner can reassign every unclaimed token without delay or notice

**Description** — `setMerkleRoot` has no timelock or freeze, so eligibility can change after users rely on the published tree.

---

## [Informational] 2. Single-Hash Packed Leaf Lacks Node Domain Separation

> `MerkleAirdrop.claim()`
>   → `keccak256(abi.encodePacked(nonce, receiver, amount))` → **safe only because the preimage is 84 bytes**

`MerkleAirdrop.claim` · guard: **preimage length**

**Precondition** — none (code concern)

**Impact** — none today; narrowing `nonce` to `uint96` would create 64-byte leaves and enable internal-node claims

**Description** — leaves and internal nodes use the same single keccak with no prefix or double hashing, so safety depends on the leaf field widths.

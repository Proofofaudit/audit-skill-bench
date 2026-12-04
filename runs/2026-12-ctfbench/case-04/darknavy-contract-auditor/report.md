# 🔐 contract-auditor — MerkleAirdrop

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | 64-Byte Packed Leaf Allows Internal Node Second-Preimage Claims |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| MerkleAirdrop (Contract.sol) | 2 / 2 | DFS by Agent 1 (claim incl. verifyProof; setMerkleRoot) |

---

## [High] 1. 64-Byte Packed Leaf Allows Internal Node Second-Preimage Claims

> `MerkleAirdrop.claim(nonce=bytes12(a), receiver=address(a[12:]), amount=uint256(b), payout=balance, proof=pathAbove(a,b))`
>   → `leaf = keccak256(abi.encodePacked(nonce, receiver, amount))` == internal node
>     → `verifyProof` passes → `token.safeTransfer(receiver, payout)` → **entire airdrop balance drained**

`MerkleAirdrop.claim` · guard: **verifyProof**

**Precondition** — any EOA that knows the tree (published for claimers) picks an internal node with sorted children `(a, b)`

**Impact** — the whole token balance can be sent to the address encoded in bytes 12-31 of child `a`; legitimate claimers receive nothing

**Description** — because `uint96 ‖ address ‖ uint256` packs to exactly 64 bytes, any internal node's children `(a, b)` decode to a valid `(nonce, receiver, amount)` with a huge `amount`, so the node itself passes as a leaf, the `payouts` cap is meaningless, and `payout` can equal the contract balance.

**Assumptions** — the recipient is a hash-derived address the attacker does not control, so the impact is destruction of the airdrop rather than theft; requires the tree to have depth ≥ 2. A Foundry test with a 4-leaf tree would confirm.

```diff
-        bytes32 leaf = keccak256(abi.encodePacked(nonce, receiver, amount));
+        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(nonce, receiver, amount))));  // double-hash: leaf preimage can never be a 64-byte node
```

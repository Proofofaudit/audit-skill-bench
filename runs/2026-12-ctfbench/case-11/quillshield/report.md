# QuillShield BSA Audit: case-11 (MerkleAirdrop, single claim)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: MerkleAirdrop
Type: Token distribution (DeFi-lite)
States: merkleRoot, paid[leaf]
Key Invariants:
  - only leaves in the tree are paid
  - each leaf paid at most once
  - Σ paid amounts <= funded amount
Privileged Roles: owner (setMerkleRoot)
Value Entry/Exit Points: token funding in; claim() out to receiver
```

Engines: ETE Yes, ACTE Yes, SITE Lite. Layers: Signature & Replay (hash encoding / replay across roots), Input, State Invariant, External Call (SafeERC20), Semantic Guard. Reentrancy: `paid` set before transfer. Oracle, Proxy, DoS: N/A.

## Phase 2: Threat Modeling

- Encoding: leaf = `keccak256(abi.encodePacked(uint256, address, uint256))` = 84-byte preimage, different from the 64-byte internal-node preimage, so internal nodes cannot be replayed as leaves. Packed encoding of fixed-size types has no collisions.
- Replay: `paid` keyed by leaf persists across root changes; the same leaf cannot be paid twice under a new root. A new root with new nonces can re-grant intentionally.
- ACTE: `setMerkleRoot` onlyOwner (F-1).
- Claims are permissionless but pay the leaf's receiver; front-running only executes the intended payment.

No Critical/High findings.

## Findings

### [F-1] Owner can replace the Merkle root at any time; no recovery of unclaimed tokens
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L23-L25, setMerkleRoot()
Root Cause: No timelock or claim-window rules. A compromised owner can publish a root that pays all remaining tokens to themselves; conversely, there is no sweep for unclaimed tokens after the campaign.

### [F-2] Leaf is a single hash with no leaf/node domain separation
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L33, claim()
Root Cause: Safe today only because the preimage is 84 bytes. Changing the leaf fields (e.g., a uint96 nonce) would make it 64 bytes and enable second-preimage claims. Prefer the OpenZeppelin double-hash leaf.

### [F-3] No proof-length limit; empty proof accepted when leaf == root
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L45-L60, verifyProof()
Root Cause: Zero-length proof verifies a leaf equal to the root; proof length unbounded. Not exploitable alone.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | Low | 15% | n/a |
| F-2 | Low | 10% | n/a |
| F-3 | Low | 10% | n/a |

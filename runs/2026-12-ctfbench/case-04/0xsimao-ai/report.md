# Security Review — MerkleAirdrop (case-04)

**Scope:** 1 file, 1 contract (`MerkleAirdrop`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 1 High · 0 Medium · 1 Low · 0 Info

A Merkle-proof airdrop with partial pay-outs. Each leaf commits to `(nonce, receiver, amount)`; a caller presents a proof and a `payout`, the contract checks `payouts[leaf] + payout <= amount`, accumulates `payouts[leaf]`, and transfers `payout` tokens to `receiver`. The claim total per leaf is capped at `amount`, and the receiver is fixed inside the leaf, so there is no obvious over-withdraw against an honest tree. The weakness is in how a leaf is distinguished from an internal node of the tree.

## Money map (summary)

- Assets: the airdrop ERC-20, held as a live balance; distribution source.
- Tracked totals: `payouts[leaf]` (+ only, capped at `amount` per leaf), `merkleRoot` (owner-settable).
- Invariant: for any leaf, `payouts[leaf] <= amount`; only leaves present in the committed tree should be claimable.
- Lifecycle: `setMerkleRoot → claim (repeatable up to amount per leaf)`.
- Cohort: eligible claimants vs. a forger who presents a non-leaf as a leaf.

## Findings

### H-1. Leaf and internal-node preimages are both 64 bytes, enabling a second-preimage forgery of claims

**Description:**

`claim()` computes `leaf = keccak256(abi.encodePacked(nonce, receiver, amount))` where `nonce` is `uint96` (12 bytes), `receiver` is `address` (20 bytes) and `amount` is `uint256` (32 bytes) — a 64-byte packed preimage. `verifyProof` hashes internal nodes as `keccak256(abi.encodePacked(computedHash, proofElement))`, also a 64-byte preimage. Because leaves and internal nodes are hashed over inputs of the same length with no domain separation (no leaf prefix, no double hashing), any internal node of the tree is a structurally valid "leaf": its 64 bytes can be reinterpreted as `nonce(12) || receiver(20) || amount(32)`.

An attacker who knows two sibling hashes (they are revealed in ordinary proofs, or derivable from published trees) can treat their concatenation as a leaf, set `receiver` to the 20 bytes they control at that offset, and set `amount` to the trailing 32 bytes — which is typically enormous — then claim up to that `amount` of tokens to an address they influence. This drains the airdrop beyond any legitimate allocation. Victim: all legitimate claimants and the protocol treasury funding the airdrop.

**Recommended Mitigation:**

Domain-separate leaves from nodes: hash leaves with an extra byte/prefix or double-hash them (`keccak256(bytes.concat(keccak256(abi.encode(nonce, receiver, amount))))`), as OpenZeppelin's standard Merkle trees do. Prefer `abi.encode` over `abi.encodePacked` for the leaf, and use OZ `MerkleProof` rather than a hand-rolled verifier.

**Fix review:**

### L-1. `setMerkleRoot` lets the owner redirect unclaimed funds, and `payouts` persists across roots

**Description:**

`setMerkleRoot` can be called by the owner at any time with no timelock. A new root can make previously-unclaimed allocations unclaimable or introduce new ones against the same token balance, and existing `payouts[leaf]` counters carry over, so reusing a `(nonce, receiver, amount)` tuple across campaigns silently inherits prior consumption. This is a trust/centralization property rather than an unprivileged exploit.

**Recommended Mitigation:**

Gate root changes behind a timelock or make the root immutable per campaign; namespace `payouts` by root or campaign id.

**Fix review:**

## Unverified leads

- `MerkleAirdrop::claim` — `payout` is caller-supplied and the tokens go to `receiver` (fixed in the leaf), so a third party can force-claim on someone's behalf; harmless for a pure airdrop but noted in case claiming has side effects elsewhere.

# Security Review — MerkleAirdrop (case-11)

**Scope:** 1 file, 1 contract (`MerkleAirdrop`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 0 Medium · 2 Low · 1 Info

A one-claim-per-leaf Merkle airdrop. Each leaf commits to `(nonce, receiver, amount)` with `nonce` a `uint256`; a caller presents a proof, the contract marks `paid[leaf]` and transfers the full `amount` to the fixed `receiver`. Because the receiver is baked into the leaf and each leaf pays once, there is no over-withdraw against an honest tree, and — unlike the partial-payout sibling — the leaf preimage here is 84 bytes, not the 64-byte width of an internal node, so the node/leaf confusion is not directly available. The residual risk is the hand-rolled verifier and the owner's control of the root.

## Money map (summary)

- Assets: the airdrop ERC-20 held as a live balance; distribution source.
- Tracked totals: `paid[leaf]` (set-once bool), `merkleRoot` (owner-settable).
- Invariant: each committed leaf pays its `amount` exactly once to its `receiver`.
- Lifecycle: `setMerkleRoot → claim (once per leaf)`.
- Cohort: eligible claimants; owner controls the committed set.

## Findings

### L-1. Hand-rolled sorted-pair `verifyProof` instead of an audited library

**Description:**

`verifyProof` reimplements OpenZeppelin's sorted-pair Merkle verification. The leaf is `keccak256(abi.encodePacked(nonce(uint256), receiver, amount))` — an 84-byte preimage, so it does not collide with the 64-byte internal-node preimage and the second-preimage forgery that affects fixed-width-64 leaves does not apply here. The implementation looks correct, but rolling your own proof check forgoes the review and test coverage of a standard library and is easy to regress on a later edit.

**Recommended Mitigation:**

Use OpenZeppelin's `MerkleProof.verify`, and keep leaves domain-separated (double-hash) as a defence-in-depth against any future change to the leaf encoding.

**Fix review:**

### L-2. `setMerkleRoot` lets the owner change the committed set at will

**Description:**

`setMerkleRoot` is `onlyOwner` but has no timelock, so the owner can swap the root to make unclaimed allocations unclaimable or to introduce new ones against the same token balance. `paid[leaf]` persists across roots, so a reused `(nonce, receiver, amount)` tuple keeps its claimed status. Trust/centralization property, not an unprivileged exploit.

**Recommended Mitigation:**

Timelock root changes or make the root immutable per campaign; namespace `paid` by root/campaign id if reuse is possible.

**Fix review:**

### I-1. `claim` is permissionless; a third party can trigger a claim to `receiver`

**Description:**

Anyone can submit a valid proof and the `amount` goes to the leaf's `receiver`, not the caller. Harmless for a pure airdrop (no caller-chosen destination), reported in case claiming has side effects elsewhere.

**Recommended Mitigation:**

None required for a pure transfer airdrop.

**Fix review:**

## Unverified leads

- If `amount` across all leaves exceeds the funded balance, late claimants' `safeTransfer` reverts (first-come-first-served); not a defect of this contract but a funding/operational note.

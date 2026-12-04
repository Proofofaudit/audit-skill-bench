# Security audit report: MerkleAirdrop (case-11)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (MerkleAirdrop, 61 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 61 LoC, a Merkle-proof airdrop with one-shot full-amount
  claims (`uint256` nonce).
- Findings: 2 (Low: 1, Info: 1). No high-severity exploit found.
- No exploit/ headline: highest severity is Low.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | Low | Owner can replace the Merkle root at any time | setMerkleRoot | reasoning |
| 2 | Info | verifyProof lacks leaf domain separation (not exploitable at this leaf width) | verifyProof | n/a |

## Detailed findings

### 1. Owner root swap (Low)

`setMerkleRoot` (L23-25) lets the owner overwrite `merkleRoot` at any time with
no timelock. A compromised/malicious owner can redirect unclaimed tokens to
attacker leaves. Centralization/trust risk.

### 2. No leaf domain separation (Info)

`verifyProof` hashes leaves and nodes identically with sorted pairs (L45-60).
Unlike case-04 (`uint96` nonce, 64-byte leaf), the leaf preimage here is
`abi.encodePacked(uint256 nonce, address receiver, uint256 amount)` = 84 bytes,
which does not match the 64-byte internal-node width, so the leaf/internal-node
forgery of case-04 does not apply. Recorded as a latent hardening item
(double-hash or domain-separate leaves).

## Methodology and coverage

Explicitly contrasted with case-04 to confirm the forgery does not transfer to
the 84-byte leaf encoding. `claim` is permissionless but pays only the committed
`receiver`, and `paid[leaf]` prevents replay; both reviewed and safe. Reduced
mode in run.md.

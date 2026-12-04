# Security audit report: MerkleAirdrop (case-04)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (MerkleAirdrop, 67 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 67 LoC, a Merkle-proof airdrop with partial payouts.
- Findings: 2 (High: 1, Info: 1). The High is PoC-backed and PASSING.
- No exploit/ headline (forged receiver is hash-derived, so it is an
  allowlist-integrity break / griefing-drain rather than clean attacker
  extraction); per-finding PoC under report/POC/.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Merkle leaf/internal-node length ambiguity forges claims | claim / verifyProof | PASSING |
| 2 | Info | verifyProof lacks leaf domain separation | verifyProof | n/a |

## Detailed findings

### 1. 64-byte leaf collides with internal-node width (High)

The leaf preimage is `abi.encodePacked(uint96 nonce, address receiver,
uint256 amount)` = 12 + 20 + 32 = 64 bytes (L37), exactly the width of the
sorted concatenation of two 32-byte hashes that `verifyProof` feeds to keccak
at each level (L60, L62). So an internal node (or, in a small tree, the root)
can be reinterpreted as a leaf: a `(nonce, receiver, amount)` tuple that was
never issued hashes to a node already present in the tree and passes
verification, so `claim()` pays out against a fabricated entry and the allowlist
is bypassed.

PoC: `report/POC/merkle-leaf-node-ambiguity/Exploit.t.sol`
(`testExploit_ForgedLeafBypassesAllowlist`) builds a 2-leaf tree, derives the
forged `(nonce, receiver, amount)` from the sorted node concatenation, asserts
the forged leaf equals the in-tree node, and drains 1,000 tokens via `claim`
with an empty proof.

Caveat (triager view): the forged `receiver` is hash-derived, so direct profit
to the attacker needs grinding/controlling that address; the practical impact is
allowlist-bypass and griefing-drain to arbitrary addresses, plus full break of
the Merkle soundness guarantee. Fix: double-hash leaves (`keccak(keccak(...))`)
or domain-separate leaf vs node hashing (OpenZeppelin's standard leaf hashing).

### 2. No leaf domain separation (Info)

Root cause of the above: leaves and nodes are hashed identically with sorted
pairs and no tag (L51-65).

## Methodology and coverage

Contrast with case-11 (same contract shape but `uint256` nonce -> 84-byte leaf,
which does not match the 64-byte node width and is therefore not forgeable this
way). Reduced mode in run.md.

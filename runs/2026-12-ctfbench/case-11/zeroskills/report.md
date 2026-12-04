# ZeroSkills report: case-11 (MerkleAirdrop, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `paid` mapping keyed by a hash of caller input (manual mapping key construction) |
| symmetry-sniper | Fail | No mirrored pair |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Slot-sleuth

- Step 1 inventory: `merkleRoot` (owner-only `setMerkleRoot`), `token` (constructor), `paid[leaf]` (`claim`).
- Step 2 (lost writes): `paid[leaf] = true` is written before the transfer. None found.
- Step 3 (attacker-influenced keys): the key is `keccak256(abi.encodePacked(uint256 nonce, address receiver, uint256 amount))`, a 96-byte preimage. It cannot equal a 64-byte internal-node preimage, and all three fields are fixed-size, so packed encoding is unambiguous. The Merkle proof constrains the key to an allocated leaf. None found.
- Step 4 (upgrade layout): no proxy. Not applicable.
- Step 5 (other storage semantics): `paid` persists across `setMerkleRoot`, so a leaf cannot be paid twice under a new root. None found.

## Findings

None. The skill's gates and probes did not produce a finding with a clear persistence or state-integrity impact, and the skill says not to force findings.

# ZeroSkills report: case-04 (MerkleAirdrop with partial payouts, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `payouts` mapping keyed by a hash built from caller input (manual mapping key construction) |
| symmetry-sniper | Fail | No mirrored pair |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Storage inventory (slot-sleuth step 1)

`merkleRoot` (owner-only `setMerkleRoot`), `token` (constructor), `payouts[leaf]` (`claim`). The `payouts` key is `keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount))`, entirely caller-supplied, and is only constrained by the Merkle proof.

## Findings

### [H-01] 64-byte leaf equals an internal-node preimage, so internal nodes pass as leaves and the airdrop can be drained
- Detector / probe: slot-sleuth step 3 (attacker-controlled input builds the mapping key; the validation that is supposed to constrain it is not tight)
- Location: `claim` lines 37-46, `verifyProof` lines 51-66
- `abi.encodePacked(uint96, address, uint256)` is 12 + 20 + 32 = 64 bytes, the same length as an internal node preimage `keccak256(a || b)` in `verifyProof`. Leaves are not domain-separated or double-hashed. Take any internal node with sorted children `a <= b`: set `nonce || receiver = a` (first 12 bytes as nonce, next 20 as receiver) and `amount = uint256(b)`, then supply the proof from that node to the root. `verifyProof` accepts it.
- `amount` is then a ~2^255 number, so the check `payouts[leaf] + payout <= amount` allows any `payout` up to the contract balance. Anyone can call `claim` and move the whole token balance to `receiver`, an address derived from the node hash that no one controls.
- Impact: all airdrop tokens can be sent to an unusable address, so legitimate claimants lose their allocation.
- Fix: hash leaves twice (`keccak256(bytes.concat(keccak256(abi.encode(...))))`) or use a leaf length that cannot equal 64 bytes, as OpenZeppelin's MerkleProof guidance recommends.

## Summary

1 finding (1 High).

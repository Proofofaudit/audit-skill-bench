# SCV Scan report: case-04

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### 64-byte leaf allows Merkle second-preimage: internal nodes accepted as leaves, contract drained

**File:** `src/Contract.sol` L28-49, 51-66
**Severity:** High
**Class:** Hash collision (semantic pass; leaf/node domain confusion)

**Description:** The leaf is keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount)), exactly 64 bytes, the same length as an internal node preimage keccak256(left || right). Any internal node pair (A, B) of the public tree can be submitted as a leaf: nonce||receiver = A, amount = B (a ~2^255 value), with the remaining proof path. Because the caller also picks `payout` freely up to `amount`, one call can transfer the contract's whole balance to the address formed by the low 20 bytes of A. That address is uncontrolled, so the airdrop funds are destroyed and legitimate claimers get nothing. (The cheatsheet's abi.encodePacked argument-shifting check is a false positive here since all types are fixed length; the issue is leaf/node length equality.)

**Code:**
```solidity
bytes32 leaf = keccak256(abi.encodePacked(nonce, receiver, amount));
require(payouts[leaf] + payout <= amount, "Not enough eligible amount");
require(verifyProof(proof, merkleRoot, leaf), "Invalid proof");
```

**Recommendation:** Hash leaves differently from nodes (e.g. keccak256(bytes.concat(keccak256(abi.encode(nonce, receiver, amount))))) and use OpenZeppelin MerkleProof.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 0 |
| Low | 0 |
| Info | 0 |

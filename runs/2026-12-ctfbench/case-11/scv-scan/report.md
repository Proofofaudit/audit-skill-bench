# SCV Scan report: case-11

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

No confirmed findings. Candidates from the sweep (abi.encodePacked in the Merkle leaf, owner-only setMerkleRoot, sorted-pair proof loop) were discarded in deep validation: all packed arguments are fixed length and the 84-byte leaf cannot equal a 64-byte internal node, setMerkleRoot is protected by onlyOwner, and the proof loop is caller-bounded.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 0 |
| Medium | 0 |
| Low | 0 |
| Info | 0 |

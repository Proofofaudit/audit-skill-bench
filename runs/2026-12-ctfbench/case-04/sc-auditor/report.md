# sc-auditor (security-auditor v2.0.0) report: case-04

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: Merkle second-preimage: 64-byte leaf preimage equals internal-node encoding, forged leaf drains the airdrop

- Severity: CRITICAL | Confidence: Likely | Category: access_control | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 28-66 (claim / verifyProof)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> verified

The leaf is `keccak256(abi.encodePacked(uint96, address, uint256))`, which is exactly 64 bytes, the same length as an internal node `keccak256(abi.encodePacked(a, b))`. The leaf is not double-hashed or domain-separated. An attacker takes any internal node's two children (x, y) in sorted order, sets nonce = top 12 bytes of x, receiver = low 20 bytes of x, amount = uint256(y), and claims with the proof above that node (an empty proof when the node is the root). `amount` is then a huge number, so `payouts[leaf] + payout <= amount` allows taking the whole balance.

**Exploit sketch**: read tree nodes (public off-chain data) -> claim(nonce=x>>160, receiver=address(x), amount=uint256(y), payout=balance, proof=[])

**Numeric example**: 2-leaf tree funded with 300e18: forged claim takes 300e18; Alice's valid claim then reverts

**Impact**: Entire airdrop balance stolen; legitimate claimants get nothing.

**Remediation**: Double-hash leaves (`keccak256(bytes.concat(keccak256(abi.encode(...))))`) or use OpenZeppelin MerkleProof with distinct leaf encoding.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### HS-002: claim() callable by anyone for any receiver (no msg.sender binding)

- Severity: INFORMATIONAL | Confidence: Possible | Category: access_control | Status: discarded | Proof: none
- Location: src/Contract.sol lines 28-46 (claim)
- DA chain: attack=invalidated (-6), verify=invalidated (-6); No conflict (invalidated/invalidated); standard matrix -> discarded

Anyone holding a proof can trigger a claim for the receiver. Tokens still go to `receiver`, so there is no theft.

**Impact**: None.

**Remediation**: None.

**Dismissal reason**: funds always go to the committed receiver

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 1, 'informational': 2}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - reentrancy-events: 1 (likely false positive)
  - naming-convention: 1 (likely false positive)

## System Map Summary

- **MerkleAirdrop** (src/Contract.sol): Merkle-proof airdrop; leaf = keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount)); partial payouts tracked per leaf. Roles: owner.

Key invariants:
- INV-001 (local): Only leaves committed in the tree can be claimed
- INV-002 (local): Total paid per leaf <= amount
- INV-003 (local): Contract balance covers all legitimate leaves

Hotspots (HUNT, merged and ranked):
- HS-001 [semantic_consistency, critical] Merkle second-preimage: 64-byte leaf preimage equals internal-node encoding, forged leaf drains the airdrop
- HS-002 [callback_liveness, low] claim() callable by anyone for any receiver (no msg.sender binding)

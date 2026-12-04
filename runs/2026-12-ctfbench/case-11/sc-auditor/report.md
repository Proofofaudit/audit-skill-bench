# sc-auditor (security-auditor v2.0.0) report: case-11

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-002: No way to recover unclaimed or surplus tokens

- Severity: LOW | Confidence: Likely | Category: missing_validation | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 8-60 (contract)
- DA chain: attack=sustained (-1), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

There is no owner withdraw/sweep; tokens not claimed (or surplus funding) stay locked forever, and a root change cannot recover them.

**Exploit sketch**: claims finish

**Numeric example**: 50e18 stuck

**Impact**: Locked funds.

**Remediation**: Add an owner sweep after a claim deadline.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### HS-001: Leaf not double-hashed: internal-node forgery

- Severity: HIGH | Confidence: Possible | Category: access_control | Status: discarded | Proof: foundry_poc
- Location: src/Contract.sol lines 26-60 (claim / verifyProof)
- DA chain: attack=invalidated (-6), verify=invalidated (-6); No conflict (invalidated/invalidated); standard matrix -> discarded

Hotspot asked whether an internal node can be presented as a leaf.

**Impact**: None.

**Remediation**: None.

**Dismissal reason**: leaf preimage length differs from node preimage (PoC: forged claim reverts Invalid proof)

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 1, 'informational': 2}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - reentrancy-events: 1 (likely false positive)
  - naming-convention: 1 (likely false positive)

## System Map Summary

- **MerkleAirdrop** (src/Contract.sol): Merkle airdrop; leaf = keccak256(abi.encodePacked(uint256 nonce, address receiver, uint256 amount)) claimed once. Roles: owner.

Key invariants:
- INV-001 (local): Only committed leaves claimable, once each
- INV-002 (local): Unclaimed tokens recoverable

Hotspots (HUNT, merged and ranked):
- HS-001 [semantic_consistency, high] Leaf not double-hashed: internal-node forgery
- HS-002 [economic_differential, low] No way to recover unclaimed or surplus tokens

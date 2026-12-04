# sc-auditor (security-auditor v2.0.0) report: case-06

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: Voting power read live with no snapshot: same tokens vote again from new addresses

- Severity: HIGH | Confidence: Likely | Category: accounting_entitlement | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 43-53 (vote)
- DA chain: attack=sustained (1), verify=sustained (0); No conflict (sustained/sustained); standard matrix -> verified

`vote` uses `votingPower(msg.sender)` at call time and only marks the address as voted. If voting power follows a transferable balance, a holder votes, moves the tokens to a fresh address and votes again, repeating until quorum. There is no snapshot block or deadline.

**Exploit sketch**: vote() -> transfer power to new address -> vote() again -> executeProposal()

**Numeric example**: 100 power -> 1000 votes

**Impact**: Minority holder reaches quorum and executes an arbitrary proposal call.

**Remediation**: Use checkpointed voting power at a fixed snapshot block.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

## 2. Confirmed (Unproven)

### HS-002: No voting deadline or cancellation; quorum may be 0

- Severity: LOW | Confidence: Likely | Category: missing_validation | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 27-64 (constructor / executeProposal)
- DA chain: attack=sustained (-1), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

The proposal has no end time; votes can accumulate forever and execution can happen at any later time when state may differ. `quorumVotes` is not validated, so 0 lets anyone execute immediately.

**Exploit sketch**: executeProposal()

**Numeric example**: quorum 0 -> immediate execution

**Impact**: Stale or unintended execution.

**Remediation**: Validate quorum and add a voting period.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 1, 'informational': 2}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - reentrancy-events: 1 (likely false positive)
  - low-level-calls: 1 (likely false positive)

## System Map Summary

- **Voting** (src/Contract.sol): Single-proposal vote; weight read live from an external votingPower contract; anyone executes target.call(data) once quorum is reached. Roles: none.

Key invariants:
- INV-001 (local): Each unit of voting power is counted at most once
- INV-002 (local): Proposal executes only with genuine quorum

Hotspots (HUNT, merged and ranked):
- HS-001 [accounting_entitlement, critical] Voting power read live with no snapshot: same tokens vote again from new addresses
- HS-002 [semantic_consistency, low] No voting deadline or cancellation; quorum may be 0

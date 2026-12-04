# sc-auditor (security-auditor v2.0.0) report: case-05

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: setOwner() has no access control: anyone becomes owner

- Severity: CRITICAL | Confidence: Likely | Category: access_control | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 45-47 (setOwner)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> verified

`setOwner` is public with no `onlyOwner`. Any address can take ownership and then call `addProposal` and `extendVoting`, controlling the proposal set and the voting period (for example extending voting indefinitely or adding proposals late).

**Exploit sketch**: setOwner(attacker) -> addProposal / extendVoting

**Numeric example**: owner taken in 1 tx; deadline +365 days

**Impact**: Full takeover of the vote administration.

**Remediation**: Add `onlyOwner` (and a zero-address check) to `setOwner`.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

### HS-002: extendVoting can reopen an ended vote and has no upper bound

- Severity: LOW | Confidence: Likely | Category: state_machine_gap | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 41-43 (extendVoting)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

`extendVoting` adds time without checking that voting is still open, so a finished vote can be reopened and results changed. With HS-001 any attacker can do this.

**Exploit sketch**: wait past deadline -> extendVoting(10 days) -> vote

**Numeric example**: vote cast 2 days after end

**Impact**: Final results can be changed after the vote closed.

**Remediation**: Require `block.timestamp < votingDeadline` and cap total extension.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

### HS-003: winningProposal returns index 0 on ties or zero votes

- Severity: INFORMATIONAL | Confidence: Likely | Category: other | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 49-57 (winningProposal)
- DA chain: attack=sustained (-1), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

Strict `>` comparison means ties resolve to the lowest index and an empty vote returns proposal 0 as the winner.

**Exploit sketch**: no votes, call winningProposal

**Numeric example**: 0 votes -> index 0

**Impact**: Ambiguous result.

**Remediation**: Handle ties and zero votes explicitly.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS003`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 4, 'informational': 2}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - events-maths: 1 (likely false positive)
  - missing-zero-check: 1 (likely real)
  - timestamp: 2 (likely false positive)

## System Map Summary

- **CTFVoting** (src/Contract.sol): One-address-one-vote proposal voting with owner-managed proposals and deadline. Roles: owner.

Key invariants:
- INV-001 (local): Only the owner can change ownership, proposals and deadline
- INV-002 (local): Voting closes at votingDeadline
- INV-003 (local): winningProposal reflects the most-voted proposal

Hotspots (HUNT, merged and ranked):
- HS-001 [semantic_consistency, critical] setOwner() has no access control: anyone becomes owner
- HS-002 [economic_differential, medium] extendVoting can reopen an ended vote and has no upper bound
- HS-003 [economic_differential, low] winningProposal returns index 0 on ties or zero votes

# sc-auditor (security-auditor v2.0.0) report: case-08

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: vestedAmount uses live balanceOf: any balance decrease makes releasableAmount underflow and release() revert

- Severity: MEDIUM | Confidence: Likely | Category: accounting_entitlement | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 33-46 (vestedAmount / releasableAmount)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

`vestedAmount` is `(balanceOf(this) + released) * elapsed / duration`. If the balance drops (rebasing/slashing or fee-on-transfer token), the vested figure can fall below `released`, so `vestedAmount() - released` underflows and `release()` reverts until enough time passes or more tokens arrive.

**Exploit sketch**: release() -> balance decreases -> release()

**Numeric example**: vested 360 < released 500

**Impact**: Temporary freeze of vesting.

**Remediation**: Store the total allocation instead of reading balanceOf.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### HS-002: Tokens added later vest immediately pro-rata (balance-based schedule)

- Severity: INFORMATIONAL | Confidence: Likely | Category: design_tradeoff | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 33-42 (vestedAmount)
- DA chain: attack=sustained (-1), verify=sustained (-2); No conflict (sustained/sustained); standard matrix -> verified

Because the schedule uses the current balance, tokens sent later are treated as if vesting from `start`, so a large share becomes releasable immediately.

**Exploit sketch**: fund mid-schedule

**Numeric example**: 1000 added at 50% -> 500 releasable

**Impact**: Schedule weaker than intended for top-ups.

**Remediation**: Document or use a fixed allocation.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 2, 'informational': 5}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - timestamp: 2 (likely false positive)

## System Map Summary

- **Vesting** (src/Contract.sol): Linear token vesting with cliff for one beneficiary; vested amount derived from live balance + released. Roles: none.

Key invariants:
- INV-001 (local): released <= vestedAmount at all times
- INV-002 (local): Beneficiary can always release vested tokens

Hotspots (HUNT, merged and ranked):
- HS-001 [accounting_entitlement, high] vestedAmount uses live balanceOf: any balance decrease makes releasableAmount underflow and release() revert
- HS-002 [economic_differential, low] Tokens added later vest immediately pro-rata (balance-based schedule)

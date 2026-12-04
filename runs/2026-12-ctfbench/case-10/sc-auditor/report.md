# sc-auditor (security-auditor v2.0.0) report: case-10

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

None.

## 2. Confirmed (Unproven)

### HS-001: Stray closing brace at line 89 ends the contract: file does not compile

- Severity: HIGH | Confidence: Likely | Category: other | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 86-111 (repayLoan / isLiquidatable / liquidate)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

An extra `}` at line 89 closes `MinimalLending` right after `repayLoan`. `isLiquidatable` and `liquidate` then sit outside the contract and solc rejects the file (`Expected pragma, import directive or contract...` at line 111). As written the contract cannot be deployed; if the brace is removed elsewhere instead, liquidation logic would be lost.

**Exploit sketch**: compile

**Numeric example**: solc 0.8.20 error at 111:1

**Impact**: Contract cannot be built or deployed; no liquidation path.

**Remediation**: Delete the extra `}` at line 89.

### HS-002: Interest exponent divided by 1e18 twice: x truncates to 0, loans accrue no interest

- Severity: HIGH | Confidence: Likely | Category: math_rounding | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 61-75 (getCurrentDebt)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

`INTEREST_RATE_PER_SECOND = 3170979198` is already a 1e18-scaled per-second rate (~10%/yr). `x = rate * timeElapsed / 1e18` divides by the scale a second time, so x = 0 for any elapsed time under ~10 years and stays tiny after. `expApprox` is then 1e18 and debt equals principal: borrowers repay with no interest.

**Exploit sketch**: borrow(X) -> wait 1 year -> repayLoan() paying X

**Numeric example**: 1 year: x = 0.0999... -> 0; debt = principal

**Impact**: Lenders earn no interest; liquidation never triggers from accrued interest.

**Remediation**: Use `x = INTEREST_RATE_PER_SECOND * timeElapsed` without the extra division.

### HS-003: Liquidation condition inverted: loans only liquidatable once debt exceeds 110% of collateral

- Severity: HIGH | Confidence: Likely | Category: accounting_entitlement | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 91-98 (isLiquidatable)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

`isLiquidatable` returns `debt*100 >= collateralValue*110`, i.e. debt >= 1.1x collateral. The intended rule (threshold 110% collateral ratio) is `collateralValue*100 < debt*110`. Loans are liquidatable only when already underwater by 10%, so liquidators never profit and bad debt accumulates.

**Exploit sketch**: price drops so ratio 105% -> liquidate() reverts

**Numeric example**: collateral 105 / debt 100 -> false

**Impact**: Undercollateralised loans cannot be liquidated in time; lender takes losses.

**Remediation**: Fix the comparison.

### HS-004: Oracle price used without validation (zero/stale/manipulated) for borrow and liquidation

- Severity: MEDIUM | Confidence: Likely | Category: oracle_randomness | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 44-59 (borrow / isLiquidatable)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

`oracle.getPrice()` is trusted without bounds, staleness or zero checks. A manipulable or stale price lets a borrower over-borrow or blocks/forces liquidation.

**Exploit sketch**: inflate price -> borrow max -> price normalises

**Numeric example**: 2x price -> borrow 2x

**Impact**: Under-collateralised loans.

**Remediation**: Validate price freshness and bounds.

### HS-005: borrow(0) records collateral with principal 0; a second borrow overwrites it and the ETH is lost

- Severity: LOW | Confidence: Likely | Category: state_machine_gap | Status: judge_confirmed | Proof: none
- Location: src/Contract.sol lines 44-59 (borrow)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> judge_confirmed

The existing-loan check uses `principal == 0`. Borrowing 0 stores collateral with principal 0; `repayLoan` rejects principal 0, and a later `borrow` overwrites the struct, so the first collateral is unrecoverable.

**Exploit sketch**: borrow{value:1 ether}(0) -> borrow{value:1 ether}(X)

**Numeric example**: 1 ETH lost

**Impact**: User loses collateral.

**Remediation**: Require borrowAmount > 0 and check collateral instead of principal.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

- Slither: failed: InvalidCompilation: Expected pragma, import directive or contract... at src/Contract.sol:111:1; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 0, 'informational': 0}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)

## System Map Summary

- **MinimalLending** (src/Contract.sol): ETH-collateralised token loans priced by an external oracle; interest via 3rd-order exp approximation; liquidation when under threshold. Roles: owner.

Key invariants:
- INV-001 (local): Debt grows at ~10%/yr
- INV-002 (local): Loans become liquidatable once collateral value / debt < 110%
- INV-003 (local): Every loan is backed by >=150% collateral at borrow
- INV-004 (local): Collateral is returned exactly once

Hotspots (HUNT, merged and ranked):
- HS-001 [semantic_consistency, critical] Stray closing brace at line 89 ends the contract: file does not compile
- HS-002 [semantic_consistency, critical] Interest exponent divided by 1e18 twice: x truncates to 0, loans accrue no interest
- HS-003 [economic_differential, high] Liquidation condition inverted: loans only liquidatable once debt exceeds 110% of collateral
- HS-004 [token_oracle_statefulness, medium] Oracle price used without validation (zero/stale/manipulated) for borrow and liquidation
- HS-005 [economic_differential, low] borrow(0) records collateral with principal 0; a second borrow overwrites it and the ETH is lost

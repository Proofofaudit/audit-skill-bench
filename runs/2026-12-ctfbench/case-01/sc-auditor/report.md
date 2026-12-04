# sc-auditor (security-auditor v2.0.0) report: case-01

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: Self-transfer mints tokens (cached balance_to in _transfer)

- Severity: CRITICAL | Confidence: Likely | Category: accounting_entitlement | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 37-49 (_transfer / transfer / transferFrom)
- DA chain: attack=sustained (2), verify=sustained (2); No conflict (sustained/sustained); standard matrix -> verified

`_transfer` reads `balance_from` and `balance_to` before writing either. When `_from == _to`, `balanceOf[_from] = balance_from - _value` is overwritten by `balanceOf[_to] = balance_to + _value`, so a self-transfer increases the caller's balance by `_value`. Any holder can repeat this to create unlimited tokens; `totalSupply` no longer matches the sum of balances.

**Exploit sketch**: transfer(attacker, balanceOf(attacker)) repeated n times

**Numeric example**: 1e18 -> 1024e18 after 10 self-transfers while totalSupply stays 1000e18

**Impact**: Unlimited token creation; attacker can dump inflated balance on any market or drain pools pairing the token.

**Remediation**: Update storage directly (`balanceOf[_from] -= _value; balanceOf[_to] += _value;`) or require `_from != _to`.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

### HS-002: approve() allowance-change race (front-running)

- Severity: LOW | Confidence: Likely | Category: token_integration | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 57-61 (approve)
- DA chain: attack=sustained (-1), verify=sustained (-2); No conflict (sustained/sustained); standard matrix -> verified

`approve` overwrites the allowance. If an owner changes a non-zero allowance, the spender can front-run and spend both the old and new allowance.

**Exploit sketch**: owner approve(spender,50) -> owner approve(spender,10) pending -> spender transferFrom 50 (front-run) -> spender transferFrom 10

**Numeric example**: intended max 10, spent 60

**Impact**: Spender can take old + new allowance.

**Remediation**: Provide increaseAllowance/decreaseAllowance or require setting to 0 first.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 0, 'informational': 10}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - naming-convention: 7 (likely false positive)
  - solc-version: 1 (likely false positive)
  - immutable-states: 2 (likely false positive)

## System Map Summary

- **SimpleToken** (src/Contract.sol): Minimal ERC-20 token with fixed supply minted to deployer; transfer/approve/transferFrom. Roles: none.

Key invariants:
- INV-001 (local): sum(balanceOf) == totalSupply; transfers conserve total balances
- INV-002 (local): A spender can move at most the allowance the owner intends

Hotspots (HUNT, merged and ranked):
- HS-001 [accounting_entitlement, critical] Self-transfer inflates balance: _transfer caches balance_to before writing balance_from
- HS-002 [token_oracle_statefulness, low] approve() overwrites allowance: classic ERC-20 approve front-running race

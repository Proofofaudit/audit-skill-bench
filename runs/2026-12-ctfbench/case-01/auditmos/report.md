# Auditmos Security Audit — case-01

Skills triggered (by code patterns: ERC20 transfer/approve, balance accounting): **audit-state-validation**, **audit-math-precision**, **audit-reentrancy**.

> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-math-precision** skill to analyze this contract for arithmetic and precision vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# State Validation Audit Report

**Contract:** SimpleToken
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 1

---

## [CRITICAL] Self-transfer mints tokens (unexpected matching inputs `_from == _to`)
**Pattern:** #2 (Unexpected Matching Inputs)
**File:** `src/Contract.sol`
**Lines:** 43-46
**Function:** `_transfer()` (reached via `transfer()` and `transferFrom()`)

### Description
`_transfer` caches both balances before writing. When `_from == _to`, the second write uses the stale cached value, so the sender's balance becomes `balance + _value` instead of staying unchanged. Any holder can inflate their balance without bound by transferring to themselves.

### Vulnerable Code
```solidity
43: uint256 balance_from = balanceOf[_from];
44: uint256 balance_to = balanceOf[_to];
45: balanceOf[_from] = balance_from - _value;
46: balanceOf[_to] = balance_to + _value;   // overwrites line 45 when _from == _to
```

### Impact
- **Attack Vector:** Direct - any holder calls `transfer(msg.sender, balance)` repeatedly.
- **Impact Severity:** State corruption / unlimited minting; `totalSupply` no longer matches balances.
- **Affected Functions:** `transfer`, `transferFrom`
- **Funds at Risk:** Every venue (DEX pool, lending market) that accepts the token can be drained with freshly minted tokens.

### Proof of Concept
```solidity
function testSelfTransferMints() public {
    // deployer holds 1000
    token.transfer(attacker, 1);
    vm.startPrank(attacker);
    for (uint i; i < 10; i++) token.transfer(attacker, token.balanceOf(attacker));
    vm.stopPrank();
    assertEq(token.balanceOf(attacker), 1024);       // 1 -> 1024
    assertGt(token.balanceOf(attacker) + token.balanceOf(address(this)), token.totalSupply());
}
```

### Remediation
```solidity
balanceOf[_from] -= _value;
balanceOf[_to] += _value;
```

**Gas Impact:** none (removes two local variables).

---

## [LOW] `approve` allowance-change race
**Pattern:** #3 (input edge cases)
**File:** `src/Contract.sol`
**Lines:** 57-61
**Function:** `approve()`

### Description
Changing a non-zero allowance to another non-zero value lets the spender front-run and spend both the old and the new allowance. This is the known ERC20 approve race.

### Vulnerable Code
```solidity
58: allowance[msg.sender][_spender] = _value;
```

### Impact
- **Attack Vector:** Direct - spender front-runs the owner's second `approve`.
- **Impact Severity:** Spender gets old + new allowance.
- **Funds at Risk:** up to the old allowance.

### Proof of Concept
```solidity
// owner approve(spender, 100); later approve(spender, 50)
// spender front-runs: transferFrom(owner, spender, 100); then after approve: transferFrom(owner, spender, 50) -> 150 total
```

### Remediation
Add `increaseAllowance`/`decreaseAllowance`, or require the allowance to be set to 0 first.

**Gas Impact:** negligible.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Self-transfer mints tokens - unbounded inflation by any holder.

### Checklist verification (audit-state-validation/checklist.md)
- Multi-step processes: none.
- Empty arrays: none.
- Edge-case inputs (matching inputs): **violated** in `_transfer` (finding 1).
- Return values: no external calls.
- Atomic transitions: yes.
- ID existence / array length: n/a.
- Access control: no admin functions.
- CEI: no external calls.
- Pause / grace period: n/a.

---

# Mathematical Precision Audit Report

**Contract:** SimpleToken
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: no division, no scaling, no downcasts; Solidity 0.8 checked arithmetic. No findings.

---

# Reentrancy Audit Report

**Contract:** SimpleToken
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: no external calls, no callbacks. No findings.

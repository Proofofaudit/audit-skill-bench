# Auditmos Security Audit — case-08

Skills triggered (by code patterns: time-based linear release, `balanceOf(address(this))` accounting, multiplication/division): **audit-math-precision**, **audit-staking** (reward/vesting accounting from contract balance), **audit-state-validation**, **audit-reentrancy**.

> I'm using the **audit-math-precision** skill to analyze this contract for arithmetic and precision vulnerabilities...
> I'm using the **audit-staking** skill to analyze this contract for balance-based distribution vulnerabilities...
> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# Mathematical Precision Audit Report

**Contract:** Vesting
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist:
- Multiplication before division: yes (`totalBalance * (block.timestamp - start) / duration`, line 40).
- Rounding to zero: rounds down in favour of the contract; the remainder is released at the end.
- Division by zero: `duration == 0` reaches the `>= start + duration` branch first, and `cliff >= start`, so line 40 never divides by 0.
- Decimals / scaling / downcasts: none.
No findings.

---

# Staking / Distribution Audit Report

**Contract:** Vesting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Balance-based accounting reverts for tokens whose balance can drop (negative rebase / fee on transfer)
**Pattern:** direct-balance accounting
**File:** `src/Contract.sol`
**Lines:** 33-46
**Function:** `vestedAmount()`, `releasableAmount()`, `release()`

### Description
`vestedAmount()` uses `token.balanceOf(address(this)) + released`. If the token's balance falls after a release (negative rebase, transfer-fee taken from the sender), `vestedAmount()` can become smaller than `released`, and `releasableAmount()` underflows and reverts. Release is blocked until the balance recovers. For fee-on-transfer tokens the beneficiary also receives less than `released` records.

### Vulnerable Code
```solidity
34: uint256 totalBalance = token.balanceOf(address(this)) + released;
45: return vestedAmount() - released;
```

### Reward Theft Analysis
No theft; temporary DoS and accounting drift with non-standard tokens only.

### Proof of Concept
Mock token with negative rebase: release half, rebase balance down 60%; `release()` reverts with an arithmetic underflow.

### Remediation
Track the total allocation explicitly or document that only standard ERC20s are supported.

---

# State Validation Audit Report

**Contract:** Vesting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Schedule parameters not validated in the constructor
**Pattern:** #3 (unexpected inputs)
**File:** `src/Contract.sol`
**Lines:** 16-23
**Function:** `constructor`

### Description
`_cliff` may exceed `_duration`, `_duration` may be 0, and `_start` may be far in the future. These configurations lock tokens until an unintended time or release everything at the cliff. The beneficiary is immutable, so a lost or blocklisted beneficiary key locks the tokens forever.

### Vulnerable Code
```solidity
21: cliff = _start + _cliff;
22: duration = _duration;
```

### Impact
- **Impact Severity:** Deployer misconfiguration only (Low per skill criteria).

### Proof of Concept
Deploy with `_cliff = 10 years`, `_duration = 1 year`: nothing releasable for 10 years, then 100% at once.

### Remediation
`require(_duration > 0 && _cliff <= _duration)`.

**Gas Impact:** negligible.

---

# Reentrancy Audit Report

**Contract:** Vesting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `released` is updated (line 29) before `safeTransfer` (line 30); recipient is the fixed beneficiary. No findings.

---

## Summary

No Critical/High/Medium issues found. `release()` is permissionless but always pays the fixed beneficiary, which is intended.

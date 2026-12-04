# SCV Scan report: case-08

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### Balance-based vesting underflows if the token balance shrinks

**File:** `src/Contract.sol` L33-46
**Severity:** Low
**Class:** Inadherence to Standards

**Description:** vestedAmount derives the total from the current token balance plus `released`. With rebasing-down or fee-charging tokens, or any balance reduction, vestedAmount can drop below `released`, so `vestedAmount() - released` reverts and release() is blocked until the balance recovers.

**Code:**
```solidity
return vestedAmount() - released;
```

**Recommendation:** Track the total allocation explicitly, or return 0 when vested <= released; document supported token types.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 0 |
| Medium | 0 |
| Low | 1 |
| Info | 0 |

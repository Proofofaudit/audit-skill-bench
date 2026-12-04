# SCV Scan report: case-01

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### Self-transfer mints tokens: cached recipient balance overwrites the sender debit

**File:** `src/Contract.sol` L35-48
**Severity:** Critical
**Class:** Arithmetic / state corruption (semantic pass)

**Description:** _transfer caches balance_from and balance_to before writing. When _from == _to, balanceOf[_from] is set to balance - value and then overwritten by balanceOf[_to] = balance + value. Any holder can call transfer(self, balance) repeatedly to double their balance each time, minting unlimited tokens without changing totalSupply (also reachable through transferFrom with _from == _to).

**Code:**
```solidity
uint256 balance_from = balanceOf[_from];
uint256 balance_to = balanceOf[_to];
balanceOf[_from] = balance_from - _value;
balanceOf[_to] = balance_to + _value;
```

**Recommendation:** Update storage directly (`balanceOf[_from] -= _value; balanceOf[_to] += _value;`) or reject `_from == _to`.

### ERC20 approve race condition

**File:** `src/Contract.sol` L57-61
**Severity:** Low
**Class:** Transaction-Ordering Dependence

**Description:** approve overwrites an existing allowance. A spender who sees an allowance change in the mempool can front-run it, spend the old allowance and then also spend the new one. No increaseAllowance/decreaseAllowance alternative is provided.

**Code:**
```solidity
allowance[msg.sender][_spender] = _value;
```

**Recommendation:** Add increaseAllowance/decreaseAllowance, or require the allowance to be set to 0 before a new non-zero value.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1 |
| High | 0 |
| Medium | 0 |
| Low | 1 |
| Info | 0 |

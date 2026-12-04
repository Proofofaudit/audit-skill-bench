# SCV Scan report: case-03

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### One reverting transfer in the distribution loop freezes the whole airdrop

**File:** `src/Contract.sol` L36-50
**Severity:** High
**Class:** DoS with (Unexpected) Revert

**Description:** distribute pushes tokens to every participant in one transaction and requires every transfer to succeed. If any participant cannot receive (blocklisted by a USDC/USDT-style token, or a token hook that reverts), the whole call reverts. There is no other way to withdraw, and `distributed` cannot be set otherwise, so the entire token balance is locked permanently.

**Code:**
```solidity
for (uint256 i = 0; i < totalParticipants; i++) {
    require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
}
```

**Recommendation:** Use a pull pattern: record the per-participant amount once and let each participant claim.

### Unbounded participants array makes distribute exceed the block gas limit

**File:** `src/Contract.sol` L27-33, 47-49
**Severity:** Medium
**Class:** DoS with Block Gas Limit

**Description:** register appends to `participants` with no cap, and distribute iterates over all of them in a single transaction with no batching. With enough eligible registrations the loop cannot fit in a block and the tokens are stuck forever.

**Code:**
```solidity
participants.push(msg.sender);
...
for (uint256 i = 0; i < totalParticipants; i++) {
```

**Recommendation:** Cap the number of participants, add paginated distribution, or switch to per-user claims.

### Raw IERC20.transfer return value is required; non-compliant tokens make distribution impossible

**File:** `src/Contract.sol` L48
**Severity:** Medium
**Class:** Inadherence to Standards

**Description:** `require(token.transfer(...))` reverts for tokens that return no bool (e.g. USDT). With such a token distribute can never succeed and all tokens remain locked.

**Code:**
```solidity
require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
```

**Recommendation:** Use OpenZeppelin SafeERC20 `safeTransfer`.

### Division remainder is left locked in the contract

**File:** `src/Contract.sol` L42-45
**Severity:** Low
**Class:** Lack of Precision

**Description:** amountPerParticipant = balance / totalParticipants truncates. The remainder (up to totalParticipants - 1 units), and any tokens sent after distribution, stay in the contract forever because distribute can run only once and there is no sweep function.

**Code:**
```solidity
uint256 amountPerParticipant = balance / totalParticipants;
```

**Recommendation:** Send the remainder to the last participant or add a sweep for leftover tokens.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 2 |
| Low | 1 |
| Info | 0 |

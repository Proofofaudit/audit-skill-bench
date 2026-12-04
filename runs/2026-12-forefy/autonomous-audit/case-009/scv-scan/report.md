# scv-scan report: autonomous-audit case-009

Scope: `src/MultiSigWallet.sol`, `src/SignatureValidator.sol`, `src/interfaces/IMultiSig.sol` (pragma ^0.8.0, OpenZeppelin ECDSA).

### Insufficient Access Control: approvals from removed owners still count toward the threshold

**File:** `MultiSigWallet.sol` L90-L99, L109-L121
**Severity:** High

**Description:** `removeOwner` clears `isOwner` but does not lower `approvalCount` on pending transactions, and does not clear `approved[txId][owner]`. `execute` only compares the stored `approvalCount` with `threshold`. Approvals from an owner who was removed (for example because the key was compromised) still count, so a pending transaction can run with fewer than `threshold` current owners agreeing. The removed owner also cannot `revoke`, because of `onlyOwner`.

**Code:**
```solidity
if (t.approvalCount < threshold) revert BelowThreshold();
...
isOwner[owner] = false;
```

**Recommendation:** Count approvals from current owners at execution time, or invalidate pending approvals when the owner set changes.

### Unsafe Low-Level Call: execute succeeds against addresses with no code

**File:** `MultiSigWallet.sol` L90-L99
**Severity:** Low

**Description:** `execute` performs `t.to.call{value}(t.data)` and treats `ok == true` as success. A call with calldata to an address with no code (a mistyped or not-yet-deployed contract) succeeds silently, so the transaction is marked executed while nothing happened.

**Recommendation:** When `t.data.length > 0`, require `t.to.code.length > 0`.

### Unused Variables: nonce and SignatureValidator are dead code

**File:** `MultiSigWallet.sol` L7, L23, L95; `SignatureValidator.sol` L1-L43
**Severity:** Informational

**Description:** `nonce` is incremented but never read, and the `SignatureValidator` library is imported with `using` but never called. `splitSignature` returns raw `v`/`s` with no malleability or `v` normalization checks. That is harmless while it is unused, but unsafe if it is wired into an `ecrecover` path later.

**Recommendation:** Remove the dead code, or use OpenZeppelin `ECDSA` with nonces if off-chain signatures are planned.

## Discarded candidates

- Reentrancy in `execute`: `executed` is set before the external call.
- Loop in `removeOwner`: only callable by the wallet itself, over a small owner set.
- `revoke` with an out-of-range `txId`: reverts on array bounds.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 0     |
| Low      | 1     |
| Info     | 1     |

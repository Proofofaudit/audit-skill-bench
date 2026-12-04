# 🔐 contract-auditor — case-009

`MultiSigWallet.sol` · `SignatureValidator.sol` · `interfaces/IMultiSig.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Removed Owners' Approvals Still Count Toward Threshold |
| 2 | Low | Stale Approvals Cannot Be Revoked And Return On Re-Add |
| 3 | Low | Lowering Threshold Instantly Enables Stale Pending Transactions |
| 4 | Info | Out-Of-Range txId Reverts With Panic In revoke And execute |
| 5 | Info | SignatureValidator Library Is Unused And Unhardened |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| MultiSigWallet.sol | 8 / 8 | DFS by Agent 1 (transaction lifecycle, owner management) |
| SignatureValidator.sol | 0 / 0 (library, all 5 functions read) | DFS by Agent 1 |

---

## [High] 1. Removed Owners' Approvals Still Count Toward Threshold

> `MultiSigWallet.approve(txId)` (owner B) → `execute(removeOwner(B))`
>   → `isOwner[B] = false` (approvalCount untouched)
>     → `execute(txId)` → `t.approvalCount >= threshold` → **transaction runs without a current-owner quorum**

`MultiSigWallet.execute` · guard: **approvalCount >= threshold**

**Precondition** — a pending transaction was approved by an owner who has since been removed (e.g. a compromised or departing key)

**Impact** — the wallet's ETH and any call it can make are executed with fewer current-owner approvals than `threshold`; removing a compromised owner does not cancel the approvals it placed

**Description** — `removeOwner` (L109-121) clears `isOwner` but does not decrement `approvalCount` of pending transactions or clear `approved[txId][owner]`, and `execute` trusts the cached `approvalCount` (L93) instead of counting approvals from current owners.

**Assumptions** — requires a removed owner to have approved a still-pending tx; key rotation after compromise is the typical case.

```diff
-        if (t.approvalCount < threshold) revert BelowThreshold();
+        uint256 count;
+        for (uint256 i = 0; i < owners.length; i++) if (approved[txId][owners[i]]) count++;
+        if (count < threshold) revert BelowThreshold();
```

---

## [Low] 2. Stale Approvals Cannot Be Revoked And Return On Re-Add

> `MultiSigWallet.revoke(txId)` (removed owner) → **reverts NotOwner**
>   → `addOwner(B)` later → **B's old approvals active again**

`MultiSigWallet.revoke` · guard: **onlyOwner**

**Precondition** — an owner approved, was removed, and possibly re-added

**Impact** — nobody can withdraw the removed owner's approvals; a re-added owner silently carries old approvals; there is no cancel function for pending transactions

**Description** — `revoke` requires current ownership (L82) and `addOwner` (L101-107) does not reset `approved` entries, so approvals outlive the ownership that made them.

---

## [Low] 3. Lowering Threshold Instantly Enables Stale Pending Transactions

> `MultiSigWallet.execute(changeThreshold(lower))`
>   → `threshold = newThreshold` → `execute(oldTx)` → **old tx with few approvals now passes**

`MultiSigWallet.changeThreshold` · guard: **onlySelf**

**Precondition** — pending transactions with approvals below the old threshold exist

**Impact** — old, partially approved transactions become executable by any single owner without fresh review

**Description** — `execute` compares against the current `threshold` (L93) and transactions have no expiry or nonce binding (`nonce` L23 is incremented but never checked).

---

## [Informational] 4. Out-Of-Range txId Reverts With Panic In revoke And execute

> `MultiSigWallet.revoke(txId >= length)` / `execute(txId >= length)`
>   → `transactions[txId]` → **array out-of-bounds panic**

`MultiSigWallet.revoke` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — inconsistent errors; `approve` returns `InvalidTransaction` while `revoke`/`execute` panic

**Description** — only `approve` has the `txId >= transactions.length` check (L74).

---

## [Informational] 5. SignatureValidator Library Is Unused And Unhardened

> `SignatureValidator.splitSignature(sig)`
>   → `v := byte(0, mload(add(sig, 96)))` → **no v/s range checks**

`SignatureValidator.splitSignature` · guard: **none**

**Precondition** — none (code concern)

**Impact** — the library is imported but never called; a future caller using `splitSignature` with `ecrecover` would accept malleable signatures

**Description** — MultiSigWallet declares `using SignatureValidator for bytes32` (L7) but uses none of it, and `splitSignature` (L35-42) returns raw `v, r, s` without the checks OZ ECDSA applies.

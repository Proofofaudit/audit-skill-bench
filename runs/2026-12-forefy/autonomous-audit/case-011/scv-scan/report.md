# scv-scan report: autonomous-audit case-011

Scope: `src/VestedAirdrop.sol`, `src/MerkleLib.sol`, `src/interfaces/` (pragma ^0.8.0).

### Per-window totalAllocation is never enforced on claims

**File:** `VestedAirdrop.sol` L130-L142, L159-L168
**Severity:** Medium

**Description:** `claim` adds to `w.claimed` but never checks it against `w.totalAllocation`. All windows draw from the same token balance. If a window's Merkle tree (plus the 5% acceleration bonuses) adds up to more than `totalAllocation`, its claimants take tokens set aside for other windows. Once `w.claimed > w.totalAllocation`, `revokeWindow` underflows on `w.totalAllocation - w.claimed` and the window can no longer be revoked.

**Code:**
```solidity
windowClaimed[windowId][msg.sender] += amount;
w.claimed += amount;
token.transfer(msg.sender, amount);
```

**Recommendation:** `require(w.claimed + amount <= w.totalAllocation)` and keep each window's balance separate.

### revokeWindow takes tokens that have already vested

**File:** `VestedAirdrop.sol` L159-L168
**Severity:** Medium

**Description:** `revokeWindow` sends the admin everything not yet claimed, including amounts already vested for users who simply had not claimed. After revocation `claim` reverts, so users lose vested tokens. An admin can also front-run a large claim with `revokeWindow`. Revoking a window that was never funded can take tokens belonging to other windows.

**Recommendation:** On revocation, freeze vesting at `block.timestamp` and leave vested amounts claimable. Return only the unvested part.

### Unchecked ERC20 Return Values

**File:** `VestedAirdrop.sol` L140, L165
**Severity:** Medium

**Description:** `token.transfer` results are ignored. With a token that returns `false`, `claim` records the claim and emits `Claimed` even though no tokens moved, and the user's allocation is used up.

**Recommendation:** Use `SafeERC20.safeTransfer`.

### Merkle leaf is not bound to the window

**File:** `MerkleLib.sol` L33-L39; `VestedAirdrop.sol` L134, L153
**Severity:** Low

**Description:** Leaves are `keccak256(abi.encodePacked(account, amount))` with no `windowId`. The `doubleLeafHash` helper that includes `windowId` is never used. If the same tree, or overlapping leaves, are used for two windows, one proof claims in every window.

**Recommendation:** Use `doubleLeafHash(account, windowId, amount)` for leaves.

## Discarded candidates

- Merkle second-preimage: leaves are 52-byte preimages and internal nodes 64-byte, so an internal node cannot pass as a leaf.
- `abi.encodePacked` hash collision: all arguments have fixed size.
- Timestamp dependence: linear vesting over long windows.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 3     |
| Low      | 1     |
| Info     | 0     |

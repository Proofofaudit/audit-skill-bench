# Security Review — VestedAirdrop / MerkleLib

**Scope:** 2 files, 2 contracts (VestedAirdrop.sol, MerkleLib.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 Medium · 1 Low · 1 Info

The protocol is a linearly-vesting merkle airdrop. The admin adds windows (merkle root, start/end, `totalAllocation`), funds the contract with tokens, and eligible accounts claim their linearly-vested share proven by a merkle leaf `keccak256(account, totalAllocation)`. The admin can grant a 5% acceleration bonus to a proven account, or revoke a window and sweep the unclaimed remainder. Tracked totals: per-window `claimed`, per-user `windowClaimed`. The parties shorted by a defect are users with vested-but-unclaimed tokens and, under underfunding, whichever users claim last.

## Systemic observations

`revokeWindow` sweeps on the gross unclaimed figure rather than the unvested remainder, and nothing ties the sum of window allocations to the contract's token balance.

## M-1. `revokeWindow` claws back vested-but-unclaimed tokens from users at any time

**Description:**

`revokeWindow` (VestedAirdrop.sol:142) can be called by the admin at any moment with no time restriction, sets `revoked = true`, and transfers `w.totalAllocation - w.claimed` to the admin. `w.claimed` only counts tokens users have actually pulled, so the swept amount includes every user's already-vested-but-unclaimed balance. A user who has vested 80% of their allocation but not yet claimed loses that 80% the instant the admin revokes, and `claim` then reverts with `WindowRevoked`. Revocation should only reclaim the genuinely-unvested remainder.

Attack path: 1. A window vests over 100 days; at day 80 users have vested 80% but many have not claimed. 2. Admin calls `revokeWindow`; the full unclaimed total (including the vested 80%) goes to the admin. 3. Users can no longer claim anything.

Impact: loss of vested entitlements for passive claimers. Medium (admin-triggered, but an unbounded clawback of earned value). Victim: vested, unclaimed recipients.

**Recommended Mitigation:**

On revoke, compute and retain each account's vested amount (or only sweep the aggregate unvested remainder), and/or restrict revoke to before `startTime`.

**Fix review:**

## M-2. No solvency link between window allocations, claims, and token balance

**Description:**

`claim` increments `w.claimed += amount` and `token.transfer`s without checking `w.claimed <= w.totalAllocation` or that the contract holds enough tokens, and `addWindow` never verifies the contract is funded for the new `totalAllocation` (VestedAirdrop.sol:128-136, 82-90). Multiple windows share one token balance, so an underfunded or over-summed set of windows lets earlier claimers drain the balance and leaves later claimers' `token.transfer` failing. Because the transfer return value is unchecked, a no-revert-on-failure token would mark `windowClaimed`/`w.claimed` as paid while the user receives nothing.

**Recommended Mitigation:**

Track a global funded/allocated total, require the contract balance covers new windows in `addWindow`, cap `w.claimed` at `totalAllocation`, and use `SafeERC20`.

**Fix review:**

## L-1. Claim leaves do not bind `windowId`

**Description:**

`claim` and `accelerateVesting` verify `MerkleLib.leafHash(account, amount)` = `keccak256(account, amount)` (VestedAirdrop.sol:120), which omits `windowId`, even though `MerkleLib.doubleLeafHash(account, windowId, amount)` exists for exactly that binding and is unused. Each window has its own root, so a leaf is normally confined to one window; but if the admin ever reuses the same merkle root across two windows, a single proof becomes valid in both, letting an account claim the allocation twice.

**Recommended Mitigation:**

Use `doubleLeafHash` to bind `windowId` into every leaf.

**Fix review:**

## I-1. `token.transfer` return values are unchecked

**Description:**

`claim` (VestedAirdrop.sol:135) and `revokeWindow` (VestedAirdrop.sol:149) ignore the ERC20 return. With a non-standard token, claimed accounting advances while tokens may not actually move.

**Recommended Mitigation:**

Use `SafeERC20.safeTransfer`.

**Fix review:**

## Unverified leads

- `revokeWindow` — if a window's merkle tree sums to more than `totalAllocation`, `w.claimed` can exceed `totalAllocation` and `totalAllocation - w.claimed` underflows, reverting revoke; depends on admin-built tree contents, not establishable from code.

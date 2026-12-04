# 🔐 contract-auditor — case-011

`MerkleLib.sol` · `VestedAirdrop.sol` · `interfaces/IAirdrop.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Window Budget Not Enforced, Claims Consume Other Windows' Tokens |
| 2 | Low | revokeWindow Confiscates Vested But Unclaimed Tokens |
| 3 | Low | Merkle Leaf Not Bound To Window Id |
| 4 | Low | revokeWindow Underflows After Over-Claim |
| 5 | Low | Unchecked Token Transfer Return Values |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| VestedAirdrop.sol | 5 / 5 | DFS by Agent 1 (windows and claims) |
| MerkleLib.sol | 0 / 0 (library, all 4 functions read) | DFS by Agent 1 |

---

## [Medium] 1. Window Budget Not Enforced, Claims Consume Other Windows' Tokens

> `VestedAirdrop.claim(windowId, totalAllocation, proof)`
>   → `claimable()` (incl. 5% acceleration bonus)
>     → `w.claimed += amount; token.transfer(msg.sender, amount)` → **w.claimed > w.totalAllocation, paid from shared balance**

`VestedAirdrop.claim` · guard: **none**

**Precondition** — the leaves of a window plus acceleration bonuses sum to more than `w.totalAllocation`

**Impact** — the excess is paid out of tokens funded for other windows; the last claimants of those windows cannot claim

**Description** — `claim` never checks `w.claimed + amount <= w.totalAllocation` (L96-99), and `accelerateVesting` adds up to 5% per account on top of the Merkle allocation (L82-84) without reducing any budget, so one window can draw more than its allocation from the shared token balance.

**Assumptions** — assumes windows share one funded balance and bonuses are granted; window totals equal to the leaf sum make any bonus overflow the budget.

```diff
         uint256 amount = claimable(windowId, msg.sender, totalAllocation);
         if (amount == 0) revert NothingToClaim();
+        require(w.claimed + amount <= w.totalAllocation, "window budget exceeded");
```

---

## [Low] 2. revokeWindow Confiscates Vested But Unclaimed Tokens

> `VestedAirdrop.revokeWindow(windowId)`
>   → `token.transfer(admin, totalAllocation - claimed)` → `claim()` reverts `WindowRevoked` → **users lose vested tokens**

`VestedAirdrop.revokeWindow` · guard: **onlyAdmin**

**Precondition** — admin revokes a window after part of it has vested

**Impact** — claimants lose tokens that had already vested to them

**Description** — `revokeWindow` returns everything not yet claimed (L123-125) instead of only the unvested part, and `claim` and `claimable` stop all payouts once `revoked` is set (L77, L92).

---

## [Low] 3. Merkle Leaf Not Bound To Window Id

> `VestedAirdrop.claim(windowB, alloc, proofFromWindowA)`
>   → `MerkleLib.leafHash(msg.sender, alloc)` → **same leaf valid in every window using that tree**

`VestedAirdrop.claim` · guard: **MerkleLib.verify**

**Precondition** — admin reuses a root, or the same (account, amount) pair appears in several windows' trees

**Impact** — one allocation is claimed once per window that shares the leaf

**Description** — `claim` and `accelerateVesting` use `leafHash(account, amount)` (L94, L113) without the window id, while the unused `doubleLeafHash` (MerkleLib L37-39) shows window binding was intended.

---

## [Low] 4. revokeWindow Underflows After Over-Claim

> `VestedAirdrop.revokeWindow(windowId)` with `w.claimed > w.totalAllocation`
>   → `w.totalAllocation - w.claimed` → **panic revert**

`VestedAirdrop.revokeWindow` · guard: **onlyAdmin**

**Precondition** — Finding 1 has occurred

**Impact** — the window can no longer be revoked

**Description** — the subtraction at L123 assumes `claimed <= totalAllocation`, which `claim` does not enforce.

---

## [Low] 5. Unchecked Token Transfer Return Values

> `claim()` / `revokeWindow()`
>   → `token.transfer()` → **false return ignored**

`VestedAirdrop.claim` · guard: **none**

**Precondition** — token returns `false` on failure (e.g. underfunded contract with a non-reverting token)

**Impact** — `windowClaimed` is credited although no tokens arrived; the user cannot claim again

**Description** — return values at L100 and L125 are discarded.

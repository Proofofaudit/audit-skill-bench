# 🔐 contract-auditor — Vesting

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Low | Balance-Derived Vesting Underflows When Token Balance Shrinks |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Vesting (Contract.sol) | 1 / 1 | DFS by Agent 1 (release incl. vestedAmount/releasableAmount) |

---

## [Low] 1. Balance-Derived Vesting Underflows When Token Balance Shrinks

> `Vesting.release()`
>   → `releasableAmount()` → `vestedAmount() - released`
>     → **checked underflow revert while balance + released < released-implied total**

`Vesting.releasableAmount` · guard: **none**

**Precondition** — the vested token's balance can drop without a `release` (negative rebase, admin burn/seizure)

**Impact** — `release` and the view functions revert until the balance recovers, stalling vesting

**Description** — `vestedAmount` recomputes the total from the live balance, so any external balance reduction makes the vested figure fall below `released` and the subtraction reverts.

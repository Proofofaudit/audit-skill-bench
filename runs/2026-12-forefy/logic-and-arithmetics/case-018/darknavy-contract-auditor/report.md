# 🔐 contract-auditor — case-018

`VestingFactory.sol` · `interfaces/IVestingFactory.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Low | Interface createSchedule Makes Unfunded Token-Less Schedules |
| 2 | Low | totalClaimable Ignores Claimable Amounts Of Terminated Schedules |
| 3 | Low | Unvalidated Start Time Vests Immediately Or Overflows |
| 4 | Low | Fee-On-Transfer Token Underfunds Shared Schedules |
| 5 | Low | transferAdmin Accepts Zero Address |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| VestingFactory.sol | 5 / 5 | DFS by Agent 1 (schedules) |

---

## [Low] 1. Interface createSchedule Makes Unfunded Token-Less Schedules

> `VestingFactory.createSchedule(beneficiary, total, ...)`
>   → `_createSchedule(beneficiary, address(0), ...)` → `claim()` → **Claimed event, no transfer**

`VestingFactory.createSchedule` · guard: **onlyAdmin**

**Precondition** — admin uses the `IVestingFactory` entry point

**Impact** — beneficiaries see vesting and `Claimed` events but receive nothing; integrators relying on the interface create worthless schedules

**Description** — `createSchedule` hardcodes `token = address(0)` (L61), which skips funding (L86-88) and payouts (L126-128).

---

## [Low] 2. totalClaimable Ignores Claimable Amounts Of Terminated Schedules

> `VestingFactory.totalClaimable(beneficiary)`
>   → `if (!schedules[id].terminated)` → **vested-but-unclaimed tokens omitted**

`VestingFactory.totalClaimable` · guard: **none**

**Precondition** — a schedule was terminated with vested, unclaimed tokens

**Impact** — beneficiaries and UIs under-report claimable tokens, so they may never claim them

**Description** — `claimable` returns `terminatedVested - claimed` for terminated schedules, but `totalClaimable` (L150-157) skips them.

---

## [Low] 3. Unvalidated Start Time Vests Immediately Or Overflows

> `VestingFactory._createSchedule(..., start, ...)`
>   → `vested()` → `block.timestamp < start + cliff` / `block.timestamp - start` → **past start fully vested; huge start overflows**

`VestingFactory._createSchedule` · guard: **onlyAdmin**

**Precondition** — admin passes a start in the past or near `type(uint256).max`

**Impact** — schedules vest instantly, or `vested`, `claim` and `terminate` revert forever (tokens locked)

**Description** — `start` is stored without bounds (L94) and used in unchecked-by-design additions (L109).

---

## [Low] 4. Fee-On-Transfer Token Underfunds Shared Schedules

> `createScheduleForToken(b, feeToken, total, ...)`
>   → `transferFrom(admin, this, total)` receives less → `schedules[id].total = total` → **last claimant of that token reverts**

`VestingFactory._createSchedule` · guard: **onlyAdmin**

**Precondition** — token charges transfer fees

**Impact** — schedules sharing the token are collectively underfunded

**Description** — the recorded total (L93) is not the amount received (L87).

---

## [Low] 5. transferAdmin Accepts Zero Address

> `VestingFactory.transferAdmin(address(0))` → **create/terminate disabled forever**

`VestingFactory.transferAdmin` · guard: **onlyAdmin**

**Precondition** — admin error

**Impact** — unvested tokens of active schedules can no longer be recovered by termination

**Description** — no zero-address check at L159-162.

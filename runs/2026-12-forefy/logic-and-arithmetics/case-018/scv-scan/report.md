# scv-scan report: logic-and-arithmetics case-018

Scope: `src/VestingFactory.sol`, `src/interfaces/IVestingFactory.sol` (pragma ^0.8.0).

### createSchedule creates unfunded schedules (token = address(0))

**File:** `VestingFactory.sol` L54-L62, L86-L88, L119-L130
**Severity:** Medium

**Description:** The interface function `createSchedule` always uses `token = address(0)` and pulls no tokens. `claim` then raises `claimed` and emits `Claimed` without transferring anything, and `terminate` returns nothing. Beneficiaries and integrators that read `vested`/`claimable` and the `Claimed` event see a vesting grant that is never paid.

**Recommendation:** Require a non-zero token and fund every schedule, or remove `createSchedule`.

### totalClaimable excludes terminated schedules that still have claimable vested amounts

**File:** `VestingFactory.sol` L150-L157
**Severity:** Low

**Description:** After termination, `terminatedVested - claimed` can still be claimed through `claim`, but `totalClaimable` skips terminated schedules and reports less than the beneficiary is owed.

**Recommendation:** Include terminated schedules (since `vested` already returns `terminatedVested`).

### Schedule start is not validated

**File:** `VestingFactory.sol` L75-L103
**Severity:** Low

**Description:** `start` can be far in the past (the schedule is fully vested at once) or so large that `s.start + s.cliff` overflows, which makes `vested`, `claim` and `terminate` revert for that schedule forever and locks the funded tokens.

**Recommendation:** Bound `start` (for example `start >= block.timestamp - X` and `start <= block.timestamp + Y`).

### transferAdmin without zero-address check or two-step

**File:** `VestingFactory.sol` L159-L162
**Severity:** Low

**Description:** A mistaken `transferAdmin(address(0))` permanently disables schedule creation and termination.

## Discarded candidates

- Underflow in `claimable`: `vested >= claimed` always holds, because termination freezes the current vested amount.
- Precision: multiplication happens before division in `vested`.
- `totalClaimable` loop: view-only, and only the admin can add entries.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 1     |
| Low      | 3     |
| Info     | 0     |

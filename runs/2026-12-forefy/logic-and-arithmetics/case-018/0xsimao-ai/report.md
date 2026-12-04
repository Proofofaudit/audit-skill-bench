# Security Review — VestingFactory

**Scope:** 2 files, 1 contract (VestingFactory.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 1 Medium · 2 Low · 1 Info

`VestingFactory` manages multiple linear-with-cliff vesting schedules per beneficiary. `createScheduleForToken` funds a schedule by pulling `total` of a named ERC20; the IVestingFactory `createSchedule` variant creates a schedule with `token == address(0)`. Beneficiaries claim their vested-minus-claimed amount; the admin can terminate, returning the unvested remainder and freezing the vested figure. Tracked state: per-schedule `total`/`claimed`/`terminatedVested`. The vesting arithmetic and per-token solvency reconcile; the defects are a funding-less schedule variant and admin-key hygiene.

The linear accrual, cliff gate, claim, and terminate accounting were walked end to end against the solvency invariant `Σ(vested - claimed) <= token balance` per token, and no fund-loss desync was found.

## M-1. `createSchedule` creates an unfunded (`token == address(0)`) schedule that pays nothing

**Description:**

The interface `createSchedule` routes to `_createSchedule(..., address(0), ...)` (VestingFactory.sol:? createSchedule), creating a schedule whose `token` is the zero address. `_createSchedule` skips the funding `transferFrom` when `token == address(0)`, and `claim` skips the payout `transfer` for such schedules while still advancing `s.claimed` (VestingFactory.sol:? claim). If an admin uses `createSchedule` (the primary interface method) intending a real token grant, the beneficiary's `claimable` is consumed over time but they receive nothing, and `terminate` returns nothing. The funded path (`createScheduleForToken`) is the correct sibling.

**Recommended Mitigation:**

Remove the token-less `createSchedule`, or require `token != address(0)` so every schedule is funded.

**Fix review:**

## L-1. `transferAdmin` has no zero-address check

**Description:**

`transferAdmin` (VestingFactory.sol:? transferAdmin) sets `admin` with no non-zero validation; a zero transfer permanently removes `createSchedule*` and `terminate` powers.

**Recommended Mitigation:**

Require `newAdmin != address(0)` (consider two-step transfer).

**Fix review:**

## L-2. Unbounded per-beneficiary schedule loop

**Description:**

`totalClaimable` iterates `beneficiarySchedules[beneficiary]` (VestingFactory.sol:? totalClaimable), which grows one entry per schedule and is never pruned, so the view becomes gas-heavy for a beneficiary with many schedules. View-only.

**Recommended Mitigation:**

Paginate or cap, or compute off-chain.

**Fix review:**

## I-1. Vesting/claim/terminate accounting reconciles

**Description:**

For funded schedules the cliff gate, linear accrual (`total * elapsed / duration`), claim, and terminate (returning `total - vestedNow`, freezing `terminatedVested`) conserve `total` across every ordering tested; no over-claim or insolvency path was found.

**Recommended Mitigation:**

None for this item.

**Fix review:**

## Unverified leads

- `start` is caller-supplied and may be in the past or future; the `block.timestamp < start + cliff` guard prevents underflow, and no manipulation beyond the admin's own choice was established.

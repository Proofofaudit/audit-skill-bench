# Security Review — Vesting (case-08)

**Scope:** 1 file, 1 contract (`Vesting`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 0 Medium · 2 Low · 1 Info

A single-beneficiary linear token vesting. `vestedAmount()` is computed over `token.balanceOf(address(this)) + released` and ramps linearly from `start` to `start + duration`, gated by a `cliff`; `release()` transfers the newly-vested portion to the fixed beneficiary and increments `released`. The accounting is internally consistent — each release moves value out and adds the same amount to `released`, so `balanceOf + released` is invariant across releases and `releasableAmount` cannot underflow. The soft spot is that the schedule is driven by the live balance rather than a recorded total allocation.

## Money map (summary)

- Assets: the vesting ERC-20 held by the contract.
- Tracked totals: `released` (+ only). The schedule base `totalBalance = balanceOf(this) + released` is a derived live read, not a stored allocation.
- Invariant: `vestedAmount` monotonic non-decreasing in time; `releasableAmount = vestedAmount - released >= 0` (holds: after release, `balanceOf` drops by `unreleased` while `released` rises by the same, so `totalBalance` is unchanged and `vestedAmount` never drops below `released`).
- Lifecycle: `fund → (cliff) → release repeatedly → fully vested at start+duration`.
- Cohort: the single beneficiary; no competing claimants, so no last-out shortfall.

## Findings

### L-1. Schedule uses live balance, so tokens funded after `start` become instantly part-vested

**Description:**

`vestedAmount()` bases the ramp on `token.balanceOf(address(this)) + released`, evaluated against `(block.timestamp - start)`. Any tokens sent to the contract after `start` are treated as if they had been vesting since `start`, so a late top-up is immediately releasable up to the elapsed fraction rather than vesting from when it arrived. If the contract is funded in tranches (or anyone donates tokens), the beneficiary can withdraw a chunk of a fresh deposit at once, contrary to a per-deposit linear schedule. Impact is confined to the beneficiary vs. the funder's intent (no third-party theft), hence Low.

**Recommended Mitigation:**

Record the total allocation once (e.g. a stored `totalAllocation` set at funding) and base `vestedAmount` on that fixed figure instead of the live balance, so later transfers do not retroactively vest.

**Fix review:**

### L-2. Donated tokens accelerate/inflate the beneficiary's claim with no recovery path

**Description:**

Because the base is a live balance read, anyone can `transfer` tokens to the contract and they become vestable by the beneficiary; there is no sweep or accounting separation. This is a benign direction (it only ever benefits the beneficiary) but it means stray tokens cannot be recovered and the schedule is externally perturbable.

**Recommended Mitigation:**

Track the intended allocation explicitly and ignore/segregate any balance in excess of it.

**Fix review:**

### I-1. No revoke, no zero-duration guard

**Description:**

There is no owner revoke path (fine if irrevocable vesting is intended) and no explicit guard against `duration == 0` (which would divide by zero in the linear branch, though `start + duration == start` makes the fully-vested branch catch most timestamps). Reported for completeness.

**Recommended Mitigation:**

`require(duration > 0)` in the constructor; document irrevocability.

**Fix review:**

## Unverified leads

None — the vesting arithmetic is internally consistent and no cross-user accounting exists.

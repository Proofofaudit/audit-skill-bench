# Security Review — VestingVault / GrantScheduler

**Scope:** 3 files, 2 contracts (VestingVault.sol, GrantScheduler.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 0 Medium · 2 Low · 2 Info

`VestingVault` holds ERC20 grants that vest linearly from `start` over `duration`, gated by a `cliff`, with per-beneficiary claim tracking. The admin funds each grant on creation (`transferFrom`), can revoke (returning the unvested remainder and freezing the beneficiary's vested amount), and can accelerate by shortening `duration`. `GrantScheduler` is a separate admin ledger of planned grants. Tracked totals: per-grant `total`/`claimed`/`revokedVested`. The solvency invariant `Σ(vested - claimed) <= token balance` holds because every grant is pre-funded and revoke returns only the unvested part.

The vesting arithmetic was worked end to end (cliff gate, linear accrual, revoke freeze, acceleration, and the Last-User-Out unwind) and no fund-loss desync was found; the grant math and revoke/claim accounting reconcile to `total`. The findings below are a disconnected helper contract and admin-key hygiene.

## L-1. `GrantScheduler` is disconnected from `VestingVault`

**Description:**

`GrantScheduler.scheduleGrant`/`markExecuted` only append to and flag an internal array; they never call `VestingVault.createGrant` and move no funds (GrantScheduler.sol:33-50). Scheduling a grant therefore has no on-chain effect on vesting, and `markExecuted` is a manual flag the admin can set independently of whether a grant was actually created. The two contracts that look like a pipeline are not wired together.

**Recommended Mitigation:**

Have `GrantScheduler` call `VestingVault.createGrant` on execution (and grant it the admin role), or document that the scheduler is an off-chain-style ledger only.

**Fix review:**

## L-2. `transferAdmin` has no zero-address check in either contract

**Description:**

`VestingVault.transferAdmin` (VestingVault.sol:150) and `GrantScheduler.transferAdmin` (GrantScheduler.sol:66) set `admin` with no non-zero validation. Transferring to `address(0)` permanently removes the ability to `createGrant`, `revokeGrant`, and `accelerate` (and to schedule), stranding those controls; `GrantScheduler.transferAdmin` also emits no event.

**Recommended Mitigation:**

Require `newAdmin != address(0)` (consider two-step transfer) and emit on change.

**Fix review:**

## I-1. One grant per beneficiary

**Description:**

`createGrant` reverts with `GrantExists` if `grants[beneficiary].total != 0` (VestingVault.sol:? createGrant), so a beneficiary can never receive a second grant even after the first fully vests or is revoked (the struct is never cleared). This may be intended but limits reuse.

**Recommended Mitigation:**

Allow a new grant once the prior one is fully claimed/revoked, or support multiple grants per beneficiary.

**Fix review:**

## I-2. `accelerate` does not re-validate against `cliff`

**Description:**

`accelerate` only requires `newDuration < g.duration` (VestingVault.sol:131), not `newDuration > g.cliff`. Setting `newDuration <= cliff` makes the grant fully vest the instant the cliff passes. This is admin-initiated and favorable to the beneficiary, so it is informational.

**Recommended Mitigation:**

If a post-cliff vesting tail is required, enforce `newDuration > g.cliff`.

**Fix review:**

## Unverified leads

- None of substance; the vesting/claim/revoke accounting reconciles to `total` in every ordering tested.

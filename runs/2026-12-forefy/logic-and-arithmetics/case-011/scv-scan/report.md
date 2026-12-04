# scv-scan report: logic-and-arithmetics case-011

Scope: `src/VestingVault.sol`, `src/GrantScheduler.sol`, `src/interfaces/IVesting.sol` (pragma ^0.8.0).

### Requirement Violation: accelerate does not keep duration > cliff and allows instant full vesting

**File:** `VestingVault.sol` L169-L176, L135-L143
**Severity:** Medium

**Description:** `createGrant` enforces `duration > cliff`, but `accelerate` only requires `newDuration < g.duration`. `newDuration` can be 0, or below the cliff or the time already elapsed, so the whole grant becomes claimable as soon as the cliff passes. An `elapsed >= duration` jump makes linear vesting meaningless. This invariant break is irreversible, and a compromised or careless admin call has no lower bound.

**Code:**
```solidity
require(newDuration < g.duration, "must shorten duration");
g.duration = newDuration;
```

**Recommendation:** Require `newDuration > g.cliff` (and `>= elapsed` if acceleration should not vest instantly).

### Revoked beneficiaries can never receive a new grant

**File:** `VestingVault.sol` L121-L133, L155-L167
**Severity:** Low

**Description:** `revokeGrant` keeps `g.total`, and `createGrant` reverts with `GrantExists` whenever `total != 0`. A revoked (or fully vested and claimed) beneficiary is blocked from any future grant.

**Recommendation:** Allow a new grant once the old one is revoked and fully claimed, or key grants by ID.

### GrantScheduler is not connected to VestingVault

**File:** `GrantScheduler.sol` L33-L49
**Severity:** Low

**Description:** `markExecuted` only flips a flag. No grant is created, and nothing checks that `VestingVault` has a matching grant. A scheduled grant can be marked executed without ever being funded, and cliff/duration are never validated.

**Recommendation:** Execute through `VestingVault.createGrant`, or validate parameters at schedule time.

### Insufficient Access Control: transferAdmin has no zero-address check or two-step process

**File:** `VestingVault.sol` L197-L200; `GrantScheduler.sol` L67-L69
**Severity:** Low

**Description:** Admin can be set to `address(0)` or a mistyped address. In `VestingVault` that permanently disables `createGrant`, `revokeGrant` and `accelerate`. `GrantScheduler.transferAdmin` does not emit an event either.

**Recommendation:** Validate the address and use a two-step transfer.

## Discarded candidates

- Underflow in `claim`/`claimable`: `vested` never drops below `claimed` (revocation freezes at the current vested amount, and acceleration only increases it).
- Precision in `total * elapsed / duration`: multiplication happens before division.
- Unbounded loop in `getPendingGrants`: view-only, and only the admin can add entries.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 1     |
| Low      | 3     |
| Info     | 0     |

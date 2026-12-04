# QuillShield BSA Audit — logic-and-arithmetics case-011

Scope: `VestingVault.sol`, `GrantScheduler.sol`, `interfaces/IVesting.sol`
Layers used: state-invariant (vesting monotonicity / conservation), semantic-guard, input-arithmetic, external-call. Oracle, proxy, signature, reentrancy, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: VestingVault
Type: Token vesting -> ETE Yes, ACTE Yes, SITE Yes
States: per grant {pre-cliff, vesting, fully vested, revoked}
Key Invariants:
  - claimed <= vested <= total
  - vested is monotonic in time and follows the cliff/duration schedule set at creation
  - token balance >= Σ (total - claimed) of non-revoked + Σ (revokedVested - claimed) of revoked
Privileged Roles: admin (create, revoke, accelerate, transferAdmin)
Value Entry/Exit Points: createGrant (in), claim, revokeGrant (out)

Contract: GrantScheduler
Type: Utility (off-chain schedule list) -> ACTE Lite, SITE Lite
```

## Invariant analysis

| Invariant | Function | Status |
|---|---|---|
| schedule cliff < duration | accelerate | not re-checked (newDuration can be <= cliff or 0) |
| one grant per beneficiary lifetime | revokeGrant | revoked grant blocks any new grant |
| scheduled == created | GrantScheduler.markExecuted | no link to VestingVault |

## Findings

### [F-1] `accelerate` accepts any shorter duration, including values at or below the cliff or 0
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: VestingVault.sol#L99-L106, accelerate()
Root Cause: Only `newDuration < g.duration` is checked; `createGrant` requires `duration > cliff`, but `accelerate` does not. With `newDuration <= elapsed` the whole grant vests at once; with `newDuration <= cliff` the linear phase disappears and the full grant unlocks at the cliff.
Exploit: admin (or compromised key) calls `accelerate(b, 1)` → the beneficiary claims `total` right away.
Impact: The vesting schedule gives no protection against admin key misuse; it is an instant unlock lever.
Fix: require `newDuration > g.cliff` and `newDuration >= block.timestamp - g.start`, or bound the change.

### [F-2] Revoked beneficiaries can never receive a new grant
Severity: Low  |  Confidence: 20%
Location: VestingVault.sol#L57, #L85-L97
Root Cause: `GrantExists` checks `total != 0`; revocation keeps `total`, so the address is locked out forever (also after a full claim).
Fix: allow a new grant when the old one is revoked and fully claimed.

### [F-3] `GrantScheduler` is not connected to `VestingVault`; `markExecuted` creates nothing
Severity: Low  |  Confidence: 15%
Location: GrantScheduler.sol#L33-L49
Root Cause: Scheduled grants are bookkeeping only; "executed" can be set without any grant being created, and parameters are never validated (duration > cliff, total > 0).
Fix: have the scheduler call `createGrant`, or validate and document.

### [F-4] `transferAdmin` has no zero-address check in both contracts
Severity: Low  |  Confidence: 15%
Location: VestingVault.sol#L127-L130; GrantScheduler.sol#L67-L69
Root Cause: Setting `address(0)` permanently disables create/revoke/accelerate.
Fix: zero check and two-step transfer.

### [F-5] Grant start is always `block.timestamp` of creation
Severity: Info  |  Confidence: 10%
Location: VestingVault.sol#L61
Root Cause: No custom start; batch creation at different times shifts schedules.

### [F-6] Unbounded `scheduledGrants` loop in `getPendingGrants`
Severity: Info  |  Confidence: 10%
Location: GrantScheduler.sol#L51-L61

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | accelerate below cliff / to zero | Medium |
| F-2 | Revoked address locked out | Low |
| F-3 | Scheduler disconnected | Low |
| F-4 | transferAdmin zero address | Low |
| F-5 | Fixed start time | Info |
| F-6 | Unbounded loop | Info |

No Critical/High findings, so no PoC generated (per skill rules).

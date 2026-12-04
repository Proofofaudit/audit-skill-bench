# QuillShield BSA Audit — logic-and-arithmetics case-018

Scope: `VestingFactory.sol`, `interfaces/IVestingFactory.sol`
Layers used: state-invariant (conservation per token), input-arithmetic, semantic-guard, external-call. Oracle, proxy, signature, reentrancy, DoS (loop is view only): N/A.

## Phase 1: Behavioral Decomposition

```
Contract: VestingFactory
Type: Token vesting (multi-schedule, multi-token) -> ETE Yes, ACTE Yes, SITE Yes
States: per schedule {pre-cliff, vesting, vested, terminated}
Key Invariants:
  - claimed <= vested <= total
  - Σ_token (total - claimed - returned) <= token balance held
  - a claim transfers the vested tokens to the beneficiary
Privileged Roles: admin (create, terminate, transferAdmin)
Value Entry/Exit Points: createScheduleForToken (in), claim, terminate (out)
```

## Findings

### [F-1] `createSchedule` creates unfunded schedules with `token = address(0)`: claims succeed and transfer nothing
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: VestingFactory.sol#L54-L62 createSchedule(); #L86-L88; #L119-L130 claim()
Root Cause: The interface entry point always passes `token = address(0)`; no tokens are pulled, and `claim` skips the transfer for that case while still incrementing `claimed` and emitting `Claimed`.
Impact: Beneficiaries of schedules created via the standard interface never receive anything, while events and `claimed` show the grant as paid.
Fix: require a token (or native ETH handling with `msg.value == total`) and revert on `token == address(0)`.

### [F-2] Schedule `start` is not validated: past start dates skip the cliff and vest instantly
Severity: Low  |  Confidence: 20%
Location: VestingFactory.sol#L75-L103, _createSchedule()
Root Cause: Any `start` is accepted; `start + duration < now` makes the full total claimable at creation; a far-future start locks funds.
Fix: require `start >= block.timestamp` (or a bounded back-date).

### [F-3] `totalClaimable` omits terminated schedules that still have vested, unclaimed tokens
Severity: Low  |  Confidence: 20%
Location: VestingFactory.sol#L150-L157
Root Cause: Terminated schedules keep `terminatedVested` claimable via `claim`, but the view skips them.
Fix: include terminated schedules.

### [F-4] Fee-on-transfer tokens: schedules are credited with nominal `total`, last claims of that token revert
Severity: Low  |  Confidence: 15%
Location: VestingFactory.sol#L87
Root Cause: No balance-delta check; schedules share one balance per token.
Fix: credit the received amount.

### [F-5] No zero-address checks for `beneficiary` and `transferAdmin`
Severity: Low  |  Confidence: 10%
Location: VestingFactory.sol#L75-L101, #L159-L162

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Unfunded address(0) schedules | Medium |
| F-2 | Unvalidated start | Low |
| F-3 | totalClaimable skips terminated | Low |
| F-4 | Fee-on-transfer | Low |
| F-5 | Zero addresses | Low |

No Critical/High findings, so no PoC generated (per skill rules).

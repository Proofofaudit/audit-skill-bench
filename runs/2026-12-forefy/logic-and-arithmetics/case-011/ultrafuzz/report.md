# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| L-01 | [[L-01] - accelerate can set the duration at or below the cliff, so the whole grant vests the moment the cliff passes](#l-01---accelerate-can-set-the-duration-at-or-below-the-cliff-so-the-whole-grant-vests-the-moment-the-cliff-passes) |
| L-02 | [[L-02] - GrantScheduler is not connected to VestingVault, so marking a grant executed creates nothing](#l-02---grantscheduler-is-not-connected-to-vestingvault-so-marking-a-grant-executed-creates-nothing) |
| L-03 | [[L-03] - A beneficiary can only ever hold one grant, even after it is revoked or fully claimed](#l-03---a-beneficiary-can-only-ever-hold-one-grant-even-after-it-is-revoked-or-fully-claimed) |

The report contains 3 issues, with severity distribution 0 high, 0 medium, and 3 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-011`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 30s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [L-01] - accelerate can set the duration at or below the cliff, so the whole grant vests the moment the cliff passes

createGrant enforces `duration > cliff`, but accelerate only requires `newDuration < g.duration`. With newDuration <= cliff (including 0), vested returns 0 before the cliff and then jumps straight to the full total, skipping linear vesting; with newDuration below the elapsed time the full total vests immediately. The invariant enforced at creation is not kept.

### Severity

- **Impact**: Low: Only the admin can trigger it; the schedule invariant is broken.
- **Likelihood**: Medium: Any acceleration with a short new duration.
- **Source nodes**: `dynamic:threat:vesting:accelerate-bypasses-cliff`
- **Location**: `VestingVault.sol` lines 65-73, 99-106, `accelerate, vested`

### Proof of Concept

1. Grant: total 1000, cliff 100 days, duration 400 days.
2. Admin calls accelerate(beneficiary, 50 days).
3. At day 100 the beneficiary claims all 1000.

### Remediation

Require `newDuration > g.cliff` in accelerate (and decide whether elapsed time should bound it).

## [L-02] - GrantScheduler is not connected to VestingVault, so marking a grant executed creates nothing

GrantScheduler records grants and lets the admin mark them executed, but it never calls VestingVault.createGrant and VestingVault never reads it. A grant can be marked executed without being funded or created, and getPendingGrants then hides it, so beneficiaries can lose a scheduled grant without any on-chain trace of the mismatch.

### Severity

- **Impact**: Low: Bookkeeping mismatch; no tokens move.
- **Likelihood**: Medium: Any manual execution step.
- **Source nodes**: `dynamic:threat:scheduler:not-linked`
- **Location**: `GrantScheduler.sol` lines 33-49, `scheduleGrant, markExecuted`

### Proof of Concept

1. Admin schedules a grant for Alice and calls markExecuted.
2. VestingVault has no grant for Alice.

### Remediation

Create the vesting grant inside markExecuted (or remove the scheduler).

## [L-03] - A beneficiary can only ever hold one grant, even after it is revoked or fully claimed

createGrant reverts with GrantExists whenever `grants[beneficiary].total != 0`, and grants are never cleared after revocation or full claim. A second grant for the same address is impossible, and GrantScheduler can schedule several grants for one beneficiary that can never all be created.

### Severity

- **Impact**: Low: Functional limitation; no loss.
- **Likelihood**: Medium: Common for top-up grants.
- **Source nodes**: `dynamic:threat:vesting:one-grant-per-beneficiary`
- **Location**: `VestingVault.sol` lines 51-63, `createGrant`

### Proof of Concept

1. Alice's grant is fully claimed.
2. Admin calls createGrant(alice, ...): reverts with GrantExists.

### Remediation

Key grants by id, or allow re-creation once a grant is revoked and fully claimed.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| transferAdmin accepts the zero address | `defensive-hardening` | Admin input mistake; Low at most. |

## Goal search coverage

- `dynamic:threat:vesting:accelerate-bypasses-cliff`: 1 finding (promoted)
- `dynamic:threat:scheduler:not-linked`: 1 finding (promoted)
- `dynamic:threat:vesting:one-grant-per-beneficiary`: 1 finding (promoted)
- `dynamic:threat:vesting:revoke-math`: no finding (vested at revocation stays claimable; returned = total - vested)
- `dynamic:threat:config:admin-zero-address`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

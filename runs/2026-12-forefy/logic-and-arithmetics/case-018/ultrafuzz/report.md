# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - createSchedule records token = address(0), so its schedules are unfunded and claims transfer nothing](#m-01---createschedule-records-token--address0-so-its-schedules-are-unfunded-and-claims-transfer-nothing) |
| L-01 | [[L-01] - start is not validated, so a schedule can begin in the past and vest instantly or bypass the cliff](#l-01---start-is-not-validated-so-a-schedule-can-begin-in-the-past-and-vest-instantly-or-bypass-the-cliff) |
| L-02 | [[L-02] - totalClaimable skips terminated schedules although their vested amount is still claimable](#l-02---totalclaimable-skips-terminated-schedules-although-their-vested-amount-is-still-claimable) |

The report contains 3 issues, with severity distribution 0 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-018`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 30s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [M-01] - createSchedule records token = address(0), so its schedules are unfunded and claims transfer nothing

The interface function createSchedule calls _createSchedule with `token = address(0)`. No tokens are pulled at creation, and claim and terminate skip the transfer when token is address(0) while still increasing `claimed` and emitting Claimed. Beneficiaries of such schedules see vesting progress and successful claims but never receive any tokens.

### Severity

- **Impact**: Medium: Beneficiaries receive nothing for their vested allocation while the contract reports successful claims.
- **Likelihood**: High: Every schedule created through the IVestingFactory entry point.
- **Source nodes**: `dynamic:threat:funding:zero-token-schedule`
- **Location**: `VestingFactory.sol` lines 54-62, 86-88, 119-130, `createSchedule, claim, terminate`

### Proof of Concept

1. Admin calls createSchedule(alice, 1000, now, 0, 100 days).
2. After 100 days Alice calls claim: claimed = 1000, Claimed is emitted, Alice receives no tokens.

### Remediation

Remove the tokenless createSchedule or require a non-zero token and fund it.

## [L-01] - start is not validated, so a schedule can begin in the past and vest instantly or bypass the cliff

_createSchedule accepts any start. A start far in the past makes the cliff and duration already elapsed, so the full total is claimable immediately; a start far in the future locks tokens without bound. The cliff and duration checks therefore do not guarantee any vesting period.

### Severity

- **Impact**: Low: Admin-only configuration; schedule guarantees are not enforced.
- **Likelihood**: Medium: Any schedule created with a back-dated start.
- **Source nodes**: `dynamic:threat:schedule:start-in-past`
- **Location**: `VestingFactory.sol` lines 75-103, 105-113, `_createSchedule, vested`

### Proof of Concept

1. Admin creates a schedule with start = 0, cliff 365 days, duration 4 years.
2. Beneficiary claims the whole total immediately.

### Remediation

Require `start >= block.timestamp` (or a bounded back-dating window).

## [L-02] - totalClaimable skips terminated schedules although their vested amount is still claimable

After terminate, the beneficiary can still claim `terminatedVested - claimed`, but totalClaimable excludes terminated schedules, so beneficiaries and front-ends are told nothing is left to claim.

### Severity

- **Impact**: Low: View-only under-reporting.
- **Likelihood**: Medium: Every terminated schedule with unclaimed vested tokens.
- **Source nodes**: `dynamic:threat:view:total-claimable-terminated`
- **Location**: `VestingFactory.sol` lines 150-157, `totalClaimable`

### Proof of Concept

1. Schedule is terminated with 400 vested and 0 claimed.
2. totalClaimable returns 0; claim(id) still pays 400.

### Remediation

Include terminated schedules in totalClaimable.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| transferAdmin accepts the zero address | `defensive-hardening` | Admin input mistake; Low at most. |

## Goal search coverage

- `dynamic:threat:funding:zero-token-schedule`: 1 finding (promoted)
- `dynamic:threat:schedule:start-in-past`: 1 finding (promoted)
- `dynamic:threat:view:total-claimable-terminated`: 1 finding (promoted)
- `dynamic:threat:termination:vested-math`: no finding (vested at termination remains claimable; returned = total - vested)
- `dynamic:threat:config:admin-zero-address`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Approvals of removed owners still count toward the threshold](#h-01---approvals-of-removed-owners-still-count-toward-the-threshold) |
| L-01 | [[L-01] - Any single owner can execute once threshold is met, at a time of its choosing, with no expiry](#l-01---any-single-owner-can-execute-once-threshold-is-met-at-a-time-of-its-choosing-with-no-expiry) |

The report contains 2 issues, with severity distribution 1 high, 0 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-009`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 17s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Approvals of removed owners still count toward the threshold

removeOwner clears isOwner but does not clear `approved[txId][owner]` or decrement `approvalCount` on pending transactions. execute compares the stored approvalCount with threshold, so approvals from owners who were removed (for example because their key was compromised) still authorize execution, and the removed owner can no longer revoke them. If the address is re-added later its old approvals are also still set, so it cannot approve again but its stale approval counts.

### Severity

- **Impact**: High: A transaction can execute with fewer than threshold current owners approving, moving wallet funds.
- **Likelihood**: Medium: Requires a pending transaction approved by an owner that is later removed.
- **Source nodes**: `dynamic:threat:governance:removed-owner-approvals`
- **Location**: `MultiSigWallet.sol` lines 73-99, 109-121, `removeOwner, execute`

### Proof of Concept

1. 2-of-3 wallet: compromised Owner C submits and approves a drain transaction.
2. Owners A and B remove C (and lower threshold or keep 2).
3. Owner A approves something else by mistake, or with threshold 2 only one more approval is needed: B or A approves, and C's stale approval completes the threshold; the drain executes.

### Remediation

Count approvals at execution time by iterating current owners (as Gnosis Safe does), or invalidate pending transactions when the owner set changes.

## [L-01] - Any single owner can execute once threshold is met, at a time of its choosing, with no expiry

Approved transactions never expire and are not bound to the nonce. A transaction approved long ago (for example a payment whose context changed) can be executed by any one owner at any later time, as long as the approvals were not revoked. The `nonce` counter is incremented but never used.

### Severity

- **Impact**: Medium: Stale but still-approved transactions can move funds unexpectedly.
- **Likelihood**: Low: Requires owners to leave outdated approvals in place.
- **Source nodes**: `goal-roaming`
- **Location**: `MultiSigWallet.sol` lines 90-99, `execute`

### Proof of Concept

1. Owners approve a payment to Vendor but decide not to pay and forget to revoke.
2. Months later one owner executes it.

### Remediation

Add an expiry or bind approvals to a nonce/owner-set version.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| SignatureValidator helpers are unused and splitSignature does not validate v or s | `defensive-hardening` | The library is not called by MultiSigWallet; no reachable production path. |
| revoke does not check txId bounds | `false-positive` | Out-of-range txId reverts with an array panic; no state change is possible. |

## Goal search coverage

- `dynamic:threat:governance:removed-owner-approvals`: 1 finding (promoted)
- `dynamic:threat:governance:readded-owner-stale-approval`: folded into the removed-owner finding (dedupe)
- `dynamic:threat:signature:unused-validator`: 1 candidate (demoted)
- `dynamic:threat:governance:revoke-bounds`: 1 candidate (demoted)
- `goal-roaming`: 1 finding (promoted)

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| L-01 | [[L-01] - Window claims are not capped by totalAllocation, so one window can consume other windows' tokens and make revokeWindow revert](#l-01---window-claims-are-not-capped-by-totalallocation-so-one-window-can-consume-other-windows-tokens-and-make-revokewindow-revert) |
| L-02 | [[L-02] - revokeWindow sends vested but unclaimed tokens to the admin and makes them unclaimable](#l-02---revokewindow-sends-vested-but-unclaimed-tokens-to-the-admin-and-makes-them-unclaimable) |
| L-03 | [[L-03] - Token transfer return values are ignored in claim and revokeWindow](#l-03---token-transfer-return-values-are-ignored-in-claim-and-revokewindow) |

The report contains 3 issues, with severity distribution 0 high, 0 medium, and 3 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-011`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 29s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [L-01] - Window claims are not capped by totalAllocation, so one window can consume other windows' tokens and make revokeWindow revert

claim adds to `w.claimed` but never checks `w.claimed <= w.totalAllocation`. The acceleration bonus (5% of each accelerated user's allocation, paid early) and any Merkle tree whose leaves sum above the window total let claims exceed the window's allocation. All windows share one token balance, so the excess is paid with tokens reserved for other windows, and `revokeWindow` then underflows at `w.totalAllocation - w.claimed` and can never revoke the window.

### Severity

- **Impact**: Medium: Other windows' recipients can be left unfunded and revocation is blocked.
- **Likelihood**: Low: Requires allocations or bonuses that exceed the declared window total.
- **Source nodes**: `dynamic:threat:accounting:window-allocation-cap`
- **Location**: `VestedAirdrop.sol` lines 75-102, 119-128, `claim, claimable, revokeWindow`

### Proof of Concept

1. Admin adds window 0 with totalAllocation 1000 and a tree summing to 1100.
2. Users claim 1100; 100 tokens come from window 1's funding.
3. revokeWindow(0) reverts on underflow.

### Remediation

Require `w.claimed + amount <= w.totalAllocation` in claim and use saturating math in revokeWindow.

## [L-02] - revokeWindow sends vested but unclaimed tokens to the admin and makes them unclaimable

On revoke, claimable returns 0 and claim reverts, and the admin receives `totalAllocation - claimed`, which includes tokens that had already vested for users but were not yet claimed. Users lose vested entitlements, not only future vesting.

### Severity

- **Impact**: Medium: Recipients lose tokens that already vested.
- **Likelihood**: Low: Requires the admin to revoke a window.
- **Source nodes**: `dynamic:threat:lifecycle:revoke-takes-vested`
- **Location**: `VestedAirdrop.sol` lines 75-77, 90-93, 119-128, `revokeWindow, claim`

### Proof of Concept

1. Window vests linearly; at 50% Alice has not claimed.
2. Admin revokes: the admin receives Alice's vested 50% and Alice's claim reverts with WindowRevoked.

### Remediation

Record the vesting cutoff at revoke time and let users claim what vested before it; return only the unvested remainder.

## [L-03] - Token transfer return values are ignored in claim and revokeWindow

token.transfer results are not checked. With a token that returns false (for example when the contract is underfunded), claim records the amount as claimed without paying it, and the user's allocation is lost.

### Severity

- **Impact**: Medium: Users lose claimed allocations when a transfer silently fails.
- **Likelihood**: Low: Only with tokens that return false instead of reverting.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `VestedAirdrop.sol` lines 100, 125, `claim, revokeWindow`

### Proof of Concept

1. The contract holds fewer tokens than claimable and the token returns false.
2. Alice claims: windowClaimed increases, no tokens arrive.

### Remediation

Use SafeERC20.safeTransfer.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Merkle leaf does not include the window id | `spec-gated` | Each window has its own root; reuse of a root across windows is an admin configuration choice, and doubleLeafHash exists but is unused. |

## Goal search coverage

- `dynamic:threat:merkle:leaf-second-preimage`: no finding (52-byte packed leaf cannot equal a 64-byte inner node)
- `dynamic:threat:accounting:window-allocation-cap`: 1 finding (promoted)
- `dynamic:threat:lifecycle:revoke-takes-vested`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:merkle:leaf-not-window-bound`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

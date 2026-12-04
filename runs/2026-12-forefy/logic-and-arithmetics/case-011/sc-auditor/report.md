# Security Audit Report: forefy logic-and-arithmetics case-011 (VestingVault, GrantScheduler)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (VestingVault.sol, GrantScheduler.sol, interfaces/IVesting.sol)`.

Summary: 3 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [LOW] accelerate accepts any shorter duration, including values at or below the cliff, so vesting jumps from 0 to 100% at the cliff  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/VestingVault.sol` lines 99-106, `accelerate, vested`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

createGrant enforces duration > cliff, but accelerate only requires newDuration < duration. With newDuration <= cliff, vested() returns 0 until the cliff and then the whole total, and newDuration = 0 makes the grant fully vested at the cliff. The linear schedule invariant is broken by an honest acceleration.

**Impact:** Unexpected vesting cliffs; inconsistent with createGrant validation.

**Exploit sketch:**

1. createGrant(1000, cliff 100d, 400d)
1. accelerate(50d)
1. vested 0 at day 60, 1000 at day 100

Numeric example: test_exploit_HS001.

**Remediation:** require(newDuration > g.cliff).

### [LOW] A beneficiary can never receive a second grant, even after full claim or revocation  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/VestingVault.sol` lines 51-63, `createGrant`
- **DA chain:** ATTACK sustained (-1) / VERIFY degraded (-3). Degraded/mixed DA chain; proof passed

grants is keyed only by beneficiary and createGrant reverts GrantExists whenever total != 0; grants are never deleted.

**Impact:** Admin must use new addresses for follow-up grants.

**Exploit sketch:**

1. grant, full claim
1. createGrant again reverts

Numeric example: test_exploit_HS002.

**Remediation:** Support multiple grants per beneficiary (grant ids).

### [LOW] GrantScheduler is not connected to VestingVault; markExecuted does not create or fund a grant  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/GrantScheduler.sol` lines 33-49, `scheduleGrant, markExecuted`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

Scheduled grants are bookkeeping only: markExecuted flips a flag without calling VestingVault.createGrant, and there is no check that the parameters satisfy duration > cliff or that a matching grant exists.

**Impact:** Scheduled and real grants can diverge.

**Exploit sketch:**

1. scheduleGrant
1. markExecuted
1. no grant in VestingVault

Numeric example: test_exploit_HS003.

**Remediation:** Execute through VestingVault or verify the grant on markExecuted.

## 2. Confirmed (Unproven)

### [LOW] createGrant credits `total` without checking the received amount (fee-on-transfer tokens)  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/VestingVault.sol` lines 60-61, `createGrant`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

With a fee-on-transfer token the vault receives less than total, and the last claimant cannot be paid.

**Impact:** Shortfall for late claims with non-standard tokens.

**Remediation:** Measure balance delta.

### [LOW] transferAdmin has no zero-address check and is single-step in both contracts (GrantScheduler also emits no event)  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** access_control | **Proof:** none
- **Location:** `src/VestingVault.sol` lines 127-130, `VestingVault.transferAdmin, GrantScheduler.transferAdmin`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

A mistaken transfer permanently loses revoke/accelerate/createGrant control; with admin = address(0), revokeGrant would also send returned tokens to address(0) if ever callable.

**Impact:** Loss of administration.

**Remediation:** Zero check and two-step acceptance.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Revocation confiscates vested tokens  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/VestingVault.sol` lines 85-97, `revokeGrant`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Hypothesis that revokeGrant takes already-vested tokens.

**Dismissal reason:** revokeGrant returns only total - vestedNow and freezes revokedVested, which stays claimable.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `incorrect-equality` x2 (total == 0, claimable == 0): benign. Medium `reentrancy-no-eth` in createGrant (admin-only, transferFrom before write): false positive for a standard token. Medium `uninitialized-local` x2 (GrantScheduler): false positives. Low `missing-zero-check` transferAdmin x2 and `events-access`: confirmed low (HS-005). Low `timestamp`: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `VestingVault` (src/VestingVault.sol): One linear vesting grant with cliff per beneficiary, funded on creation; admin can revoke (unvested returned) or accelerate (shorten duration).
- `GrantScheduler` (src/GrantScheduler.sol): Admin list of planned grants with an executed flag.

**Key invariants:**

- INV-001: cliff < duration for every grant; vesting is monotone and continuous after the cliff.
- INV-002: claimed <= vested <= total; revoke returns only unvested tokens.
- INV-003: Scheduled grants become vesting grants when executed.
- INV-004: Vault balance >= sum(total - claimed) of active grants.

**Trust assumptions:**

- admin honest
- beneficiaries untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | semantic_consistency | medium | accelerate can set duration <= cliff (or 0) |
| HS-002 | state_machine | low | Only one grant per beneficiary ever |
| HS-003 | semantic_consistency | low | GrantScheduler not connected to VestingVault |
| HS-004 | token_oracle_statefulness | low | Fee-on-transfer token underfunds grants |
| HS-005 | access_control | low | transferAdmin without zero check / two-step |
| HS-006 | accounting_entitlement | medium | Revocation takes vested tokens |

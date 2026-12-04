# Security Audit Report: forefy logic-and-arithmetics case-018 (VestingFactory)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (VestingFactory.sol, interfaces/IVestingFactory.sol)`.

Summary: 3 proved, 1 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 5.

## 1. Proved Findings

### [MEDIUM] createSchedule (the IVestingFactory entry point) creates schedules with token address(0): nothing is escrowed and claim marks tokens as claimed without transferring anything  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/VestingFactory.sol` lines 54-130, `createSchedule, _createSchedule, claim`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

createSchedule forwards token = address(0). _createSchedule skips the transferFrom for address(0) and claim skips the transfer, yet claimed increases and Claimed is emitted. Integrations using the interface create schedules that look valid but pay beneficiaries nothing.

**Impact:** Beneficiaries receive no tokens for 'vested' schedules.

**Exploit sketch:**

1. createSchedule(bob, 100, now, 0, 10)
1. bob claim after 10s: claimed=100, balance 0

Numeric example: test_exploit_HS001.

**Remediation:** Require a non-zero token (or support native ETH explicitly) in every creation path.

### [LOW] totalClaimable ignores terminated schedules even though their vested balance remains claimable  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/VestingFactory.sol` lines 150-157, `totalClaimable`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

After terminate, terminatedVested - claimed is still claimable via claim, but totalClaimable skips terminated ids, under-reporting what the beneficiary is owed.

**Impact:** Wrong view; beneficiaries may not claim.

**Exploit sketch:**

1. terminate at 50%
1. totalClaimable = 0, claimable(id) = 50

Numeric example: test_exploit_HS002.

**Remediation:** Include terminated schedules.

### [LOW] Schedule start is not validated, so a past start vests immediately and a far-future start locks tokens  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/VestingFactory.sol` lines 75-103, `_createSchedule`
- **DA chain:** ATTACK sustained (-1) / VERIFY degraded (-3). Degraded/mixed DA chain; proof passed

start is taken as given; start = 0 makes the schedule fully vested at creation, defeating the vesting purpose after an input error.

**Impact:** Vesting bypass on mistaken input.

**Exploit sketch:**

1. createScheduleForToken(..., start 0, ...)
1. vested == total

Numeric example: test_exploit_HS003.

**Remediation:** require(start >= block.timestamp) or bound it.

## 2. Confirmed (Unproven)

### [LOW] transferAdmin lacks zero-address check and two-step acceptance  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/VestingFactory.sol` lines 159-162, `transferAdmin`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

A mistaken transfer loses schedule creation/termination forever; terminate would send returned tokens to the new admin address.

**Impact:** Loss of admin.

**Remediation:** Zero check, two-step.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] terminate confiscates vested tokens  (HS-004)

- **Status:** discarded | **Confidence:** Possible | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/VestingFactory.sol` lines 132-144, `terminate`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Hypothesis that termination takes vested tokens.

**Dismissal reason:** terminate returns only total - vestedNow and freezes terminatedVested, which stays claimable.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `incorrect-equality` (amount == 0): benign. Low `missing-zero-check` transferAdmin: low (HS-005). Low `reentrancy-benign`, `timestamp` x3: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `VestingFactory` (src/VestingFactory.sol): Admin-created linear vesting schedules (optional ERC20 escrow), beneficiary claims, admin termination returning unvested tokens.

**Key invariants:**

- INV-001: Every schedule is backed by escrowed tokens; claims deliver tokens.
- INV-002: Vesting starts no earlier than creation and follows start/cliff/duration.
- INV-003: Views report what a beneficiary can actually claim.
- INV-004: Termination returns only unvested tokens.

**Trust assumptions:**

- admin honest
- beneficiaries untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | token_oracle_statefulness | medium | createSchedule uses token address(0): unfunded schedules, claims transfer nothing |
| HS-002 | semantic_consistency | low | totalClaimable excludes terminated schedules |
| HS-003 | missing_validation | low | start not validated (past start vests instantly) |
| HS-004 | accounting_entitlement | medium | terminate confiscates vested tokens |
| HS-005 | access_control | low | transferAdmin without zero check |

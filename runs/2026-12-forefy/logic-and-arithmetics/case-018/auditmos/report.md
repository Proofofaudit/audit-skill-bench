# Auditmos Security Skills Audit: logic-and-arithmetics/case-018

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (state updated before transfers), signature, slippage, staking
**Files Analyzed:** `VestingFactory.sol`, `interfaces/IVestingFactory.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 0 | Medium: 1 | Low: 4

---

# State Validation Audit Report

**Contract:** VestingFactory, IVestingFactory
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 3

## [MEDIUM] Finding #1: createSchedule creates token-less schedules: claims and terminations move nothing
**Pattern:** #1 - multi-step process / unfunded state
**File:** `VestingFactory.sol`
**Lines:** 54-62,126-128,140-142
**Function:** `createSchedule(), claim(), terminate()`

### Description
createSchedule (the interface function) passes token = address(0), so no tokens are escrowed, and claim/terminate skip the transfer when token == address(0) while still marking amounts as claimed and emitting Claimed/Terminated. There is no native-ETH path either. Beneficiaries see vesting schedules and successful claims but never receive anything.

### Vulnerable Code
```solidity
54:     function createSchedule(
55:         address beneficiary,
56:         uint256 total,
57:         uint256 start,
58:         uint256 cliff,
59:         uint256 duration
60:     ) external override onlyAdmin returns (uint256 scheduleId) {
61:         return _createSchedule(beneficiary, address(0), total, start, cliff, duration);
62:     }
// ...
126:         if (s.token != address(0)) {
127:             if (!IERC20(s.token).transfer(s.beneficiary, amount)) revert TransferFailed();
128:         }
// ...
140:         if (returned > 0 && s.token != address(0)) {
141:             if (!IERC20(s.token).transfer(admin, returned)) revert TransferFailed();
142:         }
```

### Impact
- **Impact Severity:** beneficiaries of default schedules receive nothing; events misreport payouts

### Proof of Concept
```solidity
id = f.createSchedule(alice, 1000e18, now, 0, 30 days); vm.warp(+30 days);
vm.prank(alice); f.claim(id); // succeeds, alice gets 0 tokens
```

### Remediation
Require a token (or accept msg.value and pay ETH) in createSchedule.

**Gas Impact:** negligible

## [LOW] Finding #2: totalClaimable skips terminated schedules even though their vested amount is still claimable
**Pattern:** #5 - view inconsistency
**File:** `VestingFactory.sol`
**Lines:** 150-157
**Function:** `totalClaimable()`

### Description
After termination, vested returns terminatedVested and claim still pays `terminatedVested - claimed`, but totalClaimable excludes terminated schedules, so users and UIs are told they have nothing to claim.

### Vulnerable Code
```solidity
150:     function totalClaimable(address beneficiary) external view returns (uint256 total) {
151:         uint256[] storage ids = beneficiarySchedules[beneficiary];
152:         for (uint256 i = 0; i < ids.length; i++) {
153:             if (!schedules[ids[i]].terminated) {
154:                 total += claimable(ids[i]);
155:             }
156:         }
157:     }
```

### Impact
- **Impact Severity:** beneficiaries may never claim what they are owed

### Proof of Concept
```solidity
f.terminate(id); assertGt(f.claimable(id), 0); assertEq(f.totalClaimable(alice), 0);
```

### Remediation
Include terminated schedules in totalClaimable.

**Gas Impact:** negligible

## [LOW] Finding #3: start, beneficiary and cliff are unvalidated
**Pattern:** #3 - Unexpected inputs
**File:** `VestingFactory.sol`
**Lines:** 75-101
**Function:** `_createSchedule()`

### Description
start may be far in the past (fully vested at creation) or far in the future, beneficiary may be address(0) (tokens locked forever, only terminate recovers the unvested part), and cliff == duration is allowed. Admin-only, Low.

### Vulnerable Code
```solidity
75:     function _createSchedule(
76:         address beneficiary,
77:         address token,
78:         uint256 total,
79:         uint256 start,
80:         uint256 cliff,
81:         uint256 duration
82:     ) internal returns (uint256 scheduleId) {
83:         if (total == 0) revert ZeroTotal();
84:         if (duration == 0) revert ZeroDuration();
85:         if (cliff > duration) revert CliffExceedsDuration();
86:         if (token != address(0)) {
87:             if (!IERC20(token).transferFrom(msg.sender, address(this), total)) revert TransferFailed();
88:         }
89:         scheduleId = scheduleCount++;
90:         schedules[scheduleId] = Schedule({
91:             beneficiary: beneficiary,
92:             token: token,
```

### Impact
- **Impact Severity:** misconfigured schedules

### Proof of Concept
```solidity
f.createScheduleForToken(address(0), t, 1e18, 0, 0, 1); // locked
```

### Remediation
Validate beneficiary != 0 and a sensible start.

**Gas Impact:** negligible

## [LOW] Finding #4: Single-step admin transfer accepts address(0)
**Pattern:** #1 - Unchecked Ownership Transfer
**File:** `VestingFactory.sol`
**Lines:** 159-162
**Function:** `transferAdmin()`

### Description
A mistaken transfer loses schedule creation and termination permanently.

### Vulnerable Code
```solidity
159:     function transferAdmin(address newAdmin) external onlyAdmin {
160:         emit AdminTransferred(admin, newAdmin);
161:         admin = newAdmin;
162:     }
```

### Impact
- **Impact Severity:** admin lock-out

### Proof of Concept
```solidity
f.transferAdmin(address(0));
```

### Remediation
Two-step transfer with a zero check.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | createSchedule records schedules that are never funded (#1) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | start in the past accepted (#3); beneficiary zero accepted |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | PASS | InvalidSchedule checks |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | admin functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** VestingFactory, IVestingFactory
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #5: Schedule total recorded without checking the received amount
**Pattern:** #9 - token assumptions
**File:** `VestingFactory.sol`
**Lines:** 86-88
**Function:** `_createSchedule()`

### Description
Fee-on-transfer tokens deliver less than `total`; schedules sharing the token become under-collateralised and the last claims or terminations revert.

### Vulnerable Code
```solidity
86:         if (token != address(0)) {
87:             if (!IERC20(token).transferFrom(msg.sender, address(this), total)) revert TransferFailed();
88:         }
```

### Impact
- **Loss Magnitude:** transfer fee per schedule

### Proof of Concept
```solidity
// 1% fee token: schedule of 100 holds 99
```

### Remediation
Record the balance delta.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS | multiply before divide |
| 2 | Checks for rounding to zero with appropriate reverts | PASS |  |
| 3 | Token amounts scaled to common precision before calculations | FAIL | received amount not measured (#5) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | vesting rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | PASS | seconds |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
None at Critical/High.

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Medium | audit-state-validation | createSchedule creates token-less schedules: claims and terminations move nothing | VestingFactory.sol:54-62,126-128,140-142 |
| 2 | Low | audit-state-validation | totalClaimable skips terminated schedules even though their vested amount is still claimable | VestingFactory.sol:150-157 |
| 3 | Low | audit-state-validation | start, beneficiary and cliff are unvalidated | VestingFactory.sol:75-101 |
| 4 | Low | audit-state-validation | Single-step admin transfer accepts address(0) | VestingFactory.sol:159-162 |
| 5 | Low | audit-math-precision | Schedule total recorded without checking the received amount | VestingFactory.sol:86-88 |

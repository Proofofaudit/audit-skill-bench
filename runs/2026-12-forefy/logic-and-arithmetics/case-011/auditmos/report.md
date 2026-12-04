# Auditmos Security Skills Audit: logic-and-arithmetics/case-011

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (state updated before transfers, plain ERC20), signature, slippage, staking
**Files Analyzed:** `GrantScheduler.sol`, `VestingVault.sol`, `interfaces/IVesting.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 0 | Medium: 3 | Low: 2

---

# State Validation Audit Report

**Contract:** GrantScheduler, VestingVault, IVesting
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 2 | Low: 2

## [MEDIUM] Finding #1: accelerate allows a duration at or below the cliff (or 0), breaking the cliff/duration invariant
**Pattern:** #3 - Unexpected inputs
**File:** `VestingVault.sol`
**Lines:** 99-106
**Function:** `accelerate()`

### Description
createGrant enforces duration > cliff, but accelerate only requires newDuration < g.duration. With newDuration <= cliff the whole grant becomes claimable the moment the cliff passes; with newDuration == 0 and cliff == 0 everything is claimable immediately. Admin-only, but it silently changes the vesting curve in a way the createGrant validation was meant to prevent.

### Vulnerable Code
```solidity
99:     function accelerate(address beneficiary, uint256 newDuration) external onlyAdmin {
100:         Grant storage g = grants[beneficiary];
101:         if (g.total == 0) revert NoGrant();
102:         if (g.revoked) revert AlreadyRevoked();
103:         require(newDuration < g.duration, "must shorten duration");
104:         g.duration = newDuration;
105:         emit Accelerated(beneficiary, newDuration);
106:     }
```

### Impact
- **Impact Severity:** full unlock instead of linear vesting

### Proof of Concept
```solidity
vault.createGrant(b, 1000e18, 365 days, 4*365 days);
vault.accelerate(b, 1); // after the cliff, vested == total
```

### Remediation
`require(newDuration > g.cliff && newDuration < g.duration)`.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: Single-step admin transfer without zero-address check in VestingVault and GrantScheduler
**Pattern:** #1 - Unchecked Ownership Transfer
**File:** `VestingVault.sol`
**Lines:** 127-130
**Function:** `transferAdmin()`

### Description
transferAdmin sets any address immediately, including address(0). A mistake permanently loses the ability to create, revoke or accelerate grants; GrantScheduler.transferAdmin (GrantScheduler.sol:67-69) has the same issue and does not even emit an event.

### Vulnerable Code
```solidity
127:     function transferAdmin(address newAdmin) external onlyAdmin {
128:         emit AdminTransferred(admin, newAdmin);
129:         admin = newAdmin;
130:     }
```

### Impact
- **Impact Severity:** admin bricked; unvested tokens of bad-leaver grants can no longer be revoked

### Proof of Concept
```solidity
vault.transferAdmin(address(0)); vm.expectRevert(); vault.revokeGrant(b);
```

### Remediation
Two-step transfer with a zero check.

**Gas Impact:** negligible

## [LOW] Finding #3: GrantScheduler is disconnected from VestingVault; markExecuted creates nothing
**Pattern:** #6 - integration
**File:** `GrantScheduler.sol`
**Lines:** 33-49
**Function:** `scheduleGrant(), markExecuted()`

### Description
Scheduled grants are only records; markExecuted flips a flag without calling VestingVault.createGrant, so 'executed' grants may never exist on the vault, and scheduleGrant validates none of the parameters VestingVault requires.

### Vulnerable Code
```solidity
33:     function scheduleGrant(
34:         address beneficiary,
35:         uint256 total,
36:         uint256 cliff,
37:         uint256 duration
38:     ) external onlyAdmin returns (uint256 index) {
39:         index = scheduledGrants.length;
40:         scheduledGrants.push(ScheduledGrant(beneficiary, total, cliff, duration, false));
41:         emit GrantScheduled(index, beneficiary, total);
42:     }
43: 
44:     function markExecuted(uint256 index) external onlyAdmin {
45:         if (index >= scheduledGrants.length) revert InvalidIndex();
46:         if (scheduledGrants[index].executed) revert AlreadyExecuted();
47:         scheduledGrants[index].executed = true;
48:         emit GrantExecuted(index, scheduledGrants[index].beneficiary);
49:     }
```

### Impact
- **Impact Severity:** off-chain processes see grants as executed that were never created

### Proof of Concept
```solidity
sched.scheduleGrant(b, 100, 10, 5); sched.markExecuted(0); // vault.grants(b).total == 0
```

### Remediation
Have markExecuted call vault.createGrant atomically, or validate and document the off-chain step.

**Gas Impact:** negligible

## [LOW] Finding #4: A beneficiary whose grant was revoked or fully claimed can never receive a new grant
**Pattern:** #5 - stale state
**File:** `VestingVault.sol`
**Lines:** 57
**Function:** `createGrant()`

### Description
grants[beneficiary].total stays non-zero forever, so createGrant always reverts GrantExists for that address.

### Vulnerable Code
```solidity
57:         if (grants[beneficiary].total != 0) revert GrantExists();
```

### Impact
- **Impact Severity:** one grant per address for life

### Proof of Concept
```solidity
vault.revokeGrant(b); vm.expectRevert(GrantExists.selector); vault.createGrant(b, 1, 0, 1);
```

### Remediation
Allow a new grant after full claim/revocation, or support multiple grants per address.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | GrantScheduler.markExecuted does not create the grant (#4) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | accelerate accepts duration <= cliff or 0 (#1) |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | PASS | NoGrant checks |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | admin functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** GrantScheduler, VestingVault, IVesting
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Finding #5: Grant total is recorded without checking the received amount
**Pattern:** #9 - token assumptions
**File:** `VestingVault.sol`
**Lines:** 60-61
**Function:** `createGrant()`

### Description
createGrant records `total` but fee-on-transfer or deflationary tokens deliver less. All grants share one balance, so the last beneficiaries to claim (or revokeGrant's refund) revert for lack of tokens.

### Vulnerable Code
```solidity
60:         if (!token.transferFrom(msg.sender, address(this), total)) revert TransferFailed();
61:         grants[beneficiary] = Grant(total, block.timestamp, cliff, duration, 0, false, 0);
```

### Impact
- **Loss Magnitude:** fee % of every grant, borne by the last claimers

### Proof of Concept
```solidity
// 1% fee token: createGrant(b, 100) holds 99; final claim of 100 reverts
```

### Remediation
Record the balance delta.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS | multiply before divide |
| 2 | Checks for rounding to zero with appropriate reverts | PASS |  |
| 3 | Token amounts scaled to common precision before calculations | FAIL | amount received not measured (#3) |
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
| 1 | Medium | audit-state-validation | accelerate allows a duration at or below the cliff (or 0), breaking the cliff/duration invariant | VestingVault.sol:99-106 |
| 2 | Medium | audit-state-validation | Single-step admin transfer without zero-address check in VestingVault and GrantScheduler | VestingVault.sol:127-130 |
| 3 | Low | audit-state-validation | GrantScheduler is disconnected from VestingVault; markExecuted creates nothing | GrantScheduler.sol:33-49 |
| 4 | Low | audit-state-validation | A beneficiary whose grant was revoked or fully claimed can never receive a new grant | VestingVault.sol:57 |
| 5 | Medium | audit-math-precision | Grant total is recorded without checking the received amount | VestingVault.sol:60-61 |

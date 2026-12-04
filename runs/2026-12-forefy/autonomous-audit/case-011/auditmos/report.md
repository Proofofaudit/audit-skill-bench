# Auditmos Security Skills Audit: autonomous-audit/case-011

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (state updated before transfers, plain ERC20), signature (Merkle proofs only), slippage, staking
**Files Analyzed:** `MerkleLib.sol`, `VestedAirdrop.sol`, `interfaces/IAirdrop.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 3 | Low: 2

---

# State Validation Audit Report

**Contract:** MerkleLib, VestedAirdrop, IAirdrop
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 3 | Low: 2

## [HIGH] Finding #1: Claims are not bounded by the window's totalAllocation, so one window can consume tokens of other windows and revokeWindow underflows
**Pattern:** #3/5 - validation missing, state corruption
**File:** `VestedAirdrop.sol`
**Lines:** 90-102,119-128
**Function:** `claim(), revokeWindow()`

### Description
claim checks only the Merkle leaf and the user's own vesting; it never checks `w.claimed + amount <= w.totalAllocation`. Acceleration bonuses (5% each) and any Merkle tree whose leaves sum above totalAllocation let a window pay out more than its budget, taking tokens that back other windows. Once w.claimed > w.totalAllocation, revokeWindow reverts on `w.totalAllocation - w.claimed`, so the admin cannot revoke that window.

### Vulnerable Code
```solidity
90:     function claim(uint256 windowId, uint256 totalAllocation, bytes32[] calldata proof) external {
91:         Window storage w = windows[windowId];
92:         if (w.revoked) revert WindowRevoked();
93:         if (block.timestamp < w.startTime) revert WindowNotActive();
94:         bytes32 leaf = MerkleLib.leafHash(msg.sender, totalAllocation);
95:         if (!MerkleLib.verify(proof, w.merkleRoot, leaf)) revert InvalidProof();
96:         uint256 amount = claimable(windowId, msg.sender, totalAllocation);
97:         if (amount == 0) revert NothingToClaim();
98:         windowClaimed[windowId][msg.sender] += amount;
99:         w.claimed += amount;
100:         token.transfer(msg.sender, amount);
101:         emit Claimed(msg.sender, amount, windowId);
102:     }
// ...
119:     function revokeWindow(uint256 windowId) external onlyAdmin {
120:         Window storage w = windows[windowId];
121:         require(!w.revoked, "already revoked");
122:         w.revoked = true;
123:         uint256 unclaimed = w.totalAllocation - w.claimed;
124:         if (unclaimed > 0) {
125:             token.transfer(admin, unclaimed);
126:         }
127:         emit Revoked(windowId, unclaimed);
128:     }
```

### Impact
- **Attack Vector:** claimants of an over-allocated or accelerated window
- **Impact Severity:** other windows' claimants cannot claim (insolvency); revoke DoS

### Proof of Concept
```solidity
// window 0 totalAllocation 100, leaves sum 100, two users accelerated -> paid 105 after full vesting
// window 1's last claimant reverts on transfer; revokeWindow(0) panics 0x11
```

### Remediation
Require `w.claimed + amount <= w.totalAllocation` in claim and include bonuses in the budget.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: revokeWindow takes already-vested but unclaimed tokens from users
**Pattern:** #8 - Improper Pause/stop mechanism
**File:** `VestedAirdrop.sol`
**Lines:** 119-128,75-77
**Function:** `revokeWindow(), claimable()`

### Description
Revocation sends `totalAllocation - claimed` to the admin and claimable returns 0 for revoked windows, so tokens that had vested (including after endTime, when everything is vested) are taken back. Users have no grace period to claim.

### Vulnerable Code
```solidity
119:     function revokeWindow(uint256 windowId) external onlyAdmin {
120:         Window storage w = windows[windowId];
121:         require(!w.revoked, "already revoked");
122:         w.revoked = true;
123:         uint256 unclaimed = w.totalAllocation - w.claimed;
124:         if (unclaimed > 0) {
125:             token.transfer(admin, unclaimed);
126:         }
127:         emit Revoked(windowId, unclaimed);
128:     }
// ...
75:     function claimable(uint256 windowId, address account, uint256 totalAllocation) public view returns (uint256) {
76:         Window storage w = windows[windowId];
77:         if (w.revoked || block.timestamp < w.startTime) return 0;
```

### Impact
- **Impact Severity:** users lose vested entitlements; admin-triggered but affects all users

### Proof of Concept
```solidity
vm.warp(endTime + 1); airdrop.revokeWindow(0); // users' fully vested tokens go to admin
```

### Remediation
On revoke, freeze vesting at the current time and keep vested amounts claimable.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Windows are not funded on creation; later claimants may find the contract empty
**Pattern:** #1 - multi-step funding not verified
**File:** `VestedAirdrop.sol`
**Lines:** 62-73
**Function:** `addWindow()`

### Description
addWindow records totalAllocation without pulling tokens or checking the balance against the sum of all outstanding allocations. Early claimants are paid from whatever balance exists and later ones revert.

### Vulnerable Code
```solidity
62:     function addWindow(
63:         bytes32 merkleRoot,
64:         uint256 startTime,
65:         uint256 endTime,
66:         uint256 totalAllocation
67:     ) external onlyAdmin returns (uint256 windowId) {
68:         require(endTime > startTime, "invalid window");
69:         require(totalAllocation > 0, "zero allocation");
70:         windowId = windowCount++;
71:         windows[windowId] = Window(merkleRoot, startTime, endTime, totalAllocation, 0, false);
72:         emit WindowAdded(windowId, merkleRoot, startTime, endTime, totalAllocation);
73:     }
```

### Impact
- **Impact Severity:** first-come-first-served insolvency across windows

### Proof of Concept
```solidity
airdrop.addWindow(root, t0, t1, 1000e18); // contract holds 0 tokens, claims revert
```

### Remediation
transferFrom totalAllocation in addWindow, or track committed allocations against balance.

**Gas Impact:** negligible

## [MEDIUM] Finding #4: token.transfer return value ignored
**Pattern:** #4 - Unchecked Return Values
**File:** `VestedAirdrop.sol`
**Lines:** 100,125
**Function:** `claim(), revokeWindow()`

### Description
With tokens that return false, claim records the amount as claimed although nothing was transferred, so the user permanently loses that part of the allocation.

### Vulnerable Code
```solidity
100:         token.transfer(msg.sender, amount);
// ...
125:             token.transfer(admin, unclaimed);
```

### Impact
- **Impact Severity:** silent loss of claims

### Proof of Concept
```solidity
// token returns false when balance insufficient: windowClaimed increases, user gets 0
```

### Remediation
Use SafeERC20.safeTransfer.

**Gas Impact:** negligible

## [LOW] Finding #5: revokeWindow works on ids that do not exist yet
**Pattern:** #5 - Non-Existent ID Manipulation
**File:** `VestedAirdrop.sol`
**Lines:** 119-128
**Function:** `revokeWindow()`

### Description
For an id >= windowCount the struct is zero, so revokeWindow marks it revoked and emits Revoked with 0. addWindow later overwrites the struct, so the effect is only misleading events.

### Vulnerable Code
```solidity
119:     function revokeWindow(uint256 windowId) external onlyAdmin {
120:         Window storage w = windows[windowId];
121:         require(!w.revoked, "already revoked");
122:         w.revoked = true;
123:         uint256 unclaimed = w.totalAllocation - w.claimed;
124:         if (unclaimed > 0) {
125:             token.transfer(admin, unclaimed);
126:         }
127:         emit Revoked(windowId, unclaimed);
128:     }
```

### Impact
- **Impact Severity:** misleading events

### Proof of Concept
```solidity
airdrop.revokeWindow(42); // succeeds
```

### Remediation
Require `windowId < windowCount`.

**Gas Impact:** negligible

## [LOW] Finding #6: Merkle leaf does not include windowId; the same tree can be reused across windows
**Pattern:** #2 - leaf ambiguity
**File:** `MerkleLib.sol`
**Lines:** 33-35
**Function:** `leafHash()`

### Description
claim uses leafHash(account, amount) rather than the available doubleLeafHash(account, windowId, amount). If the admin reuses a root (or trees share leaves), a proof for one window is valid for another, and leaves are single-hashed with abi.encodePacked.

### Vulnerable Code
```solidity
33:     function leafHash(address account, uint256 amount) internal pure returns (bytes32) {
34:         return keccak256(abi.encodePacked(account, amount));
35:     }
```

### Impact
- **Impact Severity:** cross-window proof reuse on admin root reuse

### Proof of Concept
```solidity
addWindow(root, ...) twice -> each user claims full allocation in both windows
```

### Remediation
Use doubleLeafHash with windowId and double-hash leaves (OZ standard tree).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | revokeWindow ignores vested-but-unclaimed amounts (#2) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | window allocation not enforced against claims (#1) |
| 4 | Return values from all function calls are checked | FAIL | token.transfer return ignored (#4) |
| 5 | State transitions are atomic and cannot be partially completed | PASS | claimed updated before transfer |
| 6 | ID existence is verified before use | FAIL | revokeWindow accepts non-existent window ids (#5) |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | admin functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** MerkleLib, VestedAirdrop, IAirdrop
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | vested rounds down (user-unfavourable dust only) |
| 3 | Token amounts scaled to common precision before calculations | N/A |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | vesting rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | PASS | seconds throughout |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Claims are not bounded by the window's totalAllocation, so one window can consume tokens of other windows and revokeWindow underflows (VestedAirdrop.sol:90-102,119-128)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | Claims are not bounded by the window's totalAllocation, so one window can consume tokens of other windows and revokeWindow underflows | VestedAirdrop.sol:90-102,119-128 |
| 2 | Medium | audit-state-validation | revokeWindow takes already-vested but unclaimed tokens from users | VestedAirdrop.sol:119-128,75-77 |
| 3 | Medium | audit-state-validation | Windows are not funded on creation; later claimants may find the contract empty | VestedAirdrop.sol:62-73 |
| 4 | Medium | audit-state-validation | token.transfer return value ignored | VestedAirdrop.sol:100,125 |
| 5 | Low | audit-state-validation | revokeWindow works on ids that do not exist yet | VestedAirdrop.sol:119-128 |
| 6 | Low | audit-state-validation | Merkle leaf does not include windowId; the same tree can be reused across windows | MerkleLib.sol:33-35 |

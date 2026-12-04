# Auditmos Security Skills Audit: logic-and-arithmetics/case-005

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-staking`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant on all state-changing functions), signature, slippage
**Files Analyzed:** `VaultRegistry.sol`, `YieldVault.sol`, `interfaces/IVault.sol`

> I'm using the **audit-staking** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 1 | High: 1 | Medium: 2 | Low: 2

---

# Staking & Reward Security Audit Report

**Contract:** VaultRegistry, YieldVault, IVault
**Skill:** `audit-staking`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 0 | Low: 0

## [HIGH] Finding #1: First-depositor share inflation via direct token donation
**Pattern:** #1/2 - First depositor / direct transfer dilution
**File:** `YieldVault.sol`
**Lines:** 58-62,70
**Function:** `deposit(), redeem()`

### Description
Share price is asset.balanceOf(vault) / totalShares. The first depositor deposits 1 wei (1 share), then transfers a large amount directly. Later deposits get `assets * 1 / balance` shares, which rounds to 0 (reverts ZeroShares) or loses up to almost half of the deposit to the attacker's share.

### Vulnerable Code
```solidity
58:     function deposit(uint256 assets) external override nonReentrant whenNotPaused returns (uint256 shares) {
59:         uint256 supply = totalShares;
60:         uint256 totalAssets = asset.balanceOf(address(this));
61:         shares = supply == 0 ? assets : assets * supply / totalAssets;
62:         if (shares == 0) revert ZeroShares();
// ...
70:         assets = shares * asset.balanceOf(address(this)) / totalShares;
```

### Impact
- **Impact:** later depositors lose funds to the first depositor

### Proof of Concept
```solidity
vault.deposit(1); asset.transfer(address(vault), 1000e18);
vm.prank(victim); vault.deposit(1999e18); // 1 share, attacker's share worth ~1500e18
```

### Remediation
Track totalAssets internally and use virtual shares / dead shares (OZ ERC4626 offset).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Separate tokens:** Reward token cannot be same as staking token (prevents first depositor attack) | N/A | single asset vault |
| 2 | **No direct transfer dilution:** totalSupply tracks staked amounts, not token balance | FAIL | share price uses balanceOf, donations count (#2) |
| 3 | **Precision protection:** Minimum stake enforced or sufficient scaling to prevent rounding to zero | FAIL | no minimum deposit or virtual shares (#2) |
| 4 | **Flash protection:** Time locks, minimum duration, or anti-sandwich mechanisms implemented | N/A |  |
| 5 | **Index updates:** updateReward called before AND after reward distribution | N/A |  |
| 6 | **Balance integrity:** Cached balances updated correctly during claims | FAIL | no per-user share balance at all (#1) |

---

# Mathematical Precision Audit Report

**Contract:** VaultRegistry, YieldVault, IVault
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #2: Accumulated fees stay in balanceOf and are counted in the share price
**Pattern:** #5 - Mismatched accounting
**File:** `YieldVault.sol`
**Lines:** 70-76,95-100
**Function:** `redeem(), collectFees()`

### Description
The fee is recorded in accumulatedFees but the tokens remain in the vault, and both deposit and redeem price shares with the full balanceOf. Remaining shareholders are credited with fees owed to the owner; when collectFees later removes them the share price drops. If the last holder redeems all shares first, they take the fees too and collectFees reverts on insufficient balance.

### Vulnerable Code
```solidity
70:         assets = shares * asset.balanceOf(address(this)) / totalShares;
71:         if (assets == 0) revert ZeroAssets();
72:         uint256 fee = assets * FEE_BPS / BASIS_POINTS;
73:         accumulatedFees += fee;
74:         assets -= fee;
75:         totalShares -= shares;
76:         if (!asset.transfer(msg.sender, assets)) revert TransferFailed();
// ...
95:     function collectFees() external onlyOwner {
96:         uint256 fees = accumulatedFees;
97:         accumulatedFees = 0;
98:         if (!asset.transfer(owner, fees)) revert TransferFailed();
99:         emit FeeCollected(fees);
100:     }
```

### Impact
- **Loss Magnitude:** fees double counted (0.1% of redemptions)

### Proof of Concept
```solidity
// after redemptions, the last redeemer receives balanceOf including accumulatedFees; collectFees() then reverts
```

### Remediation
Use `balanceOf - accumulatedFees` as totalAssets.

**Gas Impact:** negligible

## [LOW] Finding #3: Redemption fee rounds down to zero for small redemptions
**Pattern:** #7 - Rounding Leaks Value
**File:** `YieldVault.sol`
**Lines:** 72
**Function:** `redeem()`

### Description
`assets * 10 / 10000` is 0 for assets < 1000, so splitting redemptions avoids the fee.

### Vulnerable Code
```solidity
72:         uint256 fee = assets * FEE_BPS / BASIS_POINTS;
```

### Impact
- **Loss Magnitude:** dust

### Proof of Concept
```solidity
vault.redeem(sharesFor999assets); // fee 0
```

### Remediation
Round the fee up.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | first-deposit inflation rounds victims to 0 shares (#2) |
| 3 | Token amounts scaled to common precision before calculations | PASS |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | FAIL | accumulatedFees counted in share price (#3) |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | shares round down on deposit |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** VaultRegistry, YieldVault, IVault
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 1 | Low: 1

## [CRITICAL] Finding #4: Vault does not track shares per user; anyone can redeem everyone's deposits
**Pattern:** #6 - Missing Access Control
**File:** `YieldVault.sol`
**Lines:** 58-78
**Function:** `deposit(), redeem()`

### Description
deposit adds to totalShares but never credits the depositor, and redeem burns from totalShares without checking that the caller owns any shares. Any address calls redeem(totalShares) and receives the whole vault balance minus the 0.1% fee.

### Vulnerable Code
```solidity
58:     function deposit(uint256 assets) external override nonReentrant whenNotPaused returns (uint256 shares) {
59:         uint256 supply = totalShares;
60:         uint256 totalAssets = asset.balanceOf(address(this));
61:         shares = supply == 0 ? assets : assets * supply / totalAssets;
62:         if (shares == 0) revert ZeroShares();
63:         totalShares += shares;
64:         if (!asset.transferFrom(msg.sender, address(this), assets)) revert TransferFailed();
65:         emit Deposited(msg.sender, assets, shares);
66:     }
67: 
68:     function redeem(uint256 shares) external override nonReentrant whenNotPaused returns (uint256 assets) {
69:         if (shares == 0) revert ZeroShares();
70:         assets = shares * asset.balanceOf(address(this)) / totalShares;
71:         if (assets == 0) revert ZeroAssets();
72:         uint256 fee = assets * FEE_BPS / BASIS_POINTS;
73:         accumulatedFees += fee;
74:         assets -= fee;
75:         totalShares -= shares;
```

### Impact
- **Attack Vector:** Direct, any address with no deposit
- **Impact Severity:** theft of 100% of vault assets

### Proof of Concept
```solidity
vm.prank(victim); vault.deposit(1000e18);
vm.prank(attacker); vault.redeem(vault.totalShares()); // attacker gets 999e18
```

### Remediation
Keep `balanceOf[user]` shares (or mint an ERC20/ERC4626 share token) and burn from msg.sender in redeem.

**Gas Impact:** negligible

## [MEDIUM] Finding #5: Emergency pause blocks redemptions, trapping user funds
**Pattern:** #8 - Improper Pause Mechanism
**File:** `YieldVault.sol`
**Lines:** 68,102-105
**Function:** `redeem(), setEmergencyPause()`

### Description
redeem has whenNotPaused, so during an emergency users cannot exit, while the owner can still call collectFees. Owner-controlled but affects every user.

### Vulnerable Code
```solidity
68:     function redeem(uint256 shares) external override nonReentrant whenNotPaused returns (uint256 assets) {
// ...
102:     function setEmergencyPause(bool _paused) external onlyOwner {
103:         paused = _paused;
104:         emit EmergencyPauseToggled(_paused);
105:     }
```

### Impact
- **Impact Severity:** all funds frozen while paused

### Proof of Concept
```solidity
vault.setEmergencyPause(true); vm.expectRevert(); vault.redeem(s);
```

### Remediation
Allow redeem while paused (pause deposits only).

**Gas Impact:** negligible

## [LOW] Finding #6: VaultRegistry accepts any vault/asset pair and deactivated vaults cannot be reactivated
**Pattern:** #3 - validation
**File:** `VaultRegistry.sol`
**Lines:** 36-48
**Function:** `registerVault(), deactivateVault()`

### Description
registerVault does not check that vault.asset() matches `asset` or that the address is non-zero, and isRegistered stays true after deactivation, so a vault can never be re-registered or reactivated. Owner-only, Low.

### Vulnerable Code
```solidity
36:     function registerVault(address vault, address asset, string calldata name) external onlyOwner {
37:         if (isRegistered[vault]) revert AlreadyRegistered();
38:         vaultIndex[vault] = vaults.length;
39:         vaults.push(VaultEntry(vault, asset, name, true));
40:         isRegistered[vault] = true;
41:         emit VaultRegistered(vault, asset, name);
42:     }
43: 
44:     function deactivateVault(address vault) external onlyOwner {
45:         if (!isRegistered[vault]) revert NotRegistered();
46:         vaults[vaultIndex[vault]].active = false;
47:         emit VaultDeactivated(vault);
48:     }
```

### Impact
- **Impact Severity:** wrong registry data on owner mistakes

### Proof of Concept
```solidity
registry.registerVault(address(0), address(0), "x"); // accepted
```

### Remediation
Validate inputs and add a reactivate path.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | PASS | zero shares rejected |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | redeem never checks caller's shares (#1) |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | fees and share price inconsistent (#3) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | owner functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | FAIL | pause blocks redeem (#4) |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
4. [Critical] Vault does not track shares per user; anyone can redeem everyone's deposits (YieldVault.sol:58-78)
1. [High] First-depositor share inflation via direct token donation (YieldVault.sol:58-62,70)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-staking | First-depositor share inflation via direct token donation | YieldVault.sol:58-62,70 |
| 2 | Medium | audit-math-precision | Accumulated fees stay in balanceOf and are counted in the share price | YieldVault.sol:70-76,95-100 |
| 3 | Low | audit-math-precision | Redemption fee rounds down to zero for small redemptions | YieldVault.sol:72 |
| 4 | Critical | audit-state-validation | Vault does not track shares per user; anyone can redeem everyone's deposits | YieldVault.sol:58-78 |
| 5 | Medium | audit-state-validation | Emergency pause blocks redemptions, trapping user funds | YieldVault.sol:68,102-105 |
| 6 | Low | audit-state-validation | VaultRegistry accepts any vault/asset pair and deactivated vaults cannot be reactivated | VaultRegistry.sol:36-48 |

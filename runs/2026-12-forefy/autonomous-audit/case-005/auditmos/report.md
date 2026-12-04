# Auditmos Security Skills Audit: autonomous-audit/case-005

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-staking`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle (RewardOracle is a rate config, not a price feed), reentrancy (no callbacks or state after calls of concern), signature, slippage
**Files Analyzed:** `RewardOracle.sol`, `StakingPool.sol`, `interfaces/IStaking.sol`

> I'm using the **audit-staking** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 1 | High: 2 | Medium: 3 | Low: 3

---

# Staking & Reward Security Audit Report

**Contract:** RewardOracle, StakingPool, IStaking
**Skill:** `audit-staking`
**Vulnerabilities Found:** Critical: 0 | High: 2 | Medium: 1 | Low: 1

## [HIGH] Finding #1: Tier multiplier can be obtained without lockup by switching tier before claiming
**Pattern:** #4 - Flash / lockup bypass
**File:** `StakingPool.sol`
**Lines:** 75-84,98-106
**Function:** `stakeWithTier(), claimRewards(), unstake()`

### Description
The boost multiplier is read from the current lockupTier at claim time and applied to all accrued rewards, and claimRewards does not check the lockup. A user stakes at tier 0, later calls stakeWithTier(0, 2) and claims with a 1.5x boost, then calls stakeWithTier(0, 0) to drop the lockup and unstakes immediately.

### Vulnerable Code
```solidity
75:     function stakeWithTier(uint256 amount, uint8 tier) external notStopped {
76:         require(tier <= 2, "invalid tier");
77:         _updateRewards(msg.sender);
78:         token.transferFrom(msg.sender, address(this), amount);
79:         stakedBalance[msg.sender] += amount;
80:         totalStaked += amount;
81:         lockupTier[msg.sender] = tier;
82:         lockupStart[msg.sender] = block.number;
83:         emit Staked(msg.sender, amount, tier);
84:     }
// ...
98:     function claimRewards() external notStopped {
99:         _updateRewards(msg.sender);
100:         uint256 reward = pendingRewards[msg.sender];
101:         pendingRewards[msg.sender] = 0;
102:         uint8 tier = lockupTier[msg.sender];
103:         uint256 boostedReward = (reward * lockupMultiplierBps[tier]) / 10000;
104:         token.transfer(msg.sender, boostedReward);
105:         emit RewardClaimed(msg.sender, boostedReward);
106:     }
```

### Impact
- **Impact:** 50% extra rewards with no lock, paid from other stakers' tokens

### Proof of Concept
```solidity
pool.stake(100e18); vm.roll(block.number + 1000);
pool.stakeWithTier(0, 2); pool.claimRewards(); // 1.5x
pool.stakeWithTier(0, 0); pool.unstake(100e18); // no lockup
```

### Remediation
Store the boost per stake period, apply it only to rewards accrued while locked, and forbid lowering the tier during an active lockup.

**Gas Impact:** negligible

## [HIGH] Finding #2: Rewards are unfunded and paid from stakers' principal; per-user share formula over-issues
**Pattern:** #1/2 - reward accounting
**File:** `StakingPool.sol`
**Lines:** 86-96,104
**Function:** `_updateRewards(), claimRewards()`

### Description
Rewards are paid in the staking token from the same balance as principal, with no reward reserve. Each user's reward uses the current totalStaked at that user's update time instead of a global rewardPerToken index, so the sum over users is not bounded by rewardPerBlock * blocks (e.g. a user who updates while others have unstaked gets a share computed against a smaller totalStaked for the whole period). Claims eventually consume principal and the last stakers cannot unstake.

### Vulnerable Code
```solidity
86:     function _updateRewards(address user) internal {
87:         if (lastUpdateBlock[user] == 0) {
88:             lastUpdateBlock[user] = block.number;
89:             return;
90:         }
91:         uint256 blocks = block.number - lastUpdateBlock[user];
92:         uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
93:         uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
94:         pendingRewards[user] += reward;
95:         lastUpdateBlock[user] = block.number;
96:     }
// ...
104:         token.transfer(msg.sender, boostedReward);
```

### Impact
- **Impact:** pool insolvency, last withdrawers lose principal

### Proof of Concept
```solidity
// A and B stake 50 each; B unstakes at block 100; A updates at block 200:
// A's reward = 200 * rate * 100% although A owned 50% for the first 100 blocks
```

### Remediation
Use a global rewardPerTokenStored accumulator (Synthetix pattern) and a separate funded reward balance.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Reward rate changes apply retroactively to all unaccounted blocks
**Pattern:** #5 - Update Not Called After Reward Change
**File:** `StakingPool.sol`
**Lines:** 86-96,129-132
**Function:** `setRewardPerBlock(), _updateRewards()`

### Description
Changing rewardPerBlock does not checkpoint users, so the new rate applies to every block since each user's last update. Rate increases overpay and decreases underpay past periods.

### Vulnerable Code
```solidity
86:     function _updateRewards(address user) internal {
87:         if (lastUpdateBlock[user] == 0) {
88:             lastUpdateBlock[user] = block.number;
89:             return;
90:         }
91:         uint256 blocks = block.number - lastUpdateBlock[user];
92:         uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
93:         uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
94:         pendingRewards[user] += reward;
95:         lastUpdateBlock[user] = block.number;
96:     }
// ...
129:     function setRewardPerBlock(uint256 _rewardPerBlock) external {
130:         rewardPerBlock = _rewardPerBlock;
131:         emit RewardPerBlockUpdated(_rewardPerBlock);
132:     }
```

### Impact
- **Impact:** incorrect rewards for all users after each change

### Proof of Concept
```solidity
// rate 1e18 for 1000 blocks, then set to 10e18: unclaimed users get 10x for the past 1000 blocks
```

### Remediation
Checkpoint a global index before changing the rate.

**Gas Impact:** negligible

## [LOW] Finding #4: slash does not settle rewards before reducing the balance
**Pattern:** #6 - Balance Caching Issues
**File:** `StakingPool.sol`
**Lines:** 121-127
**Function:** `slash()`

### Description
slash lowers stakedBalance without calling _updateRewards, so the user's reward for blocks before the slash is later computed on the reduced balance (and the reduced totalStaked inflates other users' shares).

### Vulnerable Code
```solidity
121:     function slash(address user, uint256 amount) external onlyOwner {
122:         if (stakedBalance[user] < amount) revert InsufficientStake();
123:         stakedBalance[user] -= amount;
124:         totalStaked -= amount;
125:         token.transfer(treasury, amount);
126:         emit Slashed(user, amount, treasury);
127:     }
```

### Impact
- **Impact:** small misallocation of rewards after slashing

### Proof of Concept
```solidity
vm.roll(+1000); pool.slash(user, half); // user's 1000-block reward now computed on half balance
```

### Remediation
Call _updateRewards(user) at the start of slash.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Separate tokens:** Reward token cannot be same as staking token (prevents first depositor attack) | FAIL | rewards paid in the staking token out of the same balance (#3) |
| 2 | **No direct transfer dilution:** totalSupply tracks staked amounts, not token balance | PASS | totalStaked tracked separately |
| 3 | **Precision protection:** Minimum stake enforced or sufficient scaling to prevent rounding to zero | FAIL | share computed with 1e18 scaling but per-user and rounds |
| 4 | **Flash protection:** Time locks, minimum duration, or anti-sandwich mechanisms implemented | FAIL | no minimum duration for tier 0; tier can be switched (#2) |
| 5 | **Index updates:** updateReward called before AND after reward distribution | FAIL | rate changes not checkpointed (#5) |
| 6 | **Balance integrity:** Cached balances updated correctly during claims | FAIL | slash does not update rewards first (#8) |

---

# State Validation Audit Report

**Contract:** RewardOracle, StakingPool, IStaking
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 2 | Low: 1

## [CRITICAL] Finding #5: setRewardPerBlock has no access control: anyone can set an arbitrary rate and drain the pool
**Pattern:** #6 - Missing Access Control
**File:** `StakingPool.sol`
**Lines:** 129-132
**Function:** `setRewardPerBlock()`

### Description
setRewardPerBlock is external without onlyOwner. Because rewards are computed lazily as `blocks * rewardPerBlock * share`, an attacker who staked earlier sets the rate to a huge value, calls claimRewards, and receives the pool's whole token balance, which includes every staker's principal.

### Vulnerable Code
```solidity
129:     function setRewardPerBlock(uint256 _rewardPerBlock) external {
130:         rewardPerBlock = _rewardPerBlock;
131:         emit RewardPerBlockUpdated(_rewardPerBlock);
132:     }
```

### Impact
- **Attack Vector:** Direct, any address with a stake
- **Impact Severity:** theft of all staked tokens
- **Funds at Risk:** 100% of the pool

### Proof of Concept
```solidity
vm.startPrank(attacker); pool.stake(1e18); vm.roll(block.number + 1);
pool.setRewardPerBlock(token.balanceOf(address(pool)) * 1e18);
pool.claimRewards(); // receives entire balance (capped by balance)
```

### Remediation
Add onlyOwner (or read the capped, cooldown-protected rate from RewardOracle).

**Gas Impact:** negligible

## [MEDIUM] Finding #6: Division by zero when totalStaked is 0 blocks re-staking
**Pattern:** #3 - Unexpected Empty Inputs
**File:** `StakingPool.sol`
**Lines:** 91-93
**Function:** `_updateRewards()`

### Description
After a user who has staked before fully exits and totalStaked returns to 0, any later stake/stakeWithTier/claimRewards by that user computes `stakedBalance * 1e18 / totalStaked` with totalStaked == 0 and panics. The user can never stake again.

### Vulnerable Code
```solidity
91:         uint256 blocks = block.number - lastUpdateBlock[user];
92:         uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
93:         uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
```

### Impact
- **Impact Severity:** permanent DoS for returning users of an empty pool

### Proof of Concept
```solidity
pool.stake(1e18); pool.unstake(1e18); vm.roll(block.number+1);
vm.expectRevert(); pool.stake(1e18); // panic 0x12
```

### Remediation
Return early (only update lastUpdateBlock) when totalStaked == 0 or stakedBalance == 0.

**Gas Impact:** negligible

## [MEDIUM] Finding #7: ERC20 transfer/transferFrom return values ignored
**Pattern:** #4 - Unchecked Return Values
**File:** `StakingPool.sol`
**Lines:** 68,78,104,117,125
**Function:** `stake(), stakeWithTier(), claimRewards(), unstake(), slash()`

### Description
With tokens that return false, stake credits stakedBalance although no tokens arrived, letting a user later unstake other stakers' tokens. Fee-on-transfer tokens are also credited the full amount.

### Vulnerable Code
```solidity
68:         token.transferFrom(msg.sender, address(this), amount);
// ...
78:         token.transferFrom(msg.sender, address(this), amount);
// ...
104:         token.transfer(msg.sender, boostedReward);
```

### Impact
- **Impact Severity:** free stake credit, theft from other stakers

### Proof of Concept
```solidity
// token.transferFrom returns false
pool.stake(1000e18); // credited; pool.unstake(1000e18) takes others' tokens
```

### Remediation
Use SafeERC20 and credit the balance delta.

**Gas Impact:** negligible

## [LOW] Finding #8: RewardOracle's rate cap and cooldown are never used by StakingPool
**Pattern:** #6 - integration
**File:** `RewardOracle.sol`
**Lines:** 42-58
**Function:** `updateBaseRate(), getRecommendedRate()`

### Description
RewardOracle enforces MAX_REWARD_PER_BLOCK and an update cooldown, but StakingPool keeps its own rewardPerBlock and hard-coded multipliers and never reads the oracle, so those protections do nothing.

### Vulnerable Code
```solidity
42:     function updateBaseRate(uint256 newRate) external onlyAdmin {
43:         if (block.number < lastUpdated + UPDATE_COOLDOWN) revert CooldownActive();
44:         if (newRate > MAX_REWARD_PER_BLOCK) revert ExceedsMaxRate();
45:         emit BaseRateUpdated(baseRewardPerBlock, newRate);
46:         baseRewardPerBlock = newRate;
47:         lastUpdated = block.number;
48:     }
49: 
50:     function setTierMultiplier(uint8 tier, uint256 multiplierBps) external onlyAdmin {
51:         require(tier <= 2, "invalid tier");
52:         tierMultiplierBps[tier] = multiplierBps;
53:         emit TierMultiplierSet(tier, multiplierBps);
54:     }
55: 
56:     function getRecommendedRate(uint8 tier) external view returns (uint256) {
57:         return (baseRewardPerBlock * tierMultiplierBps[tier]) / 10000;
58:     }
```

### Impact
- **Impact Severity:** intended rate limits not enforced

### Proof of Concept
```solidity
oracle.updateBaseRate(1e18); // StakingPool.rewardPerBlock unchanged
```

### Remediation
Read the rate and multipliers from RewardOracle in StakingPool.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | tier boost without lockup (#2) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | totalStaked == 0 not handled (#4) |
| 4 | Return values from all function calls are checked | FAIL | ERC20 returns unchecked (#6) |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | setRewardPerBlock unrestricted (#1) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | PASS | unstake works while stopped |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** RewardOracle, StakingPool, IStaking
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #9: userShare is truncated before multiplying by blocks and rate
**Pattern:** #1/2 - Division Before Multiplication
**File:** `StakingPool.sol`
**Lines:** 92-93
**Function:** `_updateRewards()`

### Description
`userShare = staked * 1e18 / totalStaked` is truncated and then multiplied by `blocks * rewardPerBlock`. Tiny stakes in a large pool get share 0 and earn nothing.

### Vulnerable Code
```solidity
92:         uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
93:         uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
```

### Impact
- **Loss Magnitude:** dust per update; 100% for stakes below totalStaked/1e18

### Proof of Concept
```solidity
// totalStaked = 1e36, stake 1e17 -> share 0 -> reward 0
```

### Remediation
Compute `blocks * rewardPerBlock * staked / totalStaked` in one mulDiv.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | FAIL | share divided before multiplying by rate (#9) |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | small stakes earn 0 |
| 3 | Token amounts scaled to common precision before calculations | PASS |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | N/A |  |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
5. [Critical] setRewardPerBlock has no access control: anyone can set an arbitrary rate and drain the pool (StakingPool.sol:129-132)
1. [High] Tier multiplier can be obtained without lockup by switching tier before claiming (StakingPool.sol:75-84,98-106)
2. [High] Rewards are unfunded and paid from stakers' principal; per-user share formula over-issues (StakingPool.sol:86-96,104)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-staking | Tier multiplier can be obtained without lockup by switching tier before claiming | StakingPool.sol:75-84,98-106 |
| 2 | High | audit-staking | Rewards are unfunded and paid from stakers' principal; per-user share formula over-issues | StakingPool.sol:86-96,104 |
| 3 | Medium | audit-staking | Reward rate changes apply retroactively to all unaccounted blocks | StakingPool.sol:86-96,129-132 |
| 4 | Low | audit-staking | slash does not settle rewards before reducing the balance | StakingPool.sol:121-127 |
| 5 | Critical | audit-state-validation | setRewardPerBlock has no access control: anyone can set an arbitrary rate and drain the pool | StakingPool.sol:129-132 |
| 6 | Medium | audit-state-validation | Division by zero when totalStaked is 0 blocks re-staking | StakingPool.sol:91-93 |
| 7 | Medium | audit-state-validation | ERC20 transfer/transferFrom return values ignored | StakingPool.sol:68,78,104,117,125 |
| 8 | Low | audit-state-validation | RewardOracle's rate cap and cooldown are never used by StakingPool | RewardOracle.sol:42-58 |
| 9 | Low | audit-math-precision | userShare is truncated before multiplying by blocks and rate | StakingPool.sol:92-93 |

# Auditmos Security Skills Audit: logic-and-arithmetics/case-007

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-staking`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant on all entry points), signature, slippage
**Files Analyzed:** `StakingRewards.sol`, `interfaces/IStaking.sol`

> I'm using the **audit-staking** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 2 | High: 1 | Medium: 2 | Low: 2

---

# Staking & Reward Security Audit Report

**Contract:** StakingRewards, IStaking
**Skill:** `audit-staking`
**Vulnerabilities Found:** Critical: 2 | High: 1 | Medium: 0 | Low: 1

## [CRITICAL] Finding #1: stake does not update rewardDebt, so new stakers claim all historical rewards
**Pattern:** #6 - Balance Caching Issues
**File:** `StakingRewards.sol`
**Lines:** 82-89,106-108
**Function:** `stake(), _harvest()`

### Description
stake increases staked[msg.sender] but leaves rewardDebt unchanged (0 for a new user). The next harvest pays `staked * accRewardPerShare / 1e12 - rewardDebt`, i.e. rewards for the whole history of the pool on the freshly staked amount. An attacker stakes a large amount, harvests in the next block, and drains the reward token. Existing users who add to their stake are overpaid in the same way.

### Vulnerable Code
```solidity
82:     function stake(uint256 amount) external override nonReentrant whenNotPaused {
83:         if (amount == 0) revert ZeroAmount();
84:         _updatePool();
85:         if (!stakingToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
86:         totalStaked += amount;
87:         staked[msg.sender] += amount;
88:         emit Staked(msg.sender, amount);
89:     }
// ...
106:     function _harvest(address user) internal returns (uint256 reward) {
107:         reward = staked[user] * accRewardPerShare / 1e12 - rewardDebt[user];
108:         rewardDebt[user] = staked[user] * accRewardPerShare / 1e12;
```

### Impact
- **Attack Vector:** Direct, any user, can be flash-funded
- **Impact:** theft of the whole reward balance

### Proof of Concept
```solidity
vm.roll(block.number + 10000); // accRewardPerShare large
vm.prank(attacker); pool.stake(1_000_000e18);
vm.roll(block.number + 1); vm.prank(attacker); pool.harvest(); // receives history * stake
```

### Remediation
Harvest pending rewards before changing the stake and set `rewardDebt = staked * acc / 1e12` after every balance change.

**Gas Impact:** negligible

## [CRITICAL] Finding #2: distributeRewards is permissionless and transfers no tokens, so anyone can inflate accRewardPerShare
**Pattern:** #5 - Update Not Called After Reward Distribution / missing access control
**File:** `StakingRewards.sol`
**Lines:** 115-120
**Function:** `distributeRewards()`

### Description
Anyone can call distributeRewards(hugeAmount): accRewardPerShare increases by hugeAmount * 1e12 / totalStaked but no reward tokens are deposited. Any staker then harvests up to the contract's reward balance.

### Vulnerable Code
```solidity
115:     function distributeRewards(uint256 rewardAmount) external {
116:         if (totalStaked > 0) {
117:             accRewardPerShare += rewardAmount * 1e12 / totalStaked;
118:         }
119:         emit RewardsDistributed(rewardAmount);
120:     }
```

### Impact
- **Attack Vector:** Direct, any staker
- **Impact:** theft of all reward tokens

### Proof of Concept
```solidity
pool.stake(1e18); pool.distributeRewards(1e40); pool.harvest(); // takes all reward tokens
```

### Remediation
Restrict to the owner and pull rewardAmount with transferFrom.

**Gas Impact:** negligible

## [HIGH] Finding #3: unstake leaves rewardDebt at the pre-unstake balance, causing underflow DoS or lost rewards
**Pattern:** #6 - Balance Caching Issues
**File:** `StakingRewards.sol`
**Lines:** 91-99
**Function:** `unstake()`

### Description
_harvest sets rewardDebt from the old balance, then staked is reduced. The user's rewardDebt is now larger than staked * acc, so the next harvest/unstake reverts on underflow until enough new rewards accrue to cover the gap; those accrued rewards are effectively lost to the user. A partial unstake therefore locks the remaining stake in unstake (only emergencyWithdraw works, forfeiting rewards).

### Vulnerable Code
```solidity
91:     function unstake(uint256 amount) external override nonReentrant whenNotPaused {
92:         if (staked[msg.sender] < amount) revert InsufficientStake();
93:         _updatePool();
94:         _harvest(msg.sender);
95:         staked[msg.sender] -= amount;
96:         totalStaked -= amount;
97:         if (!stakingToken.transfer(msg.sender, amount)) revert TransferFailed();
98:         emit Unstaked(msg.sender, amount);
99:     }
```

### Impact
- **Impact:** DoS of unstake/harvest after partial withdrawals; users forfeit rewards

### Proof of Concept
```solidity
pool.stake(100e18); vm.roll(+100); pool.unstake(50e18);
vm.roll(+1); vm.expectRevert(); pool.unstake(50e18); // underflow
```

### Remediation
Recompute rewardDebt after changing staked.

**Gas Impact:** negligible

## [LOW] Finding #4: Staking and reward token can be the same
**Pattern:** #1 - Separate tokens
**File:** `StakingRewards.sol`
**Lines:** 60-65
**Function:** `constructor()`

### Description
No check that rewardToken != stakingToken; combined with the reward bugs above, harvests would pay out other users' principal.

### Vulnerable Code
```solidity
60:     constructor(address _stakingToken, address _rewardToken) {
61:         stakingToken = IERC20(_stakingToken);
62:         rewardToken = IERC20(_rewardToken);
63:         owner = msg.sender;
64:         lastRewardBlock = block.number;
65:     }
```

### Impact
- **Impact:** principal at risk if deployed with one token

### Proof of Concept
```solidity
new StakingRewards(t, t);
```

### Remediation
require(_stakingToken != _rewardToken).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Separate tokens:** Reward token cannot be same as staking token (prevents first depositor attack) | FAIL | staking and reward token may be the same (#7) |
| 2 | **No direct transfer dilution:** totalSupply tracks staked amounts, not token balance | PASS | totalStaked tracked |
| 3 | **Precision protection:** Minimum stake enforced or sufficient scaling to prevent rounding to zero | FAIL | 1e12 precision rounds rewards to 0 (#5) |
| 4 | **Flash protection:** Time locks, minimum duration, or anti-sandwich mechanisms implemented | FAIL | no flash protection; combined with #1 instant claims |
| 5 | **Index updates:** updateReward called before AND after reward distribution | FAIL | distributeRewards updates index without funds (#2) |
| 6 | **Balance integrity:** Cached balances updated correctly during claims | FAIL | rewardDebt not updated in stake/unstake (#1, #3) |

---

# Mathematical Precision Audit Report

**Contract:** StakingRewards, IStaking
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Finding #5: accRewardPerShare uses only 1e12 precision
**Pattern:** #2 - Rounding Down To Zero
**File:** `StakingRewards.sol`
**Lines:** 77,117
**Function:** `_updatePool(), distributeRewards()`

### Description
`reward * 1e12 / totalStaked` truncates. With 18-decimal staking tokens and totalStaked above reward * 1e12 (e.g. 1e9 tokens staked and 1e-6 tokens of reward per block) the increment is 0 and the rewards are lost; updates every block make it worse.

### Vulnerable Code
```solidity
77:             accRewardPerShare += reward * 1e12 / totalStaked;
// ...
117:             accRewardPerShare += rewardAmount * 1e12 / totalStaked;
```

### Impact
- **Loss Magnitude:** up to 100% of rewards in large pools with small rates

### Proof of Concept
```solidity
// totalStaked = 1e27, rewardRate = 1e14 -> 1e26/1e27 = 0 per block
```

### Remediation
Use 1e18 or higher precision and carry remainders.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | reward * 1e12 / totalStaked rounds to 0 (#5) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | 1e12 scale insufficient for 18-dec tokens |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | PASS | rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | PASS | per block |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** StakingRewards, IStaking
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #6: Rewards are not funded or bounded by the contract balance
**Pattern:** #1 - unfunded rewards
**File:** `StakingRewards.sol`
**Lines:** 145-150
**Function:** `setRewardRate()`

### Description
setRewardRate sets a rate and end block without pulling or checking reward tokens, so accrued rewards can exceed the balance and harvest/unstake revert with TransferFailed for late users (unstake bundles harvest).

### Vulnerable Code
```solidity
145:     function setRewardRate(uint256 _rewardRate, uint256 _rewardEndBlock) external onlyOwner {
146:         _updatePool();
147:         rewardRate = _rewardRate;
148:         rewardEndBlock = _rewardEndBlock;
149:         emit RewardRateUpdated(_rewardRate, _rewardEndBlock);
150:     }
```

### Impact
- **Impact:** unstake DoS when rewards are underfunded

### Proof of Concept
```solidity
pool.setRewardRate(1e18, block.number + 1e6); // contract holds 0 reward tokens; unstake reverts
```

### Remediation
Require balance >= rate * duration; let unstake proceed when the reward transfer fails.

**Gas Impact:** negligible

## [LOW] Finding #7: setRewardRate does not validate the end block
**Pattern:** #3 - validation
**File:** `StakingRewards.sol`
**Lines:** 145-150
**Function:** `setRewardRate()`

### Description
rewardEndBlock can be in the past or arbitrarily far in the future. Owner-only, Low.

### Vulnerable Code
```solidity
145:     function setRewardRate(uint256 _rewardRate, uint256 _rewardEndBlock) external onlyOwner {
146:         _updatePool();
147:         rewardRate = _rewardRate;
148:         rewardEndBlock = _rewardEndBlock;
149:         emit RewardRateUpdated(_rewardRate, _rewardEndBlock);
150:     }
```

### Impact
- **Impact:** misconfiguration

### Proof of Concept
```solidity
pool.setRewardRate(1e18, 0); // no rewards
```

### Remediation
Require _rewardEndBlock > block.number.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | PASS | zero amount rejected |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | rewardEndBlock not validated (#6) |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | rewardDebt inconsistent after stake/unstake (#1, #3) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | distributeRewards unrestricted (#2) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | PASS | emergencyWithdraw unpaused |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] stake does not update rewardDebt, so new stakers claim all historical rewards (StakingRewards.sol:82-89,106-108)
2. [Critical] distributeRewards is permissionless and transfers no tokens, so anyone can inflate accRewardPerShare (StakingRewards.sol:115-120)
3. [High] unstake leaves rewardDebt at the pre-unstake balance, causing underflow DoS or lost rewards (StakingRewards.sol:91-99)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-staking | stake does not update rewardDebt, so new stakers claim all historical rewards | StakingRewards.sol:82-89,106-108 |
| 2 | Critical | audit-staking | distributeRewards is permissionless and transfers no tokens, so anyone can inflate accRewardPerShare | StakingRewards.sol:115-120 |
| 3 | High | audit-staking | unstake leaves rewardDebt at the pre-unstake balance, causing underflow DoS or lost rewards | StakingRewards.sol:91-99 |
| 4 | Low | audit-staking | Staking and reward token can be the same | StakingRewards.sol:60-65 |
| 5 | Medium | audit-math-precision | accRewardPerShare uses only 1e12 precision | StakingRewards.sol:77,117 |
| 6 | Medium | audit-state-validation | Rewards are not funded or bounded by the contract balance | StakingRewards.sol:145-150 |
| 7 | Low | audit-state-validation | setRewardRate does not validate the end block | StakingRewards.sol:145-150 |

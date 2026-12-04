# Security Audit Report: forefy autonomous-audit case-005 (StakingPool, RewardOracle)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (StakingPool.sol, RewardOracle.sol, interfaces/IStaking.sol)`.

Summary: 4 proved, 3 confirmed (unproven), 1 detected candidates, 0 design tradeoffs, 0 discarded. Hotspots from HUNT: 8.

## 1. Proved Findings

### [CRITICAL] Anyone can call setRewardPerBlock and set an arbitrary rate, draining all staked tokens through claimRewards  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/StakingPool.sol` lines 129-132, `setRewardPerBlock`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

setRewardPerBlock has no onlyOwner modifier and no bound (RewardOracle's MAX_REWARD_PER_BLOCK and cooldown are not used). Any account can set a huge rate, wait one block and claimRewards; rewards are paid in the staking token from the pool balance, which is the stakers' principal.

**Impact:** Complete theft of all tokens in the pool.

**Exploit sketch:**

1. Alice stakes 1000e18
1. Eve stakes 1e18
1. Next block Eve setRewardPerBlock(1002000e18)
1. Eve claimRewards

Numeric example: Eve receives ~1000e18 of Alice's principal; pool left with <2e18 (test_exploit_HS001).

**Remediation:** Add onlyOwner and cap the rate (or read it from RewardOracle).

### [HIGH] Lockup tier can be changed at any time via stakeWithTier(0, tier): users claim past rewards with the 1.5x tier-2 boost and then downgrade to tier 0 to unstake without lockup  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/StakingPool.sol` lines 75-113, `stakeWithTier, claimRewards, unstake`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

stakeWithTier accepts amount 0 and overwrites lockupTier. claimRewards applies the multiplier of the current tier to all pending rewards, including those earned while in tier 0. unstake only enforces lockup for tier > 0, so after claiming the boost the user calls stakeWithTier(0, 0) and unstakes immediately.

**Impact:** Users get the maximum 1.5x boost without any lockup, over-distributing rewards at the expense of other stakers.

**Exploit sketch:**

1. Eve and Alice stake 100e18 at tier 0
1. 100 blocks pass
1. Eve stakeWithTier(0, 2); claimRewards
1. Eve stakeWithTier(0, 0); unstake(100e18)

Numeric example: Eve fair share 50e18, receives 75e18 and exits in the same block (test_exploit_HS002).

**Remediation:** Disallow tier changes while staked (or only upgrades with a fresh lockup), apply multipliers at accrual time, and require amount > 0.

### [HIGH] Reward accrual uses the user's current share of totalStaked for all elapsed blocks, so total rewards can exceed the emission rate  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/StakingPool.sol` lines 86-96, `_updateRewards`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

_updateRewards computes userShare = stakedBalance/totalStaked at update time and multiplies by all blocks since the user's last update. There is no global reward-per-token accumulator, so when others unstake, the remaining user is credited as if they held 100% for the whole period. Sum of accrued rewards is not bounded by rewardPerBlock * blocks; with rewards paid from the pool, later users cannot withdraw (insolvency). Division before multiplication (line 92-93) adds precision loss.

**Impact:** Over-distribution of rewards; pool becomes insolvent and principal is paid out as rewards.

**Exploit sketch:**

1. Alice stakes 1e18, Bob 999e18
1. 100 blocks
1. Bob unstakes (accrues ~99.9e18)
1. Alice claims: credited 100 blocks at 100% share

Numeric example: ~200e18 credited for 100e18 emitted (test_exploit_HS003).

**Remediation:** Use a Synthetix-style rewardPerTokenStored global accumulator updated on every stake change.

### [MEDIUM] _updateRewards reverts on division by zero when totalStaked is 0, blocking returning stakers  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/StakingPool.sol` lines 86-96, `_updateRewards, stake, stakeWithTier, claimRewards`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

For a user with lastUpdateBlock != 0, _updateRewards divides by totalStaked. If the pool is empty (all users unstaked) a returning user cannot stake (or claim) because the division reverts; the pool is stuck until a brand-new user stakes.

**Impact:** DoS of staking/claiming for previous stakers when the pool is empty.

**Exploit sketch:**

1. Alice stake 10e18
1. Alice unstake 10e18
1. Alice stake again -> panic 0x12

Numeric example: test_exploit_HS004.

**Remediation:** Skip the reward calculation when totalStaked == 0 or stakedBalance == 0.

## 2. Confirmed (Unproven)

### [MEDIUM] Rewards are paid from the same token balance that holds staker principal, with no separate reward reserve  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/StakingPool.sol` lines 98-106, `claimRewards`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

claimRewards transfers boosted rewards in the staking token with no accounting of a reward budget. Without enough separately funded rewards, every claim consumes other stakers' principal, and the last stakers to unstake cannot withdraw.

**Impact:** Insolvency for late withdrawers.

**Remediation:** Track a reward reserve and cap payouts at it; never pay rewards from totalStaked.

### [LOW] RewardOracle is not wired into StakingPool; its rate cap, cooldown and tier multipliers are never enforced  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/RewardOracle.sol` lines 42-58, `updateBaseRate, getRecommendedRate`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

StakingPool keeps its own rewardPerBlock and lockupMultiplierBps; nothing reads RewardOracle. Rate changes on the oracle have no effect, and the MAX_REWARD_PER_BLOCK/UPDATE_COOLDOWN safety limits do not protect the pool (which makes HS-001 unbounded). setTierMultiplier also has no upper bound.

**Impact:** Configuration drift; intended safety bounds absent.

**Remediation:** Read the rate and multipliers from RewardOracle, or remove it.

### [LOW] Unchecked return values of token transfer/transferFrom  (HS-007)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/StakingPool.sol` lines 66-127, `stake, stakeWithTier, claimRewards, unstake, slash`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

Return values of transfer/transferFrom are ignored (lines 68, 78, 104, 117, 125). With a token that returns false instead of reverting, stake credits balances without receiving tokens, letting a user mint stake for free and withdraw real tokens.

**Impact:** Free stake with non-reverting tokens.

**Remediation:** Use SafeERC20.

## 3. Detected Candidates

### [LOW] Any additional stake resets lockupStart, extending the lockup of the whole existing balance  (HS-008)

- **Status:** candidate | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/StakingPool.sol` lines 66-84, `stake, stakeWithTier`
- **DA chain:** ATTACK sustained (-2) / VERIFY degraded (-3). Degraded/mixed DA chain; no proof

stake and stakeWithTier set lockupStart = block.number for the entire balance, so topping up restarts the lockup of previously locked tokens.

**Impact:** Users' existing funds locked longer than expected.

**Remediation:** Track lockups per deposit or weight the start time.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` x5 (StakingPool 68,78,104,117,125): confirmed (HS-007, low impact with standard tokens). Medium `divide-before-multiply` in _updateRewards (92-93): precision loss, folded into HS-003. Medium `incorrect-equality` (lastUpdateBlock == 0): benign. Medium/Low `reentrancy-no-eth`/`benign` in stake/stakeWithTier: no exploitable reentrancy with a standard token. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `StakingPool` (src/StakingPool.sol): Stake an ERC20, accrue per-block rewards in the same token, optional lockup tiers with reward multipliers, owner slashing and emergency stop.
- `RewardOracle` (src/RewardOracle.sol): Admin-set base reward rate with cooldown and max, and tier multipliers; intended rate source for the pool.

**Key invariants:**

- INV-001: Only governance can change the reward rate, bounded by RewardOracle MAX_REWARD_PER_BLOCK.
- INV-002: Total rewards accrued across users <= rewardPerBlock * elapsed blocks.
- INV-003: Principal of stakers is never paid out as rewards (pool solvent for stakes).
- INV-004: Tier boost is only earned while locked for the tier duration.
- INV-005: Users can always stake/unstake when not stopped.

**Trust assumptions:**

- owner/admin honest
- stakers untrusted
- token is the staking and reward token

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | setRewardPerBlock has no access control |
| HS-002 | economic_differential | high | Tier can be changed at any time with amount 0: retroactive boost and lockup bypass |
| HS-003 | accounting_entitlement | high | Rewards use the user's current share of totalStaked retroactively instead of a global index |
| HS-004 | callback_liveness | medium | _updateRewards divides by totalStaked == 0 |
| HS-005 | semantic_consistency | medium | RewardOracle is never used; its rate bounds and cooldown are not enforced on the pool |
| HS-006 | token_oracle_statefulness | medium | Rewards are paid from the same token balance as principal (no reserve) |
| HS-007 | token_oracle_statefulness | low | Unchecked transfer/transferFrom |
| HS-008 | adversarial_deep | medium | stake() resets lockupStart, extending lockup of existing stake |

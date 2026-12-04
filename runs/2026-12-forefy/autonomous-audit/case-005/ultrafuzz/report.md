# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - setRewardPerBlock has no access control, so anyone can set an arbitrary reward rate and drain the pool](#h-01---setrewardperblock-has-no-access-control-so-anyone-can-set-an-arbitrary-reward-rate-and-drain-the-pool) |
| H-02 | [[H-02] - stakeWithTier lets a user switch tier at any time, bypassing lockups and applying boosts retroactively](#h-02---stakewithtier-lets-a-user-switch-tier-at-any-time-bypassing-lockups-and-applying-boosts-retroactively) |
| H-03 | [[H-03] - Rewards use the current totalStaked for the whole elapsed period, so emissions are not proportional and can exceed the schedule](#h-03---rewards-use-the-current-totalstaked-for-the-whole-elapsed-period-so-emissions-are-not-proportional-and-can-exceed-the-schedule) |
| M-01 | [[M-01] - Rewards are paid from the same token balance as principal, with no reward reserve](#m-01---rewards-are-paid-from-the-same-token-balance-as-principal-with-no-reward-reserve) |
| M-02 | [[M-02] - ERC20 transfer return values are ignored](#m-02---erc20-transfer-return-values-are-ignored) |
| L-01 | [[L-01] - _updateRewards divides by zero when totalStaked is 0, blocking returning stakers](#l-01---updaterewards-divides-by-zero-when-totalstaked-is-0-blocking-returning-stakers) |
| L-02 | [[L-02] - RewardOracle limits are not used by StakingPool](#l-02---rewardoracle-limits-are-not-used-by-stakingpool) |

The report contains 7 issues, with severity distribution 3 high, 2 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-005`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 45s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - setRewardPerBlock has no access control, so anyone can set an arbitrary reward rate and drain the pool

setRewardPerBlock lacks onlyOwner. Any account can set rewardPerBlock to a huge value, wait one block, and call claimRewards to receive a reward larger than the contract balance (it receives the whole balance, including every staker's principal, by choosing a rate that matches it). It can also set the rate to 0 to deny rewards to everyone. RewardOracle's MAX_REWARD_PER_BLOCK and cooldown are bypassed entirely.

### Severity

- **Impact**: High: All staked principal and reward tokens can be stolen.
- **Likelihood**: High: Any external account, one transaction plus a claim.
- **Source nodes**: `dynamic:threat:auth:reward-rate-unprotected`
- **Location**: `StakingPool.sol` lines 129-132, `setRewardPerBlock`

### Proof of Concept

1. Attacker stakes 1 token and waits one block.
2. Attacker calls setRewardPerBlock(poolBalance * totalStaked / stake).
3. Attacker calls claimRewards and receives the pool's whole balance.

### Remediation

Add onlyOwner to setRewardPerBlock, and bound it (for example by RewardOracle.MAX_REWARD_PER_BLOCK).

## [H-02] - stakeWithTier lets a user switch tier at any time, bypassing lockups and applying boosts retroactively

lockupTier is overwritten on every stakeWithTier call, even with amount 0. A user can (a) stake at tier 0 for a long time, call stakeWithTier(0, 2) just before claimRewards, and receive the 1.5x boost on rewards accrued without any lockup, because claimRewards applies the current tier's multiplier to all pending rewards; and (b) after staking at tier 2, call stakeWithTier(0, 0) to drop to tier 0 and unstake immediately, since unstake only enforces the lockup of the current tier.

### Severity

- **Impact**: High: Users take boosted rewards they did not earn, paid from the pool's tokens, and lockups are not enforced.
- **Likelihood**: High: Any staker, with a zero-amount call.
- **Source nodes**: `dynamic:threat:lockup:tier-switch`
- **Location**: `StakingPool.sol` lines 75-84, 98-119, `stakeWithTier, claimRewards, unstake`

### Proof of Concept

1. Alice stakes 100 tokens at tier 0 and waits 10000 blocks.
2. Alice calls stakeWithTier(0, 2) then claimRewards: she receives 1.5x rewards.
3. Alice calls stakeWithTier(0, 0) and unstake(100) in the same block with no lockup.

### Remediation

Store the tier per stake position, forbid lowering the tier while a lockup is active, and apply the multiplier when rewards accrue, not at claim.

## [H-03] - Rewards use the current totalStaked for the whole elapsed period, so emissions are not proportional and can exceed the schedule

_updateRewards computes `userShare = stakedBalance[user] * 1e18 / totalStaked` with the totalStaked at the moment of the update and multiplies by all blocks since the user's last update. There is no global reward accumulator. A user who has not updated for a long time gets a share based on whatever totalStaked is now: if other stakers unstake (or the user waits until they do), the user is credited as the sole staker for the whole period. Summed over users, credited rewards exceed `rewardPerBlock * blocks`.

### Severity

- **Impact**: High: Over-crediting is paid from the pool, which also holds principal, so other stakers' funds are consumed.
- **Likelihood**: Medium: Needs totalStaked to fall between a user's updates, which happens in normal use or can be arranged with a flash withdrawal by a large staker.
- **Source nodes**: `dynamic:threat:rewards:snapshot-share`
- **Location**: `StakingPool.sol` lines 86-96, `_updateRewards`

### Proof of Concept

1. Alice and Bob each stake 100; 1000 blocks pass with no updates.
2. Bob unstakes 100 (his update uses share 1/2).
3. Alice claims: her share is now 100/100 = 1 for all 1000 blocks, so she is credited 1000 * rate while Bob got 500 * rate; total 1500 * rate for 1000 blocks.

### Remediation

Use a global rewardPerTokenStored accumulator updated on every stake/unstake (MasterChef/Synthetix pattern).

## [M-01] - Rewards are paid from the same token balance as principal, with no reward reserve

claimRewards transfers rewards in the staking token from the contract balance, which is the stakers' principal. There is no funding function or separate reward accounting. Once rewards exceed any extra tokens sent to the contract, claims are paid out of other users' stakes and the last stakers cannot unstake.

### Severity

- **Impact**: High: Principal of remaining stakers is used to pay rewards; unstake reverts for the last users.
- **Likelihood**: Low: Depends on the owner not topping up rewards, which the contract does not track.
- **Source nodes**: `dynamic:threat:rewards:unfunded-from-principal`
- **Location**: `StakingPool.sol` lines 98-106, `claimRewards`

### Proof of Concept

1. Alice and Bob stake 100 each; no reward tokens are added.
2. After enough blocks Alice claims 100 tokens of rewards.
3. Bob's unstake(100) reverts because only 100 tokens remain after Alice also unstakes.

### Remediation

Track a separate reward reserve and cap claims at it, or pay rewards in a separate funded token.

## [M-02] - ERC20 transfer return values are ignored

transferFrom in stake/stakeWithTier and transfer in claimRewards/unstake/slash ignore the returned bool. With a token that returns false, stake credits stakedBalance without receiving tokens, and the attacker can later unstake real tokens of other users.

### Severity

- **Impact**: High: Free stake credit can be withdrawn as other users' tokens.
- **Likelihood**: Low: Only with a staking token that returns false instead of reverting.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `StakingPool.sol` lines 68, 78, 104, 117, 125, `stake, stakeWithTier, claimRewards, unstake, slash`

### Proof of Concept

1. Token returns false on failed transferFrom.
2. Attacker with no balance calls stake(1000): stakedBalance becomes 1000.
3. Attacker unstakes 1000 real tokens deposited by others.

### Remediation

Use SafeERC20.

## [L-01] - _updateRewards divides by zero when totalStaked is 0, blocking returning stakers

For a user with a non-zero lastUpdateBlock, _updateRewards always divides by totalStaked. When every staker has left (totalStaked == 0), a returning user's stake, stakeWithTier and claimRewards revert with division by zero until a brand-new user stakes first.

### Severity

- **Impact**: Medium: Returning users cannot stake or claim pending rewards while the pool is empty.
- **Likelihood**: Low: Requires the pool to be fully emptied.
- **Source nodes**: `dynamic:threat:rewards:div-by-zero`
- **Location**: `StakingPool.sol` lines 91-92, `_updateRewards`

### Proof of Concept

1. Alice stakes and unstakes everything; totalStaked = 0.
2. Alice calls stake(10): _updateRewards divides by zero and reverts.

### Remediation

Skip the share computation when totalStaked == 0 (or stakedBalance == 0).

## [L-02] - RewardOracle limits are not used by StakingPool

RewardOracle defines MAX_REWARD_PER_BLOCK, an update cooldown and tier multipliers, but StakingPool keeps its own hardcoded rewardPerBlock and lockupMultiplierBps and never reads the oracle. Rate caps and multiplier changes made in the oracle have no effect.

### Severity

- **Impact**: Low: Configuration in RewardOracle is ineffective; the real risk is covered by the missing access control finding.
- **Likelihood**: High: Always.
- **Source nodes**: `dynamic:threat:oracle:unused-reward-oracle`
- **Location**: `StakingPool.sol` lines 20, 24-25, 129-132; RewardOracle.sol 42-58, `setRewardPerBlock`

### Proof of Concept

1. Admin lowers the base rate in RewardOracle.
2. StakingPool still pays rewardPerBlock = 1e18.

### Remediation

Read rate and multipliers from RewardOracle or remove it.

## Non-production outcomes

None.

## Goal search coverage

- `dynamic:threat:auth:reward-rate-unprotected`: 1 finding (promoted)
- `dynamic:threat:lockup:tier-switch`: 1 finding (promoted)
- `dynamic:threat:rewards:snapshot-share`: 1 finding (promoted)
- `dynamic:threat:rewards:unfunded-from-principal`: 1 finding (promoted)
- `dynamic:threat:rewards:div-by-zero`: 1 finding (promoted)
- `dynamic:threat:oracle:unused-reward-oracle`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

# scv-scan report: autonomous-audit case-005

Scope: `src/StakingPool.sol`, `src/RewardOracle.sol`, `src/interfaces/IStaking.sol` (pragma ^0.8.0).

### Insufficient Access Control: setRewardPerBlock is callable by anyone

**File:** `StakingPool.sol` L129-L132
**Severity:** Critical

**Description:** `setRewardPerBlock` has no `onlyOwner` modifier. Any address can set `rewardPerBlock` to a huge value, wait one block, and call `claimRewards`. Rewards are paid from the same token balance that holds the stakes, so the attacker drains all staked tokens. Anyone can also set it to 0 to stop all rewards.

**Code:**
```solidity
function setRewardPerBlock(uint256 _rewardPerBlock) external {
    rewardPerBlock = _rewardPerBlock;
```

**Recommendation:** Add `onlyOwner` and an upper bound (for example the oracle's `MAX_REWARD_PER_BLOCK`).

### Insufficient Access Control / Requirement Violation: lockup bypass by changing tier

**File:** `StakingPool.sol` L75-L84, L98-L119
**Severity:** High

**Description:** `stakeWithTier` overwrites `lockupTier` with no check against the current tier and accepts `amount == 0`. A user stakes at tier 2 (1.5x boost), then calls `stakeWithTier(0, 0)` to drop to tier 0 and unstakes immediately, skipping the lockup. The reverse also works: a tier 0 staker accrues rewards with no lockup, then calls `stakeWithTier(1, 2)` just before `claimRewards`, and the 1.5x multiplier applies to all rewards accrued before the tier change.

**Code:**
```solidity
lockupTier[msg.sender] = tier;
lockupStart[msg.sender] = block.number;
...
uint256 boostedReward = (reward * lockupMultiplierBps[tier]) / 10000;
```

**Recommendation:** Do not allow lowering the tier while a lockup is active. Apply the multiplier when rewards accrue, not at claim time.

### Reward accounting: rewards depend on the current share over the whole period and are not funded

**File:** `StakingPool.sol` L86-L96, L121-L127
**Severity:** High

**Description:** `_updateRewards` pays `blocks * rewardPerBlock * (stakedBalance / totalStaked)` using each user's share at update time, not a global reward-per-token accumulator. The total paid to all users is therefore not bounded by `rewardPerBlock * blocks`. A user who stays idle while others unstake gets their whole idle period credited at their newly inflated share. Rewards are paid from the pool's token balance, which also holds the stakes, so later unstakers can be left insolvent. `slash` changes `stakedBalance` without settling the user's rewards first.

**Code:**
```solidity
uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
```

**Recommendation:** Use a global `rewardPerTokenStored` accumulator (Synthetix pattern), keep reward funds separate from stakes, and call `_updateRewards` in `slash`.

### DoS with Unexpected Revert: division by zero when totalStaked is 0

**File:** `StakingPool.sol` L91-L92
**Severity:** Medium

**Description:** When `totalStaked == 0` and the user has an existing `lastUpdateBlock` (for example after everyone unstaked or was slashed), `_updateRewards` divides by zero. `stake`, `stakeWithTier` and `claimRewards` then revert for that user until someone else stakes.

**Code:**
```solidity
uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
```

**Recommendation:** Return early when `totalStaked == 0` or `stakedBalance[user] == 0`.

### Unchecked ERC20 Return Values / Inadherence to Standards

**File:** `StakingPool.sol` L68, L78, L104, L117, L125
**Severity:** Medium

**Description:** Raw `transfer`/`transferFrom` calls ignore the returned bool. With a token that returns `false` on failure, `stake` credits `stakedBalance` without receiving tokens, and the attacker can then unstake real tokens of other users. Fee-on-transfer tokens are not accounted for either.

**Code:**
```solidity
token.transferFrom(msg.sender, address(this), amount);
stakedBalance[msg.sender] += amount;
```

**Recommendation:** Use `SafeERC20` and measure the balance before and after.

### Unused contract: RewardOracle is never consulted

**File:** `RewardOracle.sol` L1-L63; `StakingPool.sol` L20, L25
**Severity:** Low

**Description:** `RewardOracle` enforces a cooldown and a `MAX_REWARD_PER_BLOCK` cap, but `StakingPool` never reads it and uses its own hard-coded `rewardPerBlock` and `lockupMultiplierBps`. The oracle's safety limits therefore do nothing. `setTierMultiplier` also has no upper bound.

**Recommendation:** Read the rate from the oracle or remove it. Bound the tier multipliers.

## Discarded candidates

- Reentrancy on token calls: the token is a fixed trusted ERC20 with no hooks, and state is mostly updated before transfers.
- `block.number` lockups: these span many blocks, not tight windows.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 2     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 0     |

# scv-scan report: logic-and-arithmetics case-007

Scope: `src/StakingRewards.sol`, `src/interfaces/IStaking.sol` (pragma ^0.8.0).

### Insufficient Access Control: distributeRewards is permissionless and unfunded

**File:** `StakingRewards.sol` L115-L120
**Severity:** Critical

**Description:** Anyone can call `distributeRewards(hugeAmount)`. It increases `accRewardPerShare` without transferring any reward tokens. An attacker with even a tiny stake inflates the accumulator and then `harvest`s the contract's whole reward token balance.

**Code:**
```solidity
function distributeRewards(uint256 rewardAmount) external {
    if (totalStaked > 0) {
        accRewardPerShare += rewardAmount * 1e12 / totalStaked;
```

**Recommendation:** Restrict it to the owner and pull `rewardAmount` with `transferFrom` in the same call.

### stake does not settle rewards or update rewardDebt: new stakers claim past rewards

**File:** `StakingRewards.sol` L82-L89, L106-L113
**Severity:** Critical

**Description:** `stake` increases `staked[msg.sender]` but leaves `rewardDebt` unchanged (0 for a new user). The next `harvest` pays `staked * accRewardPerShare / 1e12 - 0`, which includes all rewards accrued since launch. An attacker stakes a large amount (flash-loaned if possible), harvests in the same block, and drains the reward pool. Existing stakers who add stake are paid rewards on the new amount retroactively in the same way.

**Recommendation:** In `stake`, harvest pending rewards first, then set `rewardDebt = staked * accRewardPerShare / 1e12` after updating `staked`.

### unstake leaves rewardDebt stale: underflow DoS

**File:** `StakingRewards.sol` L91-L99, L106-L113, L132-L143
**Severity:** High

**Description:** `_harvest` sets `rewardDebt` from the old `staked`, and then `unstake` lowers `staked` without recalculating `rewardDebt`. Afterwards `staked * acc / 1e12 < rewardDebt`, so the next `harvest`, `unstake` and `pendingReward` revert on underflow until accrual catches up. A full partial unstake can lock the remaining stake (only `emergencyWithdraw` works, which forfeits rewards).

**Recommendation:** Recalculate `rewardDebt` after every change to `staked`.

### Lack of Precision: 1e12 accumulator scale

**File:** `StakingRewards.sol` L77, L117
**Severity:** Low

**Description:** `reward * 1e12 / totalStaked` truncates to 0 when `totalStaked` is large compared with the per-update reward (for example 18-decimal staking tokens with large supply staked and a small `rewardRate`), so those rewards are lost.

**Recommendation:** Use a 1e18 (or larger) precision factor.

### setRewardRate has no funding or end-block check

**File:** `StakingRewards.sol` L145-L150
**Severity:** Low

**Description:** The owner can set a rate and end block that the reward balance cannot cover, and can set `rewardEndBlock` in the past. Late harvesters then revert on `TransferFailed` because rewards were promised but never funded.

**Recommendation:** Require `rewardToken.balanceOf(this) >= rate * (end - block.number)`.

## Discarded candidates

- Reentrancy: `nonReentrant` is on all external mutators.
- `emergencyWithdraw` resets debt correctly.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 2     |
| High     | 1     |
| Medium   | 0     |
| Low      | 2     |
| Info     | 0     |

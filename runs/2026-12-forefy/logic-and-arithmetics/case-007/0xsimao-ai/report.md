# Security Review — StakingRewards

**Scope:** 2 files, 1 contract (StakingRewards.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 1 Medium · 1 Info

A MasterChef-style single-pool staking contract. Users stake `stakingToken`; rewards accrue per staked unit via `accRewardPerShare` and a per-block `rewardRate` bounded by `rewardEndBlock`, tracked per user with `rewardDebt`. Rewards are paid in `rewardToken` from the contract's balance. The invariant that must hold is the MasterChef one: `pending = staked * accRewardPerShare / 1e12 - rewardDebt`, with `rewardDebt` resynced on every stake/unstake. The party left short is an existing staker whose rewards a newcomer siphons, or the reward reservoir.

## Systemic observations

`stake` and `unstake` break the `rewardDebt` resync discipline that the accumulator relies on, and `distributeRewards` is an unguarded, token-less accumulator bump.

## H-1. `stake` does not settle or resync `rewardDebt`, letting a new staker claim historical rewards

**Description:**

`stake` calls `_updatePool` but never calls `_harvest` and never updates `rewardDebt[msg.sender]` (StakingRewards.sol:95-101). In the MasterChef pattern, after changing `staked` the contract must set `rewardDebt = staked * accRewardPerShare / 1e12`. Because it does not, a fresh staker has `rewardDebt == 0` while `staked` jumps to their deposit, so their first `pendingReward` is `staked * accRewardPerShare / 1e12` — the entire accumulator, as if they had been staked since inception. An existing staker who adds to their position likewise gets retroactive rewards on the increment.

Attack path: 1. Alice stakes 100 at block 0; `accRewardPerShare` grows to `X`. 2. Bob stakes 100; `_updatePool` sets `accRewardPerShare = X`, `rewardDebt[Bob] = 0`. 3. Bob calls `harvest` and receives `100 * X / 1e12`, equal to Alice's entire accrued reward, halving what Alice can collect.

Impact: theft of accrued rewards from existing stakers / reward-pool drain. High.

**Recommended Mitigation:**

In `stake`, `_harvest(msg.sender)` (or at minimum set `rewardDebt[msg.sender] = staked[msg.sender] * accRewardPerShare / 1e12`) after updating `staked`.

**Fix review:**

## H-2. `distributeRewards` is unprotected and moves no tokens

**Description:**

`distributeRewards` (StakingRewards.sol:130) has no access control and takes a caller-supplied `rewardAmount`, bumping `accRewardPerShare += rewardAmount * 1e12 / totalStaked` without transferring any `rewardToken` in. Anyone can inflate the accumulator arbitrarily and then `harvest` real `rewardToken` out of the contract, draining the reward reservoir (and the rewards other stakers were owed).

Attack path: 1. Attacker stakes a small amount. 2. Calls `distributeRewards(huge)` — no tokens required. 3. `harvest` pays out `staked * accRewardPerShare / 1e12` in real `rewardToken`.

Impact: theft of the entire reward-token balance. High.

**Recommended Mitigation:**

Restrict `distributeRewards` to the owner and require it to `transferFrom` the `rewardAmount` of `rewardToken` into the contract before bumping the accumulator.

**Fix review:**

## M-1. `unstake` leaves `rewardDebt` above the new position, bricking later harvests

**Description:**

`unstake` calls `_harvest` (which sets `rewardDebt = staked * accRewardPerShare / 1e12` using the pre-decrement `staked`) and only then does `staked -= amount` (StakingRewards.sol:104-110). So after a partial unstake, `rewardDebt` reflects the larger old stake while `staked` is smaller. The next `_harvest` computes `staked * accRewardPerShare / 1e12 - rewardDebt`, which is negative and underflows (Solidity ≥0.8), reverting. The user cannot harvest again until `accRewardPerShare` rises enough to cover the gap.

**Recommended Mitigation:**

Recompute `rewardDebt[user] = staked[user] * accRewardPerShare / 1e12` *after* decrementing `staked` in `unstake`.

**Fix review:**

## I-1. Rewards are unfunded by design

**Description:**

Rewards are paid from the contract's `rewardToken` balance with no funding accounting; combined with H-2 there is no guarantee the balance covers accrued rewards.

**Recommended Mitigation:**

Track funded reward balance and reconcile against accrued rewards.

**Fix review:**

## Unverified leads

- `setRewardRate` — can set `rewardEndBlock` in the past, which `_updatePool` handles via the `endBlock` clamp, but interactions with a mid-stream rate change over an already-elapsed window deserve a direct check.

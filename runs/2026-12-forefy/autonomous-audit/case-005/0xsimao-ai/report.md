# Security Review — StakingPool / RewardOracle

**Scope:** 2 files, 2 contracts (StakingPool.sol, RewardOracle.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 2 Medium · 1 Info

The protocol is a single-token staking pool. Users stake an ERC20, accrue rewards at `rewardPerBlock` pro-rata to their share of `totalStaked`, and claim them boosted by a lockup-tier multiplier. The same token is used for stake and rewards, and the pool holds the pooled stake. Tracked totals: `stakedBalance[user]`, `totalStaked`, `pendingRewards[user]`. `RewardOracle` is a separate admin-managed rate advisor. The party left short is whoever withdraws last, because rewards are paid out of the same balance that backs everyone's principal.

## Systemic observations

Rewards have no dedicated funding source and are transferred from the pool's token balance, which is the staked principal. The rate that drives those payouts is writable by anyone.

## H-1. `StakingPool::setRewardPerBlock()` has no access control

**Description:**

`setRewardPerBlock` (StakingPool.sol:147) is `external` with no `onlyOwner` modifier and no bound. Anyone can set `rewardPerBlock` to an arbitrary value. An attacker sets it to a huge number, lets `_updateRewards` accrue, then `claimRewards` pays out `blocks * rewardPerBlock * share`, transferring the pool's entire token balance (every staker's principal) to the attacker.

Attack path: 1. Attacker stakes a nominal amount so `stakedBalance > 0`. 2. Attacker calls `setRewardPerBlock(type-large)`. 3. After one or more blocks, `claimRewards` computes an enormous reward and `token.transfer` sends it. 4. The pool is drained; remaining stakers cannot unstake.

Impact: theft of all staked funds. Victims: all other stakers. High.

**Recommended Mitigation:**

Add `onlyOwner` to `setRewardPerBlock` (and ideally a max-rate bound like `RewardOracle.MAX_REWARD_PER_BLOCK`).

**Fix review:**

## H-2. Rewards are paid from staked principal, leaving the pool insolvent

**Description:**

`claimRewards` (StakingPool.sol:120) and the stake accounting share one token balance: there is no separate reward reservoir and no funding function. Every claimed reward (and the tier boost in `boostedReward = reward * lockupMultiplierBps[tier] / 10000`) is transferred out of the balance that also backs `stakedBalance`. `totalStaked` is never decremented by reward payouts, so the invariant `Σ stakedBalance <= token.balanceOf(pool)` breaks as soon as any reward is claimed. Running the Last-User-Out test: once earlier stakers claim rewards and unstake, the final staker's `unstake` reverts because the balance is short by the total rewards paid.

**Recommended Mitigation:**

Fund rewards from a dedicated pool/reservoir distinct from staked principal, or mint reward tokens; never pay rewards out of staked balance.

**Fix review:**

## M-1. `_updateRewards` divides by `totalStaked`, reverting when it is zero

**Description:**

`_updateRewards` computes `userShare = (stakedBalance[user] * 1e18) / totalStaked` (StakingPool.sol:109). When `totalStaked == 0` — reachable after all stakers unstake or are slashed — any call path that reaches the division (a user whose `lastUpdateBlock != 0` calling `claimRewards`, or `stake`/`stakeWithTier` when the caller still has a stale `lastUpdateBlock`) reverts with a division-by-zero. This can temporarily brick staking/claiming until someone else stakes.

**Recommended Mitigation:**

Guard the division: if `totalStaked == 0`, skip accrual (set `lastUpdateBlock` and return).

**Fix review:**

## M-2. Tier boost is applied to all accrued rewards using the tier current at claim time

**Description:**

`claimRewards` boosts the entire `pendingRewards` by `lockupMultiplierBps[lockupTier[msg.sender]]`, where the tier is whatever the user most recently set via `stakeWithTier`. A user can accrue rewards at tier 0, then call `stakeWithTier(dust, 2)` to raise their tier to the 1.5x multiplier, and claim the whole backlog boosted — without having committed to the tier-2 lockup for that period. The multiplier is retroactive rather than applied per-block to the stake that earned it.

**Recommended Mitigation:**

Apply the tier multiplier per accrual period inside `_updateRewards` using the tier in force at that time, not at claim time.

**Fix review:**

## I-1. `RewardOracle` is not consumed by `StakingPool`

**Description:**

`StakingPool` holds its own `rewardPerBlock` and `lockupMultiplierBps` and never reads `RewardOracle.getRecommendedRate`/`currentRate`. The oracle's rate cap and cooldown therefore protect nothing; the pool's own `setRewardPerBlock` (H-1) is unprotected.

**Recommended Mitigation:**

Drive the pool's rate from `RewardOracle` (inheriting its bounds/cooldown) or remove the oracle.

**Fix review:**

## Unverified leads

- `StakingPool::_updateRewards` — the pro-rata share is snapshotted only at each user's own update using the current `totalStaked`, so stale snapshots can over- or under-distribute between cohorts; a precise two-user timeline was not fully quantified.

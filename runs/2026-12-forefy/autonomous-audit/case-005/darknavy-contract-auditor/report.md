# 🔐 contract-auditor — case-005

`StakingPool.sol` · `RewardOracle.sol` · `interfaces/IStaking.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Unrestricted setRewardPerBlock Lets Anyone Drain The Pool |
| 2 | High | Mutable Lockup Tier Gives Retroactive Boost And Lockup Escape |
| 3 | Medium | Reward Share Uses Current totalStaked, Over-Emitting Rewards |
| 4 | Medium | Rewards Are Paid Out Of Staked Principal |
| 5 | Low | Division By Zero When Pool Is Empty Blocks Returning Stakers |
| 6 | Low | Unchecked ERC20 Transfer Return Values |
| 7 | Info | RewardOracle Is Never Consulted By StakingPool |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| StakingPool.sol | 8 / 8 | DFS by Agent 1 (staking and rewards) |
| RewardOracle.sol | 3 / 3 | DFS by Agent 2 (reward oracle) |

---

## [Critical] 1. Unrestricted setRewardPerBlock Lets Anyone Drain The Pool

> `StakingPool.setRewardPerBlock(hugeRate)`
>   → `claimRewards()` → `_updateRewards()` → `token.transfer(msg.sender, boostedReward)` → **entire token balance stolen**

`StakingPool.setRewardPerBlock` · guard: **none**

**Precondition** — attacker holds any stake (`stakedBalance > 0`) for at least one block

**Impact** — all staked tokens of every user are transferred to the attacker; pool insolvent

**Description** — `setRewardPerBlock` (L129-132) has no `onlyOwner`, so an attacker sets `rewardPerBlock` to a value where `blocks * rewardPerBlock * userShare / 1e18` equals the pool balance and claims it, since rewards come from the same token balance as principal.

**Assumptions** — none; any EOA can call.

```diff
-    function setRewardPerBlock(uint256 _rewardPerBlock) external {
+    function setRewardPerBlock(uint256 _rewardPerBlock) external onlyOwner {
```

---

## [High] 2. Mutable Lockup Tier Gives Retroactive Boost And Lockup Escape

> `StakingPool.stake(amount)` (tier 0, no lock) → accrue rewards
>   → `stakeWithTier(1, 2)` → `claimRewards()` → **1.5x on all past rewards**
>     → `stakeWithTier(1, 0)` → `unstake(all)` → **no lockup served**

`StakingPool.stakeWithTier` · guard: **none**

**Precondition** — any staker; costs 2 wei of extra stake

**Impact** — attacker earns the top 1.5x multiplier on rewards accrued without any lockup, at the expense of the pool's principal; tier-2 stakers can drop to tier 0 and exit early

**Description** — `stakeWithTier` overwrites `lockupTier` for the whole balance at any time (L81), `claimRewards` applies the current tier's multiplier to all accrued rewards (L102-103), and `unstake` checks only the current tier (L110-113), so a user switches to tier 2 just before claiming and to tier 0 just before unstaking.

**Assumptions** — none beyond normal token approvals.

```diff
+        require(tier >= lockupTier[msg.sender], "cannot lower tier");
         lockupTier[msg.sender] = tier;
```

---

## [Medium] 3. Reward Share Uses Current totalStaked, Over-Emitting Rewards

> `StakingPool.claimRewards()` / `stake()` / `unstake()`
>   → `_updateRewards(user)` → `userShare = stakedBalance[user] * 1e18 / totalStaked` → **share for whole elapsed period computed from current total**

`StakingPool._updateRewards` · guard: **none**

**Precondition** — multiple stakers; one updates after others have unstaked (or the attacker withdraws a second account's stake first)

**Impact** — a user is credited as if they held the current share during the whole interval; total emissions exceed `rewardPerBlock` per block, paid from other stakers' principal

**Description** — rewards are computed per user from `blocks` since that user's last update times the share at update time (L91-93) instead of a global reward-per-token accumulator, so a staker who updates after `totalStaked` drops (e.g. after their own second account unstakes) receives up to the full `rewardPerBlock` for every elapsed block.

**Assumptions** — profit scales with `rewardPerBlock` (1e18 default) and idle time; a two-account simulation confirms.

```diff
-        uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
-        uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
+        // use a global rewardPerTokenStored accumulator updated on every stake/unstake
```

---

## [Medium] 4. Rewards Are Paid Out Of Staked Principal

> `StakingPool.claimRewards()`
>   → `token.transfer(msg.sender, boostedReward)` → **pays rewards from users' stake**

`StakingPool.claimRewards` · guard: **notStopped**

**Precondition** — reward token equals stake token and no separate funding exists

**Impact** — claims reduce the balance backing `totalStaked`; the last stakers to `unstake` cannot withdraw their principal

**Description** — rewards and stakes are the same `token` with no reward reserve accounting, so every `claimRewards` (L104) transfers tokens that back other users' `stakedBalance`, making the pool insolvent once emissions exceed any donated surplus.

**Assumptions** — assumes owner does not separately top up rewards; there is no funding function.

```diff
+    uint256 public rewardReserve; // funded separately; claims must be <= rewardReserve
```

---

## [Low] 5. Division By Zero When Pool Is Empty Blocks Returning Stakers

> `StakingPool.stake()` (user with lastUpdateBlock != 0, totalStaked == 0)
>   → `_updateRewards()` → `/ totalStaked` → **panic revert**

`StakingPool._updateRewards` · guard: **none**

**Precondition** — every staker has unstaked (`totalStaked == 0`) and a previous staker tries to stake or claim again

**Impact** — returning users cannot stake or claim until a first-time user stakes

**Description** — `_updateRewards` divides by `totalStaked` (L92) without a zero check for users whose `lastUpdateBlock` is already set.

---

## [Low] 6. Unchecked ERC20 Transfer Return Values

> `stake()` / `stakeWithTier()` / `claimRewards()` / `unstake()` / `slash()`
>   → `token.transfer*()` → **false return ignored**

`StakingPool.stake` · guard: **none**

**Precondition** — staking token returns `false` on failure instead of reverting

**Impact** — a failed `transferFrom` still credits `stakedBalance`, allowing free stake

**Description** — return values of `transferFrom` (L68, L78) and `transfer` (L104, L117, L125) are ignored.

---

## [Informational] 7. RewardOracle Is Never Consulted By StakingPool

> `RewardOracle.updateBaseRate()` / `setTierMultiplier()`
>   → (no link) → `StakingPool.rewardPerBlock` / `lockupMultiplierBps` → **oracle settings have no effect**

`RewardOracle.updateBaseRate` · guard: **onlyAdmin**

**Precondition** — none (code concern)

**Impact** — the cooldown and `MAX_REWARD_PER_BLOCK` cap in RewardOracle (L8-9, L43-44) do not protect StakingPool, whose rate and multipliers are independent

**Description** — StakingPool keeps its own `rewardPerBlock` (L20) and `lockupMultiplierBps` (L25) and never reads RewardOracle.

# 🔐 contract-auditor — case-007

`StakingRewards.sol` · `interfaces/IStaking.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | stake Never Sets rewardDebt, New Stake Claims Past Rewards |
| 2 | Critical | Unrestricted distributeRewards Inflates Rewards Without Funding |
| 3 | Medium | Partial Unstake Leaves Stale rewardDebt And Locks Harvests |
| 4 | Low | 1e12 Reward Precision Truncates Rewards For Large Stakes |
| 5 | Info | setRewardRate Does Not Check Reward Funding |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| StakingRewards.sol | 7 / 7 | DFS by Agent 1 (staking rewards) |

---

## [Critical] 1. stake Never Sets rewardDebt, New Stake Claims Past Rewards

> `StakingRewards.stake(amount)` (fresh address)
>   → `staked[msg.sender] += amount` (rewardDebt stays 0)
>     → `harvest()` → `staked * accRewardPerShare / 1e12 - 0` → **all historical rewards paid**

`StakingRewards.stake` · guard: **nonReentrant, whenNotPaused**

**Precondition** — `accRewardPerShare > 0` (any time after rewards started)

**Impact** — the attacker drains the entire reward token balance by staking, harvesting, unstaking and repeating from fresh addresses; existing stakers' rewards are stolen

**Description** — `stake` (L82-89) neither harvests pending rewards nor sets `rewardDebt[msg.sender] = staked * accRewardPerShare / 1e12`, so newly added stake is credited with the full accumulated reward per share.

**Assumptions** — none.

```diff
         _updatePool();
+        _harvest(msg.sender);
         if (!stakingToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
         totalStaked += amount;
         staked[msg.sender] += amount;
+        rewardDebt[msg.sender] = staked[msg.sender] * accRewardPerShare / 1e12;
```

---

## [Critical] 2. Unrestricted distributeRewards Inflates Rewards Without Funding

> `StakingRewards.distributeRewards(hugeAmount)`
>   → `accRewardPerShare += hugeAmount * 1e12 / totalStaked`
>     → `harvest()` → `rewardToken.transfer(attacker, ...)` → **reward pool drained**

`StakingRewards.distributeRewards` · guard: **none**

**Precondition** — attacker has any stake

**Impact** — all reward tokens go to the attacker in one harvest; remaining stakers' harvests then revert

**Description** — `distributeRewards` (L115-120) has no access control and pulls no tokens, so any caller raises `accRewardPerShare` arbitrarily.

**Assumptions** — none.

```diff
-    function distributeRewards(uint256 rewardAmount) external {
+    function distributeRewards(uint256 rewardAmount) external onlyOwner {
+        if (!rewardToken.transferFrom(msg.sender, address(this), rewardAmount)) revert TransferFailed();
```

---

## [Medium] 3. Partial Unstake Leaves Stale rewardDebt And Locks Harvests

> `StakingRewards.unstake(part)`
>   → `_harvest()` sets `rewardDebt = oldStaked * acc / 1e12` → `staked -= part`
>     → later `harvest()` / `unstake()` → `staked * acc / 1e12 - rewardDebt` → **underflow revert**

`StakingRewards.unstake` · guard: **nonReentrant**

**Precondition** — user unstakes part of their position

**Impact** — the user can no longer harvest or unstake until `accRewardPerShare` grows enough; the only exit is `emergencyWithdraw`, which forfeits pending rewards

**Description** — `rewardDebt` is set from the pre-withdrawal balance in `_harvest` (L108) and not recomputed after `staked[msg.sender] -= amount` (L95).

**Assumptions** — none.

```diff
         staked[msg.sender] -= amount;
         totalStaked -= amount;
+        rewardDebt[msg.sender] = staked[msg.sender] * accRewardPerShare / 1e12;
```

---

## [Low] 4. 1e12 Reward Precision Truncates Rewards For Large Stakes

> `_updatePool()` / `distributeRewards()`
>   → `reward * 1e12 / totalStaked` → **0 when totalStaked > reward * 1e12**

`StakingRewards._updatePool` · guard: **none**

**Precondition** — 18-decimal staking token with large `totalStaked` and small per-block rewards

**Impact** — rewards for elapsed blocks are lost while `lastRewardBlock` advances

**Description** — the accumulator uses 1e12 precision (L77, L117), and frequent updates round each increment down.

---

## [Informational] 5. setRewardRate Does Not Check Reward Funding

> `StakingRewards.setRewardRate(rate, end)`
>   → no balance check → `harvest()` → **TransferFailed once tokens run out**

`StakingRewards.setRewardRate` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — late harvesters cannot claim if emissions exceed the funded reward balance

**Description** — `setRewardRate` (L145-150) does not verify `rewardRate * (end - now)` against the reward token balance.

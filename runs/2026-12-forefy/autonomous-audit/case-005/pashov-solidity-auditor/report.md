# 🔐 Security Review — autonomous-audit-case-005

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/RewardOracle.sol` · `./src/StakingPool.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. Any caller sets rewardPerBlock and takes the pool tokens**

`StakingPool.setRewardPerBlock` · Confidence: 100

**Description**
Any caller sets rewardPerBlock to a huge value and calls claimRewards, because setRewardPerBlock has no guard, so the caller takes every staked token.

**Fix**

```diff
-    function setRewardPerBlock(uint256 _rewardPerBlock) external {
+    function setRewardPerBlock(uint256 _rewardPerBlock) external onlyOwner {
+        require(_rewardPerBlock <= 100e18, "rate too high");
```

---

[90] **2. A staker changes tier at any time to boost old rewards and skip the lockup**

`StakingPool.stakeWithTier` · Confidence: 90

**Description**
A staker calls stakeWithTier(0, 2) before claimRewards for a 1.5x boost on all past rewards, then stakeWithTier(0, 0) and unstakes with no lockup.

**Fix**

```diff
         require(tier <= 2, "invalid tier");
+        require(stakedBalance[msg.sender] == 0 || tier >= lockupTier[msg.sender], "tier downgrade");
         _updateRewards(msg.sender);
+        pendingRewards[msg.sender] = pendingRewards[msg.sender] * lockupMultiplierBps[lockupTier[msg.sender]] / 10000;
```

---

[85] **3. Rewards use the current share for the whole past period**

`StakingPool._updateRewards` · Confidence: 85

**Description**
Alice and Bob stake 100 each; after 1000 blocks Bob unstakes and gets 500, then Alice gets 1000, so the pool pays 1500 for 1000 emitted.

**Fix**

```diff
-        uint256 userShare = (stakedBalance[user] * 1e18) / totalStaked;
-        uint256 reward = (blocks * rewardPerBlock * userShare) / 1e18;
+        // use a global rewardPerTokenStored accumulator updated on every stake, unstake and slash
+        uint256 reward = stakedBalance[user] * (rewardPerTokenStored - userRewardPerTokenPaid[user]) / 1e18;
```

---

[70] **4. A returning staker cannot stake while totalStaked is zero**

`StakingPool.stake` · Confidence: 70

**Description**
A user who staked before calls stake when totalStaked is 0, and _updateRewards divides by totalStaked, so the call reverts.

---

[65] **5. stake credits the amount without a check of the transferFrom result**

`StakingPool.stake` · Confidence: 65

**Description**
With a token that returns false, a caller stakes without a transfer and then unstakes real tokens of other stakers.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | Any caller sets rewardPerBlock and takes the pool tokens |
| 2 | [90] | A staker changes tier at any time to boost old rewards and skip the lockup |
| 3 | [85] | Rewards use the current share for the whole past period |
| | | **Below Confidence Threshold** |
| 4 | [70] | A returning staker cannot stake while totalStaked is zero |
| 5 | [65] | stake credits the amount without a check of the transferFrom result |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **StakingPool never reads RewardOracle limits** — `RewardOracle.getRecommendedRate` — Code smells: MAX_REWARD_PER_BLOCK and UPDATE_COOLDOWN exist only in RewardOracle; StakingPool keeps its own rewardPerBlock — The cap and cooldown of the oracle do not protect the pool rate. The intended link between the two contracts is unverified.
- **Rewards come out of the staked principal** — `StakingPool.claimRewards` — Code smells: no reward reserve; claimRewards transfers the stake token from the same balance as stakes — Reward payouts reduce the tokens that back stakedBalance, so the last stakers cannot unstake. The funding model of rewards is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

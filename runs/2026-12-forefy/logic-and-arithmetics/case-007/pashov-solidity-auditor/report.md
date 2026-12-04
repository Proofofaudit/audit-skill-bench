# 🔐 Security Review — logic-and-arithmetics-case-007

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/StakingRewards.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. Any caller raises accRewardPerShare with no tokens**

`StakingRewards.distributeRewards` · Confidence: 100

**Description**
Any staker calls distributeRewards with a huge rewardAmount and then harvest, because the function has no guard and pulls no tokens, so the staker takes every reward token.

**Fix**

```diff
-    function distributeRewards(uint256 rewardAmount) external {
+    function distributeRewards(uint256 rewardAmount) external onlyOwner {
+        _updatePool();
+        if (!rewardToken.transferFrom(msg.sender, address(this), rewardAmount)) revert TransferFailed();
```

---

[95] **2. stake never sets rewardDebt, so a new staker takes past rewards**

`StakingRewards.stake` · Confidence: 95

**Description**
A new staker stakes 100 when accRewardPerShare is 10e12 and harvests 1000 at once, because stake leaves rewardDebt at 0.

**Fix**

```diff
         _updatePool();
+        _harvest(msg.sender);
         if (!stakingToken.transferFrom(msg.sender, address(this), amount)) revert TransferFailed();
         totalStaked += amount;
         staked[msg.sender] += amount;
+        rewardDebt[msg.sender] = staked[msg.sender] * accRewardPerShare / 1e12;
```

---

[85] **3. unstake keeps the old rewardDebt, so later harvests revert**

`StakingRewards.unstake` · Confidence: 85

**Description**
A staker unstakes half, so rewardDebt is above staked * accRewardPerShare and every later harvest or unstake underflows until the index doubles.

**Fix**

```diff
         staked[msg.sender] -= amount;
         totalStaked -= amount;
+        rewardDebt[msg.sender] = staked[msg.sender] * accRewardPerShare / 1e12;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | Any caller raises accRewardPerShare with no tokens |
| 2 | [95] | stake never sets rewardDebt, so a new staker takes past rewards |
| 3 | [85] | unstake keeps the old rewardDebt, so later harvests revert |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Reward per share uses only 1e12 precision** — `StakingRewards._updatePool` — Code smells: reward * 1e12 / totalStaked truncates when totalStaked is above reward * 1e12; any stake call updates the pool each block — With a large totalStaked and a small rewardRate, a caller who updates the pool every block makes per-block rewards round to zero. The values that trigger it are unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

# Security Audit Report: forefy logic-and-arithmetics case-007 (StakingRewards)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (StakingRewards.sol, interfaces/IStaking.sol)`.

Summary: 3 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] stake does not settle pending rewards or update rewardDebt, so new stakers claim all rewards accrued before they joined  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/StakingRewards.sol` lines 82-89, `stake`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

stake increases staked[msg.sender] but leaves rewardDebt unchanged. _harvest pays staked * accRewardPerShare / 1e12 - rewardDebt, so a new staker (rewardDebt 0) is paid as if they had staked since accRewardPerShare was 0. An attacker stakes a large amount, harvests and unstakes in one transaction, taking the rewards of everyone else. Existing stakers topping up are also overpaid.

**Impact:** Theft of the reward pool.

**Exploit sketch:**

1. Alice stakes 100; 100 blocks (100 rewards)
1. Eve stakes 100 and harvests immediately

Numeric example: Eve gets 100 rewards for 0 blocks (test_exploit_HS001).

**Remediation:** Harvest pending rewards before changing staked and set rewardDebt = staked * acc / 1e12 after.

### [CRITICAL] distributeRewards has no access control and transfers no tokens, letting anyone inflate accRewardPerShare and drain the reward balance  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/StakingRewards.sol` lines 115-120, `distributeRewards`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

Any caller can add an arbitrary rewardAmount to accRewardPerShare without sending reward tokens. A staker inflates the accumulator and harvests the whole rewardToken balance.

**Impact:** Complete drain of reward tokens.

**Exploit sketch:**

1. Eve stakes 1
1. Eve distributeRewards(10000)
1. Eve harvest

Numeric example: Eve receives 10000 reward tokens (test_exploit_HS002).

**Remediation:** Restrict to owner and pull rewardAmount via transferFrom.

### [HIGH] unstake computes rewardDebt with the pre-withdrawal stake, so users lose future rewards and harvest can revert on underflow  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/StakingRewards.sol` lines 91-113, `unstake, _harvest`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

unstake calls _harvest (which sets rewardDebt = staked * acc) and only then reduces staked. rewardDebt stays at the old, larger stake. Later rewards are reduced by the excess debt, and after a large partial unstake staked * acc < rewardDebt, so harvest, unstake and pendingReward revert with underflow until acc grows enough (stake is then only recoverable via emergencyWithdraw, forfeiting rewards).

**Impact:** Loss of earned rewards; DoS of harvest/unstake.

**Exploit sketch:**

1. Stake 100, 10 blocks, unstake 50
1. 10 blocks: harvest pays 5 instead of 10
1. unstake 40, next harvest reverts 0x11

Numeric example: test_exploit_HS003.

**Remediation:** Recompute rewardDebt after updating staked.

## 2. Confirmed (Unproven)

### [LOW] accRewardPerShare uses 1e12 precision and truncates rewards when totalStaked is large  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** math_rounding | **Proof:** none
- **Location:** `src/StakingRewards.sol` lines 73-78, `_updatePool, distributeRewards`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

reward * 1e12 / totalStaked rounds to 0 when totalStaked > reward * 1e12 (e.g. 1e30 staked units vs 1e18 reward per block), and the lost remainder is never carried over.

**Impact:** Rewards silently lost for large pools / low rates.

**Remediation:** Use 1e18 or higher precision and carry remainders.

### [LOW] Reward emission is not bounded by the funded reward balance  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** economic_differential | **Proof:** none
- **Location:** `src/StakingRewards.sol` lines 145-150, `setRewardRate`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

setRewardRate sets rate and end block without checking rewardToken balance; late harvesters revert when the balance runs out.

**Impact:** Late claimers unpaid.

**Remediation:** Require balance >= rate * remaining blocks.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Reentrancy in stake/unstake  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/StakingRewards.sol` lines 82-99, `stake, unstake`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

Slither reentrancy-no-eth.

**Dismissal reason:** Both functions are nonReentrant; harvest is also guarded.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `reentrancy-no-eth` in stake/unstake: nonReentrant present, false positive. Low `reentrancy-benign`: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `StakingRewards` (src/StakingRewards.sol): MasterChef-style staking: accRewardPerShare (1e12 precision), per-user rewardDebt, block reward rate until rewardEndBlock, plus distributeRewards top-ups and emergencyWithdraw.

**Key invariants:**

- INV-001: rewardDebt[user] == staked[user] * accRewardPerShare / 1e12 after every stake/unstake/harvest.
- INV-002: Rewards paid <= rewards funded/emitted.
- INV-003: A user earns only for blocks while staked.
- INV-004: Only funded rewards increase accRewardPerShare.

**Trust assumptions:**

- owner honest
- stakers untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | stake does not harvest or update rewardDebt |
| HS-002 | access_control | critical | distributeRewards is permissionless and moves no tokens |
| HS-003 | accounting_entitlement | high | unstake sets rewardDebt before reducing staked |
| HS-004 | semantic_consistency | low | 1e12 precision truncates rewards for large totalStaked |
| HS-005 | economic_differential | low | Reward rate not checked against funded balance |
| HS-006 | callback_liveness | low | Reentrancy in stake/unstake (Slither) |

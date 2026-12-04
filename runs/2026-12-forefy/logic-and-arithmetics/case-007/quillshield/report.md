# QuillShield BSA Audit — logic-and-arithmetics case-007

Scope: `StakingRewards.sol`, `interfaces/IStaking.sol`
Layers used: state-invariant (primary, MasterChef accounting), semantic-guard, input-arithmetic, reentrancy (guarded), external-call. Oracle, proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: StakingRewards
Type: DeFi (MasterChef-style staking) -> ETE Yes, ACTE Yes, SITE Yes
States: active / paused; rewards running until rewardEndBlock
Key Invariants:
  - rewardDebt[u] == staked[u] * acc / 1e12 after every balance change
  - Σ rewards paid <= rewardRate * blocks + funded distributions
  - only funded rewards increase accRewardPerShare
Privileged Roles: owner (rate, pause)
Value Entry/Exit Points: stake (in); unstake, harvest, emergencyWithdraw (out)
```

## Invariant analysis

| Function | Changes staked | Updates rewardDebt | Status |
|---|---|---|---|
| stake | + | **no** | broken |
| unstake | - | before decrement only | broken |
| emergencyWithdraw | 0 | 0 | ok |
| distributeRewards | - | - | acc grows unfunded, unguarded |

## Guard matrix
`accRewardPerShare` writers: `_updatePool` (internal, via guarded entry points), `setRewardRate` (onlyOwner path), **`distributeRewards` (no guard)**.

## Findings

### [F-1] `stake` does not settle or update `rewardDebt`: new stake earns all historical rewards
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: StakingRewards.sol#L82-L89, stake(); #L106-L113 _harvest()
Root Cause: After `staked += amount`, `rewardDebt` keeps its old value (0 for new users). `_harvest` pays `staked * acc / 1e12 - rewardDebt`.
Exploit: 1. Pool has run for a while, `acc` large. 2. Attacker stakes a big amount (flash-loan possible) and calls `harvest()` in the same tx. 3. Receives `amount * acc / 1e12` reward tokens, then `unstake`.
Impact: Drain of the reward token balance.
Fix: in `stake`, harvest pending first, then set `rewardDebt = staked * acc / 1e12`.
PoC:
```solidity
vm.roll(block.number + 1000);
vm.startPrank(att); pool.stake(1_000_000e18); pool.harvest(); vm.stopPrank();
assertGt(reward.balanceOf(att), 0);   // rewards for blocks before staking
```

### [F-2] `distributeRewards` is permissionless and takes no tokens: anyone can inflate `accRewardPerShare`
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.15)
Location: StakingRewards.sol#L115-L120, distributeRewards()
Root Cause: No access control and no `transferFrom` of `rewardAmount`.
Exploit: attacker stakes 1 wei, calls `distributeRewards(rewardBalance * totalStaked)`, harvests the entire reward balance.
Impact: All reward tokens stolen; honest harvests revert afterwards.
Fix: `onlyOwner` + pull `rewardAmount` from the caller.

### [F-3] `unstake` does not recompute `rewardDebt` after reducing the stake: later harvests underflow or under-pay
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: StakingRewards.sol#L91-L99, unstake()
Root Cause: `_harvest` sets `rewardDebt = oldStaked * acc` and then `staked -= amount`. Next harvest computes `newStaked * acc' - oldStaked * acc`, which underflows (revert) until `acc` grows enough, and permanently loses the difference.
Exploit: user partially unstakes; their `harvest`/`unstake` revert, so remaining stake can only exit via `emergencyWithdraw` forfeiting rewards.
Impact: Frozen rewards and stuck users (DoS on unstake).
Fix: set `rewardDebt = staked * acc / 1e12` after the decrement.

### [F-4] Rewards are not funded or bounded: `rewardRate * blocks` can exceed the reward balance
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.5)
Location: StakingRewards.sol#L145-L150 setRewardRate(); #L110
Root Cause: No check that the contract holds `rate * (end - now)` tokens; harvests revert when empty.
Fix: require funding on `setRewardRate`.

### [F-5] Low precision factor (1e12) truncates rewards for large total stakes
Severity: Low  |  Confidence: 15%
Location: StakingRewards.sol#L77, #L117
Root Cause: `reward * 1e12 / totalStaked` is 0 when `totalStaked > reward * 1e12` (e.g. small per-block rate with 18-dec stakes); rewards are silently lost.
Fix: use 1e18 or higher.

### [F-6] Pause blocks `unstake`
Severity: Low  |  Confidence: 10%
Location: StakingRewards.sol#L91
Root Cause: Users must use `emergencyWithdraw` (forfeiting rewards) while paused.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | stake skips rewardDebt update | Critical |
| F-2 | Unguarded, unfunded distributeRewards | Critical |
| F-3 | unstake leaves stale rewardDebt | High |
| F-4 | Unfunded reward rate | Medium |
| F-5 | 1e12 precision loss | Low |
| F-6 | Pause blocks unstake | Low |

PoC written for Critical/High findings, not executed (see run.md).

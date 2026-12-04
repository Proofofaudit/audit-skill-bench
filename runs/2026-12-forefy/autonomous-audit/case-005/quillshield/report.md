# QuillShield BSA Audit — autonomous-audit case-005

Scope: `StakingPool.sol`, `RewardOracle.sol`, `interfaces/IStaking.sol`
Layers used: semantic-guard, state-invariant, input-arithmetic, external-call, DoS, reentrancy. Oracle layer: RewardOracle is an admin rate feed, not a price oracle (no manipulation surface). Proxy, signature: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: StakingPool
Type: DeFi (staking with lockup tiers) -> ETE Yes, ACTE Yes, SITE Yes
States: running / emergencyStopped; per user {tier, lockupStart, lastUpdateBlock}
Key Invariants:
  - totalStaked == sum(stakedBalance)
  - sum of rewards emitted per block <= rewardPerBlock * maxMultiplier
  - token.balanceOf(this) >= totalStaked (rewards must not consume principal)
  - tier > 0 stake cannot be withdrawn before lockupStart + lockupDuration[tier]
  - only owner changes economics (rewardPerBlock, treasury, stop)
Privileged Roles: owner (treasury, stop, slash)
Value Entry/Exit Points: stake, stakeWithTier (in); unstake, claimRewards, slash (out)

Contract: RewardOracle
Type: Utility (admin-set rate) -> ACTE Lite, SITE Lite
States: baseRewardPerBlock, lastUpdated
Key Invariants: rate <= MAX_REWARD_PER_BLOCK, one update per 100 blocks
Privileged Roles: admin
Value Entry/Exit Points: none
```

## Guard-State matrix (semantic-guard layer)

| Function writing economic config | Guard |
|---|---|
| setTreasury | onlyOwner |
| setEmergencyStop | onlyOwner |
| slash | onlyOwner |
| **setRewardPerBlock** | **none** |

`owner` guards 3/4 config writers (75%, and 100% of the other admin setters); `setRewardPerBlock` is the outlier.

## Findings

### [F-1] `setRewardPerBlock` has no access control: anyone can set an arbitrary reward rate and drain the pool
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.15)
Location: StakingPool.sol#L129-L132, setRewardPerBlock()
Root Cause: Missing `onlyOwner`. Rewards are paid in the same token as stakes, from the pool balance. The capped/cooldown `RewardOracle.updateBaseRate` is never consulted.
Exploit:
1. Attacker stakes 1 token (block N).
2. Block N+1: attacker calls `setRewardPerBlock(type(uint128).max)`.
3. Attacker calls `claimRewards()`; `reward = 1 * rate * share / 1e18` equals the whole pool balance (choose rate so reward == balance).
4. All staked principal of other users is transferred to the attacker.
Impact: Total loss of every staker's tokens.
Fix: add `onlyOwner` (and read/cap the rate via `RewardOracle`).
PoC:
```solidity
vm.prank(alice); pool.stake(1000e18);
vm.prank(att); pool.stake(1); vm.roll(block.number + 1);
uint bal = token.balanceOf(address(pool));
vm.prank(att); pool.setRewardPerBlock(bal * 1e18 / (1e18 * 1 / pool.totalStaked()) );
vm.prank(att); pool.claimRewards();   // receives ~bal
```

### [F-2] Lockup tier can be switched at will: claim boosted rewards with tier 2, then reset to tier 0 and unstake immediately
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: StakingPool.sol#L75-L84 stakeWithTier(), #L98-L106 claimRewards(), #L108-L119 unstake()
Root Cause: `stakeWithTier` overwrites `lockupTier` for the whole position on every call, and `claimRewards` applies the current tier multiplier retroactively to all accrued rewards. The lock check in `unstake` reads the current tier only.
Exploit:
1. Stake 1000 tokens at tier 0 and accrue rewards for many blocks.
2. `stakeWithTier(1, 2)` -> tier 2; `claimRewards()` pays 1.5x on all accrued rewards.
3. `stakeWithTier(1, 0)` -> tier 0; `unstake(all)` passes with no lockup.
Impact: 50% reward inflation without any lock commitment; lockup tiers are meaningless; excess rewards come out of other stakers' principal.
Fix: store multiplier per deposit, apply it at accrual time, and forbid lowering the tier (or the lock end) while a lock is active.

### [F-3] Per-user reward formula uses the current `totalStaked` for the whole elapsed period, over-issuing rewards (insolvency)
Severity: High  |  Confidence: 49% (E=0.7, F=0.7, I=4, FP=0.4 -> boosted by impact rule)
Location: StakingPool.sol#L86-L96, _updateRewards()
Root Cause: `reward = blocks * rewardPerBlock * stakedBalance[user] / totalStaked` uses `totalStaked` at the time of the user's update, not a time-weighted accumulator (rewardPerToken). The sum invariant `Σ rewards per block == rewardPerBlock` breaks when `totalStaked` changes.
Exploit:
1. Alice and Bob each stake 500 at block 0. 2. At block 1000 Bob unstakes (gets his 500 * 1000 share). 3. Alice now updates: `share = 500/500 = 100%` for all 1000 blocks -> she gets `1000 * rate` while Bob already got `500 * rate`. Total paid 1.5x emissions.
Impact: Rewards exceed emissions and are paid out of principal; last stakers cannot withdraw.
Fix: use a global `rewardPerTokenStored` accumulator updated before every balance change.

### [F-4] Rewards are paid out of staked principal: no separate reward reserve
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: StakingPool.sol#L98-L106, claimRewards()
Root Cause: Stake token and reward token are the same and there is no `rewardReserve`; `claimRewards` transfers from the pooled balance with no check that `balance - totalStaked >= reward`.
Impact: Any reward claim (even honest ones) reduces other users' principal backing; late unstakers revert.
Fix: track `rewardReserve` funded by the owner and cap claims to it.

### [F-5] Division by zero in `_updateRewards` blocks re-staking after the pool empties
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: StakingPool.sol#L91-L92, _updateRewards()
Root Cause: For a returning user (`lastUpdateBlock != 0`) with `totalStaked == 0`, `stakedBalance * 1e18 / totalStaked` reverts.
Exploit: all users unstake -> any returning user's `stake`/`stakeWithTier`/`claimRewards` reverts until a fresh address stakes.
Fix: skip accrual when `totalStaked == 0` or `stakedBalance[user] == 0`.

### [F-6] `RewardOracle` limits (cap, cooldown, tier multipliers) are not used by `StakingPool`; `setTierMultiplier` is unbounded
Severity: Low  |  Confidence: 20%
Location: RewardOracle.sol#L42-L58; StakingPool.sol#L20, #L25
Root Cause: StakingPool has hard-coded `rewardPerBlock` / `lockupMultiplierBps` and never reads the oracle; `setTierMultiplier` has no upper bound.
Fix: read rates from the oracle, bound multipliers.

### [F-7] Unchecked ERC20 return values; fee-on-transfer tokens over-credit stakes
Severity: Low  |  Confidence: 20%
Location: StakingPool.sol#L68, #L78, #L104, #L117, #L125
Root Cause: `transfer`/`transferFrom` results ignored; `stakedBalance += amount` without balance-before/after.
Fix: SafeERC20 and balance-delta accounting.

### [F-8] `slash` does not settle rewards before reducing the stake
Severity: Low  |  Confidence: 12%
Location: StakingPool.sol#L121-L127, slash()
Root Cause: Rewards since `lastUpdateBlock` are later computed on the reduced balance (and with a different `totalStaked`), mis-crediting the slashed user and others.
Fix: call `_updateRewards(user)` first.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Unprotected setRewardPerBlock | Critical |
| F-2 | Tier switch: boosted rewards + lock bypass | High |
| F-3 | Non-accumulator reward math over-issues | High |
| F-4 | Rewards paid from principal | Medium |
| F-5 | Division by zero when pool empties | Medium |
| F-6 | RewardOracle unused / unbounded multiplier | Low |
| F-7 | Unchecked ERC20 returns / FoT | Low |
| F-8 | slash skips reward settlement | Low |

PoC code written for Critical/High findings, not executed (see run.md).

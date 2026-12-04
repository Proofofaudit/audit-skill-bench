# ZeroSkills report: autonomous-audit case-005

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/StakingPool.sol`, `src/RewardOracle.sol`, `src/interfaces/IStaking.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Per-user mappings and fixed arrays updated on value-bearing paths. |
| symmetry-sniper | PASS | Pairs: `stake`/`stakeWithTier` (single variants of the same entry), `stake`/`unstake`, `setRewardPerBlock` vs other admin setters, `RewardOracle.updateBaseRate` vs `StakingPool.setRewardPerBlock`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `setRewardPerBlock` has no access control (symmetry-sniper, authorization parity)

- File: `StakingPool.sol`, lines 129-132, function `setRewardPerBlock`
- Every other configuration setter (`setTreasury`, `setEmergencyStop`, `slash`) is `onlyOwner`, and the oracle's equivalent `updateBaseRate` is `onlyAdmin` with a cooldown and a `MAX_REWARD_PER_BLOCK` cap. `setRewardPerBlock` has none of these.
- Exploit: an attacker stakes a small amount, waits one block, calls `setRewardPerBlock(type(uint128).max)` (any value that does not overflow `blocks * rate * share`), then `claimRewards()`. The reward is paid from the pool's token balance, which holds all stakers' principal.
- Impact: theft of all staked tokens.
- Fix: `onlyOwner`, plus the oracle's bound and cooldown.

### [H-2] `stakeWithTier` can lower the tier and reset the lockup, bypassing the lock (symmetry-sniper, pair diff)

- File: `StakingPool.sol`, lines 75-84 and 108-119, functions `stakeWithTier`, `unstake`
- `stakeWithTier` overwrites `lockupTier[msg.sender]` with any tier, including a lower one, and accepts `amount = 0`. `unstake` only checks the lockup when `tier > 0`.
- Exploit: a user staked at tier 2 (28 800-block lock, 1.5x rewards) calls `stakeWithTier(0, 0)`. Their tier becomes 0 and `unstake` skips the lockup check, so they withdraw immediately. In the reverse direction, a tier-0 staker who has accrued rewards for a long time calls `stakeWithTier(0, 2)` and then `claimRewards()`: the 1.5x multiplier is applied to all rewards accrued while unlocked (lines 102-103), and the claim itself is not subject to the lock.
- Impact: lock-up commitments are meaningless, and boosted rewards are paid for time the user was not locked.
- Fix: disallow lowering the tier while a lock is active, and apply the multiplier at accrual time in `_updateRewards`.

### [M-1] Per-user reward formula over-issues rewards and is not conserved (symmetry-sniper, conservation)

- File: `StakingPool.sol`, lines 86-96, function `_updateRewards`
- Each user's reward for the elapsed blocks is `blocks * rewardPerBlock * stakedBalance[user] / totalStaked`, using `totalStaked` at the moment that user updates, not the values over the interval. When other stakers leave, the remaining user's share for the whole earlier interval is computed against the smaller total.
- Exploit: Alice and Bob each stake 100. After N blocks Bob unstakes (gets N/2 * rate). Alice then claims and gets N * rate for the same interval, since her share is now 100 %. Emission for N blocks is 1.5 N * rate instead of N * rate. Rewards are paid from the same token balance as principal, so over-issuance makes the pool insolvent for the last unstakers.
- Fix: use a global `rewardPerTokenStored` accumulator updated before every change of `totalStaked`, and a separate reward reserve.

### [M-2] Division by zero in `_updateRewards` blocks a returning staker when `totalStaked == 0` (slot-sleuth, phase 5 stale state)

- File: `StakingPool.sol`, lines 86-96, function `_updateRewards`
- `lastUpdateBlock[user]` is never reset when a user fully exits. If every staker has left (`totalStaked == 0`) and a previous staker calls `stake` or `stakeWithTier`, `_updateRewards` divides by zero and reverts. The same user also cannot `claimRewards`.
- Impact: after the pool empties, any former staker is blocked from staking or claiming until a brand-new address stakes first.
- Fix: return early when `totalStaked == 0`.

### [L-1] `RewardOracle` is never consulted by `StakingPool`

- Files: `RewardOracle.sol` (whole contract), `StakingPool.sol` lines 20 and 25
- The oracle's capped, cooldown-protected `baseRewardPerBlock` and its tier multipliers are duplicated as unguarded constants and a free setter in `StakingPool`. Oracle updates have no effect on payouts.

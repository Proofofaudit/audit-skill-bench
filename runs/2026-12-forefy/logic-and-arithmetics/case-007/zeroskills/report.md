# ZeroSkills report: logic-and-arithmetics case-007

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/StakingRewards.sol`, `src/interfaces/IStaking.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `staked`, `rewardDebt`, `accRewardPerShare`, `totalStaked` on value paths. |
| symmetry-sniper | PASS | Pairs: `stake`/`unstake`, `unstake`/`emergencyWithdraw`, `distributeRewards`/`setRewardRate` (two reward ingresses). |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `stake` does not settle or set `rewardDebt`, so new stake earns all past rewards (slot-sleuth phase 2 missing write / symmetry-sniper stake-unstake diff)

- File: `StakingRewards.sol`, lines 82-89 and 106-113, functions `stake`, `_harvest`
- `unstake` harvests and rewrites `rewardDebt`. `stake` increases `staked[msg.sender]` but neither harvests nor updates `rewardDebt`.
- Exploit: when `accRewardPerShare` is large, a new address stakes X (rewardDebt stays 0) and immediately calls `harvest`, receiving `X * accRewardPerShare / 1e12`, i.e. rewards for the whole history. An existing staker can add stake to get retroactive rewards on the added amount.
- Impact: theft of the reward token balance from honest stakers.
- Fix: in `stake`, harvest pending, then set `rewardDebt = staked * acc / 1e12` after increasing the stake.

### [H-2] `distributeRewards` is permissionless and transfers no tokens (symmetry-sniper, authorization parity)

- File: `StakingRewards.sol`, lines 115-120, function `distributeRewards`
- The other reward ingress, `setRewardRate`, is `onlyOwner`. `distributeRewards` lets anyone increase `accRewardPerShare` by any amount without depositing reward tokens.
- Exploit: an attacker stakes, calls `distributeRewards(hugeAmount)`, then `harvest` and receives the reward token balance.
- Impact: theft of all reward tokens.
- Fix: `onlyOwner` and `transferFrom` of `rewardAmount`.

### [M-1] `unstake` writes `rewardDebt` before reducing `staked`, so later harvests underflow (slot-sleuth, write ordering)

- File: `StakingRewards.sol`, lines 91-99, function `unstake`
- `_harvest` sets `rewardDebt = staked * acc / 1e12` using the pre-unstake balance; then `staked` is reduced. For a partial unstake, `rewardDebt` exceeds `staked * acc / 1e12`, so the next `harvest`, `unstake` or `pendingReward` underflows and reverts until `acc` grows enough. The user loses rewards equal to the gap and cannot unstake the remainder except through `emergencyWithdraw` (which forfeits rewards).
- Fix: recompute `rewardDebt` after updating `staked`.

### [L-1] Reward precision of 1e12 truncates for large `totalStaked`

- File: `StakingRewards.sol`, lines 77 and 117
- `reward * 1e12 / totalStaked` rounds to zero when `totalStaked` (18-decimal tokens) exceeds `reward * 1e12`; emissions in those blocks are lost.

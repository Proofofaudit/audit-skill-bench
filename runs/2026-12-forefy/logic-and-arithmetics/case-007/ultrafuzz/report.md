# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - distributeRewards is permissionless and moves no tokens, so anyone can inflate accRewardPerShare and drain the reward token](#h-01---distributerewards-is-permissionless-and-moves-no-tokens-so-anyone-can-inflate-accrewardpershare-and-drain-the-reward-token) |
| H-02 | [[H-02] - stake does not harvest or update rewardDebt, so new and topping-up stakers claim rewards accrued before they staked](#h-02---stake-does-not-harvest-or-update-rewarddebt-so-new-and-topping-up-stakers-claim-rewards-accrued-before-they-staked) |
| M-01 | [[M-01] - unstake does not reset rewardDebt after reducing the stake, so later harvests underflow and lock rewards](#m-01---unstake-does-not-reset-rewarddebt-after-reducing-the-stake-so-later-harvests-underflow-and-lock-rewards) |

The report contains 3 issues, with severity distribution 2 high, 1 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-007`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `1m 12s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - distributeRewards is permissionless and moves no tokens, so anyone can inflate accRewardPerShare and drain the reward token

distributeRewards has no access control and does not transfer rewardAmount into the contract, yet it increases accRewardPerShare by `rewardAmount * 1e12 / totalStaked`. An attacker stakes, calls distributeRewards with a huge amount and harvests the contract's entire reward token balance.

### Severity

- **Impact**: High: All reward tokens are stolen and honest stakers' harvests revert.
- **Likelihood**: High: Any external account.
- **Source nodes**: `dynamic:threat:auth:distribute-rewards-unprotected`
- **Location**: `StakingRewards.sol` lines 115-120, `distributeRewards`

### Proof of Concept

1. Attacker stakes 1 token.
2. Attacker calls distributeRewards(rewardBalance * totalStaked).
3. Attacker calls harvest and receives the whole reward balance.

### Remediation

Restrict distributeRewards to the owner and pull rewardAmount with transferFrom.

## [H-02] - stake does not harvest or update rewardDebt, so new and topping-up stakers claim rewards accrued before they staked

stake increases staked[msg.sender] without settling pending rewards or setting `rewardDebt = staked * accRewardPerShare / 1e12`. A new staker's rewardDebt is 0, so its first harvest pays `staked * accRewardPerShare` for the whole history of the pool. An existing staker who adds stake is likewise paid the full historical accumulator on the added amount. An attacker can stake a large amount right after rewards accumulate and harvest immediately, draining rewards owed to others.

### Severity

- **Impact**: High: Reward tokens owed to long-term stakers are stolen.
- **Likelihood**: High: Any user, stake then harvest.
- **Source nodes**: `dynamic:threat:rewards:stake-reward-debt`
- **Location**: `StakingRewards.sol` lines 82-89, 106-113, `stake, _harvest`

### Proof of Concept

1. accRewardPerShare has grown to 1e12 (1 reward per staked token).
2. Attacker stakes 1000 tokens and calls harvest in the next block.
3. Attacker receives about 1000 reward tokens it never earned.

### Remediation

In stake, call _harvest (or settle pending) before changing staked, then set rewardDebt from the new balance.

## [M-01] - unstake does not reset rewardDebt after reducing the stake, so later harvests underflow and lock rewards

unstake calls _harvest, which sets rewardDebt from the old staked balance, and then reduces staked. rewardDebt stays at the old, larger value, so `staked * accRewardPerShare / 1e12 - rewardDebt` underflows on the next harvest, unstake or pendingReward until the accumulator grows enough. The user's remaining stake can then only leave through emergencyWithdraw, which forfeits rewards.

### Severity

- **Impact**: Medium: Partial unstakers lose access to rewards and normal unstake reverts.
- **Likelihood**: High: Any partial unstake.
- **Source nodes**: `dynamic:threat:rewards:unstake-reward-debt`
- **Location**: `StakingRewards.sol` lines 91-99, 106-113, 132-143, `unstake, _harvest, pendingReward`

### Proof of Concept

1. Alice stakes 100; acc = 1e12; Alice unstakes 50 (rewardDebt = 100).
2. Alice calls harvest: 50 * 1 - 100 underflows and reverts.

### Remediation

After changing staked in unstake, set `rewardDebt[user] = staked[user] * accRewardPerShare / 1e12`.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| setRewardRate does not check that reward tokens are funded | `defensive-hardening` | Owner configuration; Low at most. |

## Goal search coverage

- `dynamic:threat:auth:distribute-rewards-unprotected`: 1 finding (promoted)
- `dynamic:threat:rewards:stake-reward-debt`: 1 finding (promoted)
- `dynamic:threat:rewards:unstake-reward-debt`: 1 finding (promoted)
- `dynamic:threat:rewards:unfunded-rate`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

# Trail of Bits skills: solo run on forefy autonomous-audit case-005

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | StakingPool.stake, stakeWithTier, claimRewards, unstake, setRewardPerBlock |
| Role-restricted | StakingPool.setTreasury, setEmergencyStop, slash (owner); RewardOracle.transferAdmin, updateBaseRate, setTierMultiplier (admin) |
| Restricted (review required) | StakingPool.setRewardPerBlock: no access control |
| Contract-only | none |

## Step 1: Slither (21 results, 100 detectors, 4 contracts)

Triage: unchecked-transfer on transferFrom/transfer (TP, M-03), divide-before-multiply in _updateRewards (TP as precision note, folded into H-02), incorrect-equality lastUpdateBlock == 0 (FP, initialisation sentinel), reentrancy-benign/events around transfers (FP for a standard ERC20; noted for hook tokens), naming, immutable-states, solc-version (informational).

## Step 2: Special features

No upgradeability. Token integration (token-integration-analyzer): a single ERC20 is both the stake and the reward asset; no balance-delta accounting (fee-on-transfer tokens break totalStaked); return values not checked; tokens with hooks (ERC777) would allow reentrancy into claimRewards before state is final, but pendingRewards is zeroed first.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: setRewardPerBlock is external with no modifier. vars-and-auth: rewardPerBlock writable by anyone; lockupTier writable by the user at any time through stakeWithTier, including with amount 0. RewardOracle is not referenced by StakingPool.

## Step 4: Security properties

- Only the owner changes the reward rate: violated.
- Rewards paid never exceed rewards funded: violated; rewards are paid out of the staked principal and no reward reserve exists.
- The boost multiplier applies only to rewards earned while locked: violated (tier is read at claim time).
- A tier-2 stake cannot be withdrawn before its lockup ends: violated (switch to tier 0 with stakeWithTier(0, 0)).
- stake never reverts for a returning user: violated when totalStaked is 0 (division by zero).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: rate changes by anyone can be sandwiched. DeFi: rewards per user are computed with the current totalStaked over the whole elapsed interval, which is manipulable by timing.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | setRewardPerBlock has no access control; anyone can drain the pool | src/StakingPool.sol:129-132 (`setRewardPerBlock`) |
| H-01 | High | Lockup tier can be changed at any time: boost without lockup and early unstake | src/StakingPool.sol:75-84, 98-119 (`stakeWithTier, claimRewards, unstake`) |
| H-02 | High | Reward accrual uses the current share over the whole elapsed interval | src/StakingPool.sol:86-96 (`_updateRewards`) |
| M-01 | Medium | Rewards are paid from staked principal; the pool becomes insolvent | src/StakingPool.sol:98-106 (`claimRewards`) |
| M-02 | Medium | Returning stakers are blocked by division by zero when totalStaked is 0 | src/StakingPool.sol:91-92 (`_updateRewards`) |
| M-03 | Medium | ERC20 return values are ignored | src/StakingPool.sol:68, 78, 104, 117, 125 (`stake, stakeWithTier, claimRewards, unstake, slash`) |
| L-01 | Low | slash does not accrue rewards first | src/StakingPool.sol:121-127 (`slash`) |
| I-01 | Informational | RewardOracle is not used; its rate cap and cooldown protect nothing | src/RewardOracle.sol:42-58 (`updateBaseRate, setTierMultiplier`) |

### C-01: setRewardPerBlock has no access control; anyone can drain the pool

Severity: Critical. Location: src/StakingPool.sol:129-132, `setRewardPerBlock`.

setRewardPerBlock is external with no onlyOwner. An attacker stakes a small amount, sets rewardPerBlock to a huge value, waits one block and calls claimRewards. The reward is paid in the same token that holds every user's stake, so the attacker withdraws the whole pool balance.

Recommendation: Add onlyOwner and a maximum (for example RewardOracle.MAX_REWARD_PER_BLOCK).

### H-01: Lockup tier can be changed at any time: boost without lockup and early unstake

Severity: High. Location: src/StakingPool.sol:75-84, 98-119, `stakeWithTier, claimRewards, unstake`.

stakeWithTier overwrites lockupTier for the whole balance and accepts amount 0. The boost is read at claim time. A user stays in tier 0 (no lockup), calls stakeWithTier(0, 2) just before claimRewards to receive 1.5x on all accrued rewards, then stakeWithTier(0, 0) and unstakes immediately. Conversely a tier-2 staker escapes the 28800-block lockup by switching to tier 0.

Recommendation: Do not allow lowering the tier during a lockup, require amount > 0, and accrue rewards per tier as they are earned.

### H-02: Reward accrual uses the current share over the whole elapsed interval

Severity: High. Location: src/StakingPool.sol:86-96, `_updateRewards`.

Each user's reward is blocks * rewardPerBlock * (stakedBalance / totalStaked) with totalStaked read at update time, not integrated over the interval. A staker who has not updated for a long time can wait until others unstake (or until totalStaked is small) and then be paid as if it held that large share for the whole period. Total payouts are not bounded by rewardPerBlock per block. The share is also truncated to 1e18 precision before multiplying.

Recommendation: Use a global rewardPerTokenStored accumulator (Synthetix StakingRewards pattern).

### M-01: Rewards are paid from staked principal; the pool becomes insolvent

Severity: Medium. Location: src/StakingPool.sol:98-106, `claimRewards`.

There is no separate reward funding. Rewards are transferred out of the same token balance that backs stakedBalance, so after enough claims the last unstakers cannot withdraw their principal.

Recommendation: Track a funded reward reserve separately and cap claims to it.

### M-02: Returning stakers are blocked by division by zero when totalStaked is 0

Severity: Medium. Location: src/StakingPool.sol:91-92, `_updateRewards`.

When lastUpdateBlock[user] != 0 and totalStaked == 0 (everyone has unstaked or been slashed), `(stakedBalance * 1e18) / totalStaked` reverts. stake, stakeWithTier and claimRewards revert for every returning user until a new user stakes.

Recommendation: Skip the accrual when totalStaked == 0.

### M-03: ERC20 return values are ignored

Severity: Medium. Location: src/StakingPool.sol:68, 78, 104, 117, 125, `stake, stakeWithTier, claimRewards, unstake, slash`.

transferFrom/transfer results are discarded. With a token that returns false, stake credits stakedBalance without receiving tokens, and the attacker can then unstake real tokens of other users.

Recommendation: Use SafeERC20.

### L-01: slash does not accrue rewards first

Severity: Low. Location: src/StakingPool.sol:121-127, `slash`.

slash reduces stakedBalance and totalStaked without calling _updateRewards, so the user's rewards for the elapsed period are later computed on the reduced balance, and other users' shares shift retroactively.

Recommendation: Call _updateRewards(user) before changing balances.

### I-01: RewardOracle is not used; its rate cap and cooldown protect nothing

Severity: Informational. Location: src/RewardOracle.sol:42-58, `updateBaseRate, setTierMultiplier`.

StakingPool keeps its own rewardPerBlock and multipliers and never reads RewardOracle. The oracle's MAX_REWARD_PER_BLOCK and UPDATE_COOLDOWN do not apply. setTierMultiplier also has no upper bound.

Recommendation: Read the rate from the oracle or remove it.

## fp-check: FALSE POSITIVE

- Slither incorrect-equality on lastUpdateBlock == 0: initialisation sentinel, not attacker-controllable.
- Reentrancy in claimRewards: pendingRewards is zeroed before the transfer.

## fp-check summary

8 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Add onlyOwner and a maximum (for example RewardOracle.MAX_REWARD_PER_BLOCK).
2. [High] H-01: Do not allow lowering the tier during a lockup, require amount > 0, and accrue rewards per tier as they are earned.
3. [High] H-02: Use a global rewardPerTokenStored accumulator (Synthetix StakingRewards pattern).
4. [Medium] M-01: Track a funded reward reserve separately and cap claims to it.
5. [Medium] M-02: Skip the accrual when totalStaked == 0.
6. [Medium] M-03: Use SafeERC20.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

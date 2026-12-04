# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-007

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | StakingRewards.stake, unstake, harvest, emergencyWithdraw, distributeRewards |
| Role-restricted | StakingRewards.setRewardRate, setPaused (owner) |
| Restricted (review required) | StakingRewards.distributeRewards: no access control and no token transfer |
| Contract-only | none |

## Step 1: Slither (8 results, 100 detectors, 3 contracts)

Triage: divide-before-multiply in accRewardPerShare (precision, L-02), reentrancy (FP, nonReentrant), missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: separate staking and reward ERC20s with checked returns; reward funding is never verified.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: accRewardPerShare is written by _updatePool and by distributeRewards (anyone). rewardDebt is written only in _harvest and emergencyWithdraw, never in stake.

## Step 4: Security properties

- Total rewards paid <= rewards funded: violated (distributeRewards by anyone, no transfer).
- A new staker earns nothing for blocks before it staked: violated (stake does not set rewardDebt).
- rewardDebt[user] == staked[user] * acc / 1e12 after every user action: violated in stake and unstake.
- harvest never reverts for a user with stake: violated after a partial unstake (underflow).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: a staker can front-run distributeRewards or setRewardRate. No oracle or signatures.

## Dimensional analysis

dimensional-analysis (inline): accRewardPerShare D12{reward/stake}; staked D18{stake}; staked * acc / 1e12 = D18{reward}. rewardDebt must carry the same D18{reward} snapshot of the current stake; stake and unstake leave it as a snapshot of a different stake amount.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | distributeRewards has no access control and transfers no tokens: anyone can inflate rewards and drain the reward token | src/StakingRewards.sol:115-120 (`distributeRewards`) |
| H-01 | High | stake does not update rewardDebt: new and topping-up stakers claim past rewards | src/StakingRewards.sol:82-89 (`stake`) |
| M-01 | Medium | unstake leaves rewardDebt based on the old stake; later harvests revert or underpay | src/StakingRewards.sol:91-99, 106-113 (`unstake, _harvest`) |
| L-01 | Low | Rewards are not checked against funding; harvests revert once the reward balance runs out | src/StakingRewards.sol:67-80, 145-150 (`_updatePool, setRewardRate`) |
| L-02 | Low | 1e12 precision for accRewardPerShare loses rewards with large stakes | src/StakingRewards.sol:77, 117 (`_updatePool, distributeRewards`) |
| I-01 | Informational | Rewards for periods with zero stake are lost | src/StakingRewards.sol:69-72 (`_updatePool`) |

### C-01: distributeRewards has no access control and transfers no tokens: anyone can inflate rewards and drain the reward token

Severity: Critical. Location: src/StakingRewards.sol:115-120, `distributeRewards`.

distributeRewards is external with no modifier and only increases accRewardPerShare by rewardAmount * 1e12 / totalStaked, without receiving any tokens. An attacker stakes, calls distributeRewards(huge), and harvests the whole reward-token balance.

Recommendation: Restrict to owner/distributor and transferFrom rewardAmount in the same call.

### H-01: stake does not update rewardDebt: new and topping-up stakers claim past rewards

Severity: High. Location: src/StakingRewards.sol:82-89, `stake`.

stake updates the pool and increases staked but neither harvests nor sets rewardDebt. A new staker has rewardDebt 0, so its first harvest pays staked * accRewardPerShare, i.e. all rewards since launch on its fresh stake. An existing staker who adds stake is paid past rewards on the new amount. A flash-stake drains the reward pool.

Recommendation: Harvest pending rewards before changing staked and set rewardDebt = staked * acc / 1e12 afterwards.

### M-01: unstake leaves rewardDebt based on the old stake; later harvests revert or underpay

Severity: Medium. Location: src/StakingRewards.sol:91-99, 106-113, `unstake, _harvest`.

unstake harvests (setting rewardDebt for the old stake), then reduces staked without recomputing rewardDebt. After a partial unstake, staked * acc / 1e12 < rewardDebt until acc grows enough, so harvest, unstake and pendingReward revert on underflow; the user's rewards are locked (only emergencyWithdraw works, forfeiting them).

Recommendation: Recompute rewardDebt after changing staked.

### L-01: Rewards are not checked against funding; harvests revert once the reward balance runs out

Severity: Low. Location: src/StakingRewards.sol:67-80, 145-150, `_updatePool, setRewardRate`.

setRewardRate sets any rate and end block without requiring the contract to hold rate * duration reward tokens. Accrued rewards can exceed the balance; harvest then reverts and, because unstake calls _harvest, users cannot unstake except via emergencyWithdraw.

Recommendation: Require funding when setting the rate, and do not let reward payment failure block unstake.

### L-02: 1e12 precision for accRewardPerShare loses rewards with large stakes

Severity: Low. Location: src/StakingRewards.sol:77, 117, `_updatePool, distributeRewards`.

reward * 1e12 / totalStaked truncates to 0 when totalStaked (18 decimals) exceeds reward * 1e12, so blocks of rewards are lost while lastRewardBlock still advances.

Recommendation: Use 1e18 or higher precision and carry the remainder.

### I-01: Rewards for periods with zero stake are lost

Severity: Informational. Location: src/StakingRewards.sol:69-72, `_updatePool`.

When totalStaked is 0, lastRewardBlock moves forward and the emissions for those blocks are never distributed or recoverable.

Recommendation: Extend rewardEndBlock or allow recovery.

## fp-check: FALSE POSITIVE

- Reentrancy in unstake/harvest: nonReentrant on every external entry point.

## fp-check summary

6 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Restrict to owner/distributor and transferFrom rewardAmount in the same call.
2. [High] H-01: Harvest pending rewards before changing staked and set rewardDebt = staked * acc / 1e12 afterwards.
3. [Medium] M-01: Recompute rewardDebt after changing staked.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

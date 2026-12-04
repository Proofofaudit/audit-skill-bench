# Security audit report: StakingRewards (logic-and-arithmetics case-007)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-007)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 166 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 3.
- **Headline exploit attacker P/L**: +1,000,000 reward tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/StakingRewards.sol | undeployed | 156 | n/a |
| src/interfaces/IStaking.sol | undeployed | 10 | n/a |

## Findings summary

Findings: 4 (Critical: 2, High: 1, Medium: 0, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | stake neither harvests nor updates rewardDebt: a new staker claims all rewards accrued before it staked | StakingRewards.sol | PASSING | 95 |
| 2 | Critical | distributeRewards is permissionless and pulls no tokens: anyone inflates accRewardPerShare and drains the reward balance | StakingRewards.sol | PASSING | 97 |
| 3 | High | unstake sets rewardDebt on the pre-withdrawal stake, so partial unstakers lose future rewards (or harvest reverts) | StakingRewards.sol | PASSING | 85 |
| 4 | Low | Rewards for blocks with totalStaked == 0 are skipped and stay unallocated | StakingRewards.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_stake-no-reward-debt](../finding/CRITICAL_stake-no-reward-debt.md): stake calls _updatePool and adds to staked without setting rewardDebt = staked * accRewardPerShare. The next harvest pays staked * acc / 1e12 - 0, i.e. the historical per-share reward on the whole new stake. Existing stakers also earn retroactive rewards on top-ups.
- [CRITICAL_distribute-rewards-unprotected](../finding/CRITICAL_distribute-rewards-unprotected.md): distributeRewards(amount) adds amount * 1e12 / totalStaked to accRewardPerShare without access control or transferFrom. An attacker with any stake calls it with the contract's reward balance and harvests everything.
- [HIGH_unstake-stale-reward-debt](../finding/HIGH_unstake-stale-reward-debt.md): _harvest sets rewardDebt = staked * acc before staked is reduced. After a partial unstake rewardDebt is too large for the new balance, so later rewards are offset (90% lost in PoC) and can underflow, making harvest and unstake revert until acc catches up.
- [LOW_rewards-lost-when-empty](../finding/LOW_rewards-lost-when-empty.md): When nobody stakes, lastRewardBlock advances and emissions for those blocks are never distributed or recoverable.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (harvested <= emitted) breaks: late staker is paid history (C1).

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [CRITICAL] stake neither harvests nor updates rewardDebt: a new staker claims all rewards accrued before it staked

## Bounty Platform Submission Info

- **Target:** src/StakingRewards.sol
- **Target Description:** logic-and-arithmetics/case-007 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/stake-no-reward-debt/Exploit.t.sol |
| `measured_attacker_pl_usd` | +500,000 reward tokens after 0 blocks staked |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

stake calls _updatePool and adds to staked without setting rewardDebt = staked * accRewardPerShare. The next harvest pays staked * acc / 1e12 - 0, i.e. the historical per-share reward on the whole new stake. Existing stakers also earn retroactive rewards on top-ups.

## Detail

- **Contract:** StakingRewards.sol
- **Function:** stake
- **Line:** 82-89
- **Category:** lst-lrt.md: reward-debt accounting
- **Citations:** src/StakingRewards.sol:L84-87, src/StakingRewards.sol:L107-108

## Impact



## Step-by-Step Exploitation

1. victim stakes and accrues 500k
2. attacker stakes 1000 and harvests in the same block

## Proof of Concept

PoC path: `report/POC/stake-no-reward-debt/Exploit.t.sol`
Reproduce: `report/POC/stake-no-reward-debt/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/stake-no-reward-debt/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 325952)
Logs:
  Attacker reward (tokens) after 0 blocks staked: 500000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.51ms (220.57µs CPU time)
Ran 1 test suite in 5.05ms (1.51ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Harvest pending and set rewardDebt after updating staked in stake.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [CRITICAL] distributeRewards is permissionless and pulls no tokens: anyone inflates accRewardPerShare and drains the reward balance

## Bounty Platform Submission Info

- **Target:** src/StakingRewards.sol
- **Target Description:** logic-and-arithmetics/case-007 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 97 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/distribute-rewards-unprotected/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 reward tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

distributeRewards(amount) adds amount * 1e12 / totalStaked to accRewardPerShare without access control or transferFrom. An attacker with any stake calls it with the contract's reward balance and harvests everything.

## Detail

- **Contract:** StakingRewards.sol
- **Function:** distributeRewards
- **Line:** 115-120
- **Category:** generic: access control
- **Citations:** src/StakingRewards.sol:L115-118

## Impact



## Step-by-Step Exploitation

1. stake 1
2. distributeRewards(rewardBalance)
3. harvest

## Proof of Concept

PoC path: `report/POC/distribute-rewards-unprotected/Exploit.t.sol`
Reproduce: `report/POC/distribute-rewards-unprotected/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/distribute-rewards-unprotected/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 270656)
Logs:
  Attacker reward (tokens): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.20ms (163.70µs CPU time)
Ran 1 test suite in 4.23ms (1.20ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Restrict to owner and transferFrom the reward amount.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] unstake sets rewardDebt on the pre-withdrawal stake, so partial unstakers lose future rewards (or harvest reverts)

## Bounty Platform Submission Info

- **Target:** src/StakingRewards.sol
- **Target Description:** logic-and-arithmetics/case-007 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | only affects users who partially unstake |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/unstake-stale-reward-debt/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 90,000 of 100,000 reward tokens in PoC |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

_harvest sets rewardDebt = staked * acc before staked is reduced. After a partial unstake rewardDebt is too large for the new balance, so later rewards are offset (90% lost in PoC) and can underflow, making harvest and unstake revert until acc catches up.

## Detail

- **Contract:** StakingRewards.sol
- **Function:** unstake
- **Line:** 91-99
- **Category:** lst-lrt.md: reward-debt accounting
- **Citations:** src/StakingRewards.sol:L94-96, src/StakingRewards.sol:L108

## Impact



## Step-by-Step Exploitation

1. stake 1000
2. unstake 900
3. harvest after 100 blocks

## Proof of Concept

PoC path: `report/POC/unstake-stale-reward-debt/Exploit.t.sol`
Reproduce: `report/POC/unstake-stale-reward-debt/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/unstake-stale-reward-debt/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 388147)
Logs:
  Victim reward for 100 blocks as sole staker (tokens): 10000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.55ms (270.34µs CPU time)
Ran 1 test suite in 4.81ms (1.55ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Recompute rewardDebt after changing staked.

## Triager rejection reasons (anticipated)

- only affects users who partially unstake

## References

- Slither: none


---

# [LOW] Rewards for blocks with totalStaked == 0 are skipped and stay unallocated

## Bounty Platform Submission Info

- **Target:** src/StakingRewards.sol
- **Target Description:** logic-and-arithmetics/case-007 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | common design |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

When nobody stakes, lastRewardBlock advances and emissions for those blocks are never distributed or recoverable.

## Detail

- **Contract:** StakingRewards.sol
- **Function:** _updatePool
- **Line:** 67-80
- **Category:** generic
- **Citations:** src/StakingRewards.sol:L69-71

## Impact



## Step-by-Step Exploitation

1. empty pool periods

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Add an owner sweep or extend rewardEndBlock.

## Triager rejection reasons (anticipated)

- common design

## References

- Slither: none

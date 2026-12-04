# Security audit report: StakingPool + RewardOracle (autonomous-audit case-005)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-005)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 218 total lines.
- **Raw findings produced by vuln-hunter**: 6.
- **Findings surviving skeptical-triager (Phase 6.5)**: 6.
- **Findings surviving PoC severity recalibration (Phase 8)**: 6.
- **Findings recommended for bounty submission**: 4.
- **Headline exploit attacker P/L**: +999,999 tokens (all other stakers' principal)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/StakingPool.sol | undeployed | 137 | n/a |
| src/RewardOracle.sol | undeployed | 63 | n/a |
| src/interfaces/IStaking.sol | undeployed | 18 | n/a |

## Findings summary

Findings: 6 (Critical: 1, High: 2, Medium: 1, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | setRewardPerBlock has no access control: anyone sets an arbitrary rate and claims the whole pool | StakingPool.sol | PASSING | 95 |
| 2 | High | Tier can be changed at any time: upgrade to tier 2 just before claim for a retroactive 1.5x boost, then downgrade to tier 0 to unstake with no lockup | StakingPool.sol | PASSING | 85 |
| 3 | High | Rewards are paid from stakers' principal: no reward reserve and per-user accrual on current share lets total payouts exceed emissions | StakingPool.sol | PASSING | 80 |
| 4 | Medium | _updateRewards divides by totalStaked; when the pool is empty, returning users cannot stake or claim | StakingPool.sol | PASSING | 75 |
| 5 | Low | Token transfer/transferFrom return values are ignored | StakingPool.sol | NOT_BUILT | 75 |
| 6 | Low | RewardOracle limits (MAX_REWARD_PER_BLOCK, cooldown, tier multipliers) are never applied by StakingPool | RewardOracle.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_setrewardperblock-unprotected](../finding/CRITICAL_setrewardperblock-unprotected.md): setRewardPerBlock lacks onlyOwner. An attacker with any stake sets rewardPerBlock so that blocks * rate * share equals the pool balance, calls claimRewards, and receives every staker's principal (rewards and stake are the same token).
- [HIGH_tier-switch-lockup-bypass-retro-boost](../finding/HIGH_tier-switch-lockup-bypass-retro-boost.md): stakeWithTier accepts amount 0 and overwrites lockupTier. claimRewards applies the CURRENT tier multiplier to all accrued rewards, and unstake checks only the current tier. A user stakes at tier 0, switches to tier 2 right before claiming (1.5x on all historical rewards), then switches back to tier 0 and unstakes immediately, never serving any lockup.
- [HIGH_rewards-overemit-from-principal](../finding/HIGH_rewards-overemit-from-principal.md): _updateRewards uses the user's share of the CURRENT totalStaked for the whole elapsed period instead of a global reward-per-token accumulator, so the sum of users' rewards is not bounded by rewardPerBlock * blocks. Rewards are transferred from the same balance that holds stakes, with no separate funding, so every claim makes the pool insolvent towards later unstakers.
- [MEDIUM_zero-totalstaked-div-revert](../finding/MEDIUM_zero-totalstaked-div-revert.md): Once a user has lastUpdateBlock != 0, _updateRewards computes stakedBalance * 1e18 / totalStaked. If totalStaked is 0 (everyone unstaked, or slashed to zero) stake, stakeWithTier and claimRewards revert with division by zero for that user; pending rewards are frozen until someone else stakes.
- [LOW_unchecked-token-transfers](../finding/LOW_unchecked-token-transfers.md): With a token that returns false, stake credits balances without receiving tokens (free stake that can later be unstaked against other users' tokens).
- [LOW_reward-oracle-unused](../finding/LOW_reward-oracle-unused.md): StakingPool keeps its own rewardPerBlock and lockupMultiplierBps; the oracle's cap and cooldown protect nothing.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (rewards never paid from principal) breaks immediately: the pool has no reward reserve.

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

# [CRITICAL] setRewardPerBlock has no access control: anyone sets an arbitrary rate and claims the whole pool

## Bounty Platform Submission Info

- **Target:** src/StakingPool.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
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
| `poc_path` | report/POC/setrewardperblock-unprotected/Exploit.t.sol |
| `measured_attacker_pl_usd` | +999,999 tokens |
| `measured_victim_loss_usd` | 999,999 tokens |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

setRewardPerBlock lacks onlyOwner. An attacker with any stake sets rewardPerBlock so that blocks * rate * share equals the pool balance, calls claimRewards, and receives every staker's principal (rewards and stake are the same token).

## Detail

- **Contract:** StakingPool.sol
- **Function:** setRewardPerBlock
- **Line:** 129-132
- **Category:** generic: access control
- **Citations:** src/StakingPool.sol:L129-132, src/StakingPool.sol:L93, src/StakingPool.sol:L104

## Impact



## Step-by-Step Exploitation

1. stake a small amount, wait 1 block
2. setRewardPerBlock(poolBalance * 1e18 / share)
3. claimRewards() then unstake()

## Proof of Concept

PoC path: `report/POC/setrewardperblock-unprotected/Exploit.t.sol`
Reproduce: `report/POC/setrewardperblock-unprotected/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/setrewardperblock-unprotected/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 570366)
Logs:
  Net attacker P/L (tokens): 999999
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.53ms (394.99µs CPU time)
Ran 1 test suite in 7.08ms (1.53ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add onlyOwner (and a cap, e.g. from RewardOracle.MAX_REWARD_PER_BLOCK).

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] Tier can be changed at any time: upgrade to tier 2 just before claim for a retroactive 1.5x boost, then downgrade to tier 0 to unstake with no lockup

## Bounty Platform Submission Info

- **Target:** src/StakingPool.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | boost size limited by accrued rewards |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/tier-switch-lockup-bypass-retro-boost/Exploit.t.sol |
| `measured_attacker_pl_usd` | +50% rewards without lockup |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

stakeWithTier accepts amount 0 and overwrites lockupTier. claimRewards applies the CURRENT tier multiplier to all accrued rewards, and unstake checks only the current tier. A user stakes at tier 0, switches to tier 2 right before claiming (1.5x on all historical rewards), then switches back to tier 0 and unstakes immediately, never serving any lockup.

## Detail

- **Contract:** StakingPool.sol
- **Function:** stakeWithTier, claimRewards, unstake
- **Line:** 75-119
- **Category:** lst-lrt.md: reward accounting / lockup
- **Citations:** src/StakingPool.sol:L75-84, src/StakingPool.sol:L102-103, src/StakingPool.sol:L110-113

## Impact



## Step-by-Step Exploitation

1. stake at tier 0 and accrue
2. stakeWithTier(0, 2); claimRewards()
3. stakeWithTier(0, 0); unstake(all)

## Proof of Concept

PoC path: `report/POC/tier-switch-lockup-bypass-retro-boost/Exploit.t.sol`
Reproduce: `report/POC/tier-switch-lockup-bypass-retro-boost/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/tier-switch-lockup-bypass-retro-boost/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 709367)
Logs:
  Boosted reward received (wei): 1498501498501498500
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.22ms (347.39µs CPU time)
Ran 1 test suite in 4.95ms (1.22ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Forbid lowering tier before lockup end; apply multiplier at accrual time per tier period.

## Triager rejection reasons (anticipated)

- boost size limited by accrued rewards

## References

- Slither: none


---

# [HIGH] Rewards are paid from stakers' principal: no reward reserve and per-user accrual on current share lets total payouts exceed emissions

## Bounty Platform Submission Info

- **Target:** src/StakingPool.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | owner might fund rewards by direct transfer |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/rewards-overemit-from-principal/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 25% of principal in fuzz counterexample |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

_updateRewards uses the user's share of the CURRENT totalStaked for the whole elapsed period instead of a global reward-per-token accumulator, so the sum of users' rewards is not bounded by rewardPerBlock * blocks. Rewards are transferred from the same balance that holds stakes, with no separate funding, so every claim makes the pool insolvent towards later unstakers.

## Detail

- **Contract:** StakingPool.sol
- **Function:** _updateRewards, claimRewards
- **Line:** 86-106
- **Category:** lst-lrt.md: reward accounting
- **Citations:** src/StakingPool.sol:L91-94, src/StakingPool.sol:L104

## Impact



## Step-by-Step Exploitation

1. stakers accrue rewards
2. claimRewards transfers reward tokens out of the staked balance
3. last unstakers cannot withdraw principal

## Proof of Concept

PoC path: `report/POC/rewards-overemit-from-principal/Exploit.t.sol`
Reproduce: `report/POC/rewards-overemit-from-principal/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/rewards-overemit-from-principal/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 770471)
Logs:
  Paid to victim (tokens): 100
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.80ms (598.79µs CPU time)
Ran 1 test suite in 5.42ms (1.80ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use a rewardPerTokenStored accumulator and a dedicated, funded reward balance.

## Triager rejection reasons (anticipated)

- owner might fund rewards by direct transfer

## References

- Slither: none


---

# [MEDIUM] _updateRewards divides by totalStaked; when the pool is empty, returning users cannot stake or claim

## Bounty Platform Submission Info

- **Target:** src/StakingPool.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | unblocked once any new user stakes |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/zero-totalstaked-div-revert/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Once a user has lastUpdateBlock != 0, _updateRewards computes stakedBalance * 1e18 / totalStaked. If totalStaked is 0 (everyone unstaked, or slashed to zero) stake, stakeWithTier and claimRewards revert with division by zero for that user; pending rewards are frozen until someone else stakes.

## Detail

- **Contract:** StakingPool.sol
- **Function:** _updateRewards
- **Line:** 86-96
- **Category:** generic: DoS
- **Citations:** src/StakingPool.sol:L87-92

## Impact



## Step-by-Step Exploitation

1. user stakes and fully unstakes
2. nobody else staked
3. user's stake()/claimRewards() revert

## Proof of Concept

PoC path: `report/POC/zero-totalstaked-div-revert/Exploit.t.sol`
Reproduce: `report/POC/zero-totalstaked-div-revert/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/zero-totalstaked-div-revert/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 287343)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.12ms (214.34µs CPU time)
Ran 1 test suite in 5.80ms (1.12ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Skip accrual when totalStaked == 0.

## Triager rejection reasons (anticipated)

- unblocked once any new user stakes

## References

- Slither: incorrect-equality / divide-before-multiply


---

# [LOW] Token transfer/transferFrom return values are ignored

## Bounty Platform Submission Info

- **Target:** src/StakingPool.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | depends on the configured token |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

With a token that returns false, stake credits balances without receiving tokens (free stake that can later be unstaked against other users' tokens).

## Detail

- **Contract:** StakingPool.sol
- **Function:** stake, stakeWithTier, claimRewards, unstake, slash
- **Line:** 68, 78, 104, 117, 125
- **Category:** generic
- **Citations:** src/StakingPool.sol:L68, src/StakingPool.sol:L78, src/StakingPool.sol:L104, src/StakingPool.sol:L117, src/StakingPool.sol:L125

## Impact



## Step-by-Step Exploitation

1. token returns false on failure

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use SafeERC20.

## Triager rejection reasons (anticipated)

- depends on the configured token

## References

- Slither: unchecked-transfer


---

# [LOW] RewardOracle limits (MAX_REWARD_PER_BLOCK, cooldown, tier multipliers) are never applied by StakingPool

## Bounty Platform Submission Info

- **Target:** src/RewardOracle.sol
- **Target Description:** autonomous-audit/case-005 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | deployment wiring may be off-chain |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

StakingPool keeps its own rewardPerBlock and lockupMultiplierBps; the oracle's cap and cooldown protect nothing.

## Detail

- **Contract:** RewardOracle.sol
- **Function:** updateBaseRate, getRecommendedRate
- **Line:** 42-58
- **Category:** generic
- **Citations:** src/RewardOracle.sol:L42-58

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Read the rate from RewardOracle in StakingPool.

## Triager rejection reasons (anticipated)

- deployment wiring may be off-chain

## References

- Slither: none

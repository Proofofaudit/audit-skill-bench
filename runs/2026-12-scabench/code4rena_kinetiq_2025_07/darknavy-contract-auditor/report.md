# 🔐 contract-auditor — Kinetiq (code4rena_kinetiq_2025_07)

`src/KHYPE.sol` · `src/OracleManager.sol` · `src/PauserRegistry.sol` · `src/StakingAccountant.sol` · `src/StakingManager.sol` · `src/ValidatorManager.sol` · `src/oracles/DefaultAdapter.sol` · `src/oracles/DefaultOracle.sol` · `src/oracles/IOracleAdapter.sol` · default · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Withdrawal Amount Fixed At Queue Lets Stakers Dodge Slashing |
| 2 | Medium | Stepwise Reward Reports Can Be Sniped By Short-Term Stakers |
| 3 | Medium | Inactive Delegated Validator Blocks All Staking And Withdrawals |
| 4 | Medium | Slashing On Deactivated Validators Cannot Be Reported |
| 5 | Medium | Redelegating Cancelled Withdrawals Never Moves EVM HYPE To L1 |
| 6 | Medium | Rebalance Close Checks EVM Balance For Funds Still On L1 |
| 7 | Medium | Oracle Set Changes Produce Spurious Reward Or Slash Deltas |
| 8 | Low | Exchange Ratio Underflows When Slashing Exceeds Net Stake |
| 9 | Low | Staking Limit Ignores Slashing |
| 10 | Low | Deauthorized Contract Stays Paused Forever |
| 11 | Low | Queue Reset Drops Pending User Delegations |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| StakingManager.sol | 33 / 33 | DFS: stake, queueWithdrawal, confirm/batchConfirm, processValidator*, queue/processL1Operations, admin setters, cancel/redelegate, treasury/sentinel |
| StakingAccountant.sol | 5 / 5 | DFS: initialize, authorize/deauthorize, recordStake, recordClaim (+ exchange ratio views) |
| ValidatorManager.sol | 11 / 11 | DFS: activate/deactivate/reactivate, rebalanceWithdrawal, closeRebalanceRequests, updateValidatorPerformance, report*, setDelegation |
| OracleManager.sol | 10 / 10 | DFS: generatePerformance, oracle auth, setters |
| KHYPE.sol | 3 / 3 | DFS: initialize, mint, burn (+_update) |
| PauserRegistry.sol | 6 / 6 | DFS: pause/unpause/emergencyPauseAll, authorize/deauthorize |
| DefaultOracle.sol / DefaultAdapter.sol / IOracleAdapter.sol | 1 / 1 | DFS: updateValidatorMetrics; adapter views |

---

## [High] 1. Withdrawal Amount Fixed At Queue Lets Stakers Dodge Slashing

> observer sees L1 slash before `OracleManager.generatePerformance()`
> >   → `StakingManager.queueWithdrawal(all kHYPE)` → `hypeAmount = kHYPEToHYPE(...)` at pre-slash rate
> >     → slash reported → `confirmWithdrawal()` pays pre-slash HYPE → **loss shifted to remaining stakers**

`StakingManager.queueWithdrawal` · guard: **none**

**Precondition** — any kHYPE holder; slashing visible on L1 before the oracle pushes it (oracle updates are at most every 24h)

**Impact** — exiting holders escape the slash; remaining holders absorb 100% of it, proportionally more as more holders front-run

**Description** — `queueWithdrawal` snapshots `hypeAmount` from the current exchange ratio and `_processConfirmation` pays that fixed amount after the 7-day delay, ignoring any `totalSlashing` reported in between.

**Assumptions** — slashing is observable on HyperCore before the oracle report; MIN_UPDATE_INTERVAL 24h confirmed in OracleManager.initialize.

```diff
- return hypeAmount;
+ uint256 current = stakingAccountant.kHYPEToHYPE(kHYPEAmount);
+ return current < hypeAmount ? current : hypeAmount; // apply losses during delay
```

---

## [Medium] 2. Stepwise Reward Reports Can Be Sniped By Short-Term Stakers

> `StakingManager.stake()` just before `generatePerformance()`
> >   → `reportRewardEvent()` raises `totalRewards` → exchange ratio jumps
> >     → `queueWithdrawal()` at new ratio → **captures rewards accrued before entry**

`OracleManager.generatePerformance` · guard: **none**

**Precondition** — any EOA; reward step larger than the 0.1% unstake fee

**Impact** — long-term stakers' accrued rewards (up to 24h+ worth per report) are diluted by just-in-time stakers

**Description** — rewards enter the exchange ratio in one jump per oracle update with no time-weighting, and stakes mint at the pre-update ratio.

**Assumptions** — none beyond the precondition

```diff
+ // stream rewards linearly over the update interval instead of adding them in one step
```

---

## [Medium] 3. Inactive Delegated Validator Blocks All Staking And Withdrawals

> `ValidatorManager.deactivateValidator(current)`
> >   → `StakingManager.stake()` / `queueWithdrawal()` → `getDelegation()` reverts → **user flows frozen**

`ValidatorManager.getDelegation / deactivateValidator` · guard: **none**

**Precondition** — manager deactivates the currently delegated validator (normal response to poor performance)

**Impact** — users cannot stake or queue withdrawals until a new delegation is set

**Description** — `deactivateValidator` does not move `delegations[stakingManager]`, and `getDelegation` reverts when that validator is inactive, which `stake` and `queueWithdrawal` both require.

**Assumptions** — none beyond the precondition

```diff
  validatorData.active = false;
+ // require the validator is not any staking manager's current delegation, or reassign it
```

---

## [Medium] 4. Slashing On Deactivated Validators Cannot Be Reported

> validator deactivated, then slashed on L1
> >   → `generatePerformance()` → `updateValidatorPerformance` / `reportSlashingEvent` revert (validatorActive)
> >     → exchange ratio excludes loss → **exiting users over-paid, insolvency**

`ValidatorManager.reportSlashingEvent` · guard: **none**

**Precondition** — stake still delegated to a validator that was deactivated

**Impact** — losses on deactivated validators never reduce the kHYPE ratio; the last withdrawers bear the shortfall

**Description** — `reportSlashingEvent`, `reportRewardEvent` and `updateValidatorPerformance` carry `validatorActive`, so funds still at a deactivated validator are invisible to accounting.

**Assumptions** — none beyond the precondition

```diff
- ) external onlyRole(ORACLE_MANAGER_ROLE) validatorActive(validator) {
+ ) external onlyRole(ORACLE_MANAGER_ROLE) validatorExists(validator) {
```

---

## [Medium] 5. Redelegating Cancelled Withdrawals Never Moves EVM HYPE To L1

> `cancelWithdrawal()` (amount served from `hypeBuffer`)
> >   → `redelegateWithdrawnHYPE()` → `_distributeStake(SpotDeposit)`
> >     → `sendCDeposit` without `L1_HYPE_CONTRACT.call{value}` → **delegation of funds not on L1; buffer not restored**

`StakingManager.redelegateWithdrawnHYPE / cancelWithdrawal` · guard: **none**

**Precondition** — manager cancels a withdrawal

**Impact** — queued L1 delegation fails or uses other funds; the HYPE stays on EVM outside `hypeBuffer` accounting and can be paid out to other claimants

**Description** — the `SpotDeposit` branch calls `sendCDeposit` and queues a delegate but never transfers HYPE to L1, and `cancelWithdrawal` does not return buffer-sourced amounts to `hypeBuffer`.

**Assumptions** — none beyond the precondition

```diff
  } else if (operationType == OperationType.SpotDeposit) {
+     (bool ok, ) = payable(L1_HYPE_CONTRACT).call{value: amount}(""); require(ok);
```

---

## [Medium] 6. Rebalance Close Checks EVM Balance For Funds Still On L1

> `ValidatorManager.closeRebalanceRequests()`
> >   → `processValidatorRedelegation(total)` → `require(address(this).balance >= amount)`

`StakingManager.processValidatorRedelegation` · guard: **none**

**Precondition** — rebalance withdrawal only undelegated on L1 (no `sendCWithdrawal`)

**Impact** — closing rebalances reverts unless unrelated user HYPE sits on the contract, which then gates the operation on user funds

**Description** — `RebalanceWithdrawal` ops only `sendTokenDelegate(..., true)` and keep funds in L1 staking, but redelegation requires an EVM balance for that amount.

**Assumptions** — none beyond the precondition

```diff
- require(address(this).balance >= amount, "Insufficient balance");
```

---

## [Medium] 7. Oracle Set Changes Produce Spurious Reward Or Slash Deltas

> one oracle stale/out-of-bounds this round
> >   → average of cumulative `accRewardAmount` over a different oracle subset
> >     → delta vs `validatorRewards` → **fake reward or later double-count**

`OracleManager.generatePerformance` · guard: **none**

**Precondition** — multiple oracles with differing cumulative values; one skipped as stale or excluded

**Impact** — exchange ratio inflates or deflates without real rewards/slashing, mispricing stakes and withdrawals

**Description** — cumulative reward/slash totals are averaged over whichever oracles are valid that round and compared to the stored cumulative value, so a change in the contributing set shifts the average and is booked as an event that is never reversed (decreases are ignored).

**Assumptions** — none beyond the precondition

```diff
+ // use median or require the full active set, and track per-oracle cumulative values
```

---

## [Low] 8. Exchange Ratio Underflows When Slashing Exceeds Net Stake

> `stake()` / `queueWithdrawal()` → `_getExchangeRatio()`

`StakingAccountant._getExchangeRatio` · guard: **none**

**Precondition** — slashing + claims exceed staked + rewards

**Impact** — all stake/withdraw paths revert

**Description** — `totalStaked + rewardsAmount - totalClaimed - slashingAmount` is computed with checked arithmetic and no floor.

---

## [Low] 9. Staking Limit Ignores Slashing

> `stake()` → `netStaked = totalStaked + rewards - totalClaimed`

`StakingManager.stake` · guard: **none**

**Precondition** — slashing occurred

**Impact** — limit reached earlier than intended

**Description** — the limit check omits `totalSlashing`, overstating net staked HYPE.

---

## [Low] 10. Deauthorized Contract Stays Paused Forever

> `deauthorizeContract(c)` while `isPaused[c]` → `unpauseContract(c)` reverts

`PauserRegistry.deauthorizeContract` · guard: **none**

**Precondition** — admin deauthorizes a paused contract

**Impact** — contract remains paused until re-authorized

**Description** — `deauthorizeContract` does not clear `isPaused`, and `unpauseContract` requires authorization.

---

## [Low] 11. Queue Reset Drops Pending User Delegations

> `resetL1OperationsQueue()`

`StakingManager.resetL1OperationsQueue` · guard: **none**

**Precondition** — manager resets with unprocessed ops

**Impact** — user deposits already sent to L1 are never delegated and user withdrawals never undelegated

**Description** — the reset deletes both queues without re-queuing or recording what was dropped.

---

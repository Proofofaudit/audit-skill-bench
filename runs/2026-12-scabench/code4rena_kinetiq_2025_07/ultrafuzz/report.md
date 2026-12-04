# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Queued withdrawals lock the pre-slash exchange rate, shifting slashing losses to remaining kHYPE holders](#h-01---queued-withdrawals-lock-the-pre-slash-exchange-rate-shifting-slashing-losses-to-remaining-khype-holders) |
| M-01 | [[M-01] - Rewards and slashing cannot be reported for deactivated validators or during a pending rebalance](#m-01---rewards-and-slashing-cannot-be-reported-for-deactivated-validators-or-during-a-pending-rebalance) |
| M-02 | [[M-02] - All user withdrawals are undelegated from the current delegation validator only](#m-02---all-user-withdrawals-are-undelegated-from-the-current-delegation-validator-only) |
| M-03 | [[M-03] - Rebalance redelegation checks the EVM balance although rebalanced funds stay on HyperCore](#m-03---rebalance-redelegation-checks-the-evm-balance-although-rebalanced-funds-stay-on-hypercore) |
| L-01 | [[L-01] - Deactivating the delegated validator blocks staking and withdrawal requests](#l-01---deactivating-the-delegated-validator-blocks-staking-and-withdrawal-requests) |
| L-02 | [[L-02] - cancelWithdrawal does not restore the buffer and redelegates buffer HYPE without bridging it](#l-02---cancelwithdrawal-does-not-restore-the-buffer-and-redelegates-buffer-hype-without-bridging-it) |
| L-03 | [[L-03] - Stakes not divisible by 1e10 revert, including plain HYPE transfers](#l-03---stakes-not-divisible-by-1e10-revert-including-plain-hype-transfers) |
| L-04 | [[L-04] - Staking limit ignores slashing](#l-04---staking-limit-ignores-slashing) |
| L-05 | [[L-05] - Deauthorizing a paused contract leaves it permanently paused](#l-05---deauthorizing-a-paused-contract-leaves-it-permanently-paused) |
| L-06 | [[L-06] - OracleManager averages cumulative reward and slash totals across a changing oracle set](#l-06---oraclemanager-averages-cumulative-reward-and-slash-totals-across-a-changing-oracle-set) |
| L-07 | [[L-07] - Emergency withdrawal undelegates without updating any accounting](#l-07---emergency-withdrawal-undelegates-without-updating-any-accounting) |

The report contains 11 issues, with severity distribution 1 high, 3 medium, and 7 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `scabench-ultrafuzz-kinetiq`
- Repository: `unavailable`
- Commit: `unavailable (case src is not a git checkout)`
- Elapsed time: `see run.md`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced: single-agent manual execution of the topology, no fuzz campaign)`

## [H-01] - Queued withdrawals lock the pre-slash exchange rate, shifting slashing losses to remaining kHYPE holders

`queueWithdrawal` fixes `hypeAmount = stakingAccountant.kHYPEToHYPE(postFeeKHYPE)` at queue time and `_processConfirmation` pays exactly that amount seven days later, while the kHYPE stays in total supply until confirmation. Slashing reaches the exchange rate only when `OracleManager.generatePerformance` runs, at most once per `MIN_UPDATE_INTERVAL` (24 hours) per validator. A holder who sees a slash on HyperCore can queue a withdrawal before it is reported and receive the pre-slash value; the whole loss then falls on holders who did not exit, and slashing that happens during the 7-day delay is never applied to queued requests.

### Severity

- **Impact**: High: Slashing losses are moved from exiting holders onto remaining holders.
- **Likelihood**: Medium: Slashing is public on HyperCore before the oracle reports it, and any kHYPE holder can queue.
- **Source nodes**: `dynamic:threat:exchange-rate:slash-front-run`, `time-warp-sequences`

### Proof of Concept

1. Validator is slashed 10% on HyperCore; the oracle has not reported it yet.
2. Holder calls `queueWithdrawal(kHYPE)`; `hypeAmount` uses the pre-slash rate.
3. The slash is reported; Holder confirms after 7 days and receives full value while other holders absorb the 10% loss.

### Remediation

Compute the HYPE owed at confirmation as the minimum of the queued amount and the current rate, or apply slashing reported during the delay to queued requests.

## [M-01] - Rewards and slashing cannot be reported for deactivated validators or during a pending rebalance

`reportSlashingEvent` and `reportRewardEvent` carry the `validatorActive` modifier, `updateValidatorPerformance` does too, and `OracleManager.generatePerformance` refuses validators with a pending rebalance. A validator is usually deactivated and rebalanced away precisely after misbehaving, so a slash on it cannot be recorded in `totalSlashing`. `StakingAccountant._getExchangeRatio` keeps the overstated rate, letting exiting holders withdraw more HYPE than backs their kHYPE.

### Severity

- **Impact**: High: The kHYPE exchange rate stays above the real backing, so exits drain remaining holders.
- **Likelihood**: Low: Requires a slash on a validator that is inactive or mid-rebalance when the oracle runs.
- **Source nodes**: `dynamic:threat:oracle:inactive-validator-slash`, `state-machine-boundaries`

### Proof of Concept

1. Manager deactivates validator V after an incident.
2. V's slash is posted by the oracle adapters.
3. `generatePerformance(V)` reverts in `updateValidatorPerformance` and `totalSlashing` never increases.

### Remediation

Allow slashing and reward reports for any existing validator, regardless of active state or pending rebalance.

## [M-02] - All user withdrawals are undelegated from the current delegation validator only

`queueWithdrawal` always calls `_withdrawFromValidator(validatorManager.getDelegation(address(this)), hypeAmount, UserWithdrawal)`. After the manager changes the delegation with `setDelegation`, stake sits with earlier validators while withdrawals target the new one, which may hold less than requested. The L1 undelegate then fails asynchronously, the request is still removed from `_pendingWithdrawals`, and users reach `confirmWithdrawal` with no HYPE available.

### Severity

- **Impact**: Medium: Withdrawals stay unfunded until operators intervene manually.
- **Likelihood**: Medium: Happens after any delegation change once withdrawals exceed the new validator's stake.
- **Source nodes**: `dynamic:threat:withdrawal:wrong-validator`, `external-dependency-boundaries`

### Proof of Concept

1. 1,000 HYPE is staked to validator A; manager sets delegation to B.
2. Holder queues a 500 HYPE withdrawal.
3. The operator processes an undelegate of 500 from B, which holds nothing, and the L1 action fails.

### Remediation

Source user withdrawals from validators in proportion to their delegated balances, or track per-validator stake and pick one that can cover the amount.

## [M-03] - Rebalance redelegation checks the EVM balance although rebalanced funds stay on HyperCore

`processValidatorWithdrawals` queues only an L1 undelegate for `RebalanceWithdrawal` (no `sendCWithdrawal`), so the HYPE remains in the staking account on HyperCore, and the `RebalanceDeposit` branch of `_distributeStake` only queues an L1 delegate. Yet `processValidatorRedelegation` requires `address(this).balance >= amount`. Closing rebalance requests therefore reverts unless the EVM contract happens to hold that much HYPE, which is the buffer and confirmed-withdrawal liquidity owed to users.

### Severity

- **Impact**: Medium: Rebalances are blocked, or succeed only by depending on user liquidity.
- **Likelihood**: Medium: Any rebalance larger than the EVM-side balance.
- **Source nodes**: `externalized-state-accounting`, `dynamic:class:accounting.cross-domain-balance`

### Proof of Concept

1. Manager calls `rebalanceWithdrawal` for 10,000 HYPE from validator A.
2. The EVM contract holds a 500 HYPE buffer.
3. `closeRebalanceRequests` calls `processValidatorRedelegation(10000e18)`, which reverts with `Insufficient balance`.

### Remediation

Remove the EVM balance check for `RebalanceDeposit`, or check the HyperCore staking balance instead.

## [L-01] - Deactivating the delegated validator blocks staking and withdrawal requests

`getDelegation` reverts when the delegated validator is inactive. `stake` (through `_distributeStake`) and `queueWithdrawal` both call it, so after `deactivateValidator` on the current delegation every stake, `receive` and withdrawal request reverts until the manager sets a new delegation.

### Severity

- **Impact**: Medium: Users cannot stake or start withdrawals.
- **Likelihood**: Low: Lasts only until the manager calls `setDelegation`.
- **Source nodes**: `lifecycle-view-boundaries`

### Proof of Concept

1. Manager deactivates the delegated validator.
2. Holder calls `queueWithdrawal`.
3. `getDelegation` reverts with `Delegated validator not active`.

### Remediation

Update the delegation atomically in `deactivateValidator`, or let withdrawals proceed against an inactive validator.

## [L-02] - cancelWithdrawal does not restore the buffer and redelegates buffer HYPE without bridging it

When a withdrawal was served from `hypeBuffer`, `_withdrawFromValidator` decremented the buffer. `cancelWithdrawal` returns the kHYPE and adds the full `hypeAmount` to `_cancelledWithdrawalAmount` but never restores `hypeBuffer`. `redelegateWithdrawnHYPE` then uses `SpotDeposit`, which calls `sendCDeposit` without sending the EVM HYPE to `L1_HYPE_CONTRACT`, so HYPE that is still on the EVM is never staked and the buffer accounting drifts.

### Severity

- **Impact**: Medium: Idle HYPE and wrong buffer accounting.
- **Likelihood**: Low: Manager-only cancellation of a buffer-served request.
- **Source nodes**: `admin-config-boundaries`

### Proof of Concept

1. Holder queues a withdrawal served entirely from the buffer.
2. Manager cancels it and calls `redelegateWithdrawnHYPE`.
3. `sendCDeposit` is issued for HYPE that never left the EVM contract, and `hypeBuffer` stays reduced.

### Remediation

Restore `hypeBuffer` for the buffer-served part on cancellation and bridge EVM HYPE before `sendCDeposit`.

## [L-03] - Stakes not divisible by 1e10 revert, including plain HYPE transfers

`_distributeStake` requires `amount % 1e10 == 0` for every user deposit before the buffer logic runs, so any `stake` or `receive` with a value that is not a multiple of 1e10 wei reverts, and the remainder-to-buffer branch below it is unreachable.

### Severity

- **Impact**: Low: Usability issue; no funds lost.
- **Likelihood**: High: Any arbitrary-precision stake amount.
- **Source nodes**: `boundary-tests`

### Proof of Concept

1. Holder sends 1.000000000000000001 HYPE.
2. `_distributeStake` checks divisibility.
3. The stake reverts.

### Remediation

Keep the remainder in the buffer instead of requiring divisibility.

## [L-04] - Staking limit ignores slashing

The cap uses `totalStaked + totalRewards - totalClaimed` and omits `totalSlashing`, unlike `StakingAccountant._getExchangeRatio`. After slashing, the limit is reached earlier than intended.

### Severity

- **Impact**: Low: Cap mis-accounted.
- **Likelihood**: Medium: Any slashing event.
- **Source nodes**: `externalized-state-accounting`

### Proof of Concept

1. Limit is 1,000 HYPE; 1,000 staked and 100 slashed.
2. Holder stakes 50.
3. The check sees 1,000 net and reverts though only 900 is backed.

### Remediation

Subtract `totalSlashing` in the staking limit check.

## [L-05] - Deauthorizing a paused contract leaves it permanently paused

`unpauseContract` requires the target to be in `_authorizedContracts`, and `deauthorizeContract` does not clear `isPaused`. Deauthorizing a paused contract makes it impossible to unpause without re-authorizing it.

### Severity

- **Impact**: Medium: Core functions of the affected contract stay disabled.
- **Likelihood**: Low: Requires an admin to deauthorize while paused.
- **Source nodes**: `admin-config-boundaries`

### Proof of Concept

1. Pauser pauses StakingManager.
2. Admin deauthorizes StakingManager.
3. `unpauseContract` reverts with `Contract not authorized`.

### Remediation

Clear `isPaused` in `deauthorizeContract`, or allow unpausing deauthorized contracts.

## [L-06] - OracleManager averages cumulative reward and slash totals across a changing oracle set

Each adapter returns cumulative `accRewardAmount` and `accSlashAmount`, and the manager averages them over whichever oracles are active and fresh in that call. When an oracle is added, goes stale or is deactivated, the average jumps; a drop suppresses new slashing reports until it climbs back over `validatorSlashing`, and a rise reports a slash or reward that did not occur.

### Severity

- **Impact**: Medium: Exchange rate updates are delayed or wrong.
- **Likelihood**: Low: Requires oracle set changes or staleness.
- **Source nodes**: `dynamic:class:oracle.aggregation`

### Proof of Concept

1. Two oracles report cumulative slashing 100; it is recorded.
2. One goes stale; a new slash raises the other to 150.
3. Only one oracle remains valid and its value drives the average, while a reactivated low oracle later halves it and hides the next slash.

### Remediation

Aggregate per-oracle deltas or use the median of fresh reports from a fixed quorum.

## [L-07] - Emergency withdrawal undelegates without updating any accounting

`executeEmergencyWithdrawal` sends an undelegate directly to HyperCore but records nothing in the withdrawal or deposit queues and no rebalance request. The HYPE sits undelegated in the staking account, earns no rewards and has no on-chain path back into delegation.

### Severity

- **Impact**: Low: Idle funds until manual operator action.
- **Likelihood**: Medium: Every use of the emergency path.
- **Source nodes**: `admin-config-boundaries`

### Proof of Concept

1. Sentinel calls `executeEmergencyWithdrawal(V, 1000e18)`.
2. The stake is undelegated on L1.
3. No queue entry exists to redelegate it.

### Remediation

Record emergency withdrawals as rebalance requests so they can be redelegated.

## Non-production records

Records demoted by triage (not counted in the issue totals):

- Reward sniping by staking before a reward report (false-positive: 0.1% unstake fee and 7-day delay exceed the daily reward step).
- First-depositor exchange-rate inflation (false-positive: the rate uses internal accounting, not token balances, so donations have no effect).

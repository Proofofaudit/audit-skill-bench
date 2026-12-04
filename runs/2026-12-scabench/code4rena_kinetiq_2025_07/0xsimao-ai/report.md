# Security Review — Kinetiq (kHYPE liquid staking)

**Scope:** 9 files (KHYPE, OracleManager, PauserRegistry, StakingAccountant, StakingManager, ValidatorManager, oracles/DefaultAdapter, oracles/DefaultOracle, oracles/IOracleAdapter)
**Method:** accounting-first review across 12 attack lenses
**Findings:** 1 High · 6 Medium · 3 Low · 1 Info

Users stake native HYPE in `StakingManager` and receive kHYPE at the `StakingAccountant` exchange ratio, `(totalStaked + totalRewards - totalClaimed - totalSlashing) / Σ kHYPE supply`. Part of each deposit stays on the EVM side as `hypeBuffer` exit liquidity. The rest is sent to HyperCore L1 and delegated to the current validator through queued L1 operations. Rewards and slashing are not observed on chain. Oracles report them, `OracleManager` averages the reports, and `ValidatorManager` accumulates them as `totalRewards` and `totalSlashing`. Withdrawals are queued at the current rate, wait `withdrawalDelay`, and are paid in EVM HYPE. kHYPE holders absorb any shortfall pro rata, so a mis-reported total moves value between whoever exits early and whoever stays.

## Systemic observations

The ratio inputs mix two units: `totalStaked` and `totalClaimed` are in 18 decimals, while rewards and slashing are documented as 8 decimals. Several paths also assume HYPE sits in a particular place: EVM balance, L1 spot or L1 staking. The cancel, redelegate, rebalance-close and confirm paths each check `address(this).balance` for funds that are somewhere else.

## H-1. `StakingAccountant::_getExchangeRatio()` adds 8-decimal rewards and slashing to 18-decimal staked amounts

**Description:**

`totalStaked` is incremented by `msg.value` (18 decimals) and `totalClaimed` by the paid `hypeAmount` (18 decimals). `ValidatorManager.totalRewards` and `totalSlashing` are declared "In 8 decimals". `_getExchangeRatio()` sums them without scaling, so rewards and slashing are under-weighted by 1e10. Holders receive almost none of the reported yield, and slashing barely moves the rate. Early withdrawers exit at an unslashed rate, and the last holders carry the full loss. `StakingManager::stake()` repeats the unscaled sum in its `stakingLimit` check.

**Recommended Mitigation:**

Normalise rewards and slashing to 18 decimals (`* 1e10`) before combining them, or record every total in one unit.

**Fix review:**

## M-1. Queued withdrawals lock a fixed `hypeAmount`, so withdrawers escape slashing that lands before confirmation

**Description:**

`queueWithdrawal()` stores `hypeAmount` at the current rate and holds the kHYPE without burning it. A slash reported during the 7-day delay does not reduce that payout. The locked kHYPE still counts in supply, so the slash is spread over all supply, and the holders who stay absorb the queued withdrawers' share.

**Recommended Mitigation:**

Pay `min(stored hypeAmount, kHYPEToHYPE(kHYPEAmount))` at confirmation, or exclude queued kHYPE and HYPE from the ratio while still applying slashing to them.

**Fix review:**

## M-2. `_getExchangeRatio()` underflow freezes staking and withdrawals

**Description:**

`totalStaked + rewardsAmount - totalClaimed - slashingAmount` uses checked arithmetic. A large slash, or claims that exceeded the true backing (see H-1 and M-1), makes it revert. `stake()` and `queueWithdrawal()` then revert until an upgrade fixes the totals.

**Recommended Mitigation:**

Floor the result at zero, or handle the insolvent state explicitly.

**Fix review:**

## M-3. `redelegateWithdrawnHYPE()` checks the EVM balance, but `SpotDeposit` only moves L1 spot funds

**Description:**

`cancelWithdrawal()` adds the full `hypeAmount` to `_cancelledWithdrawalAmount` and does not restore `hypeBuffer` when the request was served from the buffer. `redelegateWithdrawnHYPE()` then requires that amount in `address(this).balance` and calls `_distributeStake(…, SpotDeposit)`. That branch only issues `sendCDeposit` from L1 spot and never sends EVM HYPE to L1. Buffer-served cancellations leave HYPE stranded on the EVM side with `hypeBuffer` understated. L1-served cancellations are gated on unrelated EVM liquidity.

**Recommended Mitigation:**

Track whether each cancelled amount came from the buffer or from L1. Restore `hypeBuffer` for the buffer part, and check the right balance for each source.

**Fix review:**

## M-4. `processValidatorRedelegation()` requires EVM balance for funds that stay on L1

**Description:**

`rebalanceWithdrawal()` only undelegates on L1. The `RebalanceDeposit` branch re-delegates the same L1 staking balance and never touches EVM HYPE, yet the function requires `address(this).balance >= amount`. `closeRebalanceRequests()` reverts unless unrelated EVM HYPE covers the amount. While the request stays pending, `generatePerformance()` and `reactivateValidator()` stay blocked for that validator.

**Recommended Mitigation:**

Remove the EVM-balance requirement for rebalance redelegation.

**Fix review:**

## M-5. Slashing cannot be reported for a deactivated validator

**Description:**

`reportSlashingEvent()`, `reportRewardEvent()` and `updateValidatorPerformance()` carry `validatorActive`. A validator is typically deactivated after it misbehaves, and from then on its slashing can never be recorded. `totalSlashing` stays understated and kHYPE overpriced, so exiting holders take value from those who stay.

**Recommended Mitigation:**

Require only `validatorExists` when reporting slashing (and rewards).

**Fix review:**

## M-6. Averaging cumulative oracle values over a changing oracle set lets inflated rewards be booked permanently

**Description:**

`generatePerformance()` averages cumulative `accRewardAmount` and `accSlashAmount` over whichever oracles are fresh and active in that call. It books only positive deltas against the stored per-validator totals, and those totals never decrease. If one oracle is fresh and over-reports while the others are stale, the high value becomes the average and is booked into `totalRewards` permanently. A similar transient low average under-books slashing, and that slashing is only recovered later if the average rises again.

**Recommended Mitigation:**

Use a median over a fixed quorum, and require `MIN_VALID_ORACLES` to be greater than 1 or a supermajority of active oracles before booking deltas.

**Fix review:**

## L-1. Deactivating the delegated validator blocks staking and withdrawal queueing

**Description:**

`getDelegation()` reverts when the delegated validator is inactive. `stake()` and `queueWithdrawal()` both call it, so they stop working until a manager calls `setDelegation()`, even for withdrawals the buffer could serve.

**Recommended Mitigation:**

Make `deactivateValidator()` require or perform a delegation switch, or serve buffer withdrawals without resolving the delegation.

**Fix review:**

## L-2. `executeEmergencyWithdrawal()` undelegates without any accounting

**Description:**

The sentinel path sends an L1 undelegate directly. It records no rebalance request or queue entry and has no redelegation path, so the undelegated HYPE sits idle on L1 and is tracked nowhere.

**Recommended Mitigation:**

Route it through the rebalance-request bookkeeping.

**Fix review:**

## L-3. Withdrawal claims depend on the operator calling `withdrawFromSpot()`

**Description:**

`confirmWithdrawal()` and `batchConfirmWithdrawals()` require EVM balance, but L1 withdrawals land in spot and only move to the EVM side through the OPERATOR-only `withdrawFromSpot()`. Matured claims are delayed until the operator acts and compete for the buffer.

**Recommended Mitigation:**

Make `withdrawFromSpot()` permissionless (its own comment suggests this) or automate it.

**Fix review:**

## I-1. Dead remainder-to-buffer branch in `_distributeStake()`

**Description:**

`require(amount % 1e10 == 0)` at the top makes the later remainder handling unreachable. `targetBuffer` is not checked for divisibility.

**Recommended Mitigation:**

Remove the dead branch, or require `targetBuffer % 1e10 == 0`.

**Fix review:**

## Unverified leads

- `StakingAccountant::deauthorizeStakingManager` — removing a manager drops its kHYPE from the supply sum while `totalStaked` keeps its HYPE, so the ratio jumps. The action is admin-only, and I could not establish an unprivileged path.
- `StakingManager::resetL1OperationsQueue` — drops pending L1 deposits and withdrawals whose EVM-side accounting has already been written. It is manager-only, and no recovery path is visible.
- `KHYPE::_update` — pausing kHYPE also blocks `_processConfirmation` burns and fee transfers, so a kHYPE pause freezes claims. I could not establish whether this is intended.

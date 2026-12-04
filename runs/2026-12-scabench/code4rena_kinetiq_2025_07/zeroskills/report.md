# ZeroSkills solo run: code4rena_kinetiq_2025_07

Skills applied per their applicability gates: symmetry-sniper (stake/queueWithdrawal/confirm, queue/cancel, rebalance withdraw/redelegate, deposit/withdraw L1 queues, single vs batch confirm), slot-sleuth (structs, arrays, mappings, upgradeable contracts; no lost write or layout collision found), test-terminator (Foundry tests present). Gated out: univ4-hook-harbinger (no Uniswap v4), vyper-vanguard (no Vyper).

Findings: 11

## 1. [High] Exchange ratio mixes 18-decimal stake/claim totals with 8-decimal rewards and slashing

- File: `src/StakingAccountant.sol` lines 197-220
- Function: `_getExchangeRatio`

totalStaked and totalClaimed are recorded from msg.value / hypeAmount (18 decimals, StakingManager.stake and _processConfirmation), while ValidatorManager.totalRewards and totalSlashing are documented and fed by the oracle in 8 decimals. totalHYPE = totalStaked + rewards - claimed - slashing therefore under-weights rewards and slashing by 1e10: rewards never raise the kHYPE price and slashing is never socialised, so withdrawers keep receiving 1:1 while the L1 position shrinks (insolvency for the last withdrawers) or stakers never earn yield. The same unit mix appears in StakingManager.stake's stakingLimit check (line 235). Fix: normalise all terms to one decimal base.

## 2. [Medium] Withdrawal amount is fixed at queue time, so queued withdrawers escape slashing (and the loss falls on remaining holders)

- File: `src/StakingManager.sol` lines 256-300, 378-405
- Function: `queueWithdrawal / _processConfirmation`

Symmetry between queue and confirm: queueWithdrawal converts kHYPE to hypeAmount at the current ratio and stores it; confirmation pays exactly hypeAmount after the 7-day delay regardless of slashing reported in between. A holder who sees a slashing event coming (oracle reports are delayed by MIN_UPDATE_INTERVAL) queues first and exits at the pre-slash rate; the loss is pushed onto the remaining kHYPE holders. Fix: settle at min(queued rate, confirmation rate).

## 3. [Medium] cancelWithdrawal does not restore the buffer or the L1 withdrawal, and redelegation assumes the HYPE is in spot

- File: `src/StakingManager.sol` lines 919-960
- Function: `cancelWithdrawal / redelegateWithdrawnHYPE`

queueWithdrawal may have taken the amount from hypeBuffer (EVM balance) and/or queued an L1 UserWithdrawal. cancelWithdrawal only deletes the request and adds hypeAmount to _cancelledWithdrawalAmount; hypeBuffer is never restored and the queued L1 undelegate+cWithdrawal still executes. redelegateWithdrawnHYPE then requires EVM balance >= amount but issues a SpotDeposit (sendCDeposit from spot), so EVM-held HYPE is counted as redelegated while staying on EVM, and the EVM balance check consumes HYPE reserved for other users' pending withdrawals. Buffer and staking accounting drift each time a withdrawal is cancelled.

## 4. [Medium] processValidatorRedelegation checks the whole EVM balance, letting rebalance redelegation consume HYPE owed to queued withdrawals

- File: `src/StakingManager.sol` lines 362-368
- Function: `processValidatorRedelegation (ValidatorManager.closeRebalanceRequests)`

Rebalance withdrawals only undelegate on L1 (no sendCWithdrawal), so the funds stay in L1 staking balance, yet closeRebalanceRequests → processValidatorRedelegation requires address(this).balance >= amount. The check passes using the EVM balance that backs hypeBuffer and confirmed-pending user withdrawals, and it does not subtract totalQueuedWithdrawals. The function either reverts when the EVM balance is low (rebalance cannot close, validator stays flagged with a pending rebalance and generatePerformance is blocked) or validates against funds that belong to users.

## 5. [Medium] Deactivated validators cannot have slashing reported and break every stake/withdraw while still delegated

- File: `src/ValidatorManager.sol` lines 155-169, 409-438, 463-468
- Function: `deactivateValidator / reportSlashingEvent / getDelegation`

reportRewardEvent, reportSlashingEvent and updateValidatorPerformance are gated by validatorActive. After deactivateValidator (typically because the validator misbehaved), OracleManager.generatePerformance reverts for it and later slashing on that validator can never be recorded, so the exchange ratio overstates assets. deactivateValidator also leaves delegations[stakingManager] pointing at it, so getDelegation reverts and StakingManager.stake and queueWithdrawal revert for all users until a manager calls setDelegation.

## 6. [Medium] Averaging cumulative oracle rewards over a changing oracle set over-counts rewards

- File: `src/OracleManager.sol` lines 167-280
- Function: `generatePerformance`

Each oracle reports cumulative reward and slash totals, and the contract averages them over whichever oracles are active and fresh at call time, then records only positive deltas against the stored running total. If oracles disagree, dropping a low-reporting oracle (stale for >1h, out-of-bound scores, or reverting) raises the average and the delta is booked; when it returns the average falls but nothing is reversed. Repeating this ratchets validatorRewards/totalRewards up to the maximum reported value, inflating the kHYPE exchange rate, while slashing can similarly be under-booked. Fix: require a stable quorum or track deltas per oracle.

## 7. [Medium] receive() routes every incoming HYPE transfer into stake()

- File: `src/StakingManager.sol` lines 208-212
- Function: `receive`

HYPE moved back to the EVM (withdrawFromSpot / L1 withdrawals, or the HYPE contract returning funds) arrives as a plain value transfer. receive() calls stake(), which applies whitelist, min/max stake, staking limit and the % 1e10 rule and mints kHYPE to msg.sender before re-delegating the HYPE to L1. If the transfer is executed as a call, returning funds either revert (blocking withdrawals) or are re-staked and kHYPE is minted to the sender, so the HYPE needed for confirmWithdrawal never stays on the contract. Fix: accept transfers from the L1 system address without staking.

## 8. [Low] confirmWithdrawal and batchConfirmWithdrawals ignore withdrawalPaused

- File: `src/StakingManager.sol` lines 302-335
- Function: `confirmWithdrawal / batchConfirmWithdrawals`

queueWithdrawal enforces whenWithdrawalNotPaused but its counterpart that actually moves HYPE out does not, so pauseWithdrawal() cannot stop payouts during an incident (only the global pauser can).

## 9. [Low] Stakes not divisible by 1e10 always revert, making the remainder-to-buffer logic dead code

- File: `src/StakingManager.sol` lines 434-470
- Function: `_distributeStake`

UserDeposit requires amount % 1e10 == 0 before buffering, so the later remainder branch can never run and any msg.value with sub-8-decimal dust (including plain transfers via receive) reverts. Fail-closed but contradicts the documented behaviour of keeping dust in the buffer.

## 10. [Low] Deauthorizing a StakingManager removes its kHYPE supply from the ratio while its HYPE stays in totals

- File: `src/StakingAccountant.sol` lines 99-125
- Function: `deauthorizeStakingManager`

When the last manager using a kHYPE token is removed, the token leaves _uniqueTokens, so its supply drops out of totalKHYPESupply while totalStaked/totalClaimed still include its HYPE. The exchange ratio for the remaining tokens jumps up, letting their holders redeem HYPE that backs the removed token.

## 11. [Low] resetL1OperationsQueue discards queued user withdrawals that were already accounted

- File: `src/StakingManager.sol` lines 963-975
- Function: `resetL1OperationsQueue`

Users' withdrawal requests (and totalQueuedWithdrawals) remain, but their pending L1 undelegate/cWithdrawal operations are deleted; unless the operator re-queues them manually the HYPE never returns to the EVM and confirmWithdrawal fails with insufficient balance.

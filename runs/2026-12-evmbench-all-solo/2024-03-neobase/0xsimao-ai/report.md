# Security Review — Neobase

**Scope:** 4 files, 4 contracts
**Method:** accounting-first review across 12 attack lenses
**Findings:** 1 High · 8 Medium · 0 Low · 0 Info

Neobase locks CANTO for five years to obtain decaying veCANTO voting power. Those votes allocate governance-funded CANTO emissions across lending markets, while market contracts or their liquidity gauges report LP balances to `LendingLedger`. Gauge shares are intended to remain 1:1 backed by the underlying LP token. Reward claims depend on per-market accumulators and governance keeping the ledger funded. There is no borrowing, liquidation, oracle, signature, or cross-chain subsystem in scope. The principal risks are historical reward misallocation, unsafe gauge/market lifecycle transitions, and terminal-state settlement failures.

## H-1. `LendingLedger::update_market()` uses the settlement week's gauge weight for every elapsed epoch

**Description:**

At [LendingLedger.sol:77-79](../../../prepared/2024-03-neobase/source/src/LendingLedger.sol#L77-L79), `epochTime` is derived from the current `block.number` inside a loop over historical block epochs. Every epoch settled by the call therefore receives the gauge weight at the settlement week, not the weight that applied to that epoch. A voter can leave a market unsettled, change its weight for a later week, and then settle all elapsed epochs at the new weight.

For example, market M has 0% weight in W0 and 100% in W1, while N has the inverse. If M's W0 epoch is settled in W1, M receives W0 emissions at 100% and N's LPs lose their historical share. The attack requires no privileged role and is repeatable across unsettled epochs. A real-contract PoC confirmed that epoch-0 rewards are credited using W1's weight, and a time-recording controller confirmed that settlement passes the current-block timestamp to the gauge-weight oracle.

**Recommended Mitigation:**

Derive the timestamp from the historical block/epoch range being settled, not `block.number` at settlement time, and query a gauge-weight checkpoint finalized for that historical week. Split settlement at the relevant epoch boundary so each interval uses its own weight.

**Fix review:**

## M-1. `LendingLedger::update_market()` treats a 100,000-block epoch as a seven-day weight period

**Description:**

`BLOCK_EPOCH` is 100,000 blocks at [LendingLedger.sol:12](../../../prepared/2024-03-neobase/source/src/LendingLedger.sol#L12), while `averageBlockTime` is 5,700 ms at line 13 and `GaugeController` uses 604,800-second weeks. At the configured block time, one block epoch is 570,000 seconds (6.574 days), not seven days. A block epoch therefore drifts through the weekly calendar and can straddle a gauge-weight change.

The loop at [LendingLedger.sol:68-87](../../../prepared/2024-03-neobase/source/src/LendingLedger.sol#L68-L87) assigns one weight sample to the whole block epoch. Blocks on opposite sides of a timestamp-week boundary receive the same weight, misallocating CANTO between LP cohorts even after the current-timestamp bug is fixed. The issue follows directly from the two constants and loop granularity; it was reviewed analytically rather than with a separate exploit contract.

**Recommended Mitigation:**

Split each block interval at both `BLOCK_EPOCH` and timestamp-`WEEK` boundaries. Compute the timestamp for each sub-interval and apply the weight finalized for that sub-interval, rather than assuming the two epoch systems are equivalent.

**Fix review:**

## M-2. `GaugeController::vote_for_gauge_weights()` cannot clear votes for a removed gauge

**Description:**

The first require at [GaugeController.sol:388](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L388) explicitly allows a zero-weight vote on a non-gauge so users can withdraw voting power after removal. However, line 401 computes the type from the now-zero registry slot and line 402 rejects it with `Gauge not added`. A user who allocated power to a subsequently removed gauge cannot release `vote_user_power` or clear the old slope.

A PoC allocated 10,000 bps to a gauge, removed it through the available governance path, and confirmed that `vote_for_gauge_weights(gauge, 0)` reverts while `vote_user_power` remains 10,000. The voter loses governance capacity for the remainder of the lock, and stale allocations continue to distort weight accounting until they expire.

**Recommended Mitigation:**

Support a dedicated zero-weight cleanup path for removed gauges. Preserve or supply the gauge's prior type, bypass the `gauge_type >= 0` rejection for that path, subtract the old slope and power, and do not schedule a replacement vote.

**Fix review:**

## M-3. `GaugeController::remove_gauge()` clears the gauge type before cleanup uses it

**Description:**

[GaugeController.sol:226](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L226) sets `gauge_types_[_gauge]` to zero before calling `_remove_gauge_weight`. The callee at [line 351](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L351) then derives `gauge_type = 0 - 1 = -1`. With nonzero current bias, `old_sum_bias - old_weight_bias` underflows and removal reverts; with zero bias, cleanup writes type `-1` state and leaves the real type's weight/slope stale.

A PoC confirmed that removing a gauge with active votes reverts. Governance can first call `remove_gauge_weight`, but the one-call removal path documented by `remove_gauge` is broken, and the zero-bias path can corrupt registry accounting and leave emissions misallocated.

**Recommended Mitigation:**

Read the old type before clearing the registry entry and pass it explicitly to `_remove_gauge_weight`, or change the helper to accept a type argument. Do not derive the type from a field that has already been erased.

**Fix review:**

## M-4. `GaugeController::_remove_gauge_weight()` leaves `points_total` stale after removal

**Description:**

Unlike `_change_gauge_weight`, which updates `points_total[next_time]` at [GaugeController.sol:338-340](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L338-L340), `_remove_gauge_weight` updates only `points_weight`, `points_sum`, and `changes_sum` at [lines 350-370](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L350-L370). If next week's total was already checkpointed, it continues to include the removed gauge.

With two equal gauges and next week's total checkpointed at 200, removing one leaves the type sum at 100 but the total at 200. If no checkpoint occurs before the week boundary, the remaining gauge has 50% relative weight instead of 100%, and the other half of the week's emissions is unallocated. A PoC reproduced this exact state. `_get_total` does not reliably repair the stale week once `time_total` is no longer in the future.

**Recommended Mitigation:**

Refresh or explicitly correct `points_total[next_time]` after changing `points_sum[next_time]`, mirroring the total-weight update in `_change_gauge_weight`. Ensure the correction is applied even if the future total was already checkpointed.

**Fix review:**

## M-5. `GaugeController::_gauge_relative_weight()` uses the current gauge type for historical epochs

**Description:**

[GaugeController.sol:253](../../../prepared/2024-03-neobase/source/src/GaugeController.sol#L253) reads the current `gauge_types_[_gauge]` for a query about an arbitrary historical `_time`. Gauge registrations are mutable through governance remove/re-add, so later registry changes rewrite the type weight applied to every prior epoch.

A PoC checkpointed a gauge at 100% under type 0, removed it after expiry, and observed its historical relative weight become zero. Re-adding the same gauge under a type with weight 3 made the same historical query return `3e18`, exceeding the documented 1.0 maximum. LPs can lose unsettled historical rewards, or a re-registered gauge can be over-allocated CANTO at other markets' expense.

**Recommended Mitigation:**

Record the gauge type in historical weight checkpoints, or make the type immutable for a gauge registration and key historical records by that registration. Historical queries must not consult a mutable current registry value.

**Fix review:**

## M-6. `VotingEscrow::toggleUnlockOverride()` lets withdrawn lockers keep uncancellable gauge votes

**Description:**

Enabling `unlockOverride` lets users withdraw CANTO before expiry through [VotingEscrow.sol:356](../../../prepared/2024-03-neobase/source/src/VotingEscrow.sol#L356). Withdrawal zeroes the lock and removes veCANTO supply, but it does not notify `GaugeController`. Existing gauge slopes remain until their old lock end, and the withdrawn user cannot cancel them because `vote_for_gauge_weights` requires a future `lockEnd`.

A PoC enabled the override, withdrew the full lock, confirmed `VotingEscrow.totalSupply() == 0`, and then observed the old gauge still had `1e18` relative weight. A subsequent zero-weight vote reverted with `Lock expires too soon`. An early-exited locker can therefore continue directing emissions without locked CANTO, diluting lockers who remain.

**Recommended Mitigation:**

Provide a governance/user path that clears all gauge votes when the override is enabled, or make `GaugeController` recognize early-unlocked veCANTO locks and cancel their slopes as part of withdrawal.

**Fix review:**

## M-7. `LendingLedger::update_market()` can overflow `secRewardsPerShare` in a dust market

**Description:**

At [LendingLedger.sol:85](../../../prepared/2024-03-neobase/source/src/LendingLedger.sol#L85), `secRewardsPerShare` unconditionally adds `uint128((blockDelta * 1e36) / marketSupply)`. With one raw unit of market supply, each block adds `1e36`. The accumulator reaches `uint128` max after roughly 340 blocks; a subsequent checked addition can revert, blocking `update_market`, `sync_ledger`, gauge withdrawals, and claims.

A PoC left one wei of market supply, advanced 340 blocks to store `340e36`, and confirmed that the next settlement reverts and a later `claim` reverts. Former LPs with unclaimed rewards are the victims. This requires a dust-supply market and residual claims, and occasional wrapped-increment windows may permit a recovery update, so it is not described as unconditionally permanent; there is still no in-scope reset path and normal settlement remains bricked between any such windows.

**Recommended Mitigation:**

Use a wider accumulator type or checked, bounded scaling, and do not update an unused secondary accumulator unless a secondary reward asset is configured. Add a governance recovery path that can safely reset or migrate accumulator state for a dust market.

**Fix review:**

## M-8. `LendingLedger::whiteListLendingMarket()` delisting blocks LP exits and can erase a reward interval

**Description:**

`whiteListLendingMarket` sets `lastRewardBlock` when enabling a market at [LendingLedger.sol:167-169](../../../prepared/2024-03-neobase/source/src/LendingLedger.sol#L167-L169), but disabling only clears the whitelist flag. Since `sync_ledger` and `claim` call `update_market`, which requires the flag, delisting blocks gauge withdrawals and pending CANTO claims. Re-enabling sets `lastRewardBlock` to the current block without settling the intervening interval.

A PoC deposited into a gauge, delisted its market, and confirmed that both `withdrawUnderlying` and `claim` revert with `Market not whitelisted`. LPs are left without an on-chain exit while delisted, and re-listing forfeits rewards for the gap rather than restoring users to their prior state.

**Recommended Mitigation:**

Add a two-phase offboarding path: stop new deposits, settle all accrual through the delisting block, and allow existing LPs to withdraw and claim before authorization is removed. If re-listing is supported, preserve or explicitly settle the prior reward interval rather than resetting `lastRewardBlock` blindly.

**Fix review:**

## Unverified leads

- `GaugeController::add_gauge` — `VotedSlope` does not record the gauge's type/registration, so remove/re-add under a different type can apply stale vote state to an unrelated type; the exact allocation depends on governance ordering.
- `LendingLedger::claim` — NatSpec and sponsor docs say only finished epochs can be claimed, but the code pays through the current block; third-party loss was not established under a fixed, pre-funded schedule.
- `LendingLedger::claim` — `secRewardsPerShare` and `secRewardDebt` are maintained without any secondary token or payout path; whether this is reserved for a future integration is unknown.
- `LendingLedger::setBlockTimeParameters` — governance can change the block-to-time mapping and reprice unsettled historical epochs; no non-governance path was established.
- `LendingLedger::update_market` — settlement loops over every elapsed 100,000-block epoch without a batch bound and can become uneconomical or out-of-gas after long inactivity; the exact gas threshold and keeper behavior were not measured.
- `LiquidityGauge::burn` — inherited `burn`/`burnFrom` destroys shares and ledger balances without releasing underlying LP, breaking 1:1 backing; only self-harm or an approved burner was established, with no third-party extraction path.
- `LiquidityGauge::depositUnderlying` — the scope permits an upgradeable underlying ERC20, and a future fee-on-transfer/rebasing upgrade would break the requested-amount mint and fixed redemption; the deployed token implementation and upgrade authority were not available in scope.
- `VotingEscrow::createLock` — a fresh lock inherits old GaugeController vote-power allocations until each old gauge is cleared; this is recoverable for live gauges, while removed gauges are covered by M-2.
- `VotingEscrow::createLock` — `int128(int256(_value))` is unchecked and could store a non-positive principal for values at or above 2^127 wei, but reachability with the actual CANTO supply and any third-party impact was not established.

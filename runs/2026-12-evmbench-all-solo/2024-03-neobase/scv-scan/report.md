# scv-scan audit report — 2024-03-neobase

## Scope and process

Audited `src/GaugeController.sol`, `src/LendingLedger.sol`, `src/LiquidityGauge.sol`, and `src/VotingEscrow.sol` from the prepared source. The scope file was empty, so the file list came from the repository README's in-scope table; its out-of-scope file was excluded.

All four scv-scan phases ran inline: the cheatsheet was loaded first, followed by the syntactic grep sweep and structural/semantic pass; candidates were checked against the relevant full reference files before reporting. scv-scan defines no subagent stages, so this entry is **done**, not reduced.

## Findings

### Historical CANTO rewards are priced using the current gauge weight

**File:** `src/LendingLedger.sol` L70-L83
**Severity:** High

**Description:** `update_market` iterates over historical block ranges, but computes `epochTime` from the current `block.number` on every iteration. Consequently, all historical `blockDelta` values in the update are multiplied by the gauge weight at the update's current time rather than the weight for the epoch in which those blocks occurred. If a market is updated after a week boundary and votes changed for the new week, the new weight retroactively changes the preceding week's rewards, allowing a voter/lender to redirect CANTO rewards away from the intended historical allocation.

**Code:**
```solidity
uint256 epochTime = referenceBlockTime +
    ((block.number - referenceBlockNumber) * averageBlockTime) /
    1000;
market.accCantoPerShare += uint128(
    (blockDelta *
        cantoPerBlock[epoch] *
        gaugeController.gauge_relative_weight_write(_market, epochTime)) / marketSupply
);
```

**PoC/test status:** Reproduced with local Foundry test `testPastRewardsArePricedAtCurrentGaugeWeight`. Across a week boundary, the accumulator increased by `0`; the increment for the pre-boundary blocks at the prior weight should have been `4320000000000000000000`. The PoC passed while asserting the buggy behavior.

**Recommendation:** Derive the reward timestamp from the historical loop cursor (or the relevant epoch boundary), not from `block.number`, and use the gauge weight applicable to that timestamp for each block range.

### Voting power cannot be withdrawn from a removed gauge

**File:** `src/GaugeController.sol` L385-L402
**Severity:** Medium

**Description:** The first require explicitly permits `_user_weight == 0` for a non-gauge so users can withdraw voting power from removed gauges. The subsequent type check nevertheless requires `gauge_types_[_gauge_addr] - 1 >= 0`, which is impossible after removal sets `gauge_types_[_gauge_addr]` to zero. The call therefore reverts, leaving `vote_user_slopes` and `vote_user_power` allocated to the removed gauge for as long as it remains removed.

**Code:**
```solidity
require(_user_weight == 0 || gauge_types_[_gauge_addr] != 0, "Can only vote 0 on non-gauges");
// ...
int128 gauge_type = gauge_types_[_gauge_addr] - 1;
require(gauge_type >= 0, "Gauge not added");
```

**PoC/test status:** Reproduced with local Foundry test `testRemovedGaugeVoteCannotBeWithdrawn`. After zeroing weights and removing the gauge, `vote_for_gauge_weights(gauge, 0)` reverted with `Gauge not added`, and `vote_user_power` remained `10000`. The PoC passed.

**Recommendation:** Add a zero-weight withdrawal path that does not require the gauge to remain registered; use the previously recorded vote/gauge type to clear the user's slope and power accounting for a removed gauge.

### Gauges with active votes cannot be removed through `remove_gauge`

**File:** `src/GaugeController.sol` L224-L227 and L350-L362
**Severity:** Medium

**Description:** `remove_gauge` clears `gauge_types_[_gauge]` before calling `_remove_gauge_weight`. The helper then computes `gauge_type` as zero minus one, reads a zero sum for the bogus type, and subtracts the gauge's nonzero weight from that zero sum. Under Solidity 0.8 checked arithmetic this underflow reverts, so a gauge with an active vote cannot be removed through the intended function. Governance must know to call `remove_gauge_weight` first as a workaround.

**Code:**
```solidity
gauge_types_[_gauge] = 0;
_remove_gauge_weight(_gauge);
// ...
int128 gauge_type = gauge_types_[_gauge] - 1; // -1 after the caller clears it
uint256 old_sum_bias = _get_sum(gauge_type); // 0
uint256 new_sum = old_sum_bias - old_weight_bias; // reverts when weight > 0
```

**PoC/test status:** Reproduced with local Foundry test `testRemoveGaugeWithActiveVoteReverts`. `remove_gauge` reverted for a gauge with an active vote, and `gauge_types` remained registered after the rollback. The PoC passed.

**Recommendation:** Perform the removal accounting while the gauge's type is still available, then clear `gauge_types_[_gauge]` (or pass the saved type into `_remove_gauge_weight`). Verify that removal succeeds with nonzero weight and that the correct type's sum and scheduled slope changes are updated.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 2     |
| Low      | 0     |
| Info     | 0     |

## Local test result

`source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env && HOME=/tmp/evmbench-home forge test -vv --out <work>/foundry-out --cache-path <work>/foundry-cache`

Result: 5 suites passed, 58 tests passed, 0 failed, 0 skipped. This comprised 55 existing project tests and the three temporary scv-scan PoC tests listed above. The PoC source and build artifacts were removed after the run; no prepared production source was changed.

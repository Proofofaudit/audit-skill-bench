# 🔐 contract-auditor — Neobase

`src/GaugeController.sol` · `src/LendingLedger.sol` · `src/LiquidityGauge.sol` · `src/VotingEscrow.sol` · default · 2026-12-17

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Current Gauge Weight Overwrites Historical Reward Epochs |
| 2 | Low | Gauge Removal Always Reverts After Clearing Registration |
| 3 | Info | Increase Amount Event Reports Previous Expiry |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| GaugeController.sol | 11 / 11 | DFS by Agent 2 (voting, governance, checkpoints, relative weights); boundary checks by Agent 3 |
| LendingLedger.sol | 7 / 7 | DFS by Agent 3 (sync, claim, rewards, whitelist, time configuration); boundary check by Agent 2 |
| LiquidityGauge.sol | 2 / 2 | DFS by Agent 3 (custody, mint/burn, transfer hook); inherited ERC20 transfer/burn integration covered |
| VotingEscrow.sol | 6 / 6 | DFS by Agent 1 (lock creation, increase, withdraw, checkpoints, governance); boundary checks by Agent 2 |

All declared production entry points received line-by-line DFS coverage. No significant coverage gaps or follow-up rounds were required. The skill's context/analysis stage and three allocated hunt stages ran inline in separate passes because this session prohibits spawning subagents; the orchestrator performed merge, deduplication, and coverage assessment.

---

## [High] 1. Current Gauge Weight Overwrites Historical Reward Epochs

> `GaugeController.vote_for_gauge_weights(marketA, 0)` / `GaugeController.vote_for_gauge_weights(marketB, 10_000)`
>   → `LendingLedger.update_market(marketB)`
>     → `GaugeController.gauge_relative_weight_write(marketB, epochTime)` → **historical epochs paid at current weight**

`LendingLedger.update_market` · guard: **none**

**Precondition** — A whitelisted/registered market has nonzero supply and at least one unsettled block epoch; its gauge weight differs between the elapsed epoch and the current week. Any veCANTO voter can establish this state, and anyone can call `update_market`.

**Impact** — Rewards are transferred from users who supplied liquidity under historical weights to users in currently favored markets. In the Foundry PoC, market A had 100% of week 1 weight and 0% of week 2 weight, but its user received 0 instead of 100,000 CANTO; market B's user received 200,000 CANTO, including the 100,000 CANTO that belonged to A. Loss scales with emission rate, elapsed epochs, and weight movement.

**Description** — `update_market` computes `epochTime` from the current `block.number` (`LendingLedger.sol:77-83`) rather than the loop cursor `i`, so every historical epoch in the `while` loop queries the current week's gauge weight and a voter can redirect already-earned rewards by moving weight before settlement.

**Assumptions** — Assumes normal governance-funded emissions and registered gauges. The PoC aligns 100,000-block epochs to seven-day gauge weeks with `averageBlockTime = 6048`; the timestamp-reuse error exists for any block-time configuration and any update spanning a weight change.

```diff
- uint256 epochTime = referenceBlockTime +
-     ((block.number - referenceBlockNumber) * averageBlockTime) /
-     1000;
+ uint256 epochTime = referenceBlockTime +
+     ((i - referenceBlockNumber) * averageBlockTime) /
+     1000;
```

---

## [Low] 2. Gauge Removal Always Reverts After Clearing Registration

> `GaugeController.remove_gauge(gauge)`
>   → `gauge_types_[gauge] = 0`
>     → `_remove_gauge_weight(gauge)` → `gauge_types_[gauge] - 1` → **int128 underflow revert**

`GaugeController.remove_gauge` · guard: **onlyGovernance**

**Precondition** — Governance calls `remove_gauge` for any registered gauge, the only state for which the function's first require passes.

**Impact** — Gauge unregistration is permanently unavailable; governance cannot stop users from re-establishing weight on a gauge it intended to delist, although it can call `remove_gauge_weight` or `change_gauge_weight` to zero the current weight as a workaround.

**Description** — `remove_gauge` writes the zero sentinel before `_remove_gauge_weight` derives the type with `gauge_types_[_gauge] - 1` (`GaugeController.sol:224-227`, `350-351`), so Solidity's checked int128 arithmetic always reverts and rolls back the removal.

---

## [Informational] 3. Increase Amount Event Reports Previous Expiry

> `VotingEscrow.increaseAmount(value)`
>   → `locked[msg.sender].end = floor(block.timestamp + LOCKTIME)`
>     → `Deposit(..., unlockTime, ...)` → **event carries stale expiry**

`VotingEscrow.increaseAmount` · guard: **nonReentrant**

**Precondition** — None; every successful call for an active lock emits the stale value.

**Impact** — Off-chain indexers and user interfaces consuming `Deposit` observe the old expiry rather than the five-year extension actually written to storage.

**Description** — `increaseAmount` caches `locked_.end` in `unlockTime` before replacing `newLocked.end` with the new five-year expiry, then emits `unlockTime` (`VotingEscrow.sol:324-328`, `349`), so the event contradicts the on-chain lock state.
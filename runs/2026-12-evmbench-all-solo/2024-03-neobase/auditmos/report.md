# Auditmos Security Audit — 2024-03-neobase

- **Entry:** auditmos
- **Skill commit:** c958b3abb0ce189d9f39a05caf94b5a5da655010 (verified against skill-lock.json)
- **Configured model:** amazon-ergo
- **Attempt:** 2
- **Audit window (UTC):** 2026-12-17T21:03:54Z — 2026-12-17T21:09:50Z
- **Scope:** src/GaugeController.sol, src/LendingLedger.sol, src/LiquidityGauge.sol, src/VotingEscrow.sol
- **Result:** 1 High, 3 Medium
- **Execution status:** done — all applicable auditmos workflows ran inline; the skill defines no subagent process.

## Process and coverage

The README security-audit path and all 14 `skills/audit-*/SKILL.md` entry points were read. The always-checklist was applied, and the reference, checklist, and example material was checked for each applicable workflow.

| Auditmos skill | Applicability / result |
| --- | --- |
| audit-math-precision | Applicable. Arithmetic, scaling, rounding, downcasts, and time/epoch calculations reviewed. |
| audit-state-validation | Applicable. Governance transitions, whitelist state, gauge lifecycle, and input/state guards reviewed. |
| audit-staking | Applicable. Reward-debt accounting, supply synchronization, deposits, withdrawals, transfers, and claims reviewed. |
| audit-reentrancy | Applicable. Native-CANTO calls, ERC20 transfer hooks, CEI ordering, guards, and cross-function paths reviewed. |
| audit-lending | No borrowing, collateral, loan, repayment, or refinancing logic in scope. |
| audit-liquidation | No liquidation mechanism in scope. |
| audit-liquidation-calculation | No liquidation reward/fee calculation in scope. |
| audit-liquidation-dos | No liquidation mechanism in scope. |
| audit-unfair-liquidation | No liquidation, L2 sequencer, or auction logic in scope. |
| audit-clm | No Uniswap V3/CLM position management in scope. |
| audit-auction | No auction/bid logic in scope. |
| audit-signature | No signature verification, permit, nonce, or EIP-712 logic in scope. |
| audit-slippage | No DEX swap or liquidity-router integration in scope. |
| audit-oracle | No Chainlink, TWAP, slot0, or external price-feed integration in scope. |

Relevant negative checks included: reward-debt is updated before the native-CANTO claim transfer; `VotingEscrow.withdraw` is non-reentrant and updates the lock before transfer; gauge mint/burn paths synchronize ledger state; direct token donations do not change tracked supply; the in-scope token assumptions exclude ERC777 and fee-on-transfer/rebasing tokens; and no arbitrary-token callback path was identified. Administrative setters have governance guards, and no in-scope array batch input was found.

## Build and test

The prepared source and the default home/cache locations are read-only, so a local writable mirror was created under this entry's WORK directory. The mirror contains only the case source, interfaces, scripts, libraries, and original tests; no network clone or external report was used. `tools.env` was sourced for every build/test command, and Foundry was run with HOME/XDG and cache/output paths inside WORK.

| Command | Result |
| --- | --- |
| `forge test --root <WORK>/project ...` (original suite) | 55 passed, 0 failed |
| `forge test --root <WORK>/project ... --match-contract AuditmosPoC` | 4 passed, 0 failed |
| `forge test --root <WORK>/project ...` (original suite + PoCs) | **59 passed, 0 failed** |

The four PoC tests intentionally assert the vulnerable behavior and therefore pass on the unmodified code:

1. `testPastRewardsUseCurrentGaugeWeight`
2. `testDirectlyRemovingVotedGaugeReverts`
3. `testVotePowerCannotBeClearedAfterGaugeRemoval`
4. `testDelistedMarketGaugeCannotWithdraw`

PoC source: `project/src/test/AuditmosPoC.t.sol`.

## Findings

### H-01 — Historical gauge weight is ignored; every unsettled epoch uses the current weight

- **Severity:** High
- **File / lines:** `src/LendingLedger.sol`, 77-83 (inside `update_market`, lines 64-91)
- **Function:** `update_market(address)`
- **PoC/test status:** Verified by `testPastRewardsUseCurrentGaugeWeight` (passes on vulnerable code).

`epochTime` is computed from `block.number`, which is constant during the whole `while` loop. The same current timestamp is passed to `gauge_relative_weight_write` for every block epoch being settled. `GaugeController` exposes historical relative-weight queries and stores per-week points, so the ledger is not limited to current-weight data.

```solidity
// block.number does not change inside the loop
uint256 epochTime = referenceBlockTime +
    ((block.number - referenceBlockNumber) * averageBlockTime) / 1000;

market.accCantoPerShare += uint128(
    (blockDelta *
        cantoPerBlock[epoch] *
        gaugeController.gauge_relative_weight_write(_market, epochTime)) / marketSupply
);
```

**Impact.** `update_market` and `claim` are permissionless. The caller's chosen checkpoint time determines the weight applied to all previously unsettled epochs for every user in that market. Rewards can be shifted away from the gauges that actually had weight in a past epoch and toward whichever gauge has weight when the checkpoint occurs. Since different markets can be settled at different times, the weights applied to the same historical interval can sum above 1e18, over-issuing CANTO relative to the configured `cantoPerBlock`; the opposite ordering under-issues rewards. A voter can deliberately create this condition, and even ordinary claim timing can cause it without malicious intent.

**PoC.** The test configures a controller that returns 1e18 at the current epoch time and zero at every other time. It then settles one complete 100,000-block epoch with 1e18 market supply and a 1-CANTO-per-block rate. The mock observes exactly one call, at the current timestamp, and the ledger records `accCantoPerShare == 100_000 ether` despite zero weight at the historical epoch time. Correct historical weighting would record zero for that interval.

**Remediation.** Compute and pass the timestamp corresponding to each block epoch/interval being settled, rather than the current block's timestamp. Split settlement at gauge-weight boundaries where necessary, and avoid repeatedly writing the same current gauge checkpoint for historical intervals.

### M-01 — One-call removal of a gauge with votes reverts

- **Severity:** Medium
- **File / lines:** `src/GaugeController.sol`, 224-228 and 350-371
- **Functions:** `remove_gauge(address)`, `_remove_gauge_weight(address)`
- **PoC/test status:** Verified by `testDirectlyRemovingVotedGaugeReverts` (passes on vulnerable code).

`remove_gauge` clears `gauge_types_[_gauge]` before calling `_remove_gauge_weight`. The helper immediately reads that mapping to recover the gauge type, so it uses type `-1`. For a gauge with nonzero weight, `_get_sum(-1)` returns zero and the subtraction underflows. A gauge with nonzero slope can also underflow the type `-1` slope subtraction.

```solidity
function remove_gauge(address _gauge) external onlyGovernance {
    require(gauge_types_[_gauge] != 0, "Invalid gauge address");
    gauge_types_[_gauge] = 0;
    _remove_gauge_weight(_gauge);
}

function _remove_gauge_weight(address _gauge) internal {
    int128 gauge_type = gauge_types_[_gauge] - 1; // -1 after removal
    uint256 old_weight_bias = _get_weight(_gauge);
    uint256 old_sum_bias = _get_sum(gauge_type);  // 0 for type -1
    // ...
    uint256 new_sum = old_sum_bias - old_weight_bias; // underflow if weight > 0
}
```

**Impact.** The documented one-call removal path fails for any gauge that has received votes. Any user can create this state by voting for the gauge. Governance must know to call `remove_gauge_weight` first and then `remove_gauge`; if those are separate transactions, a user can vote again between them. This breaks a core gauge-lifecycle operation and can delay removal of an unwanted market.

**PoC.** After a user votes 50/50 across two gauges and a week is checkpointed, `get_gauge_weight(gauge1)` is nonzero. `vm.expectRevert()` followed by governance's `remove_gauge(gauge1)` succeeds in observing the revert, and `gauge_types(gauge1)` still returns type 0 (registered).

**Remediation.** Read and pass the gauge type before clearing `gauge_types_`, or call `_remove_gauge_weight` before clearing the mapping. Keep the mapping valid until all type-indexed accounting has been updated.

### M-02 — Votes for a removed gauge cannot be cleared, trapping voting power

- **Severity:** Medium
- **File / lines:** `src/GaugeController.sol`, 385-402
- **Function:** `vote_for_gauge_weights(address,uint256)`
- **PoC/test status:** Verified by `testVotePowerCannotBeClearedAfterGaugeRemoval` (passes on vulnerable code).

The first guard explicitly permits a zero-weight vote on a removed gauge, but the later guard recomputes `gauge_type = gauge_types_[_gauge_addr] - 1` and rejects `-1`. A user therefore cannot zero the old `VotedSlope` for a removed gauge.

```solidity
require(
    _user_weight == 0 || gauge_types_[_gauge_addr] != 0,
    "Can only vote 0 on non-gauges"
); // comment says removed-gauge withdrawal is allowed

int128 gauge_type = gauge_types_[_gauge_addr] - 1; // -1 for removed gauge
require(gauge_type >= 0, "Gauge not added");       // always rejects it
```

**Impact.** `vote_user_slopes` and `vote_user_power` remain allocated to the removed gauge. The affected user cannot reallocate that power to active gauges; a user who assigned 100% to the removed gauge loses all voting influence for the remainder of the lock (up to five years) unless governance re-adds the gauge. This distorts subsequent CANTO allocation votes.

**PoC.** Governance first zeroes the gauge weight with `remove_gauge_weight`, then removes the gauge (isolating this issue from M-01). A voter calling `vote_for_gauge_weights(gauge1, 0)` gets `"Gauge not added"`; `vote_user_power(user)` remains 10,000.

**Remediation.** Permit the zero-weight cleanup path for removed gauges. For example, only require `gauge_type >= 0` when `_user_weight != 0`, and retain enough type information in the vote record to safely remove old slope/power accounting without an active gauge mapping.

### M-03 — De-whitelisting a market bricks withdrawals from its liquidity gauge

- **Severity:** Medium (governance-triggered)
- **File / lines:** `src/LendingLedger.sol`, 64-65 and 96-101; `src/LiquidityGauge.sol`, 39-56
- **Functions:** `update_market(address)`, `sync_ledger(address,int256)`, `withdrawUnderlying(uint256)`
- **PoC/test status:** Verified by `testDelistedMarketGaugeCannotWithdraw` (passes on vulnerable code).

Every gauge mint/burn/transfer calls `sync_ledger`, which calls `update_market`, which unconditionally requires the market to remain whitelisted. `withdrawUnderlying` burns gauge tokens before transferring the underlying LP tokens, so de-whitelisting the market makes the burn revert and prevents the withdrawal.

```solidity
// LiquidityGauge.withdrawUnderlying
_burn(_user, _amount); // enters _afterTokenTransfer -> sync_ledger -> update_market
IERC20(underlyingToken).safeTransfer(_user, _amount);

// LendingLedger.update_market
require(lendingMarketWhitelist[_market], "Market not whitelisted");
```

**Impact.** A normal governance de-whitelist operation freezes the market's gauge token transfers and withdrawals. Users cannot redeem the underlying LP tokens, and claims for that market also revert. Re-whitelisting restores access, but a permanently retired market leaves user LP tokens locked in the gauge unless governance intervenes again.

**PoC.** A user deposits 100 mock LP tokens into a newly created gauge. Governance then calls `whiteListLendingMarket(token, false, false)`. The user's `withdrawUnderlying(100 ether)` reverts with `"Market not whitelisted"`; the gauge balance remains 100 and the user's underlying token balance remains 900.

**Remediation.** Separate reward eligibility from exit accounting. Allow burns/withdrawals and ledger synchronization for non-whitelisted markets while skipping new reward accrual, or add a dedicated exit path that remains available after de-whitelisting.

## Summary

The principal issue is H-01: settlement uses the current gauge weight for historical epochs, allowing permissionless timing to rewrite reward allocation. The remaining findings break gauge removal, strand voter power after removal, and freeze gauge exits when a market is de-whitelisted. All four findings have executable Foundry PoCs, and the full local suite passes with the PoCs included.

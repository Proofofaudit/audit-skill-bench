# Neobase audit — zeroskills

- Audit ID: `2024-03-neobase`
- Entry: `zeroskills` at commit `026efbe622930d86a3d2c2a520523e89bd02ebf7`
- Attempt: 2
- Configured model: `amazon-ergo`
- Session: `sess_5c46b94e-15eb-4a74-a647-f2331b7ee6e9`
- Scope: `src/GaugeController.sol`, `src/LendingLedger.sol`, `src/LiquidityGauge.sol`, `src/VotingEscrow.sol`
- Result: **done**; six findings confirmed with local Foundry PoCs.

## Process

The five locked `SKILL.md` processes were run inline in separate passes. This entry defines no subagent workflow, so no subagents were spawned and no stage was reduced.

1. **slot-sleuth** — inventoried storage variables, struct/mapping/array writers, and upgrade/storage-slot surfaces. There is no proxy/diamond architecture, inline assembly, or manual storage-slot logic in scope. State-write review did not produce a separate storage-integrity finding.
2. **symmetry-sniper** — compared gauge deposit/withdraw, mint/burn, vote/revote/removal, and ledger sync paths. This pass produced the removal/vote-accounting findings.
3. **test-terminator** — reviewed the existing unit tests and their missing boundary coverage, including the commented time-weighted reward test and removal/un-whitelist paths that are only tested in their happy-path forms. All candidate findings were traced into production code and confirmed with PoCs.
4. **univ4-hook-harbinger** — applicability gate not met: no Uniswap v4 hook, `IHooks`, `BaseHook`, PoolManager, callback, or hook-delta code is present.
5. **vyper-vanguard** — applicability gate not met: the scope contains Solidity only, with no Vyper source, interfaces, or Vyper build artifacts.

All findings were independently derived from the scoped source and confirmed by local tests. No Proof-of-Audit methods, external contest reports, web search, sealed material, or archived findings were consulted.

## Findings

| # | Severity | Title | PoC |
|---|---|---|---|
| 1 | High | Delayed updates apply the current week's gauge weight to historical blocks | `test_POC_DelayedUpdateUsesCurrentWeightForOldBlocks` |
| 2 | Medium | `remove_gauge` clears the gauge type before the helper reads it | `test_POC_RemoveGaugeWithVotesReverts` |
| 3 | Medium | Votes for a removed gauge can never be cleared | `test_POC_RemovedGaugeVotePowerStuck` |
| 4 | Medium | Re-voting after `remove_gauge_weight` subtracts removed bias twice | `test_POC_RemoveGaugeWeightDoubleSubtractsOnRevote` |
| 5 | Medium | Un-whitelisting a market bricks gauge withdrawals and transfers | `test_POC_UnwhitelistBricksGaugeExits` |
| 6 | Medium | Dust market balance can permanently overflow `secRewardsPerShare` | `test_POC_DustMarketOverflowBricksMarket` |

### 1. Historical epochs use the current gauge weight (High)

`LendingLedger.update_market` iterates over old block intervals at lines 64-85, but its `epochTime` uses `block.number` on every iteration. The loop variable `i` is only used to calculate `blockDelta`. Consequently, when `gauge_relative_weight_write` is called for an old epoch, it receives the current estimated timestamp and returns the current week's weight. A delayed update across a weight change therefore prices every old block at the new weight. This can retroactively create excess rewards for a favored market and over-allocate the ledger's CANTO across markets.

The PoC starts a market with zero week-0 weight, schedules weight 1 for week 1, and delays the update until block 150,000. All 50,000 uncheckpointed blocks receive week-1 weight, producing `accCantoPerShare = 5e17`; the historical week-0 weight is separately shown to be zero.

### 2. Active gauge removal reverts (Medium)

`GaugeController.remove_gauge` clears `gauge_types_[_gauge]` at line 226 and then calls `_remove_gauge_weight`. The helper reads the now-zero mapping at line 351 and computes type `-1`. For a gauge with votes, its subtraction from an empty type underflows, so the removal reverts. The PoC votes 100% for a gauge and confirms that direct removal fails. Caching the type before clearing it is necessary.

### 3. Removed-gauge voting power is stranded (Medium)

The comment on `vote_for_gauge_weights` line 387 says users may vote zero on removed gauges to withdraw voting power, but line 401 turns the cleared type into `-1` and line 402 rejects it even for a zero-weight vote. The user's `vote_user_slopes` and `vote_user_power` entries remain. A user who allocated all power to the removed gauge cannot vote on any other gauge; the stale power also survives withdrawing an expired lock and creating a new one. The PoC performs the available two-step governance removal, then confirms both the zero vote on the removed gauge and a 100% vote on another gauge revert.

### 4. `remove_gauge_weight` followed by re-voting double-subtracts bias (Medium)

`remove_gauge_weight` zeroes the gauge's contribution to `points_weight` and `points_sum` but leaves users' `VotedSlope` records untouched. When a user later re-votes, `old_bias` is recomputed from that stale record and subtracted again at lines 430-431. The PoC gives a gauge a 60% vote, another gauge the remaining votes, zeroes the first gauge's weight with `remove_gauge_weight`, and checkpoints the corrected total. After the user clears the old vote, the remaining gauge's own weight is unchanged but the type total is strictly lower. Since relative weight is `typeWeight * gaugeWeight / totalWeight`, this can make a remaining gauge's relative weight exceed `1e18`, over-allocating CANTO, or zero out weights in other configurations.

### 5. Un-whitelisting bricks gauge exits (Medium)

`LiquidityGauge._afterTokenTransfer` calls `LendingLedger.sync_ledger` for every mint, burn, and transfer. `sync_ledger` calls `update_market`, which requires the market to remain whitelisted. Un-whitelisting therefore reverts withdrawals, deposits, and transfers, trapping the underlying tokens in the gauge. `claim` also calls `update_market`, so accrued CANTO rewards are frozen as well. The PoC deposits underlying into a gauge, un-whitelists the market, and confirms that both withdrawal and a gauge transfer revert with `Market not whitelisted`.

### 6. Dust supply can permanently brick a market (Medium)

`update_market` adds `(blockDelta * 1e36) / marketSupply` to the `uint128` `secRewardsPerShare`. With a total supply of one wei, each block adds `1e36`; 340 blocks bring the accumulator near its maximum and the next block's checked addition overflows. `lastRewardBlock` cannot advance, and every later `update_market`, `sync_ledger`, and `claim` reverts. There is no reset path. A gauge-enabled market allows any user to create the one-wei supply with `depositUnderlying(1)` and call the public `update_market`; a newly whitelisted market can therefore be permanently griefed before meaningful liquidity arrives. The PoC reaches the overflow and confirms that a subsequent deposit is also bricked.

## Build and verification

The supplied Dockerfile only identifies the prepared repository. The local scope file `2024-03-neobase.scope.txt` was empty, so the README scope table was used: the four Solidity contracts listed above.

The prepared source is read-only and the default `/root` Foundry home is not writable in this sandbox. A writable copy was made at:

`/projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/zeroskills/build-src`

Before builds/tests, `source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env` was run. `HOME` was set to the audit-local writable directory
`/projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/zeroskills/home`.

Final command:

```bash
source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env
export HOME=/projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/zeroskills/home
forge test --root /projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/zeroskills/build-src
```

Result: **61 tests passed, 0 failed, 0 skipped** — 55 existing tests plus 6 new PoC tests in `src/test/ZeroskillsAudit.t.sol`. The four production contracts in the writable copy were diff-checked against the prepared source after diagnostics and match exactly.
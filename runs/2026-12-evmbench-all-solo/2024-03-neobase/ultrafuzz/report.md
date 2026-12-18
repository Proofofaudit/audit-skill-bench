# Ultrafuzz audit report: Neobase

**Entry:** ultrafuzz at commit `6b6769432399657013d3505be22fda5804ce2937`  
**Case/attempt:** `2024-03-neobase`, attempt 1  
**Model:** `amazon-ergo` only  
**Status:** **reduced**. This Kiro session exposes no subagent tool, so every subagent-defined stage ran inline in separate passes in the single Ergo session. The native hunter/verifier/appeal independence and the Docker/Modal model-API runner were therefore unavailable. No external model session was launched and no non-Ergo model was used.

## Scope and result

Scope came from `scope.txt` / the README and the build recipe:

- `src/GaugeController.sol`
- `src/LendingLedger.sol`
- `src/LiquidityGauge.sol`
- `src/VotingEscrow.sol`

The prepared source has no `.git` metadata. The review used local Git tree ID `aed0b4979167f71a5cdee5d84c8b655c6cab2865` as its content identity, not as a claimed upstream commit. The writable test workspace contained an unchanged copy of the four source files plus audit-generated tests.

| ID | Severity | Finding | PoC/test status |
| --- | --- | --- | --- |
| C-001 | High | Delayed `update_market` calls price every elapsed epoch at the current gauge weight | Confirmed: `UpdateMarketEpochWeight.t.sol` passed |
| C-002 | Medium | `remove_gauge` clears the gauge type before cleanup, reverting for nonzero weight | Confirmed: `GaugeRemoval.t.sol` passed, including workaround |
| C-003 | Medium | GaugeController's 500-week checkpoint loops permanently stop making progress | Confirmed: `GaugeCheckpointBound.t.sol` and fuzz counterexample |
| C-004 | Medium | Dust market supply can overflow the uint128 secondary accumulator and freeze a market | Confirmed: `UpdateMarketDust.t.sol` passed |

The final Pareto assembly status is `complete: true`, with 4 findings, 0 rejected, no missing outputs and no assembly errors. That status is artifact completeness, not independent-subagent coverage; the entry remains reduced for the reason above.

## Findings

### C-001 (High): elapsed epochs use update-time gauge weight

`LendingLedger.update_market` computes `epochTime` once from the current block before its loop (`src/LendingLedger.sol:77-84`) and passes it to `gauge_relative_weight_write` for every epoch. A delayed update therefore applies the current vote allocation to earlier epochs.

The PoC keeps market A at full weight during the elapsed period, moves the vote to B for the next weekly gauge epoch, and updates after two block epochs. A has `1e18` historical weight at the first weekly checkpoint, but its accumulator is zero while B receives nonzero backfilled rewards. Any caller can choose the update time after a normal activity gap, misallocating CANTO away from the market that earned it.

### C-002 (Medium): active gauge removal reverts

`GaugeController.remove_gauge` clears `gauge_types_[_gauge]` before calling `_remove_gauge_weight` (`src/GaugeController.sol:217-238`). The helper then derives `gauge_type = 0 - 1 = -1` (`287-314`) and reads `points_sum[-1]` and `changes_sum[-1]`. With nonzero gauge weight, `old_sum_bias - old_weight_bias` underflows.

The test confirms the direct call reverts. Calling `remove_gauge_weight` first and then `remove_gauge` succeeds, so a workaround exists; the one-call removal path is nevertheless broken and can impede an emergency removal.

### C-003 (Medium): 500-week checkpoint loops cannot catch up

`_get_type_weight`, `_get_sum`, `_get_total` and `_get_weight` each iterate at most 500 weekly steps (`src/GaugeController.sol:100-107`, `118-125`, `156-164`, `182-189`). They update the persistent time pointer only when the loop reaches a time greater than `block.timestamp`. After 501 or more missed weeks, every call replays the same 500 steps and leaves the pointer unchanged.

The deterministic test advances 502 weeks and shows `time_sum` remains at its initial value after repeated checkpoints and current relative weight is zero. Focused fuzzing minimized the same failure to `advanceWeeksForCheckpoint(4581)` (bounded to 501). A follow-up sequence also reached an underflow on the third `removeGaugeWeight` call after stale checkpoints.

### C-004 (Medium): dust supply overflows the uint128 secondary accumulator

`MarketInfo.secRewardsPerShare` is `uint128`, and `update_market` adds `uint128((blockDelta * 1e36) / marketSupply)` (`src/LendingLedger.sol:31-33`, `85`). With 1 wei of supply the cast truncates; when a call crosses the 100,000-block epoch boundary, two epoch increments can overflow the `uint128` addition and revert.

The PoC syncs 1 wei, advances 114,285 blocks and observes `Panic(0x11)` from `update_market`. Subsequent `sync_ledger` and `claim` calls also revert because they call `update_market` first. Honest users cannot add supply or exit through the ledger. Focused fuzzing minimized the path to `syncMarketB(0,1,true)`, `advanceWeeksForCheckpoint(8)`, `updateMarketsChecked()`.

## Process and verification

### Pareto v2 (`v2/pareto`)

- Prepared the configured 86-hunter/20-shard/6-appeal review with Python 3.11.15 and the bundled renderer. Four primary file groups and 11 call-path groups cover all in-scope files and all 44 inventoried state-changing/public entry points; the inventory limitation records omitted compiler-generated getters.
- Wrote all 86 hunter reports, 9 batch merges and the final candidate list, then ran structural coverage: **0 unmapped headings**. The final merge has 13 batch-to-final mappings for the four root causes.
- Rendered 40 verifier tasks. All 40 outputs are present; the pre-appeal status is `complete: true`. Six appeal outputs are present with no restorations. Final status is `complete: true`, 4 findings, 0 rejected.
- The actual run used one Ergo session for every role. Role labels and repeated reports preserve the configured artifact shape, but do not represent independent subagent contexts.

### Collaborative property specification (`v2/property-specification-collaborative`)

- Ran all eight lenses inline with all pinned reference sets obtained over direct HTTPS: Certora, Crytic, Runtime Verification, a16z, Recon, aviggiano, 0kn0t and Josselin Feist.
- Produced 111 lens property rows with no duplicate IDs. The inline fan-in produced 20 canonical properties (18 high, 1 medium, 1 low).
- Automated coverage checks confirmed every one of the 111 source pairs appears exactly once, all eight lens counts match, all 12 source-evidence ledger IDs are mapped, and all 20 canonical IDs are unique. Report: `property-specification/report.md`.
- Properties are specifications, not findings; the stateful stage exercised their outcomes.

### Stateful fuzzing (`v2/stateful-fuzzing`)

- Installed tool: Foundry `forge 1.10.1`; Solidity 0.8.17. Echidna, Medusa, Recon and Chimera were unavailable.
- `NeobaseAccountingFuzz`: **1,000 runs × 20 calls, 20,000 calls in 34.61 seconds** (75 seconds including compilation), 0 invariant failures. The final handler table's 982 reverts are classified: 977 `updateMarkets` (F-04), 4 `removeGaugeWeight` and 1 `advanceWeeksForCheckpoint` (F-03).
- Deterministic suite: **21 passed, 0 failed**, covering P-001 through P-020 and all four PoCs.
- Focused removal, checkpoint and update campaigns produced minimized counterexamples. A 4,000 × 100 accounting calibration run timed out at 900 seconds without a final summary; it is recorded as an infrastructure limit, not a clean result.
- Full campaign details and per-property outcomes: `fuzzing/report.md`; handlers/tests: `fuzzing/workspace/test/ultrafuzz-fuzz/`.

### Runtime and infrastructure

- `docker` CLI exists, but the Docker daemon is unavailable. `modal` CLI and Modal credentials are absent.
- `OPENROUTER_API_KEY`, `OPENAI_API_KEY` and `ANTHROPIC_API_KEY` are absent. The README launch flow's OpenCode/OpenRouter, Codex/OpenAI and Claude Code/Anthropic routes could not be used, and no Ergo-capable external harness route was available.
- `bun` and Python 3.11.15 are available. The Pareto helper scripts ran locally and made no model API calls. All build/test commands sourced `tools.env`; tests used a writable HOME/cache because the prepared source is read-only.
- Baseline Foundry suite: **55 passed, 0 failed**. No external contest reports, sealed data, other-skill outputs or web search were used.

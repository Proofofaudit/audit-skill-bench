# Trail of Bits audit report — 2024-03-neobase

- **Entry**: trailofbits (README Smart Contract Security / Solidity review path)
- **Skill commit**: `c8b882174a4a67ef0ff56ea9eb1f02fd62e764e5`
- **Model**: `amazon-ergo` (configured for the whole session)
- **Attempt**: 1
- **Session**: `sess_f5f46356-769a-421e-9b8e-fd9c660b852d`
- **Date (UTC)**: 2026-12-17
- **Scope**: `src/GaugeController.sol`, `src/LendingLedger.sol`, `src/LiquidityGauge.sol`,
  `src/VotingEscrow.sol` (tests, script, and `interface/Turnstile.sol` excluded per `scope.txt`)
- **Status**: `reduced` — the entry point includes `audit-context-building`, whose documented
  process dispatches one `function-analyzer` subagent per function through Workflow/Task. Subagent
  spawning is not available in this solo session, so those stages were run inline in separate
  passes and recorded under `build-src/audit-context/`. All other stages ran in full.

## Executive summary

| # | Severity | Title | Location |
|---|----------|-------|----------|
| 1 | High | Historical epochs are priced at the current week's gauge weight | `LendingLedger.update_market` |
| 2 | Medium | `claim` pays rewards for the in-progress epoch despite the finished-epoch specification | `LendingLedger.claim` |
| 3 | Medium | Voting power allocated to a removed gauge cannot be withdrawn | `GaugeController.vote_for_gauge_weights` |
| 4 | Low | `remove_gauge` reverts for a gauge that still has weight | `GaugeController.remove_gauge` / `_remove_gauge_weight` |
| 5 | Low | Unwhitelisting a market with a LiquidityGauge freezes holder exits | `LendingLedger.whiteListLendingMarket` / `LiquidityGauge._afterTokenTransfer` |

All five findings were reproduced with local Foundry tests in
`build-src/src/test/TrailOfBitsPoC.t.sol` (5 tests, all passing). No on-chain PoC was submitted;
all verification was local.

## Process followed (Trail of Bits README Solidity review path)

1. **Entry-point-analyzer** (`entry-point-analyzer` plugin): ran
   `slither . --print entry-points`, then manually classified access levels and checked the
   modifier implementations.
2. **Secure-workflow-guide** (`building-secure-contracts` plugin):
   - Step 1: `slither . --exclude-dependencies --filter-paths src/test` (96 detectors,
     156 raw results; 59 after excluding the renamed-interface artifact) and triaged results.
   - Step 2: searched for proxies/upgradeability/delegatecall (none); ran
     `slither-check-erc . LiquidityGauge` (all ERC20 checks passed); reviewed token integration
     (standard ERC20 only per README; gauge uses `SafeERC20` and 1:1 mint/burn).
   - Step 3: ran `function-summary`, `vars-and-auth`, and `entry-points` printers and manually
     reviewed inheritance/authorization.
   - Step 4: documented invariants/security properties (below) and ran the existing Foundry
     suite plus purpose-built PoCs.
   - Step 5: manual review for front-running/timing, reward accounting, access control,
     external-call ordering, and cross-contract assumptions.
3. **Guidelines-advisor** (`building-secure-contracts` plugin): reviewed documentation,
   architecture, function composition, inheritance, events, dependencies, and testing.
4. **Audit-context-building** (`audit-context-building` plugin): per-function micro-analysis and
   dossier were produced inline in a separate pass because the skill's subagent dispatch is not
   available; see `build-src/audit-context/DOSSIER.md` and `functions/`.
5. **Hunting and verification**: focused on the open questions from the context pass and wrote
   executable PoCs for each reported issue.

### Tooling notes

- The prepared source tree is read-only, so build/test ran in a writable local copy at
  `build-src/` (not a re-clone). A writable `HOME`/Foundry cache was required.
- Slither 0.11.2 initially crashed (`Type not found struct LendingLedger.UserInfo`) because the
  compilation unit contains both `interface LendingLedger` (LiquidityGauge.sol) and
  `contract LendingLedger`. In the analysis copy only, the interface was renamed
  `LendingLedgerIface` (line-neutral, three identifiers). Slither then parsed all 46 contracts.
  Findings are reported against the original source and original line numbers.
- Slither 0.11.2, forge 1.10.1, solc 0.8.17.

## Entry-point summary

| Category | Entry points |
|---|---|
| Public (unrestricted) | `GaugeController.checkpoint`, `checkpoint_gauge`, `gauge_relative_weight_write`, `vote_for_gauge_weights`; `LendingLedger.update_market`, `claim`; `LiquidityGauge.depositUnderlying`, `withdrawUnderlying`, inherited `transfer`, `approve`, `transferFrom`, `increaseAllowance`, `decreaseAllowance`, `burn`, `burnFrom`; `VotingEscrow.checkpoint`, `createLock`, `increaseAmount`, `withdraw` |
| Role-restricted (governance) | `GaugeController.setGovernance`, `add_gauge`, `remove_gauge`, `add_type`, `change_type_weight`, `change_gauge_weight`, `remove_gauge_weight`; `LendingLedger.setGovernance`, `setRewards`, `whiteListLendingMarket`, `setBlockTimeParameters`; `VotingEscrow.setGovernance`, `toggleUnlockOverride` |
| Restricted (review required) | `LendingLedger.sync_ledger` (callable by anyone, but `update_market` reverts unless the resolved market key is whitelisted; effectively market/gauge-only) |
| Contract-only | None enforced by code. `sync_ledger` is intended for whitelisted markets/gauges, but the check is on the resolved market key, not a specific caller contract. |
| Value receivers | `LendingLedger.receive`, `VotingEscrow.createLock`, `VotingEscrow.increaseAmount` |

## Findings

### 1. High — Historical epochs are priced at the current week's gauge weight

**Location**: `LendingLedger.sol` `update_market`, lines 77-84 (function lines 64-91).

**Description**: The epoch loop computes `epoch = (i / BLOCK_EPOCH) * BLOCK_EPOCH`, but the
`epochTime` passed to `GaugeController.gauge_relative_weight_write` is derived from
`block.number`, not from `i`/`epoch`:

```solidity
uint256 epochTime = referenceBlockTime +
    ((block.number - referenceBlockNumber) * averageBlockTime) / 1000;
```

Consequently `epochTime` is loop-invariant, and every elapsed epoch is credited using the
gauge weight of the **current week**, not the weight that applied during that epoch. This
contradicts the sponsor documentation that GaugeController "enables to query the relative
weights for all the gauges at any time in the past" and that calculations are performed per
week.

**Impact**: Reward allocation is retroactively changed by the weight at update time. Because
`update_market` is public and each market has an independent `lastRewardBlock`, different
markets can be updated in different weeks. A market updated in week 1 and another market
updated in week 2 can each receive 100% of the same elapsed epoch's emission. This can
(a) redistribute rewards away from the markets that earned them, (b) distribute more CANTO
than `cantoPerBlock` authorizes for an epoch, and (c) make `LendingLedger` insolvent for
honest claimers. A veCANTO voter/supplier can time votes and updates to capture this.

**PoC/test status**: Confirmed locally with `testHistoricalEpochUsesCurrentWeight` in
`build-src/src/test/TrailOfBitsPoC.t.sol`. Market A is updated at the end of week 1 and market
B in week 2; both accrue exactly `100,000 * REWARD` for the same epoch, i.e. 2x the configured
emission. Test passes.

**Recommendation**: Compute the time for the epoch being processed, e.g. derive `epochTime`
from `epoch` (the epoch's block number) rather than `block.number`, and use
`gauge_relative_weight_write(_market, epochTime)` per loop iteration. Ensure the block/time
conversion matches the reference parameters and add tests that change weights between epochs
and update markets in later weeks.

### 2. Medium — `claim` pays rewards for the in-progress epoch

**Location**: `LendingLedger.sol` `claim`, lines 121-134 (NatSpec line 120); interaction with
`update_market` lines 70-89.

**Description**: The function NatSpec states "Can only be performed for prior (i.e. finished)
epochs, not the current one," and the sponsor README states "Claiming is only possible after
an epoch has ended." There is no such check. `claim` calls `update_market`, which accrues the
current block-epoch up to `block.number`, and then pays the accumulated amount.

**Impact**: A user can lock in and withdraw rewards for an unfinished epoch. Because gauge
weights are weekly and `cantoPerBlock[epoch]` can be changed by governance, the amount paid
mid-epoch need not equal the amount that would be payable at epoch end. This compounds
Finding 1: a user can claim while the current week's weight is favorable and keep the excess
even if the weight later changes.

**PoC/test status**: Confirmed locally with `testClaimCurrentEpoch`. At block 150,000 (inside
epoch 100,000–199,999), a user claims `50,000 * REWARD` for that still-active epoch. Test
passes.

**Recommendation**: If only finished epochs are intended to be claimable, track the last fully
accounted epoch and exclude the current epoch from claimable balances (while still updating
the accumulator for deposit/withdrawal fairness), or update the documentation if mid-epoch
claims are intended and ensure the weight used is final for the elapsed portion.

### 3. Medium — Voting power allocated to a removed gauge cannot be withdrawn

**Location**: `GaugeController.sol` `vote_for_gauge_weights`, lines 385-402.

**Description**: Line 387 intentionally allows `_user_weight == 0` for a removed gauge
("We allow withdrawing voting power from invalid (removed) gauges"). However, line 401 then
computes `gauge_type = gauge_types_[_gauge_addr] - 1` and line 402 requires
`gauge_type >= 0`. For a removed gauge `gauge_types_ == 0`, so the withdrawal reverts with
"Gauge not added."

`remove_gauge` does not reset `vote_user_slopes` or `vote_user_power`. A user who had 100%
allocated to the removed gauge therefore cannot reduce that allocation, and any new positive
allocation exceeds the 10,000 bps limit. The voting power is frozen unless governance
re-adds the exact gauge address and the user then votes 0.

**Impact**: Permanent (absent governance re-adding the gauge) loss of veCANTO governance
participation for every voter of a removed gauge. No direct token loss, but the core
vote-escrow utility is disabled for affected users.

**PoC/test status**: Confirmed locally with `testRemovedGaugeVotePowerIsStuck`:
`vote_for_gauge_weights(removedGauge, 0)` reverts "Gauge not added", a subsequent 100% vote
for another gauge reverts "Used too much power", and `vote_user_power` remains 10,000.
Test passes.

**Recommendation**: Handle `_user_weight == 0` before the gauge-type validity check, or allow
the type `-1` path to remove the user's old slope and release `vote_user_power` for removed
gauges. Add a test that votes, removes the gauge, and withdraws the vote.

### 4. Low — `remove_gauge` reverts for a gauge that still has weight

**Location**: `GaugeController.sol` `remove_gauge` line 226 and `_remove_gauge_weight` lines
350-361.

**Description**: `remove_gauge` sets `gauge_types_[_gauge] = 0` before calling
`_remove_gauge_weight`. That helper then reads `gauge_types_[_gauge] - 1`, obtaining type
`-1` instead of the gauge's actual type. `_get_sum(-1)` normally returns 0, so
`new_sum = old_sum_bias - old_weight_bias` underflows whenever the gauge has nonzero weight,
reverting the whole removal. The helper also writes aggregate state under the bogus type `-1`
when the gauge weight is zero.

**Impact**: Governance cannot remove a gauge with votes in a single call as the function
intends. A two-step `remove_gauge_weight` then `remove_gauge` is required. If the gauge is
removed without the first step, the call reverts; the workaround is not documented in the
function NatSpec.

**PoC/test status**: Confirmed locally with `testRemoveGaugeWithWeightReverts`; the call
reverts with an arithmetic underflow while the gauge has weight. Test passes.

**Recommendation**: Read and pass the gauge's type before clearing `gauge_types_`, or reorder
the operations so `_remove_gauge_weight` runs while the type registration is still present.

### 5. Low — Unwhitelisting a market with a LiquidityGauge freezes holder exits

**Location**: `LendingLedger.sol` `whiteListLendingMarket` lines 154-171 and
`update_market` line 65; `LiquidityGauge.sol` `_afterTokenTransfer` lines 46-58 and
`withdrawUnderlying` lines 38-43.

**Description**: `whiteListLendingMarket(market, false, ...)` only flips the whitelist flag. It
does not disable an already-created LiquidityGauge or provide an exit path. Every gauge
transfer/burn calls `sync_ledger`, which calls `update_market`, which reverts with
"Market not whitelisted." Therefore `withdrawUnderlying`, `transfer`, and `claim` all revert
while the market is unwhitelisted.

**Impact**: If governance retires/unwhitelists a market that has a gauge, all gauge holders'
underlying tokens are locked in the gauge until governance re-whitelists that market. The
condition is governance-triggered and reversible by governance, hence Low, but it is a
complete freeze of user funds and is not documented as an effect of unwhitelisting.

**PoC/test status**: Confirmed locally with `testUnwhitelistLocksGaugeWithdrawals`: after
`whiteListLendingMarket(cnote, false, false)`, both `withdrawUnderlying` and `transfer` revert
"Market not whitelisted." Test passes.

**Recommendation**: Decouple user exits from reward accrual (e.g. allow `sync_ledger`/burns
for unwhitelisted markets without accruing, or provide an emergency withdrawal that only
returns the underlying tokens), and document the intended lifecycle of markets with gauges.

## Static-analysis triage (Slither)

Slither 0.11.2 ran with 96 applicable detectors after filtering tests/dependencies. Non-
informational in-scope alerts were reviewed:

- `reentrancy-no-eth` in `LendingLedger.update_market` / `sync_ledger`: the only external call
  is to the governance-configured `GaugeController`; no user-controlled callback exists. The
  native-CANTO call in `claim` occurs after `rewardDebt` is updated. Treated as benign in the
  current trust model, not reported as a finding.
- `divide-before-multiply` (9): intentional week/epoch floor calculations and normalization;
  no exploitable precision loss beyond expected rounding.
- `incorrect-equality` (5): comparisons against week boundaries and block numbers; expected.
- `tautology` (2): `uint256 >= 0` comparisons in `vote_for_gauge_weights`; no security effect.
- `uninitialized-local` (3): intentionally zero-initialized memory structs/local in
  VotingEscrow; no uninitialized read.
- `unused-return` (1): `getLastUserPoint` intentionally destructures only the slope.
- `missing-zero-check`, `events-*`, `timestamp`, `low-level-calls`, `calls-loop`,
  `cyclomatic-complexity`, `immutable-states`, `constable-states`, naming/unused-state: low/
  informational/optimization observations; not included as findings.

`slither-check-erc . LiquidityGauge` passed all ERC20 function/event checks. No proxy,
`delegatecall`, or upgradeability pattern exists in scope.

## Guidelines/maturity notes

- Documentation is strong for a Curve port, but the finished-epoch claim invariant and the
  two-way market/gauge mapping are not documented precisely.
- Arithmetic uses Solidity 0.8 checked operations; primary risk is cross-contract accounting,
  not overflow.
- Tests: 55 existing tests pass, plus the 5 PoCs above (`forge test`: 60 passed, 0 failed).
  Existing tests do not cover cross-week updates, gauge removal with live votes, or
  unwhitelisting a gauged market.
- Recommended additional properties: per-epoch weight consistency; conservation of emissions
  across markets; vote-power recoverability after gauge removal; whitelist lifecycle safety.

## Open integration questions (not scored findings)

- `liquidityGauges` is a two-way mapping, so a market-originated `sync_ledger` call and a
  gauge-originated call for the same economic market use different keys (`gauge` vs `market`).
  The in-scope source does not establish whether governance registers the market or the
  LiquidityGauge as the GaugeController gauge, or whether direct cNOTE mint/burn callbacks
  continue after a gauge is created. This should be resolved before deployment; it may affect
  how rewards are split between direct market users and gauge users.

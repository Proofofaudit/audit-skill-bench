# sc-auditor Report — 2024-03-neobase

## Run metadata

- **Entry:** sc-auditor (`skills/security-auditor/SKILL.md`)
- **Skill commit:** `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`
- **Model:** `amazon-ergo`
- **Attempt:** 1
- **Status:** reduced
- **Reason:** No Agent/subagent tool was exposed, so delegated phases were executed inline in separate passes and the MAP/HUNT user gates were auto-confirmed for this non-interactive workflow. The sc-auditor MCP endpoints were also unavailable; Aderyn was run through its installed CLI, Slither failed during AST parsing, and checklist/Solodit data was unavailable.
- **Scope source:** `scope.txt` (the case-provided `scopeFromReadme` file was empty)
- **Framework:** Foundry, solc 0.8.17

## Executive summary

The audit produced **three unique, locally proved findings**: two HIGH and one MEDIUM. A fourth composite hotspot was proved but deduplicated into its two component findings so it would not be double-counted.

| ID | Severity | Finding | Proof |
|---|---|---|---|
| HS-011 | HIGH | Historical emissions use the current week's gauge weight | Foundry integration PoC passed; 100,000 CANTO claimed against zero historical weight |
| HS-001 | HIGH | Voting power cannot be released from a removed gauge | Foundry PoC passed |
| HS-010 | MEDIUM | Weighted gauges cannot be removed through `remove_gauge` | Foundry PoC passed |

The local PoC suite passed 4/4 tests, including the composite scenario. The existing project test suite also exited successfully.

## Scope

In scope:

- `src/GaugeController.sol`
- `src/LendingLedger.sol`
- `src/LiquidityGauge.sol`
- `src/VotingEscrow.sol`

Out of scope per `out_of_scope.txt`:

- `interface/Turnstile.sol`
- `script/Deploy.sol`
- all files under `src/test/`

## Methodology

The Map-Hunt-Attack process was followed in order:

1. **Resolve/Setup:** resolved the Foundry root, read the four in-scope contracts, attempted Slither and Aderyn, and recorded tool availability.
2. **Map:** built the component, external-surface, auth, state, call, value-flow, invariant, and audit-unit map.
3. **Hunt:** ran five standard lanes plus the automatically triggered adversarial-deep lane inline in separate passes. Merged and deduplicated the resulting hotspots.
4. **Attack:** ran Devil's Advocate evaluation before the exploit narrative for each of four selected hotspots, then generated and ran Foundry proofs.
5. **Verify:** performed independent skeptic DA passes and judge reviews, checked proof artifacts, and resolved DA conflicts (none).
6. **Conflict resolution/report:** merged the composite HS-050 into HS-010 and HS-011 because it has no independent root cause or remediation.

No public contest reports, external findings, sealed data, other skills, or web search were used. No PoA methods or rules were applied.

## Proved findings

### HS-011 — Historical emissions use the current week's gauge weight (HIGH)

- **Location:** `src/LendingLedger.sol:71-84`, `update_market(address)`
- **Status:** verified, `proof_type=foundry_poc`
- **Test:** `test_exploit_HS_011_current_weight_claims_zero_weight_historical_epoch` — passed

`update_market` loops across elapsed block epochs, but its `epochTime` expression uses `block.number` and is invariant across the loop. Every iteration passes this current-time estimate to `GaugeController.gauge_relative_weight_write`, which resolves gauge, type, and total weights for the current week. The returned weight is then applied to every historical block in the update range.

**Attack path:**

1. A lender holds a position in a whitelisted market during a zero/low-weight period.
2. The lender votes for the market, scheduling a higher weight for the next weekly checkpoint.
3. After the checkpoint, the lender calls `claim` (or anyone calls `update_market`) before another update.
4. The update uses the new current-week weight for the earlier blocks, increasing `accCantoPerShare` and the lender's claimable CANTO.

**PoC result:** with historical weight zero, current weight nonzero, 100,000 elapsed blocks, 1 CANTO/block, and a 100 LP position, the integration test accrued `1e21` `accCantoPerShare`; the lender claimed **100,000 CANTO**.

**Impact:** emissions are misallocated across lending markets and can be extracted for periods where the market had little or no weight, diluting honest participants.

**Remediation:** derive each iteration's timestamp from the loop position (for example `i` or the epoch start), then query `gauge_relative_weight_write` with that epoch-specific time.

### HS-001 — Voting power cannot be released from a removed gauge (HIGH)

- **Locations:** `src/GaugeController.sol:385-420`, `vote_for_gauge_weights(address,uint256)`; `224-227`, `remove_gauge(address)`
- **Status:** verified, `proof_type=foundry_poc`
- **Test:** `test_exploit_HS_001_removed_gauge_vote_power_is_stuck` — passed

The zero-weight vote path is documented as supporting non-gauges, but after removal `gauge_types_[_gauge_addr]` is zero. The function computes `gauge_type = 0 - 1` and then reverts at `require(gauge_type >= 0, "Gauge not added")`. The old `VotedSlope.power` remains in `vote_user_slopes` and continues to consume `vote_user_power`.

**PoC result:** after allocating 6000 bps to a gauge and removing it through the working two-step workaround, `vote_for_gauge_weights(gauge, 0)` reverted, and attempting to allocate 4001 bps to another gauge reverted with `Used too much power`.

**Impact:** affected users cannot use the removed gauge's share of their voting power for the remaining lock unless governance re-adds that exact gauge.

**Remediation:** permit zero-weight exits for removed gauges to clear stored power allocations (using historic type information for any needed accounting), or provide a removal flow that clears users' allocations.

### HS-010 — Weighted gauges cannot be removed through `remove_gauge` (MEDIUM)

- **Locations:** `src/GaugeController.sol:224-227`, `remove_gauge(address)`; `350-363`, `_remove_gauge_weight(address)`
- **Status:** verified, `proof_type=foundry_poc`
- **Test:** `test_exploit_HS_010_weighted_gauge_removal_reverts` — passed

`remove_gauge` sets `gauge_types_[_gauge] = 0` before calling `_remove_gauge_weight`. The helper immediately computes `int128 gauge_type = gauge_types_[_gauge] - 1`, so it reads `-1` rather than the former type. For a nonzero-weight gauge, `_get_sum(-1)` is normally zero and `old_sum_bias - old_weight_bias` underflows, reverting the whole transaction. Zero-weight removals can succeed while mutating type `-1` records rather than the real type aggregate.

**Impact:** the intended one-call delisting API is broken for weighted gauges. They remain registered and continue affecting emissions until governance discovers the separate `remove_gauge_weight` workaround.

**Remediation:** capture the old type before clearing `gauge_types_`, or clear the registry entry only after the helper has updated the real aggregate.

## Confirmed (unproven)

None. All three reported findings have passing Foundry proofs.

## Detected candidates

None remaining after verification.

## Design tradeoffs and scope assumptions

- Governance is assumed to act in good faith. The findings concern honest governance lifecycle operations failing or composing with permissionless accounting behavior, not malicious governance.
- The README explicitly excludes fee-on-transfer and rebasing tokens and states that governance must keep `LendingLedger` funded and checkpoint `VotingEscrow` at least once every five years. Those assumptions were not reported as new findings.
- `LiquidityGauge` is an ERC20 receipt token for underlying LP tokens; its transfer hooks keep `LendingLedger` accounting synchronized.

## Discarded / deduplicated

- **HS-050 — Failed gauge removal extends retroactive emission misallocation:** the composite sequence was proved, but it is fully explained by HS-010 and HS-011 and requires both component fixes. It was merged into those findings rather than counted as a fourth issue.

## Static analysis summary

- **Slither 0.11.2:** unavailable. Compilation succeeded with Foundry, but Slither failed while parsing the solc AST with `Type not found struct LendingLedger.UserInfo` (exit 255). Its raw results were recorded as empty.
- **Aderyn 0.6.8:** available, exit 0. After filtering to the four in-scope files, it reported **4 high** and **14 low** detector groups.
  - The ETH-send and reentrancy alerts were reviewed in context and did not produce a confirmed exploit path: claim/withdraw send to the caller after state updates with success checks, and the configured gauge-controller dependency does not provide an attacker-controlled callback.
  - The reused-contract-name alert is a deployment/style concern rather than a demonstrated vulnerability in this Foundry setup.
  - The unsigned `>= 0` tautologies are real code-quality observations but were not promoted to separate security findings.
  - None of the three proved findings was taken from Aderyn; they came from manual Map-Hunt-Attack analysis and were proved locally.
- **Checklist/Solodit:** unavailable because the MCP endpoints were not exposed. No external findings were consulted.

## System map summary

- **GaugeController:** governance-managed gauge/type registries and time-weighted vote accounting. `vote_for_gauge_weights` is the main permissionless value-allocation surface; gauge and type weights feed `gauge_relative_weight`.
- **VotingEscrow:** native CANTO locks with five-year terms and linearly decaying personal/global voting power. It supplies slope and lock-end data to GaugeController.
- **LendingLedger:** per-market lender balances and per-block primary/secondary reward indexes. `update_market` and `sync_ledger` call GaugeController, while `claim` transfers accrued CANTO.
- **LiquidityGauge:** 1:1 ERC20 receipt token for LP deposits. Mint, burn, and transfer hooks synchronize holder balances with LendingLedger.

Key invariants tracked were gauge-weight/sum consistency (INV-001), releasable voting power (INV-002), lender balance/reward-debt consistency (INV-003), epoch-correct emissions (INV-004), 1:1 gauge backing (INV-005), voting-power decay (INV-006), lock withdrawal authority (INV-007), reward solvency (INV-008), and exit liveness (INV-009).

## Verification results

- `FOUNDRY_TEST=.sc-auditor-work/pocs forge test --match-path .sc-auditor-work/pocs/ScAuditorPoC.t.sol -vvv`: **4 passed, 0 failed**.
- `forge test -q`: **exit 0**.
- `forge build`: **exit 0**.
- All build/test commands were run after sourcing `SETUP/tools.env`; a writable tool home under `SETUP/toolhome/home` was used because `/root` is read-only in this session.

## Artifacts

- `findings.json` — three unique verified findings with PoC/test status.
- `run.json` — model, attempt, tool availability, timing, and test results.
- `.sc-auditor-work/checkpoints/` — resolve/setup/map/hunt/attack/verify/judge checkpoints.
- `.sc-auditor-work/pocs/ScAuditorPoC.t.sol` — local Foundry proofs.

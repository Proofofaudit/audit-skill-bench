# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Anyone can upgrade a WellUpgradeable proxy because _authorizeUpgrade has no owner check](#h-01) |
| M-01 | [[M-01] - Stable2.decodeWellData never defaults decimal1 to 18](#m-01) |
| M-02 | [[M-02] - calcReserveAtRatioSwap and calcReserveAtRatioLiquidity silently return 0 on non-convergence](#m-02) |
| L-01 | [[L-01] - Stable2.calcReserve rounding favors the trader](#l-01) |

The report contains 4 issues, with severity distribution 1 high, 2 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `solo-2024-07-basin`
- Repository: unavailable (local copy of case src)
- Commit: unavailable (case src is not a git checkout)
- Elapsed time: 8m (agent work after skill fetch; one 5m fuzz campaign)
- Models used: Kiro Auto (workflow default; exact backing model not visible)
- Tokens used: unavailable
- Estimated spend: unavailable
- Audit profile: `default` topology, reduced and emulated (see "Run fidelity")

## Run fidelity

The Ultrafuzz orchestrator could not run here: it needs an agent CLI (Codex `gpt-5.5` by default, or Claude Code / Kimi / OpenCode / Pi) with credentials, none of which exist in this sandbox, plus `pnpm install` and `references sync` from the network. The default topology also runs about 50 agent nodes with 1 to 2 hour timeouts. Instead, the Kiro Auto agent followed the Ultrafuzz prompts by hand in order: project discovery, actors and flows, threat model, goal plan (threat and class goals), goal hunters plus the roaming goal, Foundry PoC and fuzz tests, dedupe, triage (the 4-pass, 3-of-4 quorum was done as a single reviewer), Impact x Likelihood severity matrix, and this report shape. JSON schema validation, the OWASP SCS vulnerability database reference and the stateful-invariant and property-lens nodes were not run.

Generated tests: `test/ultrafuzz/UltrafuzzPoC.t.sol` (2 PoCs, both pass) and `test/ultrafuzz/UltrafuzzStable2Fuzz.t.sol` (3 fuzz properties, 3000 runs, all 3 broken). Copies sit next to this report.

## [H-01] - Anyone can upgrade a WellUpgradeable proxy because _authorizeUpgrade has no owner check

An attacker can call `upgradeTo` on any WellUpgradeable proxy, which leads to arbitrary code running with the proxy's reserves. `_authorizeUpgrade` (src/WellUpgradeable.sol:65-87) checks delegatecall context, that the current implementation was bored by the Aquifer, that the new implementation is any Aquifer-bored well, and its `proxiableUUID`. It never checks `msg.sender == owner()`. `Aquifer.boreWell` is permissionless and accepts any implementation.

### Severity

- **Impact**: High: the attacker replaces the logic holding all pool reserves and can transfer them out.
- **Likelihood**: High: any external account can do it from public state.
- **Source nodes**: `dynamic:threat:upgrade:unauthorized-upgrade`, `goal-roaming`

### Proof of Concept

1. Attacker deploys an implementation and bores a well from it through the public Aquifer.
2. Attacker calls `upgradeTo(attackerWell)` on the victim proxy.
3. The proxy's ERC-1967 implementation is now the attacker's well; the owner never approved it.

`test_nonOwnerCanUpgrade` in `test/ultrafuzz/UltrafuzzPoC.t.sol` passes.

### Remediation

Add `onlyOwner` to `_authorizeUpgrade`, so only `owner()` can call `upgradeTo` and `upgradeToAndCall`.

## [M-01] - Stable2.decodeWellData never defaults decimal1 to 18

A well deployer who encodes `decimal1 = 0`, the documented "assume 18 decimals" value, gets a well whose token1 reserves are scaled by 1e18. The second branch at src/functions/Stable2.sol:317 tests `decimal0 == 0` again instead of `decimal1 == 0`.

### Severity

- **Impact**: Medium: with 1e18 reserves `calcLpTokenSupply` overflows, so swaps and liquidity calls revert; with smaller reserves LP supply and prices are wrong by orders of magnitude.
- **Likelihood**: Medium: needs a well configured with the documented zero default for token1.
- **Source nodes**: `dynamic:class:input-validation`, `amm-boundary-liquidity`

### Proof of Concept

`test_decodeWellDataDecimal1Zero`: `decodeWellData(abi.encode(18, 0))` returns `decimals[1] == 0`, `calcLpTokenSupply` reverts at 1e18/1e18 reserves and returns over 1000x the correct supply at 1e9/1e9.

### Remediation

Change the second check in `decodeWellData` to `if (decimal1 == 0) { decimal1 = 18; }`.

## [M-02] - calcReserveAtRatioSwap and calcReserveAtRatioLiquidity silently return 0 on non-convergence

A caller asking for the reserve at a target ratio gets `0` instead of a revert when the 255-iteration search does not reach `PRICE_THRESHOLD`. Both loops (src/functions/Stable2.sol:220-238 and 289-303) have no revert after the loop, unlike `calcReserve`.

### Severity

- **Impact**: Medium: consumers such as Beanstalk deltaB or pump readers treat 0 as a valid reserve and misprice.
- **Likelihood**: Medium: fuzzing reached it with 100/100-token reserves (6 and 18 decimals) and target prices inside the LUT range (about 0.002 and 0.05).
- **Source nodes**: `rounding-direction-audit`, `amm-boundary-liquidity`

### Proof of Concept

`testFuzz_reserveAtRatioSwapNonZero` and `testFuzz_reserveAtRatioLiquidityNonZero` fail with counterexamples r0=1e8, r1=1e20 (seed `0xdc7f352d…f771`).

### Remediation

Revert after the loop in both functions when no convergence is found.

## [L-01] - Stable2.calcReserve rounding favors the trader

A trader gains dust on swap round trips because `calcReserve` returns the ±1 Newton result and floor-divides when scaling down, and `Well.swapFrom` computes `amountOut = reserveJ - calcReserve(...)`. A 1-unit round trip returned 2 units (`testFuzz_roundTripNoProfit`).

### Severity

- **Impact**: Low: dust per swap, below gas cost.
- **Likelihood**: High.
- **Source nodes**: `rounding-direction-audit`

### Remediation

Round the returned reserve up (add 1 after scaling) in `calcReserve` so swaps round in the well's favor.

# gebug-audit solo run - 2024-07-basin

Skill: TarasBrilian/gebug-audit @ 4069946bfddb215db4a153f6c6dabf28e865c646
Full skill-native report: work/gebug-audit/report/REPORT.md

The gebug workflow (gebug-brainstorm then gebug-work) ran on the 3 in-scope files
(WellUpgradeable.sol, Stable2.sol, Stable2LUT1.sol). Scenario B (foundry project). Static analysis with Slither,
Foundry fuzzing (5000 runs), and deploy-from-source PoCs (no fork RPC available). 3 findings, each with a PASSING
PoC.

## Findings (3)

1. **High - Anyone can upgrade a WellUpgradeable proxy and drain all reserves.** `_authorizeUpgrade` lacks an
   owner check; `upgradeTo`/`upgradeToAndCall` are public. Combined with permissionless `Aquifer.boreWell`, any
   address upgrades the proxy to an attacker implementation and drains reserves. PoC net P/L +1,999,900 units.
   File: src/WellUpgradeable.sol lines 65-107.

2. **Medium - Stable2 ratio solvers fail for low in-range target prices.** `calcReserveAtRatioSwap` returns 0 and
   `calcReserveAtRatioLiquidity` reverts for target prices the LUT accepts (ratio <= ~0.1), across pool sizes.
   File: src/functions/Stable2.sol lines 173-300.

3. **Medium - decodeWellData never defaults token-1 decimals to 18.** The second guard tests `decimal0` twice, so
   a Well with `decimal1 == 0` is mis-scaled and unusable (addLiquidity reverts). File: src/functions/Stable2.sol
   lines 310-324.

See findings.json for the structured list and run.md for run metadata.

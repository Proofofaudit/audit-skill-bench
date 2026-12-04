# ZeroSkills solo run: 2024-07-basin

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. The repo has five independent SKILL.md detectors and no orchestrator; each was applied to the scope (src/functions/Stable2.sol, src/functions/StableLUT/Stable2LUT1.sol, src/WellUpgradeable.sol) following its own applicability gates and probes. Reporting rule taken from the skills: report only issues with a concrete reachable exploit or invariant break.

## Gates
- slot-sleuth: applies (UUPS/ERC-1967 proxy, implementation slot writes, unstructured reserves slot).
- symmetry-sniper: applies (token0/token1 handling, upgradeTo vs upgradeToAndCall, calcReserveAtRatioSwap vs ...Liquidity).
- test-terminator: applies (Foundry unit/fuzz suite).
- vyper-vanguard: not applicable (no Vyper).
- univ4-hook-harbinger: not applicable (no Uniswap v4 hooks/PoolManager).

## Findings
### H-1 Anyone can upgrade an upgradeable Well proxy (slot-sleuth probe 3, test-terminator probe 3)
`_authorizeUpgrade` (WellUpgradeable.sol L67-90) has no owner check. The only constraint on the new implementation is that it is some Well bored by the Aquifer, and `Aquifer.boreWell` is permissionless with an arbitrary implementation. An attacker bores a well from a malicious implementation and calls `upgradeTo` on any victim proxy, overwriting the ERC-1967 implementation slot and taking all reserves. The test suite only upgrades as `initialOwner` and has no non-owner upgrade revert test. PoC `test_nonOwnerCanUpgrade` passes.

### M-1 decodeWellData does not default decimal1 (symmetry-sniper probe 2)
Stable2.sol L315-319 tests `decimal0 == 0` twice; `decimal1 == 0` is never mapped to 18. Token 1 with "0 = 18 decimals" well data gets scaled by 1e18, corrupting every Stable2 calculation for that well. Tests only use (18,18) and (18,6) well data. PoC `test_decimal1ZeroNotDefaulted` passes.

## Considered, not reported
- calcReserve ±1 rounding direction (documented; no round-trip profit sequence shown).
- calcReserveAtRatioSwap/Liquidity fall through and return 0 after 255 iterations instead of reverting like calcReserve (no concrete reachable impact shown in scope).
- Storage layout of WellUpgradeable (Well has no own state vars except a fixed reserves slot; OZ upgradeable parents carry gaps): no collision found.

PoC file: work/test/ZsPoC.t.sol (`forge test --match-contract ZsPoC --offline --use <solc 0.8.20>`: 14 passed).

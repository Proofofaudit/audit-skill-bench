```
██████╗██████╗
██╔════╝██╔══██╗
██║     ██║  ██║
██║     ██║  ██║
╚██████╗██████╔╝
╚═════╝╚═════╝

███████╗███████╗ ██████╗██╗   ██╗██████╗ ██╗████████╗██╗   ██╗
██╔════╝██╔════╝██╔════╝██║   ██║██╔══██╗██║╚══██╔══╝╚██╗ ██╔╝
███████╗█████╗  ██║     ██║   ██║██████╔╝██║   ██║    ╚████╔╝
╚════██║██╔══╝  ██║     ██║   ██║██╔══██╗██║   ██║     ╚██╔╝
███████║███████╗╚██████╗╚██████╔╝██║  ██║██║   ██║      ██║
╚══════╝╚══════╝ ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚═╝   ╚═╝      ╚═╝

Audit Preparation v1.0
```

# Audit Readiness Report: Basin (2024-07-basin)

- **Skill:** CDSecurity/cdsecurity-skills `audit-prep` v1.0 @ 930cc41b, run as `/audit-prep --no-scan --report`
- **Framework:** Foundry (built with `FOUNDRY_SOLC_VERSION=0.8.20`)
- **Scope:** 3 files from `scope.txt`, 2,708 lines: `src/functions/Stable2.sol`, `src/functions/StableLUT/Stable2LUT1.sol`, `src/WellUpgradeable.sol`

> Skill disclaimer (from its README): these tools are not bug hunters and do not perform security analysis. The
> report below is an audit-readiness checklist. It contains no vulnerability findings by design. Code-located
> Phase 6 (Best Practices) FAIL rows are exported to `findings.json` so the benchmark can score them.

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 71.7% (average over scope) — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | WellUpgradeable.sol — 82.5% line, 46.2% branch | Add tests for upgradeTo(), upgradeToAndCall(), init() and initNoWellToken() paths |
| FAIL | Stable2.sol — 94.5% line, 79.0% branch | Add tests for calcReserve() and calcReserveAtRatio*() convergence and edge branches |
| FAIL | Stable2LUT1.sol — 90.0% line, 89.9% branch | Add tests that hit the remaining lookup-table price ranges |
| PASS | All 3 in-scope contracts have test files | — |
| PASS | No compiler warnings in scope files (87 warnings in test/ and script/ only) | — |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | 326 tests, 734 assertions (2.25/test) | — |
| PASS | 115 edge-case checks (address(0), max values) | — |
| PASS | 27% negative tests (87/326) | — |
| PASS | Integration tests present (2 files); fuzz/invariant tests present (bonus) | — |

## 3. Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | WellUpgradeable.init() (L33) missing @notice and @param tags | Add /// @notice and /// @param above the function |
| FAIL | WellUpgradeable.getImplementation(), getVersion(), getInitializerVersion() (L122-130) undocumented | Add /// @notice and /// @return |
| FAIL | Stable2.calcLpTokenSupply(), calcReserve(), _calcRate(), getScaledReserves() have named returns but no @return (L74, L114, L338, L357) | Add /// @return tags for each named return |
| PASS | All 3 contracts have @title; no stale @param tags | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Floating pragma `^0.8.20` in all 3 scope files | Change to `pragma solidity 0.8.20;` |
| FAIL | Test-library import in source: Stable2.sol:8 imports IERC20 from `forge-std` | Import IERC20 from OpenZeppelin instead |
| FAIL | Unused imports: IERC20 in Stable2.sol, SafeERC20 in WellUpgradeable.sol | Remove the unused symbols |
| FAIL | Mixed error styles: 5 `require()` strings and 5 custom errors | Use custom errors consistently |
| PASS | No TODOs, console imports, commented-out code, dead internal functions; SPDX on all files | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | lib/ dependencies (forge-std, openzeppelin-contracts, openzeppelin-contracts-upgradeable, prb-math) carry no git metadata — versions unverifiable | Restore submodules and pin tags: `git submodule update --init --recursive` |
| PASS | yarn.lock present; no patched dependencies detectable | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Unprotected upgradeTo: WellUpgradeable.upgradeTo() and upgradeToAndCall() (L93, L104) are public with no onlyOwner/role check; _authorizeUpgrade() only checks Aquifer registration | Add `onlyOwner` to _authorizeUpgrade() or to both upgrade functions |
| FAIL | Single-step ownership: WellUpgradeable inherits OwnableUpgradeable (L16) | Use Ownable2StepUpgradeable |
| FAIL | No storage gaps: WellUpgradeable/Well declare no `__gap` and no ERC-7201 namespace | Add `uint256[50] private __gap;` or ERC-7201 storage |
| PASS | init() uses reinitializer(2); Well constructor calls _disableInitializers() | — |
| PASS | No raw ERC20 calls, low-level calls, ETH transfer/send or oracles in scope; Stable2 constructor rejects zero LUT address | — |

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Tests fail: 298/316 passed (testFail* removed in Foundry 1.x, FFI disabled, expectRevert depth) | Migrate testFail* tests, document `--ffi`, fix expectRevert depth |
| FAIL | No contract verification setup in foundry.toml or deploy scripts | Add `[etherscan]` config and `--verify` to deploy commands |
| FAIL | No deployment documentation (networks, multisig, procedure) | Add a deployment section to README |
| FAIL | Uncommented hardcoded addresses: BEAN in script/deploy/Well.s.sol:21 and AquiferWell.s.sol:28; anvil keys in script/bin/deploy-local.sh | Comment each address with what it is and which chain |
| PASS | `forge build` succeeds; deploy scripts in script/deploy; README has test instructions | — |

## 8. Project Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No trust assumptions: README "All trusted roles" says N/A; no SECURITY.md | Create SECURITY.md with roles (Well owner, Aquifer), trust boundaries, upgrade authority |
| FAIL | No system invariants documented: README "Main invariants" says None | Document invariants for Stable2 and upgrades in docs/invariants.md |
| PASS | Architecture overview in README; known issues and previous audits listed; scope.txt present | — |

## Score Summary

| Phase | Score |
|-------|-------|
| 1. Test Coverage | 72/100 |
| 2. Test Quality | 100/100 |
| 3. Documentation | 76/100 |
| 4. Code Hygiene | 71/100 |
| 5. Dependencies | 90/100 |
| 6. Best Practices | 65/100 |
| 7. Deployment | 30/100 |
| 8. Project Docs | 55/100 |
| **Overall** | **71/100 — Needs Work** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Add access control to upgradeTo/upgradeToAndCall | src/WellUpgradeable.sol:93-107 |
| 2 | Raise WellUpgradeable branch coverage from 46% | test/ |
| 3 | Fix the 18 failing tests | test/ |
| 4 | Create SECURITY.md with trust assumptions | project root |
| 5 | Lock pragma to 0.8.20 and drop the forge-std import | src/functions/Stable2.sol |

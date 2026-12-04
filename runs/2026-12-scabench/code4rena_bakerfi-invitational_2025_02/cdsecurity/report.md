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

# Audit Readiness Report: BakerFi (code4rena bakerfi-invitational 2025-02)

**Framework:** Hardhat (npm)  
**Scope:** 66 files, 7,676 lines (skill discovery: contracts/ minus interfaces/, mocks/; includes contracts/tests/)

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 57.01% (all files) — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| PASS | Constants.sol — 100% line, 100% branch | — |
| PASS | EmptySlot.sol — 100% line, 100% branch | — |
| FAIL | BalancerFlashLender.sol — 86.21% line, 50% branch | Add tests for the uncovered branches of BalancerFlashLender.sol |
| FAIL | GovernableOwnable.sol — 100% line, 87.5% branch | Add tests for the uncovered branches of GovernableOwnable.sol |
| PASS | BakerFiGovernor.sol — 0% line, 100% branch | — |
| PASS | BKR.sol — 0% line, 100% branch | — |
| PASS | Timelock.sol — 100% line, 100% branch | — |
| FAIL | UseAeroSwapper.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseAeroSwapper.sol |
| FAIL | UseCurveSwapper.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseCurveSwapper.sol |
| FAIL | UseUnifiedSwapper.sol — 84.62% line, 54.17% branch | Add tests for the uncovered branches of UseUnifiedSwapper.sol |
| FAIL | UseUniV2Swapper.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseUniV2Swapper.sol |
| FAIL | UseUniV3Swapper.sol — 83.33% line, 50% branch | Add tests for the uncovered branches of UseUniV3Swapper.sol |
| FAIL | UseAAVEv3.sol — 100% line, 50% branch | Add tests for the uncovered branches of UseAAVEv3.sol |
| FAIL | UseFlashLender.sol — 100% line, 50% branch | Add tests for the uncovered branches of UseFlashLender.sol |
| FAIL | UseIERC20.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseIERC20.sol |
| FAIL | UseIERC4626.sol — 70.37% line, 42.31% branch | Add tests for the uncovered branches of UseIERC4626.sol |
| PASS | UseLeverage.sol — 100% line, 92.86% branch | — |
| FAIL | UseOracle.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseOracle.sol |
| PASS | UsePermitTransfers.sol — 100% line, 100% branch | — |
| FAIL | UseStETH.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseStETH.sol |
| FAIL | UseStrategy.sol — 75% line, 50% branch | Add tests for the uncovered branches of UseStrategy.sol |
| FAIL | UseTokenActions.sol — 100% line, 50% branch | Add tests for the uncovered branches of UseTokenActions.sol |
| FAIL | UseUniQuoter.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseUniQuoter.sol |
| FAIL | UseWETH.sol — 100% line, 50% branch | Add tests for the uncovered branches of UseWETH.sol |
| FAIL | UseWstETH.sol — 0% line, 0% branch | Add tests for the uncovered branches of UseWstETH.sol |
| FAIL | MultiCommand.sol — 90% line, 50% branch | Add tests for the uncovered branches of MultiCommand.sol |
| FAIL | MultiStrategy.sol — 89.29% line, 68% branch | Add tests for the uncovered branches of MultiStrategy.sol |
| FAIL | MultiStrategyVault.sol — 100% line, 68.75% branch | Add tests for the uncovered branches of MultiStrategyVault.sol |
| FAIL | Commands.sol — 84.62% line, 83.33% branch | Add tests for the uncovered branches of Commands.sol |
| PASS | StrategyAeroSwapAnd.sol — 0% line, 100% branch | — |
| FAIL | StrategyCurveSwapAnd.sol — 0% line, 0% branch | Add tests for the uncovered branches of StrategyCurveSwapAnd.sol |
| FAIL | StrategyLeverageAAVEv3.sol — 100% line, 50% branch | Add tests for the uncovered branches of StrategyLeverageAAVEv3.sol |
| FAIL | StrategyLeverageMorphoBlue.sol — 0% line, 0% branch | Add tests for the uncovered branches of StrategyLeverageMorphoBlue.sol |
| FAIL | StrategyLeverageSettings.sol — 100% line, 73.08% branch | Add tests for the uncovered branches of StrategyLeverageSettings.sol |
| FAIL | StrategyLeverage.sol — 85.44% line, 68.09% branch | Add tests for the uncovered branches of StrategyLeverage.sol |
| FAIL | StrategyPark.sol — 96.15% line, 81.82% branch | Add tests for the uncovered branches of StrategyPark.sol |
| FAIL | StrategySettings.sol — 100% line, 87.5% branch | Add tests for the uncovered branches of StrategySettings.sol |
| FAIL | StrategySupplyAAVEv3.sol — 92.31% line, 50% branch | Add tests for the uncovered branches of StrategySupplyAAVEv3.sol |
| FAIL | StrategySupplyBase.sol — 96.67% line, 62.5% branch | Add tests for the uncovered branches of StrategySupplyBase.sol |
| FAIL | StrategySupplyERC4626.sol — 0% line, 0% branch | Add tests for the uncovered branches of StrategySupplyERC4626.sol |
| FAIL | StrategySupplyMorpho.sol — 0% line, 0% branch | Add tests for the uncovered branches of StrategySupplyMorpho.sol |
| FAIL | StrategySwapAnd.sol — 94.34% line, 43.75% branch | Add tests for the uncovered branches of StrategySwapAnd.sol |
| PASS | StrategyUniV2SwapAnd.sol — 0% line, 100% branch | — |
| FAIL | StrategyUniV3SwapAnd.sol — 100% line, 50% branch | Add tests for the uncovered branches of StrategyUniV3SwapAnd.sol |
| FAIL | VaultBase.sol — 94.29% line, 73.08% branch | Add tests for the uncovered branches of VaultBase.sol |
| FAIL | VaultRegistry.sol — 90.91% line, 80% branch | Add tests for the uncovered branches of VaultRegistry.sol |
| FAIL | VaultRouter.sol — 81.34% line, 72.22% branch | Add tests for the uncovered branches of VaultRouter.sol |
| FAIL | VaultSettings.sol — 96.3% line, 70% branch | Add tests for the uncovered branches of VaultSettings.sol |
| FAIL | Vault.sol — 100% line, 50% branch | Add tests for the uncovered branches of Vault.sol |
| FAIL | AerodromeLibrary.sol — 0% line, 0% branch | Add tests for the uncovered branches of AerodromeLibrary.sol |
| FAIL | CurveFiLibrary.sol — 0% line, 0% branch | Add tests for the uncovered branches of CurveFiLibrary.sol |
| FAIL | MathLibrary.sol — 100% line, 87.5% branch | Add tests for the uncovered branches of MathLibrary.sol |
| FAIL | RebaseLibrary.sol — 80% line, 70% branch | Add tests for the uncovered branches of RebaseLibrary.sol |
| FAIL | UniV2Library.sol — 0% line, 0% branch | Add tests for the uncovered branches of UniV2Library.sol |
| FAIL | UniV3Library.sol — 90.91% line, 58.33% branch | Add tests for the uncovered branches of UniV3Library.sol |
| FAIL | ChainLinkExRateOracle.sol — 100% line, 33.33% branch | Add tests for the uncovered branches of ChainLinkExRateOracle.sol |
| FAIL | ChainLinkOracle.sol — 93.33% line, 66.67% branch | Add tests for the uncovered branches of ChainLinkOracle.sol |
| FAIL | CustomExRateOracle.sol — 0% line, 0% branch | Add tests for the uncovered branches of CustomExRateOracle.sol |
| PASS | ExRateOracle.sol — 100% line, 100% branch | — |
| FAIL | PythOracle.sol — 100% line, 72.22% branch | Add tests for the uncovered branches of PythOracle.sol |
| FAIL | RatioOracle.sol — 0% line, 0% branch | Add tests for the uncovered branches of RatioOracle.sol |
| FAIL | BakerFiProxyAdmin.sol — 100% line, 50% branch | Add tests for the uncovered branches of BakerFiProxyAdmin.sol |
| PASS | BakerFiProxy.sol — 100% line, 100% branch | — |
| FAIL | No test file references 38 in-scope contracts by name: Constants.sol, EmptySlot.sol, BalancerFlashLender.sol, GovernableOwnable.sol, BakerFiGovernor.sol, Timelock.sol, UseUniV3Swapper.sol, UseAAVEv3.sol, UseFlashLender.sol, UseIERC20.sol, UseLeverage.sol, UseOracle.sol, ... (-15 each, cap -45) | Create a test file per contract that imports or deploys it |
| FAIL | 3 compiler warnings: unused params in ChainLinkAggregatorMock:42 and :46, mutability can be pure at :38 (-10 each, cap -30) | Remove the unused parameter names and mark latestRound() pure |
| PASS | Overall: 76.07% statements, 73.61% lines, 57.01% branch (`npx hardhat coverage`) | — |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | 1.86 assertions/test (643/346) — below 2.0 threshold | Add more expect/assert calls to tests with fewer than 2 assertions |
| FAIL | No Integration/E2E/Fork test files with 66 source contracts | Add integration tests that exercise vault + strategy + router end to end |
| PASS | 4 edge-case checks (address(0), MaxUint256) | — |
| PASS | 33% revert checks (115/346 tests) | — |
| PASS | No fuzz/invariant tests (bonus only, no deduction) | — |

## 3. NatSpec Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | 30 public/external functions lack NatSpec, e.g. BakerFiGovernor.votingDelay():31, votingPeriod():35, proposalThreshold():39, state():45, propose():51, cancel():60, UseAeroSwapper.aeroRouter():38, UseUniV3Swapper.uniRouter():37, UseIERC4626.approveTokenForVault():29, isTokenApprovedForVault():34 (-3 each, cap -60) | Add /// @notice and /// @param above each function |
| FAIL | 31 contracts lack contract-level NatSpec, e.g. EmptySlot, BakerFiGovernor, Timelock, UseAeroSwapper, UseCurveSwapper, UseUnifiedSwapper, UseAAVEv3, UseFlashLender, UseIERC20, UseLeverage (-5 each, cap -20) | Add /// @title and /// @notice above each contract |
| FAIL | Functions with named returns lack @return, e.g. UseAeroSwapper:94, UseUniV2Swapper:103, UseIERC4626:112, UseOracle:22, UseTokenActions:101, MultiStrategy:160 (-3 each, cap -15) | Add /// @return <name> for each named return value |
| PASS | 153 public/external functions, 144 @notice, 22 @inheritdoc, 54 @title | — |
| PASS | No @param names that miss the signature | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | All 66 files use floating pragma ^0.8.24 | Change to pragma solidity 0.8.24 in all source files |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | No console imports | — |
| PASS | No commented-out code blocks | — |
| PASS | Single version ^0.8.24 | — |
| PASS | No forge-std/Test imports in contracts/ | — |
| PASS | Custom errors only (0 require, 373 custom error uses) | — |
| PASS | No unused named imports found (284 named imports) | — |
| PASS | All files have SPDX identifiers | — |
| PASS | Skipped: 80 internal functions (>40) | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | npm audit (production): 12 critical, 36 high, 32 moderate, 6 low advisories | Run npm audit fix and upgrade the affected packages |
| FAIL | High/moderate production advisories present (36 high, 32 moderate) | Upgrade affected packages or document why they are unreachable |
| FAIL | 15 packages a major version behind, incl. @openzeppelin/contracts, @openzeppelin/contracts-upgradeable, @nomicfoundation/hardhat-toolbox | Plan upgrades of the outdated majors, starting with OpenZeppelin |
| FAIL | 10 packages behind on minor/patch (e.g. @aave/core-v3 1.19.2 → 1.19.3) | Run npm update |
| PASS | package-lock.json present | — |
| PASS | No patch-package or patched dependency detected | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Raw IERC20.approve() in UseIERC4626 without SafeERC20 (return value checked, but non-standard tokens revert) | Use SafeERC20.forceApprove |
| FAIL | payable(msg.sender).transfer(excessETH) refunds via 2300-gas transfer | Use call{value:} with a checked return |
| FAIL | setDebtOracle() changes the oracle without an event | Emit an event on oracle change |
| FAIL | setMaxSlippage() changes slippage without an event | Emit an event on slippage change |
| FAIL | constructor(initialOwner) does not check address(0) | Add require(initialOwner != address(0)) |
| FAIL | initialize(initialOwner, weth) does not check address(0) | Validate both addresses |
| FAIL | constructor(priceFeed, ...) does not check address(0) | Validate priceFeed |
| FAIL | constructor(priceID, pythContract) does not check address(0) | Validate pythContract |
| FAIL | BKR and StrategyPark use Ownable without Ownable2Step | Use Ownable2Step |
| PASS | No low-level .call{value:} in scope | — |
| PASS | No external function with .call{value:} | — |
| PASS | Pausable mechanism present | — |
| PASS | Chainlink latestRoundData checks updatedAt | — |
| PASS | Sensitive setters guarded (onlyOwner/onlyGovernor); test__withdrawVault sits in UseIERC4626Mock | — |
| PASS | Initializers use `initializer`; constructors call _disableInitializers; __gap / ERC-7201 present | — |

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | README first 80 lines have no install/build/test commands ("Running tests" is at line 277) | Move setup commands near the top of README |
| FAIL | No deployment procedure, network config or multisig setup documented in README | Add a Deployment section |
| FAIL | 2 uncommented hardcoded addresses in scripts (scripts/deposit.ts:6, scripts/tasks/deploy.ts:33) | Comment what each address is or move to config |
| PASS | npx hardhat compile: 207 files compiled | — |
| PASS | 314 passing, 32 pending, 0 failing | — |
| PASS | scripts/deploy.ts, deploy-dev.ts, deploy-router.ts | — |
| PASS | etherscan/verify configured | — |
| PASS | Not a git repository — not checked | — |

## 8. Project Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No KNOWN_ISSUES.md or known-issues section | Create KNOWN_ISSUES.md |
| PASS | README Overview plus doc/architecture.png and doc/ per-contract docs | — |
| PASS | README 'All trusted roles in the protocol'; SECURITY.md (disclosure policy) | — |
| PASS | README 'Main invariants' | — |
| PASS | README mentions audits | — |
| PASS | README 'Scope' lists files in scope | — |

## Score Summary

| Phase | Score |
|-------|-------|
| 1. Test Coverage | 0/100 |
| 2. Test Quality | 75/100 |
| 3. NatSpec Documentation | 5/100 |
| 4. Code Hygiene | 90/100 |
| 5. Dependencies | 50/100 |
| 6. Best Practices | 62/100 |
| 7. Deployment Readiness | 65/100 |
| 8. Project Documentation | 85/100 |
| **Overall** | **54/100 — Needs Work** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Run npm audit fix and upgrade critical advisories | package-lock.json |
| 2 | Add tests for untested contracts and raise branch coverage to 90% | test/ |
| 3 | Add NatSpec to undocumented public functions and contracts | contracts/core/ |
| 4 | Lock pragma to 0.8.24 | contracts/ |
| 5 | Create KNOWN_ISSUES.md | project root |

## Scan (Turn 4)

Scanner detection: Slither not on PATH, Aderyn not installed, Mythril not installed, no sc-auditor MCP, no Pashov `solidity-auditor` skill. Menu answered with no selection; no scanner output. Scanner findings would not affect the score.

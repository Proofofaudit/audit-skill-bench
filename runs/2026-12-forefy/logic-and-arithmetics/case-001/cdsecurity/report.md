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

# Audit Readiness Report — logic-and-arithmetics/case-001

| Project | Framework | Scope |
|---|---|---|
| logic-and-arithmetics/case-001 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 196 lines: `src/LendingCore.sol`, `src/PriceAccumulator.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | LendingCore.sol — 0% line, 0% branch (0/20 branches) (`src/LendingCore.sol`) | Write a Foundry test suite for LendingCore.sol covering every external function and branch |
| FAIL | PriceAccumulator.sol — 0% line, 0% branch (0/3 branches) (`src/PriceAccumulator.sol`) | Write a Foundry test suite for PriceAccumulator.sol covering every external function and branch |
| FAIL | No test file imports or references LendingCore.sol (no test/ directory exists) (`src/LendingCore.sol`) | Create test/LendingCore.t.sol with unit tests |
| FAIL | No test file imports or references PriceAccumulator.sol (no test/ directory exists) (`src/PriceAccumulator.sol`) | Create test/PriceAccumulator.t.sol with unit tests |
| FAIL | forge build warning [missing-events-access-control]: `borrowedAmounts` is changed without an event but is used for access control — must fix before audit (`src/LendingCore.sol:77`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-events-access-control]: `borrowedAmounts` is changed without an event but is used for access control — must fix before audit (`src/LendingCore.sol:108`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/LendingCore.sol:66`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/LendingCore.sol:68`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/LendingCore.sol:75`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/LendingCore.sol:96`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/LendingCore.sol:93`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/LendingCore.sol:97`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/LendingCore.sol:109`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/LendingCore.sol:104`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/LendingCore.sol:110`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/LendingCore.sol:118`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/LendingCore.sol:125`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check — must fix before audit (`src/PriceAccumulator.sol:24`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No test files found (0 tests, 0 assertions) (`test/`) | Create a test/ suite before the audit |
| FAIL | No edge-case tests (address(0), max values) found (`test/`) | Add tests for zero address, zero amount and type(uint256).max inputs |
| FAIL | 0 assertions/test (0/0) — below 1.0 threshold (`test/`) | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) |
| FAIL | 0% revert checks (0/0 tests) — below 20% (`test/`) | Add vm.expectRevert tests for every custom error and require |
| PASS | Not required: 2 source contract(s) | — |
| PASS | No fuzz/invariant tests (bonus only, no deduction) | — |

## 3. Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | depositCollateral() missing @notice and @param tags (`src/LendingCore.sol:65`) | Add /// @notice and /// @param above the function |
| FAIL | borrow() missing @notice and @param tags (`src/LendingCore.sol:71`) | Add /// @notice and /// @param above the function |
| FAIL | repay() missing @notice and @param tags (`src/LendingCore.sol:81`) | Add /// @notice and /// @param above the function |
| FAIL | withdrawCollateral() missing @notice and @param tags (`src/LendingCore.sol:88`) | Add /// @notice and /// @param above the function |
| FAIL | liquidate() missing @notice and @param tags (`src/LendingCore.sol:100`) | Add /// @notice and /// @param above the function |
| FAIL | healthFactor() missing @notice and @param tags (`src/LendingCore.sol:113`) | Add /// @notice and /// @param above the function |
| FAIL | maxBorrowable() missing @notice and @param tags (`src/LendingCore.sol:121`) | Add /// @notice and /// @param above the function |
| FAIL | setPaused() missing @notice and @param tags (`src/LendingCore.sol:130`) | Add /// @notice and /// @param above the function |
| FAIL | spotPrice() missing @notice and @param tags (`src/PriceAccumulator.sol:29`) | Add /// @notice and /// @param above the function |
| FAIL | lastUpdateBlock() missing @notice and @param tags (`src/PriceAccumulator.sol:33`) | Add /// @notice and /// @param above the function |
| FAIL | 3 more public/external functions without NatSpec (first 10 listed) | Add NatSpec to every public/external function |
| FAIL | interface IERC20 has no @title/@notice (`src/LendingCore.sol:6`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract LendingCore has no @title/@notice (`src/LendingCore.sol:11`) | Add /// @title LendingCore and /// @notice above the contract |
| FAIL | interface IERC20 has no @title/@notice (`src/PriceAccumulator.sol:6`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract PriceAccumulator has no @title/@notice (`src/PriceAccumulator.sol:10`) | Add /// @title PriceAccumulator and /// @notice above the contract |
| PASS | 0/26 documentable elements have NatSpec (13 functions, 4 contracts/interfaces, 7 events, 2 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/LendingCore.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
| PASS | Consistent error handling (2 require, 8 custom error lines) | — |
| PASS | No unused named imports | — |
| PASS | All files have SPDX headers | — |
| PASS | No dead internal functions | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Project is not a git repository and has no foundry.toml, lib/, package.json or lock file | Initialise git, add foundry.toml and pin dependencies |
| PASS | Sources import no external packages (only local files) | — |
| PASS | No vendored dependencies, so none are patched | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 66, 96, 109 (`src/LendingCore.sol:66`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | constructor() stores address parameter "_collateralToken" without a zero-address check (`src/LendingCore.sol:59`) | Add if (_collateralToken == address(0)) revert ZeroAddress(); |
| FAIL | constructor() stores address parameter "_token" without a zero-address check (`src/PriceAccumulator.sol:24`) | Add if (_token == address(0)) revert ZeroAddress(); |
| PASS | No low-level .call: CEI, reentrancy-guard and unchecked-call checks not applicable | — |
| PASS | Privileged parameter-changing functions emit events | — |
| PASS | No OpenZeppelin Ownable (or Ownable2Step used) | — |
| PASS | Pause mechanism present | — |
| PASS | No Chainlink latestRoundData/latestAnswer usage | — |
| PASS | Sensitive functions carry access control | — |
| PASS | No proxy/upgradeable pattern detected — skipping upgrade checks | — |

## 7. Deployment

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | forge test found no tests (0/0 passed) (`test/`) | Add a test suite that passes on a clean checkout |
| FAIL | No deploy scripts (script/Deploy*, scripts/deploy*, deploy/, ignition/) (`script/`) | Create script/Deploy.s.sol with the deployment and wiring steps |
| FAIL | No contract verification setup (--verify/etherscan/blockscout/sourcify) | Add an [etherscan] section to foundry.toml and use --verify in deploy scripts |
| FAIL | No README.md with install/build/test instructions (`README.md`) | Create README.md with forge install / build / test commands |
| FAIL | No deployment documentation (networks, parameters, multisig setup) | Document deployment procedure and constructor parameters in README or docs/ |
| FAIL | Working tree is not a git repository, so cleanliness and the audited commit cannot be checked | Commit the code and give auditors a commit hash |
| PASS | forge build succeeds (solc 0.8.30; warnings counted in Phase 1) | — |
| PASS | No deploy scripts, so no hard-coded addresses to check | — |

## 8. Project Docs

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No README or docs/ describing the system and contract relationships | Write a README architecture section (contracts, roles, flows, diagram) |
| FAIL | No trust assumptions or threat model documented (no SECURITY.md) | Create SECURITY.md with admin roles, trust boundaries, known risks |
| FAIL | No documented system invariants (no docs/invariants.md, no @custom:invariant) | Write down the invariants the system must keep (e.g. balances vs accounting) |
| FAIL | No KNOWN_ISSUES.md or known-limitations section | Create KNOWN_ISSUES.md listing accepted risks |
| FAIL | No audit scope file defining in-scope contracts and target chains | Create scope.md listing contracts in scope, target chains, and entry points |
| PASS | No audits/ folder; treated as a first audit, so not penalised | — |

## Score Summary

| Phase | Score |
|-------|-------|
| 1. Test Coverage | 0/100 |
| 2. Test Quality | 30/100 |
| 3. Documentation | 0/100 |
| 4. Code Hygiene | 65/100 |
| 5. Dependencies | 100/100 |
| 6. Best Practices | 84/100 |
| 7. Deployment | 30/100 |
| 8. Project Docs | 0/100 |
| **Overall** | **37/100 — Not Ready** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) | test/ |
| 2 | Write a README architecture section (contracts, roles, flows, diagram) | project root |
| 3 | Add tests for zero address, zero amount and type(uint256).max inputs | test/ |
| 4 | Create SECURITY.md with admin roles, trust boundaries, known risks | project root |
| 5 | Create script/Deploy.s.sol with the deployment and wiring steps | script/ |

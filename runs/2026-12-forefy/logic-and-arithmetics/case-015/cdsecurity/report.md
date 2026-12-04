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

# Audit Readiness Report — logic-and-arithmetics/case-015

| Project | Framework | Scope |
|---|---|---|
| logic-and-arithmetics/case-015 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 173 lines: `src/BondingCurve.sol`, `src/CurveConfig.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | BondingCurve.sol — 0% line, 0% branch (0/16 branches) (`src/BondingCurve.sol`) | Write a Foundry test suite for BondingCurve.sol covering every external function and branch |
| FAIL | CurveConfig.sol — 0% line, 0% branch (0/5 branches) (`src/CurveConfig.sol`) | Write a Foundry test suite for CurveConfig.sol covering every external function and branch |
| FAIL | No test file imports or references BondingCurve.sol (no test/ directory exists) (`src/BondingCurve.sol`) | Create test/BondingCurve.t.sol with unit tests |
| FAIL | No test file imports or references CurveConfig.sol (no test/ directory exists) (`src/CurveConfig.sol`) | Create test/CurveConfig.t.sol with unit tests |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/BondingCurve.sol:54`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/BondingCurve.sol:65`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/BondingCurve.sol:54`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/BondingCurve.sol:77`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/BondingCurve.sol:72`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/BondingCurve.sol:78`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/BondingCurve.sol:101`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [block-timestamp]: usage of `block.timestamp` in a comparison may be manipulated by validators — must fix before audit (`src/CurveConfig.sol:34`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [block-timestamp]: usage of `block.timestamp` in a comparison may be manipulated by validators — must fix before audit (`src/CurveConfig.sol:52`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |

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
| FAIL | buy() missing @notice and @param tags (`src/BondingCurve.sol:53`) | Add /// @notice and /// @param above the function |
| FAIL | sell() missing @notice and @param tags (`src/BondingCurve.sol:68`) | Add /// @notice and /// @param above the function |
| FAIL | currentPrice() missing @notice and @param tags (`src/BondingCurve.sol:81`) | Add /// @notice and /// @param above the function |
| FAIL | spotBuyPrice() missing @notice and @param tags (`src/BondingCurve.sol:86`) | Add /// @notice and /// @param above the function |
| FAIL | spotSellPrice() missing @notice and @param tags (`src/BondingCurve.sol:92`) | Add /// @notice and /// @param above the function |
| FAIL | collectFees() missing @notice and @param tags (`src/BondingCurve.sol:97`) | Add /// @notice and /// @param above the function |
| FAIL | setFeeBps() missing @notice and @param tags (`src/BondingCurve.sol:104`) | Add /// @notice and /// @param above the function |
| FAIL | checkAndRecordTrade() missing @notice and @param tags (`src/CurveConfig.sol:33`) | Add /// @notice and /// @param above the function |
| FAIL | updateConfig() missing @notice and @param tags (`src/CurveConfig.sol:43`) | Add /// @notice and /// @param above the function |
| FAIL | canTrade() missing @notice and @param tags (`src/CurveConfig.sol:50`) | Add /// @notice and /// @param above the function |
| FAIL | interface IERC20 has no @title/@notice (`src/BondingCurve.sol:6`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract BondingCurve has no @title/@notice (`src/BondingCurve.sol:12`) | Add /// @title BondingCurve and /// @notice above the contract |
| FAIL | contract CurveConfig has no @title/@notice (`src/CurveConfig.sol:4`) | Add /// @title CurveConfig and /// @notice above the contract |
| FAIL | buy() has named return 'tokensOut' but no @return tag (`src/BondingCurve.sol:53`) | Add /// @return tokensOut above the function |
| FAIL | sell() has named return 'reserveOut' but no @return tag (`src/BondingCurve.sol:68`) | Add /// @return reserveOut above the function |
| FAIL | _sqrt() has named return 'y' but no @return tag (`src/BondingCurve.sol:110`) | Add /// @return y above the function |
| PASS | 0/29 documentable elements have NatSpec (10 functions, 3 contracts/interfaces, 6 events, 10 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/BondingCurve.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
| PASS | Consistent error handling (2 require, 9 custom error lines) | — |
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
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 54, 77, 100 (`src/BondingCurve.sol:54`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | constructor() stores address parameter "_reserve" without a zero-address check (`src/BondingCurve.sol:47`) | Add if (_reserve == address(0)) revert ZeroAddress(); |
| PASS | No low-level .call: CEI, reentrancy-guard and unchecked-call checks not applicable | — |
| PASS | Privileged parameter-changing functions emit events | — |
| PASS | No OpenZeppelin Ownable (or Ownable2Step used) | — |
| PASS | No deposit/stake/lock/withdraw functions | — |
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
| 6. Best Practices | 87/100 |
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

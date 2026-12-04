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

# Audit Readiness Report — logic-and-arithmetics/case-017

| Project | Framework | Scope |
|---|---|---|
| logic-and-arithmetics/case-017 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 1 files, 140 lines: `src/PermitSwapRouter.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | PermitSwapRouter.sol — 0% line, 0% branch (0/17 branches) (`src/PermitSwapRouter.sol`) | Write a Foundry test suite for PermitSwapRouter.sol covering every external function and branch |
| FAIL | No test file imports or references PermitSwapRouter.sol (no test/ directory exists) (`src/PermitSwapRouter.sol`) | Create test/PermitSwapRouter.t.sol with unit tests |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:81`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:82`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:83`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [block-timestamp]: usage of `block.timestamp` in a comparison may be manipulated by validators — must fix before audit (`src/PermitSwapRouter.sol:80`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/PermitSwapRouter.sol:85`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/PermitSwapRouter.sol:82`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:96`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:100`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [block-timestamp]: usage of `block.timestamp` in a comparison may be manipulated by validators — must fix before audit (`src/PermitSwapRouter.sol:95`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/PermitSwapRouter.sol:102`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:113`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/PermitSwapRouter.sol:117`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [block-timestamp]: usage of `block.timestamp` in a comparison may be manipulated by validators — must fix before audit (`src/PermitSwapRouter.sol:111`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [calls-loop]: external call inside a loop — must fix before audit (`src/PermitSwapRouter.sol:117`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/PermitSwapRouter.sol:121`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check — must fix before audit (`src/PermitSwapRouter.sol:128`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/PermitSwapRouter.sol:132`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No test files found (0 tests, 0 assertions) (`test/`) | Create a test/ suite before the audit |
| FAIL | No edge-case tests (address(0), max values) found (`test/`) | Add tests for zero address, zero amount and type(uint256).max inputs |
| FAIL | 0 assertions/test (0/0) — below 1.0 threshold (`test/`) | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) |
| FAIL | 0% revert checks (0/0 tests) — below 20% (`test/`) | Add vm.expectRevert tests for every custom error and require |
| PASS | Not required: 1 source contract(s) | — |
| PASS | No fuzz/invariant tests (bonus only, no deduction) | — |

## 3. Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | swap() missing @notice and @param tags (`src/PermitSwapRouter.sol:22`) | Add /// @notice and /// @param above the function |
| FAIL | getAmountOut() missing @notice and @param tags (`src/PermitSwapRouter.sol:29`) | Add /// @notice and /// @param above the function |
| FAIL | swapExact() missing @notice and @param tags (`src/PermitSwapRouter.sol:88`) | Add /// @notice and /// @param above the function |
| FAIL | multiHopSwap() missing @notice and @param tags (`src/PermitSwapRouter.sol:105`) | Add /// @notice and /// @param above the function |
| FAIL | quoteSwap() missing @notice and @param tags (`src/PermitSwapRouter.sol:124`) | Add /// @notice and /// @param above the function |
| FAIL | collectFees() missing @notice and @param tags (`src/PermitSwapRouter.sol:128`) | Add /// @notice and /// @param above the function |
| FAIL | setFeeBps() missing @notice and @param tags (`src/PermitSwapRouter.sol:135`) | Add /// @notice and /// @param above the function |
| FAIL | interface IERC20Permit has no @title/@notice (`src/PermitSwapRouter.sol:6`) | Add /// @title IERC20Permit and /// @notice above the interface |
| FAIL | interface IDex has no @title/@notice (`src/PermitSwapRouter.sol:21`) | Add /// @title IDex and /// @notice above the interface |
| FAIL | contract PermitSwapRouter has no @title/@notice (`src/PermitSwapRouter.sol:32`) | Add /// @title PermitSwapRouter and /// @notice above the contract |
| FAIL | swap() has named return 'amountOut' but no @return tag (`src/PermitSwapRouter.sol:28`) | Add /// @return amountOut above the function |
| FAIL | swapWithPermit() has named return 'amountOut' but no @return tag (`src/PermitSwapRouter.sol:79`) | Add /// @return amountOut above the function |
| FAIL | swapExact() has named return 'amountOut' but no @return tag (`src/PermitSwapRouter.sol:94`) | Add /// @return amountOut above the function |
| FAIL | multiHopSwap() has named return 'amountOut' but no @return tag (`src/PermitSwapRouter.sol:110`) | Add /// @return amountOut above the function |
| PASS | 0/17 documentable elements have NatSpec (7 functions, 3 contracts/interfaces, 4 events, 3 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: n/a | — |
| PASS | Consistent error handling (2 require, 6 custom error lines) | — |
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
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 82, 96, 113, 131 (`src/PermitSwapRouter.sol:82`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | constructor() stores address parameter "_dex" without a zero-address check (`src/PermitSwapRouter.sol:63`) | Add if (_dex == address(0)) revert ZeroAddress(); |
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
| 4. Code Hygiene | 75/100 |
| 5. Dependencies | 100/100 |
| 6. Best Practices | 87/100 |
| 7. Deployment | 30/100 |
| 8. Project Docs | 0/100 |
| **Overall** | **38/100 — Not Ready** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) | test/ |
| 2 | Write a README architecture section (contracts, roles, flows, diagram) | project root |
| 3 | Add tests for zero address, zero amount and type(uint256).max inputs | test/ |
| 4 | Create SECURITY.md with admin roles, trust boundaries, known risks | project root |
| 5 | Create script/Deploy.s.sol with the deployment and wiring steps | script/ |

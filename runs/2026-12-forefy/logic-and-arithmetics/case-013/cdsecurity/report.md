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

# Audit Readiness Report — logic-and-arithmetics/case-013

| Project | Framework | Scope |
|---|---|---|
| logic-and-arithmetics/case-013 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 168 lines: `src/CapitalPool.sol`, `src/LoanReceiver.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | CapitalPool.sol — 0% line, 0% branch (0/11 branches) (`src/CapitalPool.sol`) | Write a Foundry test suite for CapitalPool.sol covering every external function and branch |
| FAIL | LoanReceiver.sol — 0% line, 0% branch (0/2 branches) (`src/LoanReceiver.sol`) | Write a Foundry test suite for LoanReceiver.sol covering every external function and branch |
| FAIL | No test file imports or references CapitalPool.sol (no test/ directory exists) (`src/CapitalPool.sol`) | Create test/CapitalPool.t.sol with unit tests |
| FAIL | No test file imports or references LoanReceiver.sol (no test/ directory exists) (`src/LoanReceiver.sol`) | Create test/LoanReceiver.t.sol with unit tests |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/CapitalPool.sol:59`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/CapitalPool.sol:60`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/CapitalPool.sol:64`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [non-reentrant-not-first]: `nonReentrant` is not the first modifier — must fix before audit (`src/CapitalPool.sol:63`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/CapitalPool.sol:65`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/CapitalPool.sol:84`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `_locked` is updated — must fix before audit (`src/CapitalPool.sol:85`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/CapitalPool.sol:94`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/CapitalPool.sol:84`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check — must fix before audit (`src/LoanReceiver.sol:28`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check — must fix before audit (`src/LoanReceiver.sol:34`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/LoanReceiver.sol:42`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check — must fix before audit (`src/LoanReceiver.sol:49`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/LoanReceiver.sol:50`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |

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
| FAIL | deposit() missing @notice and @param tags (`src/CapitalPool.sol:58`) | Add /// @notice and /// @param above the function |
| FAIL | withdraw() missing @notice and @param tags (`src/CapitalPool.sol:63`) | Add /// @notice and /// @param above the function |
| FAIL | maxFlashLoan() missing @notice and @param tags (`src/CapitalPool.sol:68`) | Add /// @notice and /// @param above the function |
| FAIL | flashFee() missing @notice and @param tags (`src/CapitalPool.sol:73`) | Add /// @notice and /// @param above the function |
| FAIL | flashLoan() missing @notice and @param tags (`src/CapitalPool.sol:77`) | Add /// @notice and /// @param above the function |
| FAIL | setWhitelist() missing @notice and @param tags (`src/CapitalPool.sol:97`) | Add /// @notice and /// @param above the function |
| FAIL | setWhitelistEnabled() missing @notice and @param tags (`src/CapitalPool.sol:102`) | Add /// @notice and /// @param above the function |
| FAIL | setMaxLoan() missing @notice and @param tags (`src/CapitalPool.sol:106`) | Add /// @notice and /// @param above the function |
| FAIL | loanStats() missing @notice and @param tags (`src/CapitalPool.sol:111`) | Add /// @notice and /// @param above the function |
| FAIL | onFlashLoan() missing @notice and @param tags (`src/LoanReceiver.sol:33`) | Add /// @notice and /// @param above the function |
| FAIL | 2 more public/external functions without NatSpec (first 10 listed) | Add NatSpec to every public/external function |
| FAIL | interface IERC20 has no @title/@notice (`src/CapitalPool.sol:6`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract CapitalPool has no @title/@notice (`src/CapitalPool.sol:12`) | Add /// @title CapitalPool and /// @notice above the contract |
| FAIL | interface IERC20 has no @title/@notice (`src/LoanReceiver.sol:6`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract LoanReceiver has no @title/@notice (`src/LoanReceiver.sol:13`) | Add /// @title LoanReceiver and /// @notice above the contract |
| FAIL | setMaxLoan() has named return 'totalFees, totalLoans, availableLiquidity' but no @return tag (`src/CapitalPool.sol:111`) | Add /// @return totalFees above the function |
| PASS | 0/29 documentable elements have NatSpec (12 functions, 4 contracts/interfaces, 7 events, 6 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/CapitalPool.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
| PASS | Consistent error handling (1 require, 8 custom error lines) | — |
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
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 59, 64, 84 (`src/CapitalPool.sol:59`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 42, 50 (`src/LoanReceiver.sol:42`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | setWhitelistEnabled() changes protocol state/parameters but emits no event (`src/CapitalPool.sol:102`) | Emit an event in setWhitelistEnabled() with the old and new values |
| FAIL | constructor() stores address parameter "_token" without a zero-address check (`src/CapitalPool.sol:52`) | Add if (_token == address(0)) revert ZeroAddress(); |
| FAIL | constructor() stores address parameter "_pool" without a zero-address check (`src/LoanReceiver.sol:28`) | Add if (_pool == address(0)) revert ZeroAddress(); |
| FAIL | Contracts hold user funds (deposit(), withdraw()) but have no pause mechanism (`src/CapitalPool.sol:58`) | Add OpenZeppelin Pausable with whenNotPaused on fund-moving functions and an guarded pause() |
| PASS | No low-level .call: CEI, reentrancy-guard and unchecked-call checks not applicable | — |
| PASS | No OpenZeppelin Ownable (or Ownable2Step used) | — |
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
| 6. Best Practices | 71/100 |
| 7. Deployment | 30/100 |
| 8. Project Docs | 0/100 |
| **Overall** | **35/100 — Not Ready** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) | test/ |
| 2 | Write a README architecture section (contracts, roles, flows, diagram) | project root |
| 3 | Add tests for zero address, zero amount and type(uint256).max inputs | test/ |
| 4 | Create SECURITY.md with admin roles, trust boundaries, known risks | project root |
| 5 | Create script/Deploy.s.sol with the deployment and wiring steps | script/ |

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

# Audit Readiness Report — autonomous-audit/case-005

| Project | Framework | Scope |
|---|---|---|
| autonomous-audit/case-005 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 200 lines: `src/RewardOracle.sol`, `src/StakingPool.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | RewardOracle.sol — 0% line, 0% branch (0/6 branches) (`src/RewardOracle.sol`) | Write a Foundry test suite for RewardOracle.sol covering every external function and branch |
| FAIL | StakingPool.sol — 0% line, 0% branch (0/11 branches) (`src/StakingPool.sol`) | Write a Foundry test suite for StakingPool.sol covering every external function and branch |
| FAIL | No test file imports or references RewardOracle.sol (no test/ directory exists) (`src/RewardOracle.sol`) | Create test/RewardOracle.t.sol with unit tests |
| FAIL | No test file imports or references StakingPool.sol (no test/ directory exists) (`src/StakingPool.sol`) | Create test/StakingPool.t.sol with unit tests |
| FAIL | forge build warning [missing-events-arithmetic]: `baseRewardPerBlock` is changed without an event but is used in arithmetic — must fix before audit (`src/RewardOracle.sol:46`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `stakedBalance` is updated — must fix before audit (`src/StakingPool.sol:68`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/StakingPool.sol:72`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/StakingPool.sol:68`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-no-eth]: external call can be reentered before `stakedBalance` is updated — must fix before audit (`src/StakingPool.sol:78`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/StakingPool.sol:83`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/StakingPool.sol:78`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [divide-before-multiply]: division before multiplication may lose precision — must fix before audit (`src/StakingPool.sol:93`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/StakingPool.sol:105`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/StakingPool.sol:104`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/StakingPool.sol:118`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/StakingPool.sol:117`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on — must fix before audit (`src/StakingPool.sol:126`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |
| FAIL | forge build warning [erc20-unchecked-transfer]: ERC20 `transfer` or `transferFrom` call does not check the return value — must fix before audit (`src/StakingPool.sol:125`) | Fix the flagged code (or justify and silence the lint) so the build is warning-free |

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
| FAIL | transferAdmin() missing @notice and @param tags (`src/RewardOracle.sol:36`) | Add /// @notice and /// @param above the function |
| FAIL | updateBaseRate() missing @notice and @param tags (`src/RewardOracle.sol:42`) | Add /// @notice and /// @param above the function |
| FAIL | setTierMultiplier() missing @notice and @param tags (`src/RewardOracle.sol:50`) | Add /// @notice and /// @param above the function |
| FAIL | getRecommendedRate() missing @notice and @param tags (`src/RewardOracle.sol:56`) | Add /// @notice and /// @param above the function |
| FAIL | currentRate() missing @notice and @param tags (`src/RewardOracle.sol:60`) | Add /// @notice and /// @param above the function |
| FAIL | setTreasury() missing @notice and @param tags (`src/StakingPool.sol:56`) | Add /// @notice and /// @param above the function |
| FAIL | setEmergencyStop() missing @notice and @param tags (`src/StakingPool.sol:61`) | Add /// @notice and /// @param above the function |
| FAIL | stake() missing @notice and @param tags (`src/StakingPool.sol:66`) | Add /// @notice and /// @param above the function |
| FAIL | stakeWithTier() missing @notice and @param tags (`src/StakingPool.sol:75`) | Add /// @notice and /// @param above the function |
| FAIL | claimRewards() missing @notice and @param tags (`src/StakingPool.sol:98`) | Add /// @notice and /// @param above the function |
| FAIL | 4 more public/external functions without NatSpec (first 10 listed) | Add NatSpec to every public/external function |
| FAIL | contract RewardOracle has no @title/@notice (`src/RewardOracle.sol:4`) | Add /// @title RewardOracle and /// @notice above the contract |
| FAIL | interface IERC20 has no @title/@notice (`src/StakingPool.sol:4`) | Add /// @title IERC20 and /// @notice above the interface |
| FAIL | contract StakingPool has no @title/@notice (`src/StakingPool.sol:10`) | Add /// @title StakingPool and /// @notice above the contract |
| PASS | 0/35 documentable elements have NatSpec (14 functions, 3 contracts/interfaces, 9 events, 9 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/RewardOracle.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
| PASS | Consistent error handling (3 require, 8 custom error lines) | — |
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
| FAIL | Raw ERC20 transfer/transferFrom/approve calls without SafeERC20 at lines 68, 78, 104, 117, 125 (`src/StakingPool.sol:68`) | Add using SafeERC20 for IERC20 and switch to safeTransfer/safeTransferFrom/forceApprove |
| FAIL | setTreasury() changes protocol state/parameters but emits no event (`src/StakingPool.sol:56`) | Emit an event in setTreasury() with the old and new values |
| FAIL | constructor() stores address parameter "_token" without a zero-address check (`src/StakingPool.sol:50`) | Add if (_token == address(0)) revert ZeroAddress(); |
| FAIL | Contracts hold user funds (setRewardPerBlock(), stake(), stakeWithTier(), unstake()) but have no pause mechanism (`src/StakingPool.sol:66`) | Add OpenZeppelin Pausable with whenNotPaused on fund-moving functions and an guarded pause() |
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
| 6. Best Practices | 74/100 |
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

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

# Audit Readiness Report — autonomous-audit/case-010

| Project | Framework | Scope |
|---|---|---|
| autonomous-audit/case-010 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 181 lines: `src/MintPass.sol`, `src/NFTMinter.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% (estimated: forge coverage failed to compile the project) — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | No test file imports or references MintPass.sol (no test/ directory exists) (`src/MintPass.sol`) | Create test/MintPass.t.sol with unit tests |
| FAIL | No test file imports or references NFTMinter.sol (no test/ directory exists) (`src/NFTMinter.sol`) | Create test/NFTMinter.t.sol with unit tests |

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
| FAIL | setMinter() missing @notice and @param tags (`src/MintPass.sol:25`) | Add /// @notice and /// @param above the function |
| FAIL | purchase() missing @notice and @param tags (`src/MintPass.sol:31`) | Add /// @notice and /// @param above the function |
| FAIL | mintTo() missing @notice and @param tags (`src/MintPass.sol:38`) | Add /// @notice and /// @param above the function |
| FAIL | burnFrom() missing @notice and @param tags (`src/MintPass.sol:42`) | Add /// @notice and /// @param above the function |
| FAIL | withdraw() missing @notice and @param tags (`src/MintPass.sol:46`) | Add /// @notice and /// @param above the function |
| FAIL | setWhitelistRoot() missing @notice and @param tags (`src/NFTMinter.sol:46`) | Add /// @notice and /// @param above the function |
| FAIL | setPublicSaleOpen() missing @notice and @param tags (`src/NFTMinter.sol:50`) | Add /// @notice and /// @param above the function |
| FAIL | setWhitelistSaleOpen() missing @notice and @param tags (`src/NFTMinter.sol:55`) | Add /// @notice and /// @param above the function |
| FAIL | setRoyalty() missing @notice and @param tags (`src/NFTMinter.sol:60`) | Add /// @notice and /// @param above the function |
| FAIL | reveal() missing @notice and @param tags (`src/NFTMinter.sol:65`) | Add /// @notice and /// @param above the function |
| FAIL | 3 more public/external functions without NatSpec (first 10 listed) | Add NatSpec to every public/external function |
| FAIL | contract MintPass has no @title/@notice (`src/MintPass.sol:7`) | Add /// @title MintPass and /// @notice above the contract |
| FAIL | contract NFTMinter has no @title/@notice (`src/NFTMinter.sol:9`) | Add /// @title NFTMinter and /// @notice above the contract |
| PASS | 0/33 documentable elements have NatSpec (15 functions, 2 contracts/interfaces, 8 events, 8 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/MintPass.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
| PASS | Consistent error handling (2 require, 10 custom error lines) | — |
| PASS | No unused named imports | — |
| PASS | All files have SPDX headers | — |
| PASS | No dead internal functions | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | @openzeppelin/contracts is imported but not vendored (no lib/, no git submodules, no package.json) — version unverifiable and the build cannot resolve it (`@openzeppelin/contracts`) | Add @openzeppelin/contracts as a pinned dependency (forge install openzeppelin-contracts@<tag> or package.json + lock file) |
| FAIL | Project is not a git repository and has no foundry.toml, lib/, package.json or lock file | Initialise git, add foundry.toml and pin dependencies |
| PASS | No vendored dependencies, so none are patched | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | withdraw() is external and sends ETH with .call{value:} but has no nonReentrant modifier (`src/MintPass.sol:46`) | Inherit ReentrancyGuard and add nonReentrant to the function |
| FAIL | withdraw() is external and sends ETH with .call{value:} but has no nonReentrant modifier (`src/NFTMinter.sol:105`) | Inherit ReentrancyGuard and add nonReentrant to the function |
| FAIL | setWhitelistRoot() changes protocol state/parameters but emits no event (`src/NFTMinter.sol:46`) | Emit an event in setWhitelistRoot() with the old and new values |
| FAIL | Ownable used without Ownable2Step (single-step ownership transfer) (`src/MintPass.sol:5`) | Inherit Ownable2Step instead of Ownable |
| FAIL | Contracts hold user funds (withdraw()) but have no pause mechanism (`src/MintPass.sol:46`) | Add OpenZeppelin Pausable with whenNotPaused on fund-moving functions and an guarded pause() |
| PASS | No raw ERC20 transfer/approve calls without SafeERC20 | — |
| PASS | No storage writes after .call{value:} | — |
| PASS | All .call results checked | — |
| PASS | Constructor/setter address parameters are checked or not stored | — |
| PASS | No Chainlink latestRoundData/latestAnswer usage | — |
| PASS | Sensitive functions carry access control | — |
| PASS | No proxy/upgradeable pattern detected — skipping upgrade checks | — |

## 7. Deployment

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | forge build fails: Error (6275): Source "@openzeppelin/contracts/token/ERC20/ERC20.sol" not found: File not found. Searched the following locations: "/projects/sandbox/calibration/forefy/cases/autonomous-audit/case-010/solo/cdsecurity/project". (`src/MintPass.sol:4`) | Fix the compile error so a clean checkout builds |
| FAIL | forge build fails: Error (6275): Source "@openzeppelin/contracts/access/Ownable.sol" not found: File not found. Searched the following locations: "/projects/sandbox/calibration/forefy/cases/autonomous-audit/case-010/solo/cdsecurity/project". (`src/MintPass.sol:5`) | Fix the compile error so a clean checkout builds |
| FAIL | forge build fails: Error (6275): Source "@openzeppelin/contracts/token/ERC721/ERC721.sol" not found: File not found. Searched the following locations: "/projects/sandbox/calibration/forefy/cases/autonomous-audit/case-010/solo/cdsecurity/project". (`src/NFTMinter.sol:4`) | Fix the compile error so a clean checkout builds |
| FAIL | forge test found no tests (0/0 passed) (`test/`) | Add a test suite that passes on a clean checkout |
| FAIL | No deploy scripts (script/Deploy*, scripts/deploy*, deploy/, ignition/) (`script/`) | Create script/Deploy.s.sol with the deployment and wiring steps |
| FAIL | No contract verification setup (--verify/etherscan/blockscout/sourcify) | Add an [etherscan] section to foundry.toml and use --verify in deploy scripts |
| FAIL | No README.md with install/build/test instructions (`README.md`) | Create README.md with forge install / build / test commands |
| FAIL | No deployment documentation (networks, parameters, multisig setup) | Document deployment procedure and constructor parameters in README or docs/ |
| FAIL | Working tree is not a git repository, so cleanliness and the audited commit cannot be checked | Commit the code and give auditors a commit hash |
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
| 5. Dependencies | 90/100 |
| 6. Best Practices | 62/100 |
| 7. Deployment | 0/100 |
| 8. Project Docs | 0/100 |
| **Overall** | **29/100 — Not Ready** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Fix the compile error so a clean checkout builds | src/MintPass.sol:4 |
| 2 | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) | test/ |
| 3 | Write a README architecture section (contracts, roles, flows, diagram) | project root |
| 4 | Add tests for zero address, zero amount and type(uint256).max inputs | test/ |
| 5 | Create SECURITY.md with admin roles, trust boundaries, known risks | project root |

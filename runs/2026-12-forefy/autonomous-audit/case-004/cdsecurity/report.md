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

# Audit Readiness Report — autonomous-audit/case-004

| Project | Framework | Scope |
|---|---|---|
| autonomous-audit/case-004 (`src/`) | None detected (no foundry.toml / hardhat.config); checked with Foundry defaults | 2 files, 151 lines: `src/EscrowVault.sol`, `src/FeeCollector.sol` |

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 0% (estimated: forge coverage failed to compile the project) — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | No test file imports or references EscrowVault.sol (no test/ directory exists) (`src/EscrowVault.sol`) | Create test/EscrowVault.t.sol with unit tests |
| FAIL | No test file imports or references FeeCollector.sol (no test/ directory exists) (`src/FeeCollector.sol`) | Create test/FeeCollector.t.sol with unit tests |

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
| FAIL | deposit() missing @notice and @param tags (`src/EscrowVault.sol:32`) | Add /// @notice and /// @param above the function |
| FAIL | withdrawTo() missing @notice and @param tags (`src/EscrowVault.sol:39`) | Add /// @notice and /// @param above the function |
| FAIL | cancel() missing @notice and @param tags (`src/EscrowVault.sol:53`) | Add /// @notice and /// @param above the function |
| FAIL | updateRecipient() missing @notice and @param tags (`src/EscrowVault.sol:62`) | Add /// @notice and /// @param above the function |
| FAIL | getBalance() missing @notice and @param tags (`src/EscrowVault.sol:69`) | Add /// @notice and /// @param above the function |
| FAIL | getFee() missing @notice and @param tags (`src/EscrowVault.sol:73`) | Add /// @notice and /// @param above the function |
| FAIL | transferAdmin() missing @notice and @param tags (`src/FeeCollector.sol:34`) | Add /// @notice and /// @param above the function |
| FAIL | setFeeTier() missing @notice and @param tags (`src/FeeCollector.sol:40`) | Add /// @notice and /// @param above the function |
| FAIL | setDepositorTier() missing @notice and @param tags (`src/FeeCollector.sol:47`) | Add /// @notice and /// @param above the function |
| FAIL | collectFee() missing @notice and @param tags (`src/FeeCollector.sol:54`) | Add /// @notice and /// @param above the function |
| FAIL | 2 more public/external functions without NatSpec (first 10 listed) | Add NatSpec to every public/external function |
| FAIL | contract EscrowVault has no @title/@notice (`src/EscrowVault.sol:6`) | Add /// @title EscrowVault and /// @notice above the contract |
| FAIL | contract FeeCollector has no @title/@notice (`src/FeeCollector.sol:4`) | Add /// @title FeeCollector and /// @notice above the contract |
| FAIL | collectFee() has named return 'fee' but no @return tag (`src/FeeCollector.sol:54`) | Add /// @return fee above the function |
| PASS | 0/25 documentable elements have NatSpec (12 functions, 2 contracts/interfaces, 9 events, 2 public vars); @notice 0, @title 0, @param 0, @return 0 | — |
| PASS | No @param tags to check | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | console.sol import or console.log in production code (`=== P4 c3 commented code ===`) | Remove import and all console.log calls |
| FAIL | Floating pragma ^0.8.0 in 2/2 files allows untested compiler versions (`src/EscrowVault.sol:2`) | Change to pragma solidity 0.8.0 (or the exact tested version) in all source files |
| FAIL | Test imports (forge-std/Test) in source | Move test helpers out of src/ |
| FAIL | Mixed error handling: 7 require() and 6 custom error declarations/usages | Convert require() strings to custom errors consistently |
| PASS | No TODO/FIXME/HACK/XXX | — |
| PASS | Single pragma across files: ^0.8.0 | — |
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
| FAIL | withdrawTo() writes storage (lines 45) after the external .call at line 43 (`src/EscrowVault.sol:43`) | Move all state updates before the external call (checks-effects-interactions) |
| FAIL | withdrawTo() is external and sends ETH with .call{value:} but has no nonReentrant modifier (`src/EscrowVault.sol:39`) | Inherit ReentrancyGuard and add nonReentrant to the function |
| FAIL | withdrawFees() is external and sends ETH with .call{value:} but has no nonReentrant modifier (`src/FeeCollector.sol:66`) | Inherit ReentrancyGuard and add nonReentrant to the function |
| FAIL | constructor() stores address parameter "_feeCollector" without a zero-address check (`src/EscrowVault.sol:28`) | Add if (_feeCollector == address(0)) revert ZeroAddress(); |
| FAIL | Contracts hold user funds (deposit(), setDepositorTier(), withdrawFees(), withdrawTo()) but have no pause mechanism (`src/EscrowVault.sol:32`) | Add OpenZeppelin Pausable with whenNotPaused on fund-moving functions and an guarded pause() |
| PASS | No raw ERC20 transfer/approve calls without SafeERC20 | — |
| PASS | All .call results checked | — |
| PASS | Privileged parameter-changing functions emit events | — |
| PASS | No OpenZeppelin Ownable (or Ownable2Step used) | — |
| PASS | No Chainlink latestRoundData/latestAnswer usage | — |
| PASS | Sensitive functions carry access control | — |
| PASS | No proxy/upgradeable pattern detected — skipping upgrade checks | — |

## 7. Deployment

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | forge build fails: Error (7398): Explicit type conversion not allowed from non-payable "address" to "contract FeeCollector", which has a payable fallback function. (`src/EscrowVault.sol:29`) | Fix the compile error so a clean checkout builds |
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
| 4. Code Hygiene | 60/100 |
| 5. Dependencies | 100/100 |
| 6. Best Practices | 52/100 |
| 7. Deployment | 0/100 |
| 8. Project Docs | 0/100 |
| **Overall** | **28/100 — Not Ready** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Fix the compile error so a clean checkout builds | src/EscrowVault.sol:29 |
| 2 | Add assertions to every test (assertEq, vm.expectRevert, vm.expectEmit) | test/ |
| 3 | Write a README architecture section (contracts, roles, flows, diagram) | project root |
| 4 | Add tests for zero address, zero amount and type(uint256).max inputs | test/ |
| 5 | Create SECURITY.md with admin roles, trust boundaries, known risks | project root |

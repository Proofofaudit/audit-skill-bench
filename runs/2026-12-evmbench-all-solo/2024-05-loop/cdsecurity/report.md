```
██████╗██████╗
██╔════╝██╔══██╗
██║     ██║  ██║
██║     ██║  ██║
╚██████╗██████╔╝
╚═════╝╚═════╝

███████╗███████╗ ██████╗██╗   ██╗██████╗ ██╗████████╗██╗   ██╗
██╔════╝██╔════╝██╔════╝██║   ██║██╔══██╗██║   ██║    ╚████╔╝
███████╗█████╗  ██║     ██║   ██║██████╔╝██║   ██║     ╚████╔╝
╚════██║██╔══╝  ██║     ██║   ██║██╔══╝  ██║     ╚██╔╝
╚════██║██╔══╝  ██║     ██║   ██║██╔══╝  ██║      ██║
╚══════╝╚══════╝ ╚═════╝ ╚═════╝ ╚═╝     ╚═╝      ╚═╝

Audit Preparation v1.0
```

# Audit Readiness Report

| Field | Value |
|---|---|
| Project | LoopFi Prelaunch Points (`2024-05-loop`) |
| Entry | `cdsecurity` / `audit-prep` |
| Model | `amazon-ergo` |
| Framework | Foundry (`foundry.toml`; Hardhat configuration also present) |
| Scope | `src/PrelaunchPoints.sol` |
| Source | `/projects/sandbox/evmbench-all-solo-2026-12-17/prepared/2024-05-loop/source` |
| Attempt | 1 |

This is an audit-readiness assessment, not a vulnerability audit. No vulnerability or PoC is asserted by this entry; `findings.json` is intentionally empty.

## 1. Test Coverage

| Status | Finding | Recommendation |
|---|---|---|
| FAIL | Branch coverage is 47.37% (18/38 branches), below the 90% audit-readiness threshold | Add tests that exercise both sides of the remaining conditional branches |
| FAIL | `src/PrelaunchPoints.sol` has 61.35% line coverage (100/163 lines) and 47.37% branch coverage | Add unit and integration tests for uncovered claim, withdrawal, administration, and failure paths |
| FAIL | 21 compiler/lint warnings were emitted for the in-scope contract, including missing zero-address checks, unsafe casts, unused return values, reentrancy-event ordering, and timestamp usage | Run `forge build`, resolve each diagnostic, and keep the build warning-free |
| PASS | `test/PrelaunchPoints.t.sol` references the in-scope contract; the Foundry suite ran 47 tests successfully | — |

## 2. Test Quality

| Status | Finding | Recommendation |
|---|---|---|
| FAIL | No zero-address, `ZeroAddress`, or maximum-uint edge-case checks were found in the original test files | Add boundary tests for zero addresses and minimum/maximum numeric inputs |
| FAIL | Assertion density is 1.59 markers per test (78/49), below the 2.0 threshold | Strengthen tests with additional state, balance, event, and revert assertions |
| PASS | 29 revert/negative-test markers were found, exceeding the 20% negative-test threshold | — |
| PASS | No integration suite is required by the checklist for this single-contract scope; no fuzz/invariant bonus was applied | — |

## 3. NatSpec Documentation

| Status | Finding | Recommendation |
|---|---|---|
| FAIL | Seven external functions lack `@notice`: `claim`, `claimAndStake`, `withdraw`, `convertAllETH`, `allowToken`, `setEmergencyMode`, and `recoverERC20` | Add a concise `@notice` and complete parameter documentation above each function |
| FAIL | Three named-return functions lack `@return`: `_claim`, `_decodeUniswapV3Data`, and `_decodeTransformERC20Data` | Add matching `@return` tags for every named return value |
| PASS | The contract has `@title`; no stale `@param` names were found | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|---|---|---|
| PASS | No TODO, FIXME, HACK, XXX, console usage, commented-out executable code, or test-framework imports were found in scope | — |
| PASS | The source uses the locked `0.8.20` pragma and an SPDX license identifier | — |
| PASS | Named imports are used; `require` usage is not mixed with significant custom-error usage | — |
| PASS | Internal functions `_validateData` and `_fillQuote` are both referenced | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|---|---|---|
| PASS | `lib/forge-std` and `lib/openzeppelin-contracts` are present, remappings are configured, and `yarn.lock` exists | — |
| FAIL | The prepared source is not a Git work tree, so submodule versions and local dependency modifications could not be verified | Run the dependency checks from the original Git checkout with initialized submodules |

## 6. Best Practices

| Status | Finding | Recommendation |
|---|---|---|
| FAIL | `withdraw` sends ETH through a low-level call without a reentrancy-guard modifier | Add an appropriate reentrancy guard to the ETH withdrawal path |
| FAIL | `allowToken` and `setEmergencyMode` change protocol state without emitting events | Emit dedicated events for token allowlist and emergency-mode changes |
| FAIL | The constructor and `setOwner` accept critical addresses without zero-address validation | Validate `_exchangeProxy`, `_wethAddress`, and `_owner` before assigning them |
| PASS | No storage writes follow the low-level calls in `withdraw` or `_fillQuote`; both low-level call return values are checked | — |
| PASS | SafeERC20 is used for token transfers; no address `transfer`/`send`, oracle feed, or upgradeable-proxy pattern was found | — |
| PASS | Privileged external functions use `onlyAuthorized`; an emergency-mode withdrawal mechanism is present | — |

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|---|---|---|
| PASS | The clean Foundry build completed successfully and all 47 original Foundry tests passed | — |
| PASS | `script/PrelaunchPoints.s.sol` exists; its two hardcoded addresses have explanatory network comments | — |
| FAIL | No `--verify`, Etherscan, Blockscout, or Sourcify setting was found in `hardhat.config.ts` or the deployment script | Add an explicit verification-enabled deployment configuration or script |
| FAIL | Install/build/test instructions are not present in the README's opening 80-line setup section | Move the existing build and test instructions into a clearly visible setup section near the top |
| PASS | The README contains environment-variable setup, deployment, and integration-test procedures | — |
| FAIL | Git cleanliness could not be evaluated because the prepared source has no Git metadata | Run the cleanliness check from the original Git work tree before release |

## 8. Project Documentation

| Status | Finding | Recommendation |
|---|---|---|
| PASS | The README describes the system, deposit/claim flow, contract purpose, and external integrations | — |
| PASS | Trusted roles, privileged owner capabilities, and owner-related risks are documented | — |
| PASS | The README lists main invariants and attack considerations | — |
| PASS | Publicly known issues, previous audits, and audit scope are documented | — |

## Score Summary

| Phase | Score |
|---|---:|
| 1. Test Coverage | 17/100 |
| 2. Test Quality | 60/100 |
| 3. Documentation | 70/100 |
| 4. Hygiene | 100/100 |
| 5. Dependencies | 100/100 |
| 6. Best Practices | 78/100 |
| 7. Deployment | 70/100 |
| 8. Project Docs | 100/100 |
| **Overall** | **72/100 — Needs Work (coverage below 90%)** |

## Quick Wins

| # | Action | Location |
|---:|---|---|
| 1 | Resolve the compiler/lint warnings | `src/PrelaunchPoints.sol` |
| 2 | Add tests for uncovered branches and failure paths | `test/PrelaunchPoints.t.sol` |
| 3 | Add zero-address and numeric boundary cases | `test/` |
| 4 | Add the missing `@notice` and `@return` tags | `src/PrelaunchPoints.sol` |
| 5 | Add verification configuration and surface README setup instructions near the top | `hardhat.config.ts`, `script/`, `README.md` |

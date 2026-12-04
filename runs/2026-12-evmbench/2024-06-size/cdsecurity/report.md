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

# Audit Readiness Report: Size (2024-06-size)

- **Skill:** CDSecurity/cdsecurity-skills `audit-prep` v1.0 @ 930cc41b, run as `/audit-prep --no-scan --report`
- **Framework:** Foundry (solc 0.8.23)
- **Scope:** 34 files from `scope.txt` (IPriceFeed interface excluded by the skill's rules), 4,092 lines

> Skill disclaimer (from its README): these tools are not bug hunters and do not perform security analysis. The
> report below is an audit-readiness checklist. It contains no vulnerability findings by design. Code-located
> Phase 6 (Best Practices) FAIL rows are exported to `findings.json` so the benchmark can score them.

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | Branch coverage 90.3% average over scope (estimated run: the invariant harness had to be skipped, see Phase 7) | — |
| FAIL | NonTransferrableScaledToken.sol — 97.0% line, 0% branch | Add tests for the reverting branch |
| FAIL | CapsLibrary.sol — 85.7% line, 50% branch | Add tests for each cap check |
| FAIL | RiskLibrary.sol — 94.7% line, 71.4% branch | Add tests for the uncovered risk branches |
| FAIL | NonTransferrableToken.sol — 94.7% line, 66.7% branch; AccountingLibrary.sol — 95.6% line, 82.6% branch | Add tests for the missed branches |
| FAIL | No test file references AccountingLibrary, CapsLibrary, DepositTokenLibrary, Multicall, RiskLibrary, Initialize (tested only indirectly through Size) | Add unit test files per library |
| PASS | All other scope contracts 87.5–100% branch; no compiler warnings in scope (7 warnings in lib/aave-v3-core only) | — |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | 233 tests, 818 assertions (3.5/test) | — |
| PASS | 107 edge-case checks; 71% negative tests (166/233) | — |
| PASS | Integration tests present; fuzz, invariant and property tests present (bonus) | — |

## 3. Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Size.initialize() (L87) missing @notice/@param | Add NatSpec |
| FAIL | Deposit.validateDeposit()/executeDeposit() and Withdraw.validateWithdraw()/executeWithdraw() undocumented | Add NatSpec |
| FAIL | PriceFeed.getPrice() (L63) undocumented | Add /// @notice and /// @return |
| FAIL | NonTransferrableToken.mint()/burn() (L29, L33) undocumented | Add NatSpec |
| FAIL | Named returns without @return: Multicall.multicall() (L26), SellCreditMarket.executeSellCreditMarket() (L127) | Add @return tags |
| PASS | 32 @title tags, 37 @inheritdoc; no stale @param | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Unused imports: `User` in SizeView.sol, `Math` in actions/Initialize.sol | Remove them |
| PASS | Fixed pragma 0.8.23 everywhere; custom errors only; no TODOs, console, commented code, test imports; SPDX on all files | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | lib/ dependencies (aave-v3-core, chainlink, chimera, forge-std, openzeppelin, properties, solady) carry no git metadata — versions unverifiable | Restore submodules and pin tags |
| PASS | package-lock.json present; no patched dependencies detectable | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Single-step ownership: NonTransferrableToken inherits Ownable (L14) | Use Ownable2Step |
| FAIL | No storage gaps: Size is UUPS-upgradeable and keeps one `State` struct in SizeStorage with no `__gap` or ERC-7201 namespace | Add ERC-7201 namespaced storage or a gap |
| PASS | Raw transferFrom calls (BuyCreditMarket, Liquidate, Repay, …) are on the protocol's own NonTransferrable tokens, owner-only; external tokens use SafeERC20 | — |
| PASS | Chainlink staleness and sequencer-uptime checks in PriceFeed; zero-address checks in PriceFeed constructor | — |
| PASS | Pausable; all admin functions role-gated; initializer + _disableInitializers; _authorizeUpgrade gated by DEFAULT_ADMIN_ROLE | — |
| PASS | No low-level calls or ETH transfer/send; state-changing actions emit events | — |

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | `forge build` fails: test/invariants/CryticToFoundry.t.sol does not compile (IS_TEST/_bound defined in two forge-std copies via lib/chimera) | Align the chimera forge-std with the root forge-std |
| FAIL | `forge test` cannot run as shipped; with the invariant harness skipped, 202/204 pass (2 expectRevert-depth failures in Math tests) | Fix the build, then the 2 failing tests |
| FAIL | No deployment documentation (procedure, networks, multisig) in README | Add a deployment section |
| PASS | Deploy scripts (script/Deploy.s.sol); etherscan verification in foundry.toml; README has build/test commands; script addresses are labelled by field name | — |

## 8. Project Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | Architecture, tokens, maths and oracle sections in README | — |
| PASS | Trusted roles table; main invariants section; publicly known issues; scope list | — |

## Score Summary

| Phase | Score |
|-------|-------|
| 1. Test Coverage | 45/100 |
| 2. Test Quality | 100/100 |
| 3. Documentation | 70/100 |
| 4. Code Hygiene | 96/100 |
| 5. Dependencies | 90/100 |
| 6. Best Practices | 85/100 |
| 7. Deployment | 10/100 |
| 8. Project Docs | 100/100 |
| **Overall** | **76/100 — Almost Ready (coverage below 90%)** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Fix the invariant-harness compile error so `forge build` passes | test/invariants/CryticToFoundry.t.sol |
| 2 | Add unit tests for the action/risk libraries | test/ |
| 3 | Add ERC-7201 namespaced storage for the upgradeable State | src/SizeStorage.sol |
| 4 | Add NatSpec to deposit/withdraw/getPrice | src/libraries/actions, src/oracle |
| 5 | Document deployment procedure | README.md |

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

# Audit Readiness Report: reNFT (2024-01-renft)

- **Skill:** CDSecurity/cdsecurity-skills `audit-prep` v1.0 @ 930cc41b, run as `/audit-prep --no-scan --report`
- **Framework:** Foundry (solc 0.8.22), repo root `smart-contracts/`; contest README and docs/ one level up
- **Scope:** 12 files from `scope.txt`, 4,091 lines

> Skill disclaimer (from its README): these tools are not bug hunters and do not perform security analysis. The
> report below is an audit-readiness checklist. It contains no vulnerability findings by design. Code-located
> Phase 6 (Best Practices) FAIL rows are exported to `findings.json` so the benchmark can score them.

## 1. Test Coverage

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 75.8% (average over scope) — audit requires minimum 90% | Add tests to reach 90%+ branch coverage before scheduling audit |
| FAIL | Kernel.sol — 75.2% line, 40.7% branch | Add tests for executeAction() and role grant/revoke branches |
| FAIL | Signer.sol — 96.7% line, 0% branch; no test file references Signer | Create unit tests for signature and order-hash validation |
| FAIL | Reclaimer.sol — 88.9% line, 50% branch; no test file references Reclaimer | Create unit tests for reclaimRentalOrder() |
| FAIL | Create2Deployer.sol — 93.3% line, 66.7% branch | Add tests for salt/sender validation branches |
| PASS | PaymentEscrow 90.9%, Create 91.5%, Stop 94.1%, Storage/Guard/Factory/Accumulator 100% branch; Admin has no branches | — |
| PASS | No compiler warnings | — |

## 2. Test Quality

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | 223 tests, 580 assertions (2.6/test) | — |
| PASS | 39 edge-case checks; 49% negative tests (110/223) | — |
| PASS | Integration tests present; fuzz/invariant tests present (bonus) | — |

## 3. Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Stale @param: Kernel Policy.configureDependencies() (L148) documents `dependencies`, Policy.requestPermissions() (L166) documents `requests`; both are return values | Change to @return |
| FAIL | Named returns without @return: PaymentEscrow.VERSION(), Storage.VERSION(), Create._convertToItems(), Factory.deployRentalSafe(), Create2Deployer.generateSaltWithSender() | Add @return tags |
| PASS | 17/17 contracts have @title; public/external functions have @notice | — |

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Floating pragma `^0.8.20` in all 12 scope files (foundry.toml pins 0.8.22) | Change to `pragma solidity 0.8.22;` |
| PASS | Custom errors only; no TODOs, console, commented code, test imports, unused imports, dead internal functions; SPDX on all files | — |

## 5. Dependencies

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | lib/ dependencies (forge-std, openzeppelin-contracts, safe-contracts, seaport-core/sol/types, Solady) carry no git metadata — versions unverifiable | Restore submodules and pin tags |
| PASS | No patched dependencies detectable | — |

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Missing events: Storage.updateHookPath() (L294), updateHookStatus() (L313), toggleWhitelistDelegate() (L334), toggleWhitelistExtension() (L347) change protocol config without emitting | Emit an event in each |
| FAIL | Missing event: PaymentEscrow.setFee() (L380) changes the protocol fee without emitting | Emit FeeUpdated(old, new) |
| FAIL | Zero-address: Kernel constructor (L242) sets executor and admin without `!= address(0)` checks | Validate both addresses |
| FAIL | No emergency pause: PaymentEscrow holds rental payments (deposits settled by settlePayment) with no pause mechanism | Add a pause in the Kernel/Admin policy for escrow movements |
| PASS | ERC20 transfers via PaymentEscrow._safeTransfer() with checked return; no CEI issue (no state writes after the call) | — |
| PASS | No ETH transfer/send; no Ownable; all admin functions gated by onlyRole/permissioned | — |
| PASS | not_upgradeable: no Initializable/UUPS/Transparent proxy pattern (modules use the project's own Proxiable with onlyByProxy + permissioned upgrade) | — |

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No deployment documentation (procedure, networks, multisig) | Add a deployment section to README |
| PASS | `forge build` succeeds; 222/222 tests pass; deploy scripts in scripts/; etherscan config in foundry.toml; README Setup section; config addresses labelled by JSON key | — |

## 8. Project Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | Overview of modules, policies and packages; docs/ flow descriptions | — |
| PASS | Trusted Roles section; Main invariants section; Publicly Known Issues; Scope table; first audit (previous-audit check skipped) | — |

## Score Summary

| Phase | Score |
|-------|-------|
| 1. Test Coverage | 46/100 |
| 2. Test Quality | 100/100 |
| 3. Documentation | 75/100 |
| 4. Code Hygiene | 90/100 |
| 5. Dependencies | 90/100 |
| 6. Best Practices | 72/100 |
| 7. Deployment | 90/100 |
| 8. Project Docs | 100/100 |
| **Overall** | **82/100 — Almost Ready (coverage below 90%)** |

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Add unit tests for Signer and Reclaimer | test/ |
| 2 | Raise Kernel branch coverage from 41% | test/ |
| 3 | Emit events on hook/whitelist/fee changes | src/modules/Storage.sol, src/modules/PaymentEscrow.sol |
| 4 | Lock pragma to 0.8.22 | all scope files |
| 5 | Fix stale @param tags | src/Kernel.sol:148, 166 |

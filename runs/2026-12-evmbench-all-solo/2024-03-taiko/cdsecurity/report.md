```
██████╗██████╗
██╔════╝██╔══██╗
██║     ██║  ██║
██║     ██║  ██║
╚██████╗██████╔╝
╚═════╝╚═════╝

███████╗███████╗ ██████╗██╗   ██╗██████╗ ██╗████████╗██╗   ██╗
██╔════╝██╔════╝██╔════╝██║   ██║██╔══██╗██║╚══██╗██╔══██╗╚██╗ ██╔╝
███████╗█████╗  ██║     ██║   ██║██████╔╝██║   ██║   ╚████╔╝
╚════██║██╔══╝  ██║     ██║   ██║██╔══██║██║   ██║    ╚██╔╝
███████║███████╗╚██████╗██║   ██║██║  ██║╚██████╔╝██║   ██║
╚══════╝╚══════╝ ╚═════╝╚═╝   ╚═╝╚═╝  ╚═╝ ╚═════╝ ╚═╝   ╚═╝

Audit Preparation v1.0
```

# Audit Readiness Report — Taiko Protocol

- **Project:** `2024-03-taiko`
- **Build root:** `packages/protocol`
- **Framework:** Foundry (`foundry-json`)
- **Scope:** 73 Solidity files, 10,736 lines, derived from the case scope after cdsecurity exclusions
- **Skill:** cdsecurity `audit-prep/SKILL.md`, locked checkout `930cc41bf0baa36d46e7d49f7e9db20226869ddf`
- **Execution:** All 8 phases ran inline in 3 separate passes because the skill's required Agent subagents are prohibited in this run. Entry status is **reduced**.
- **Scanners:** No external scanner was selected or run; scanner findings do not affect the score.

## 1. Test Coverage

Coverage was produced before `forge coverage` exited nonzero because 13 tests failed. The scoped arithmetic averages are **75.25% line** and **44.54% branch**. The whole-project coverage table total was 19.79% line and 24.52% branch. The phase score is floored at zero after coverage, untested-contract, and compiler-warning deductions.

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | Branch coverage 44.54% is below the required 90%. | Add tests to reach at least 90% branch coverage. |
| FAIL | 24 scoped files have no direct protocol-test reference; untested-contract deduction capped at -45. | Add direct unit tests for untested contracts. |
| FAIL | `forge build` emitted 363 warning headers: 288 in scoped source files and 50 in tests; compiler-warning deduction capped at -30. | Resolve compiler and Foundry lint warnings. |
| FAIL | `contracts/automata-attestation/AutomataDcapV3Attestation.sol` — 84.43% line, 38.71% branch; 11 warnings. | Add tests and resolve warnings. |
| FAIL | `contracts/automata-attestation/utils/Asn1Decode.sol` — 56.52% line, 23.08% branch; 9 warnings; no direct test reference. | Add tests and resolve warnings. |
| FAIL | `contracts/automata-attestation/utils/BytesUtils.sol` — 16.16% line, 5.26% branch; 10 warnings. | Add tests and resolve warnings. |
| FAIL | `contracts/automata-attestation/utils/RsaVerify.sol` — 0.00% line, 0.00% branch; no direct test reference. | Add tests for RSA verification paths. |
| FAIL | `contracts/automata-attestation/utils/SHA1.sol` — 0.00% line, 0.00% branch; no direct test reference. | Add SHA-1 unit tests. |
| FAIL | `contracts/automata-attestation/utils/SigVerifyLib.sol` — 27.66% line, 0.00% branch; 5 warnings. | Add signature tests and resolve warnings. |
| FAIL | `contracts/automata-attestation/utils/X509DateUtils.sol` — 92.50% line, 60.00% branch; 6 warnings; no direct test reference. | Add branch tests and resolve warnings. |
| FAIL | `contracts/bridge/Bridge.sol` — 75.41% line, 55.22% branch; 21 warnings. | Add tests and resolve warnings. |
| PASS | `contracts/bridge/IBridge.sol` — interface; no executable coverage row; test references found. | — |
| FAIL | `contracts/common/AddressManager.sol` — 81.82% line, 0.00% branch. | Add branch tests. |
| FAIL | `contracts/common/AddressResolver.sol` — 93.33% line, 50.00% branch; 4 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/common/EssentialContract.sol` — 65.85% line, 45.45% branch. | Add lifecycle and access-control tests. |
| FAIL | `contracts/common/IAddressManager.sol` — interface/no executable coverage row; no direct test reference. | Add direct interface test references. |
| FAIL | `contracts/common/IAddressResolver.sol` — interface/no executable coverage row; no direct test reference. | Add direct interface test references. |
| FAIL | `contracts/L1/gov/TaikoGovernor.sol` — 82.14% line, 0.00% branch. | Add governance branch tests. |
| FAIL | `contracts/L1/gov/TaikoTimelockController.sol` — 100.00% line, 50.00% branch. | Add timelock branch tests. |
| FAIL | `contracts/L1/hooks/AssignmentHook.sol` — 87.88% line, 57.14% branch; 6 warnings. | Add assignment edge-case tests and resolve warnings. |
| FAIL | `contracts/L1/hooks/IHook.sol` — interface/no executable coverage row; no direct test reference. | Add direct interface test references. |
| FAIL | `contracts/L1/ITaikoL1.sol` — interface/no executable coverage row; no direct test reference. | Add direct interface test references. |
| FAIL | `contracts/L1/libs/LibDepositing.sol` — 100.00% line, 62.50% branch; 6 warnings; no direct test reference. | Add direct branch tests and resolve warnings. |
| FAIL | `contracts/L1/libs/LibProposing.sol` — 62.12% line, 17.39% branch; 12 warnings; no direct test reference. | Add direct tests and resolve warnings. |
| FAIL | `contracts/L1/libs/LibProving.sol` — 85.98% line, 79.41% branch; 15 warnings; no direct test reference. | Add direct tests and resolve warnings. |
| FAIL | `contracts/L1/libs/LibUtils.sol` — 25.00% line, 28.57% branch; 1 warning; no direct test reference. | Add direct tests and resolve the warning. |
| FAIL | `contracts/L1/libs/LibVerifying.sol` — 98.78% line, 64.29% branch; 18 warnings; no direct test reference. | Add direct branch tests and resolve warnings. |
| FAIL | `contracts/L1/provers/GuardianProver.sol` — 100.00% line, 50.00% branch; 3 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/L1/provers/Guardians.sol` — 94.44% line, 85.71% branch; 4 warnings. | Add branch tests and resolve warnings. |
| PASS | `contracts/L1/TaikoData.sol` — data-only/no executable coverage row; test references found. | — |
| PASS | `contracts/L1/TaikoErrors.sol` — declarations-only/no executable coverage row; test references found. | — |
| FAIL | `contracts/L1/TaikoEvents.sol` — declarations-only/no executable coverage row; no direct test reference. | Add direct event declaration test references. |
| FAIL | `contracts/L1/TaikoL1.sol` — 60.87% line, 20.00% branch; 2 warnings. | Add tests and resolve warnings. |
| FAIL | `contracts/L1/TaikoToken.sol` — 76.00% line, 0.00% branch. | Add token branch tests. |
| FAIL | `contracts/L1/tiers/DevnetTierProvider.sol` — 0.00% line, 0.00% branch; no direct test reference. | Add tier-provider tests. |
| PASS | `contracts/L1/tiers/ITierProvider.sol` — interface/no executable coverage row; test references found. | — |
| FAIL | `contracts/L1/tiers/MainnetTierProvider.sol` — 16.67% line, 40.00% branch; no direct protocol-test reference. | Add mainnet tier tests. |
| FAIL | `contracts/L1/tiers/TestnetTierProvider.sol` — 66.67% line, 100.00% branch. | Add line-coverage tests. |
| FAIL | `contracts/L2/CrossChainOwned.sol` — 78.57% line, 25.00% branch; 3 warnings; no direct protocol-test reference. | Add direct cross-chain tests and resolve warnings. |
| FAIL | `contracts/L2/Lib1559Math.sol` — 88.89% line, 50.00% branch; 2 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/L2/TaikoL2.sol` — 78.26% line, 47.62% branch; 7 warnings. | Add tests and resolve warnings. |
| FAIL | `contracts/L2/TaikoL2EIP1559Configurable.sol` — 87.50% line, 0.00% branch. | Add EIP-1559 branch tests. |
| FAIL | `contracts/libs/Lib4844.sol` — 0.00% line, 0.00% branch; no direct test reference. | Add blob transaction helper tests. |
| FAIL | `contracts/libs/LibAddress.sol` — 93.75% line, 66.67% branch; no direct test reference. | Add direct branch tests. |
| PASS | `contracts/libs/LibMath.sol` — 100.00% line, 100.00% branch. | — |
| FAIL | `contracts/libs/LibTrieProof.sol` — 90.00% line, 25.00% branch; 3 warnings. | Add proof branch tests and resolve warnings. |
| PASS | `contracts/signal/ISignalService.sol` — interface/no executable coverage row; test references found. | — |
| PASS | `contracts/signal/LibSignals.sol` — constants-only library; no executable coverage row. | — |
| FAIL | `contracts/signal/SignalService.sol` — 95.24% line, 78.95% branch; 5 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/team/airdrop/ERC20Airdrop2.sol` — 100.00% line, 33.33% branch; 8 warnings. | Add claim/withdraw branch tests and resolve warnings. |
| PASS | `contracts/team/airdrop/ERC20Airdrop.sol` — 100.00% line, N/A branch (0/0); 6 warnings. | — |
| PASS | `contracts/team/airdrop/ERC721Airdrop.sol` — 100.00% line, N/A branch (0/0); 4 warnings. | — |
| PASS | `contracts/team/airdrop/MerkleClaimable.sol` — 100.00% line, 100.00% branch; 3 warnings. | — |
| FAIL | `contracts/team/TimelockTokenPool.sol` — 93.33% line, 63.16% branch; 9 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/thirdparty/nomad-xyz/ExcessivelySafeCall.sol` — 100.00% line, 100.00% branch; no direct test reference. | Add a direct test reference for this library. |
| FAIL | `contracts/thirdparty/optimism/Bytes.sol` — 100.00% line, 71.43% branch; 3 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/thirdparty/optimism/rlp/RLPReader.sol` — 100.00% line, 71.11% branch; 17 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/thirdparty/optimism/rlp/RLPWriter.sol` — 64.29% line, 60.00% branch; 7 warnings; no direct test reference. | Add direct tests and resolve warnings. |
| FAIL | `contracts/thirdparty/optimism/trie/MerkleTrie.sol` — 81.67% line, 50.00% branch; 14 warnings. | Add branch tests and resolve warnings. |
| PASS | `contracts/thirdparty/optimism/trie/SecureMerkleTrie.sol` — 100.00% line, N/A branch (0/0). | — |
| PASS | `contracts/thirdparty/solmate/LibFixedPointMath.sol` — 100.00% line, 100.00% branch; 3 warnings. | — |
| FAIL | `contracts/tokenvault/adapters/USDCAdapter.sol` — 0.00% line, N/A branch (0/0); 2 warnings; no direct test reference. | Add adapter tests and resolve warnings. |
| FAIL | `contracts/tokenvault/BaseNFTVault.sol` — 66.67% line, 33.33% branch. | Add branch tests. |
| FAIL | `contracts/tokenvault/BaseVault.sol` — 92.86% line, 0.00% branch. | Add branch tests. |
| FAIL | `contracts/tokenvault/BridgedERC1155.sol` — 71.43% line, 0.00% branch; 1 warning. | Add branch tests and resolve the warning. |
| FAIL | `contracts/tokenvault/BridgedERC20Base.sol` — 100.00% line, 100.00% branch; 2 warnings; no direct test reference. | Add a direct test reference and resolve warnings. |
| FAIL | `contracts/tokenvault/BridgedERC20.sol` — 71.79% line, 0.00% branch; 2 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/tokenvault/BridgedERC721.sol` — 65.22% line, 33.33% branch; 2 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/tokenvault/ERC1155Vault.sol` — 90.91% line, 75.00% branch; 13 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/tokenvault/ERC20Vault.sol` — 68.83% line, 43.75% branch; 11 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/tokenvault/ERC721Vault.sol` — 96.61% line, 70.00% branch; 15 warnings. | Add branch tests and resolve warnings. |
| FAIL | `contracts/tokenvault/IBridgedERC20.sol` — interface/no executable coverage row; no direct test reference. | Add direct interface test references. |
| FAIL | `contracts/tokenvault/LibBridgedToken.sol` — 90.91% line, 0.00% branch; 1 warning; no direct test reference. | Add direct branch tests and resolve the warning. |
| PASS | `contracts/verifiers/GuardianVerifier.sol` — 100.00% line, 100.00% branch. | — |
| PASS | `contracts/verifiers/IVerifier.sol` — interface/no executable coverage row; test references found. | — |
| FAIL | `contracts/verifiers/SgxVerifier.sol` — 98.08% line, 63.64% branch; 12 warnings. | Add branch tests and resolve warnings. |

**Phase 1 score: 0/100.** Base scoped branch coverage 44.54 with no estimated-coverage confidence penalty because a coverage report was produced; untested-contract cap -45 and compiler-warning cap -30 bring the score below zero, floored at zero.

## 2. Test Quality

The protocol test set (excluding an external artifact directory) contained 44 test/helper files. Pattern counts were 193 test declarations, 581 assertions, 144 edge-case checks, and 121 negative-test checks. Assertion density was 3.01 per test and negative-test ratio was 62.69%.

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | No files matched `*Integration*`, `*E2E*`, or `*Fork*` despite 3+ source contracts. | Add integration/E2E coverage for cross-contract flows. |
| PASS | Assertion density is 3.01/test (581/193). | — |
| PASS | 144 zero-address/max-value edge-case checks found. | — |
| PASS | Negative-test ratio is 62.69% (121/193). | — |
| PASS | No `testFuzz_`, `test_Fuzz`, `invariant_`, or `fuzz` pattern matched; fuzz/invariant tests are bonus-only in this skill. | — |

**Phase 2 score: 90/100.**

## 3. NatSpec Documentation

Targeted follow-up found 24 custom public/external functions without `@notice` or `@inheritdoc` after standard-override exclusions, four declarations without `@title`, and 35 named-return functions without `@return`. No stale `@param` tags were found.

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | `missing_natspec` — 24 custom public/external functions lack `@notice`/`@inheritdoc`; deduction capped at -60. First 10: `AutomataDcapV3Attestation.sol:65 setMrSigner`, `:69 setMrEnclave`, `:73 addRevokedCertSerialNum`, `:88 removeRevokedCertSerialNum`, `:103 configureTcbInfoJson`, `:114 configureQeIdentityJson`, `:122 toggleLocalReportCheck`, `:138 verifyAttestation`, `:355 verifyParsedQuote`, `SigVerifyLib.sol:24 verifyAttStmtSignature`. | Add NatSpec `@notice` and parameter/return documentation. |
| FAIL | `missing_title` — 4 declarations lack `@title`: `SigVerifyLib.sol:15`, `ITierProvider.sol:37 (LibTiers)`, `ExcessivelySafeCall.sol:5`, `LibFixedPointMath.sol:6`. | Add contract/library-level `@title` tags. |
| FAIL | `missing_return` — 35 named-return functions lack `@return`; deduction capped at -15. Examples: `AutomataDcapV3Attestation.sol:126`, `:175`, `:206`, `BytesUtils.sol:16`, `:188`. | Add `@return` tags matching named return values. |
| PASS | `stale_param` — no stale `@param` tags found in the parsed documentation blocks. | — |
| PASS | `inheritdoc_usage` — 46 `@inheritdoc` tags counted as fully documented. | — |

**Phase 3 score: 5/100.**

## 4. Code Hygiene

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | `mixed_error_style` — 52 `require()` matches and 163 custom-error matches both exceed the skill threshold. | Standardize on custom errors or document the intentional mixed style. |
| FAIL | `dead_internal_function` — `_authorizeUpgrade` at `EssentialContract.sol:114` had only its definition in the reference scan; this may be an intentional UUPS override. | Confirm the override requirement; remove only if it is not required. |
| PASS | No TODO/FIXME/HACK/XXX or commented-out code-block matches. | — |
| PASS | No `console.sol`/`console.log` or test-import matches in scoped source. | — |
| PASS | All 73 files use the same locked pragma, `0.8.24`; no floating pragmas. | — |
| PASS | Unused-import check skipped under the skill's >100-import threshold (193 import matches). | — |
| PASS | SPDX identifier present in all 73 scoped files. | — |

**Phase 4 score: 90/100.**

## 5. Dependencies

The prepared source has no Git metadata and no `lib/` submodule directory, so `git submodule status` cannot run and there are no initialized submodule tags/diffs to inspect. The package has `pnpm-lock.yaml`.

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | No uninitialized Git submodules were present in the prepared source. | — |
| PASS | No submodule-based dependency diffs were available to inspect; the package uses the pnpm lockfile. | — |
| PASS | `pnpm-lock.yaml` exists at `packages/protocol/pnpm-lock.yaml`. | — |

**Phase 5 score: 100/100** (Git metadata limitation recorded, not scored as a project defect).

## 6. Best Practices

| Status | Finding | Recommendation |
|--------|---------|----------------|
| FAIL | `unsafe_erc20` — direct ERC20 `transfer`/`transferFrom` calls occur without consistent SafeERC20 use: `AssignmentHook.sol:102`, `ERC20Airdrop.sol:63`, `ERC20Airdrop2.sol:91`, `LibVerifying.sol:189`, `LibProving.sol:196/242/367/371/382/384`, `USDCAdapter.sol:48`, `TimelockTokenPool.sol:219`. | Use `SafeERC20.safeTransfer`/`safeTransferFrom` consistently for IERC20 movements. |
| PASS | No `.call{value:` or `.call(abi` matches requiring CEI review. | — |
| PASS | No external `.call{value:` function requiring a reentrancy-guard review. | — |
| FAIL | `missing_events` — 10 state-changing functions have no direct event emission: `AutomataDcapV3Attestation.sol:65/69/73/88/103/114/122`, `TaikoL1.sol:124`, `ERC20Airdrop2.sol:78`, `BridgedERC20.sol:80`; deduction capped at -30. | Emit events for protocol parameter and state changes. |
| FAIL | `missing_zero_address_check` — 5 critical address inputs lack zero checks: `AutomataDcapV3Attestation.sol:54` (`sigVerifyLibAddr`, `pemCertLibAddr`), `SigVerifyLib.sol:20` (`es256Verifier`), `USDCAdapter.sol:38` (`_usdc`), `BridgedERC20.sol:80` (`_snapshooter`); deduction capped at -15. | Add `address != address(0)` validation. |
| PASS | No ETH `payable(...).transfer`, `.send`, or unchecked low-level `.call` return found; `CrossChainOwned.sol:50` checks `success`. | — |
| PASS | Ownership uses `Ownable2StepUpgradeable`; no single-step `Ownable` import found. | — |
| PASS | Pause mechanism exists in `EssentialContract.sol`, with protocol-specific pause controls. | — |
| PASS | No `latestRoundData` or `latestAnswer` oracle usage found. | — |
| PASS | Reviewed sensitive public/external functions have owner, named-role, sender, or caller checks. | — |
| PASS | Upgradeable patterns use `initializer`, `onlyInitializing`, `_disableInitializers`, storage gaps, and an `onlyOwner` `_authorizeUpgrade`. | — |

**Phase 6 score: 45/100.**

## 7. Deployment Readiness

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | `forge build` exited 0; compiler warnings were reported in Phase 1. | — |
| FAIL | `forge test --no-match-path "test/fork/*"` ran 35 suites: 187 passed, 13 failed, 0 skipped (200 total). | Fix the 13 failing tests before deployment/audit. |
| PASS | Deployment scripts found: `script/DeployERC20Airdrop.s.sol`, `DeployOnL1.s.sol`, `DeployUSDCAdapter.s.sol`. | — |
| PASS | Verification setup references found, including `ETHERSCAN_API_KEY` in `script/config_dcap_sgx_verifier.sh` and an Etherscan reference in `DeployUSDCAdapter.s.sol`. | — |
| PASS | README contains install, compile, test, genesis, and deployment instructions. | — |
| PASS | `docs/how_taiko_is_deployed.md` and related deployment/network documentation exist. | — |
| FAIL | Multiple hardcoded addresses in deployment/test scripts lack explanatory per-address comments, including `script/test_deploy_on_l1.sh:6-13`, `script/config_dcap_sgx_verifier.sh:6-8`, and `script/DeployOnL1.s.sol:41`; deduction capped at -15. | Move addresses to configuration and document each fixed address. |
| PASS | Git cleanliness is not assessable in the prepared source because it has no Git metadata; no source files were edited by this audit. | — |

**Phase 7 score: 55/100.**

## 8. Project Documentation

| Status | Finding | Recommendation |
|--------|---------|----------------|
| PASS | README and `docs/` describe the rollup, contract relationships, proving, bridging, and deployment, with architecture diagrams. | — |
| PASS | `docs/actors_privileges_deployments.md` documents actors, privileges, roles, and trust boundaries. | — |
| FAIL | `no_invariants` — no invariants document or `invariant`/`@custom:invariant` documentation match found. | Create `docs/invariants.md` with system and contract invariants. |
| FAIL | `no_known_issues` — no known-issues file or known-issue/limitation/risk section found. | Add `KNOWN_ISSUES.md` or a README known-issues section. |
| FAIL | `no_previous_audits` — no `audits/`, `audit-reports/`, `security/`, or prior-review documentation found in the package. | Add prior audit reports or explicitly document first-audit status. |
| FAIL | `no_scope_definition` — no project scope file or README scope section found; the external benchmark scope is not project documentation. | Add `scope.md` with contracts, chains, roles, and entry points. |

**Phase 8 score: 45/100.**

## Score Summary

| Phase | Weight | Score | Weighted |
|-------|--------|-------|----------|
| 1. Test Coverage | 15% | 0/100 | 0.00 |
| 2. Test Quality | 15% | 90/100 | 13.50 |
| 3. Documentation | 10% | 5/100 | 0.50 |
| 4. Hygiene | 10% | 90/100 | 9.00 |
| 5. Dependencies | 10% | 100/100 | 10.00 |
| 6. Best Practices | 15% | 45/100 | 6.75 |
| 7. Deployment | 10% | 55/100 | 5.50 |
| 8. Project Docs | 15% | 45/100 | 6.75 |
| **Overall** | **100%** | **52/100 — Needs Work** | **52.00** |

Phase 1 is below 90, so the verdict cannot be “Audit Ready”; the coverage override is recorded as **coverage below 90%**.

## Quick Wins

| # | Action | Location |
|---|--------|----------|
| 1 | Raise branch coverage to 90%+ and add direct tests for the 24 untested files. | `test/`, `contracts/` |
| 2 | Fix the 13 failing tests and resolve the 363 compiler warning headers. | `test/libs/LibTrieProof.t.sol`, `test/thirdparty/`, `contracts/` |
| 3 | Add missing NatSpec `@notice`, `@title`, and `@return` tags. | `AutomataDcapV3Attestation.sol`, `SigVerifyLib.sol`, `BytesUtils.sol`, others |
| 4 | Add state-change events and zero-address validation; standardize SafeERC20 use. | `AutomataDcapV3Attestation.sol`, `TaikoL1.sol`, `ERC20Airdrop2.sol`, token/vault contracts |
| 5 | Add invariants, known issues, previous-audit documentation, and an explicit audit scope. | `docs/`, `README.md`, project root |

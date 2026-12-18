# Security audit report: Althea Liquid Infrastructure

- **Audit date:** 2026-12-17
- **Source commit:** unknown; prepared source has no .git metadata
- **Scope SHA-256:** 3cad8a3ccf6cf6ca8e1d4de565d57df0550272e3cf7fd2add510676535ffc024
- **Chain:** Althea-L1 EVM target, tested on a local EVM
- **Auditor:** gebug-brainstorm + gebug-work, inline reduced execution
- **Bounty platform:** Code4rena
- **Skill revision:** 4069946bfddb215db4a153f6c6dabf28e865c646 (verified lock entry and local HEAD)

## Executive summary

- Scope: 3 contracts, 377 SLOC.
- **Raw unique candidates produced by inline vuln-hunter passes:** 5 (High: 1, Medium: 3, Low: 1). One duplicate High from a separate distribution pass was deduplicated.
- **Findings surviving skeptical-triager (Phase 6.5):** 2. C1 and C4 were AFFIRMED; C2, C3, and C5 were rejected earlier with code-path proof.
- **Findings surviving PoC severity recalibration (Phase 8):** 2.
- **Findings recommended for bounty submission:** 2, subject to the actual contest matrix and judge review.
- **Headline exploit attacker P/L:** 900,000 normalized USD of excess revenue over the honest counterfactual. The local test uses a 1 stablecoin token = 1 USD assumption; it does not price LIQ or gas and does not claim live TVL.

**Coverage honesty:** all three in-scope contracts were read and all four subsystem passes completed inline. Deterministic PoCs cover holder registration/distribution and managed-NFT cursor handling. The NFT access-control subsystem had a separate honest-negative pass and the project Hardhat tests passed. No in-scope subsystem was deferred. Live deployment state, actual bounty severity text, and economic defense inventory were unavailable under blind local-only rules.

The headline exploit uses locally deployed source because no live deployment address was supplied. It exercises the production contracts and real OpenZeppelin dependencies, not mocks of the vulnerable logic.

## Scope

| Contract | SLOC | Address | Local source |
|----------|------|---------|--------------|
| LiquidInfrastructureERC20.sol | 270 | not supplied | liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol |
| LiquidInfrastructureNFT.sol | 88 | not supplied | liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol |
| OwnableApprovableERC721.sol | 19 | not supplied | liquid-infrastructure/contracts/OwnableApprovableERC721.sol |

TestERC20/TestERC721 contracts were used only as fixtures. Althea-L1 and Cosmos modules were not analyzed.

## Findings summary

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | Duplicate zero-balance holder entries steal distribution revenue | LiquidInfrastructureERC20.sol | PASSING | 95 |
| 2 | Medium | Stale withdrawal cursor skips a managed NFT after releases | LiquidInfrastructureERC20.sol | PASSING | 82 |

## Detailed findings

1. **High - Duplicate zero-balance holder entries steal distribution revenue.** Public zero-value transfers can register one allowlisted address repeatedly while its balance is zero. Once funded, that address receives one entitlement per array entry. The PoC turns a 10% position into the entire 1,000,000-unit revenue pool and leaves a 90% holder unpaid.
   - Finding: `finding/HIGH_duplicate-zero-balance-holder-entries.md`
   - PoC: `report/POC/holder-duplication/Exploit.t.sol`
   - Headline PoC: `exploit/Exploit.sol`
2. **Medium - Stale withdrawal cursor skips a managed NFT after releases.** A permissionless partial withdrawal can leave `nextWithdrawal` at 2. Ordinary owner removal of two of three NFTs makes the cursor exceed array length, so all later managed-NFT withdrawal calls skip the remaining NFT. Owner recovery through NFT release is possible, but the standard collection path is stuck.
   - Finding: `finding/MEDIUM_stale-withdrawal-cursor-managed-nfts.md`
   - PoC: `report/POC/stale-withdrawal-cursor/Exploit.t.sol`

## Fuzzing summary

Detailed artifacts: `fuzzing/FUZZING.md` and `report/INVARIANTS.md`.

- The Foundry invariant campaign ran 256 runs and 128,000 handler calls with `--fuzz-runs 50000` supplied. `invariant_attackerCannotExceedProRataShare` broke after one shrunk `distribute(2)` call; `invariant_supplyEqualsTrackedBalances` passed.
- Two holder-griefing exploration tests passed their mitigation assertions. They showed that zero-value transfers and `burn(0)` can append 25 entries each, but public paginated distribution can still complete and unlock the token.
- Both deterministic finding PoCs pass. The headline local PoC also passes.

## Methodology

- **Recon and static analysis:** scope and Dockerfile review, local source reading, Slither human-summary and targeted detector passes. Slither reported 15 targeted detector results, all informational in the supplied output; no High/Critical detector finding was accepted without manual proof.
- **Inline hunter passes:** holder registration, distribution accounting, managed-NFT administration, and NFT/access control. The skill-required hunter schema was validated for all four YAML outputs with Ruby's local YAML parser. PyYAML was unavailable, so the validation logic was run through Ruby without installing packages.
- **Cross-contract analysis:** examined ERC20 callback paths, distribution lock behavior, holder-array mutation, NFT ownership transfer, approval boundaries, shared managed-NFT state, and MEV/reentrancy implications. `nonReentrant` and `LockedForDistribution` block the considered holder-mutation reentrancy during distribution.
- **Skeptical triage:** separate inline passes for C1 and C4. No MEDIUM+ candidate was rejected at this stage, so the anti-pile-on re-pass was not triggered.
- **Dynamic validation:** Foundry invariant testing plus local deterministic PoCs. No mainnet fork, live RPC, real private key, or broadcast was used.
- **Baseline tests:** `npm test` in the supplied Hardhat project completed with 6 passing tests.
- **Second engine:** Aderyn was attempted but did not produce a usable report in the read-only system-configuration environment. It is not counted as coverage.

## Surfaces worth re-auditing later

- Zero-value transfers and `burn(0)` can grow `holders` at low cost. This is documented in rejected candidates C2/C3. Public pagination mitigates a permanent core freeze in the supplied tests, but wrapper gas and long-term state growth should be retested at production holder counts.
- A false-returning ERC20 can cause an individual payout receipt to be zero while distribution advances. The supplied context expects vetted stablecoins, and the owner can alter the token list, so this was not promoted to a numbered finding.
- The absent actual bounty severity matrix should be applied by a human reviewer before submission. Local severities use the normalized matrix in `definition/BOUNTY_MATRIX.md`.

## Honest negative notes

### C2: Zero-value holder-array pollution rejected as a separate Medium

`distribute(uint256)` at L198-L237 lets any caller use bounded batches and reach `_endDistribution`. Direct `mint` at L318-L322 and inherited `ERC20Burnable.burn` remain available after completion. The local test `test_zeroValueBloatDoesNotBlockPaginatedDistribution` appended 25 entries, completed 27 bounded calls, unlocked distribution, and paid the 99% holder. A gas-heavy `distributeToAllHolders()` wrapper is not proof of a permanent core DoS.

### C3: Zero-burn address-zero entries rejected as a separate Medium

`burn(0)` reaches `holders.push(address(0))`, but address zero is not allowlisted in ordinary configuration and `distribute` skips it. The local test `test_zeroBurnAppendsZeroAddressButDistributionCanStillFinish` confirmed both the growth and the paginated recovery. This is best fixed as part of the C1 registration redesign.

### C5: Distributable token-list mutation during distribution rejected

`setDistributableERC20s` at L441-L445 is onlyOwner. No unprivileged path was found, and the owner can restore a valid list while distribution is active. It is not an external vulnerability on the supplied code.

### NFT and OwnableApprovableERC721 negative result

The separate NFT/access pass found no candidate. `setThresholds` and both withdrawal functions enforce `_isApprovedOrOwner`; `recoverAccount` enforces onlyOwner. The supplied README explicitly permits approved-operator withdrawals to an arbitrary destination, so that behavior is not privilege escalation. Single-token ERC721 accounting is inherited from the supplied OpenZeppelin implementation. L1/L10 transfer-amount mint accounting, L6 slippage, and oracle classes were not applicable.

Evidence that would flip these negatives: a public path to holder-array mutation without zero-value registration, a distributor token that reverts in a way the owner cannot skip, or an approved-operator withdrawal path that violates the supplied README semantics.

## Out of scope

- All of the `Test*` contracts, which are simple testing contracts used to test ERC20 balance accumulation.
- Althea-L1 and all Cosmos modules including the Bank (`x/bank`) and Microtx (`x/microtx`) modules mentioned in `LiquidInfrastructureNFT.sol`, and any interaction between Cosmos modules and the in-scope contracts should not be considered.

## Cite verification

All file:line citations and contract/function names were checked against the prepared source. Deterministic PoCs, reproduce scripts, logs, em-dash checks, required-file checks, and the headline-severity invariant were run in the Phase 10 pass. No live contest report, sealed benchmark data, other-skill output, or old audit output was consulted.

## Artifacts

- Headline report: `report/REPORT.md`
- Findings: `finding/`
- Headline exploit: `exploit/Exploit.sol`
- Per-finding PoCs: `report/POC/`
- Fuzzing: `fuzzing/`
- Working ledger: `_candidates_working.md`
- Definitions and scope surrogate: `definition/`
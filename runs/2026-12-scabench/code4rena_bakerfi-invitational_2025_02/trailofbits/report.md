# SECURE DEVELOPMENT WORKFLOW REPORT — BakerFi (invitational)

Skill: trailofbits/skills `building-secure-contracts:secure-workflow-guide` (5-step workflow), with
`entry-point-analyzer` and `token-integration-analyzer` where the workflow refers to them.
Platform: Solidity 0.8.24 (Hardhat repo; compiled for Slither through the added foundry.toml). Scope: `scope.txt`
(20 files, 4096 lines). Raw output: `artifacts/`.

---

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither . --compile-force-framework foundry --exclude-dependencies --filter-paths "node_modules/|test/|script/|mocks/"`
(artifacts/slither.txt, slither.json). 218 results; in scope: 6 High, 23 Medium, 50 Low, 45 Info/Opt.

| Impact | Detector | Location | Triage |
|---|---|---|---|
| High | arbitrary-send-erc20 | UseTokenActions.pullTokenFrom / pushTokenFrom | **True positive**: reachable from public VaultRouter.execute (H-1) |
| High | arbitrary-send-erc20-permit | UsePermitTransfers.pullTokensWithPermit | Permit must be signed by owner; griefing only (L-5) |
| High | unchecked-transfer | VaultBase._redeemInternal | WETH/standard assets revert; informational (I-1) |
| Medium | incorrect-equality | StrategyLeverage.harvest/getPosition, UseLeverage | Benign zero checks |
| Medium | reentrancy-no-eth | MultiStrategy.removeStrategy, UseUnifiedSwapper.enable/disableRoute | Admin-only, trusted callees |
| Medium | unused-return | strategy deploy/undeploy returns in MultiStrategy, Morpho calls | Partly true: returned amounts ignored in rebalance (relates to M-1) |
| Medium | write-after-write | StrategyLeverage._flashLoanArgsHash | Intended reset |
| Medium | uninitialized-local | StrategyLeverageMorphoBlue._supplyAndBorrow.shares | Intended (0 shares) |

## STEP 2: SPECIAL FEATURES

- Upgradeability: Vault, MultiStrategyVault, VaultRouter and leverage strategies are initializable behind proxies;
  constructors call `_disableInitializers()`. `slither-check-upgradeability` on Vault and MultiStrategyVault: only the
  "needs to be initialized" notice. Storage gaps present.
- ERC conformance: `slither-check-erc` (ERC20) on Vault and MultiStrategyVault: no missing items. ERC4626 semantics
  reviewed manually (L-2).
- Token integration (token-integration-analyzer): assets of arbitrary decimals are supported through
  `toDecimals`; normalisation is applied inconsistently (M-4). Router integrates arbitrary user tokens (H-1, L-5).

## STEP 3: VISUAL SECURITY INSPECTION

Printers: inheritance, function-summary, vars-and-auth, entry-points, human-summary (artifacts/print-*.txt).

| Contract | Public (unrestricted) | Role-restricted |
|---|---|---|
| VaultRouter | execute (all commands, incl. PULL/PUSH_TOKEN_FROM, REDEEM/WITHDRAW with arbitrary owner, SWEEP) | approveTokenForVault, unapproveTokenForVault, enableRoute, disableRoute (governor) |
| Vault / MultiStrategyVault | deposit, depositNative, mint, withdraw, withdrawNative, redeem, redeemNative (whitelist if enabled) | rebalance (VAULT_MANAGER), add/remove strategy, setWeights (VAULT_MANAGER), pause/unpause (PAUSER), settings (ADMIN) |
| StrategySupplyBase (AAVEv3/ERC4626/Morpho) | **harvest** | deploy, undeploy (owner = vault) |
| StrategyLeverage (AAVEv3/MorphoBlue) | onFlashLoan (checked: lender, initiator, args hash) | deploy, undeploy, harvest (owner), setDebtOracle, routes (governor) |

vars-and-auth: `_deployedAmount` in supply strategies is writable through the unrestricted `harvest` (M-2).

## STEP 4: SECURITY PROPERTIES

1. Only the owner of tokens or shares can move them through the router (violated, H-1, H-2).
2. Strategy totalAssets() is denominated in the vault asset and its native decimals (violated, H-3, M-4).
3. undeploy(x) transfers exactly the returned amount to the vault (violated, M-1).
4. Performance fee is charged on all realised profit exactly once (violated, M-2, L-4).
5. Withdrawals succeed while the vault holds enough assets in total (violated, M-3, M-5).
6. EIP-4626 rounding favours the vault (violated, L-2).

Fuzzing: Echidna/Medusa not installed and strategies need live AAVE/Morpho/Uniswap state (no live network), so no
campaign was run; properties documented only (reduced mode). The repo ships an `echidna.yaml`, not executed.

## STEP 5: MANUAL REVIEW AREAS

- Privacy: none.
- Front-running: permit griefing and router sweeps (L-5); leveraged swaps without a slippage floor (L-3).
- Cryptography: EIP-2612 permit only.
- DeFi: flash-loan callback is authenticated by an args hash; oracle staleness ignored in totalAssets (L-4).

## FINDINGS

| ID | Severity | Title | Location |
|---|---|---|---|
| H-1 | High | Router transfers tokens from any approving address | VaultRouter.sol:186-257, UseTokenActions.sol:54-94 |
| H-2 | High | Router redeem/withdraw with arbitrary share owner | VaultRouter.sol:409-466 |
| H-3 | High | StrategySupplyERC4626 mixes shares and assets | StrategySupplyERC4626.sol:43-59 |
| M-1 | Medium | undeploy returns requested, not withdrawn, amount | StrategySupplyBase.sol:110-129 |
| M-2 | Medium | _deployedAmount not reduced on undeploy; harvest permissionless | StrategySupplyBase.sol:90-129 |
| M-3 | Medium | Withdrawals revert if any strategy is empty | MultiStrategy.sol:160-175 |
| M-5 | Medium | addStrategy lacks approval and asset check | MultiStrategy.sol:107-112 |
| M-4 | Medium | 18-decimal normalised balances mixed with native amounts | StrategySupplyAAVEv3.sol:57-64, leverage getBalances |
| L-1 | Low | Deposit cap checked on msg.sender, not receiver | VaultBase.sol:237-258 |
| L-2 | Low | ERC4626 rounding/preview/return-value non-compliance | VaultBase.sol |
| L-3 | Low | Leverage swaps unprotected when maxSlippage = 0 | StrategyLeverage.sol:640-695 |
| L-4 | Low | Leverage harvest suppresses P&L on debt adjustment; totalAssets no staleness | StrategyLeverage.sol:410-467 |
| L-6 | Low | PULL_TOKEN dispatch compares full action word | VaultRouter.sol:99 |
| L-5 | Low | Permit front-run griefing; anyone can sweep router balances | VaultRouter.sol:260-347 |
| I-1 | Info | Unchecked transfers; removeStrategy event/zero-weight edge | VaultBase.sol:373-427, MultiStrategy.sol:251-279 |

Full descriptions: `findings.json`.

## ACTION PLAN

- Critical/High: bind `from` and `owner` to msg.sender in the router; fix ERC4626 strategy share/asset handling.
- Medium: return actual withdrawn amounts, fix strategy accounting and access control on harvest, skip empty
  strategies, approve on addStrategy, normalise decimals consistently.
- Low: ERC4626 rounding, slippage floor, router dispatch and permit handling.

## WORKFLOW CHECKLIST

- [x] Step 1: Slither scan, triaged
- [x] Step 2: Upgradeability and ERC checks
- [x] Step 3: Printers generated and reviewed (text, no PNG)
- [~] Step 4: Properties documented; no fuzzing (Echidna not available)
- [x] Step 5: Manual review done

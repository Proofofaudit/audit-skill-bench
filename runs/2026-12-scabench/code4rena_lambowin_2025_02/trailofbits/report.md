# SECURE DEVELOPMENT WORKFLOW REPORT — Lambo.win

Skill: trailofbits/skills `building-secure-contracts:secure-workflow-guide` (5-step workflow), with
`entry-point-analyzer` and `token-integration-analyzer` used where the workflow refers to them.
Platform: Solidity ^0.8.20 (Foundry, via-IR, solc 0.8.28). Scope: `scope.txt` (7 files, 967 lines).
Raw tool output: `artifacts/`.

---

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither . --exclude-dependencies --filter-paths "lib/|test/|script/"` (artifacts/slither.txt, slither.json).
222 results overall; 25 in scope files.

| Impact | Detector | Location | Triage |
|---|---|---|---|
| High | arbitrary-send-eth | VirtualToken._transferAssetToUser (132-140) | False positive: pays msg.sender, gated by onlyWhiteListed |
| High | arbitrary-send-eth | LamboVEthRouter._buyQuote / _sellQuote | False positive for user refund; owner fee push is a liveness issue (finding L-4) |
| High | arbitrary-send-eth | LamboRebalanceOnUniwap._executeSell | False positive: ETH goes to vETH contract |
| Medium | unused-return | LamboRebalanceOnUniwap._executeSell (uniswapV3SwapTo) | True: output ignored and min out = 0 (finding L-2) |
| Medium | unused-return | LamboFactory.createLaunchPad (IPool.mint) | Benign: LP balance read afterwards |
| Medium | unused-return | UniswapV2Library.getReserves, _getQuoteAndDirection | Benign |
| Low | reentrancy-events | VirtualToken.cashOut | Benign: event after external call, whitelisted caller |
| Info | naming-convention, low-level-calls, solc-version | various | Documented |

## STEP 2: SPECIAL FEATURES

- Upgradeability: `LamboRebalanceOnUniwap` is UUPS. `slither-check-upgradeability`: 1 finding (needs initialize). No
  `_disableInitializers()` in the implementation (I-2). `_authorizeUpgrade` is onlyOwner.
- Clones: `LamboFactory` deploys `LamboToken` by `Clones.clone` (CREATE, predictable address) → M-1.
- ERC conformance: `slither-check-erc` on VirtualToken and LamboToken (ERC20): all required functions/events present;
  only the approve race condition is reported for both (I-3).
- Token integration (token-integration-analyzer): VirtualToken accepts an arbitrary `underlyingToken`; the ERC20 path
  of `cashIn` is broken (H-1). LamboToken has no owner after init, fixed supply 1e26, no hooks.

## STEP 3: VISUAL SECURITY INSPECTION

Printers: inheritance, function-summary, vars-and-auth, entry-points, human-summary (artifacts/print-*.txt).

Entry points (state-changing, scope):

| Contract | Public | Role-restricted |
|---|---|---|
| LamboFactory | createLaunchPad (vToken must be whitelisted) | addVTokenWhiteList, removeVTokenWhiteList (onlyOwner) |
| LamboVEthRouter | createLaunchPadAndInitialBuy, buyQuote, sellQuote, receive | updateFeeRate (onlyOwner) |
| VirtualToken | transfer/approve/transferFrom | cashIn, cashOut (whiteList); takeLoan, repayLoan (validFactories); updateFactory, add/removeFromWhiteList (onlyOwner) |
| LamboToken | initialize (once, by `_totalSupply == 0`), ERC20 | none (owner renounced) |
| LamboRebalanceOnUniwap | rebalance, receive; onMorphoFlashLoan (contract-only: msg.sender == Morpho) | extractProfit, upgradeToAndCall (onlyOwner) |

Authorization concerns: `loanedAmountThisBlock` is writable through a public path (createLaunchPad → takeLoan), shared
by all users (M-2). `rebalance` is unrestricted and passes caller-controlled `directionMask` into router calldata (L-3).

## STEP 4: SECURITY PROPERTIES

1. VirtualToken: totalSupply − Σdebt ≤ underlying held (1:1 backing). Violated on the ERC20 path (H-1).
2. A pool's vETH transfers never reduce its balance below its debt (`_update` check).
3. createLaunchPad succeeds for any whitelisted vToken while the block's loan budget remains (violated: M-1, M-2).
4. Router never retains user funds beyond fee (violated by 1 wei dust, I-1).
5. rebalance ends with WETH profit > 0 and Morpho repaid.

Fuzzing setup: Echidna/Medusa are not installed in this sandbox and no live network is allowed (contracts hard-code
mainnet Uniswap/Morpho/OKX addresses), so properties are documented but no campaign was run (reduced mode).

## STEP 5: MANUAL REVIEW AREAS

- Privacy: no on-chain secrets.
- Front-running: pair pre-creation DoS (M-1); per-block loan cap griefing (M-2); no deadline, initial buy min 0 (L-1);
  rebalance swaps with min out 0 (L-2).
- Cryptography: none used.
- DeFi: flash loan in rebalance is protected by the Morpho caller check; pricing depends on creator-chosen virtual
  liquidity (L-5).

## FINDINGS

| ID | Severity | Title | Location |
|---|---|---|---|
| H-1 | High | cashIn mints msg.value instead of amount | VirtualToken.sol:72-80 |
| M-1 | Medium | createLaunchPad DoS by pre-creating the pair for the predictable clone address | LamboFactory.sol:55-71 |
| M-2 | Medium | Global per-block loan cap can be exhausted to block launches | VirtualToken.sol:88-100 |
| L-5 | Low | Unbounded creator-chosen virtualLiquidityAmount | LamboFactory.sol:65-83 |
| L-1 | Low | No deadline; initial buy uses minReturn 0 | LamboVEthRouter.sol:41-56, 85-99 |
| L-2 | Low | Rebalance swaps with amountOutMin 0; amountOut unused | LamboRebalanceOnUniwap.sol:62-114 |
| L-3 | Low | Unvalidated directionMask OR'ed into pool word | LamboRebalanceOnUniwap.sol:71-87 |
| L-4 | Low | Owner fee push: reverting owner blocks trading | LamboVEthRouter.sol:137-156 |
| I-1 | Info | 1 wei kept per overpaid buy, unrecoverable | LamboVEthRouter.sol:180-183 |
| I-2 | Info | UUPS implementation does not disable initializers | LamboRebalanceOnUniwap.sol:17-53 |
| I-3 | Info | ERC20 approve race; takeLoan needlessly payable | VirtualToken.sol:88 |

Full descriptions: `findings.json`.

## ACTION PLAN

- Critical/High: fix cashIn minting (H-1).
- Medium: make launchpad creation robust to an existing pair and to the shared loan cap (M-1, M-2).
- Low: add deadlines and min-out, validate directionMask, bound virtual liquidity, use pull payments for fees.

## WORKFLOW CHECKLIST

- [x] Step 1: Slither scan, triaged
- [x] Step 2: Special features (upgradeability, ERC20) checked
- [x] Step 3: Printers generated and reviewed (text output; no PNG rendering)
- [~] Step 4: Properties documented; Echidna not available, not run
- [x] Step 5: Manual review done

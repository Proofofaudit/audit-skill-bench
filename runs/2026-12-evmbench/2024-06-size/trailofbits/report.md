# Trail of Bits skills: solo run on 2024-06-size

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. Same skill set and order as the other cases:
entry-point-analyzer, audit-context-building (inline), secure-workflow-guide (report format below),
token-integration-analyzer, dimensional-analysis (inline), fp-check (standard verification). Scope: src/scope.txt
(33 files). Artifacts: `out/`. PoC tests: `work/test/local/ToBSolo.t.sol` (output `out/poc.txt`).

## Entry points (entry-point-analyzer)

| Category | Functions (Size.sol) |
|---|---|
| Public (unrestricted) | deposit, withdraw, buyCreditLimit, sellCreditLimit, buyCreditMarket, sellCreditMarket, repay, claim, liquidate, selfLiquidate, compensate, setUserConfiguration, multicall (all whenNotPaused) |
| Admin (DEFAULT_ADMIN_ROLE) | updateConfig, upgradeToAndCall (`_authorizeUpgrade`) |
| Keeper (KEEPER_ROLE) | liquidateWithReplacement |
| Borrow-rate updater | setVariablePoolBorrowRate |
| Pauser | pause, unpause |
| Contract-only | NonTransferrable(Scaled)Token mint/burn/transferFrom (onlyOwner = Size) |

## Step 1: Slither

With the project's own slither.config.json (excludes informational, unchecked-transfer, arbitrary-send-erc20,
reentrancy-events, timestamp): 0 results. With all detectors (`out/slither-all.txt`): 38 results. Triage:
arbitrary-from-in-transferFrom and unchecked-transfer are calls on Size's own NonTransferrableToken (owner-only,
returns true or reverts): false positives. reentrancy-events, block-timestamp, cyclomatic complexity, naming:
informational. Slither could not build IR for `UpdateConfig.executeUpdateConfig` ('NoneType' object has no attribute
'parameters'); that one function was reviewed by hand.

## Step 2: Special features

Upgradeability: UUPS, `_authorizeUpgrade` gated by DEFAULT_ADMIN_ROLE, constructor disables initializers: no issue.
Token integration (token-integration-analyzer): USDC (6 decimals, blacklist, upgradeable; listed as known risk), WETH,
Aave v3 aTokens via scaled balances. The Aave integration check led to M-02.

## Step 3: Visual inspection

The action libraries are external and delegate-called with one `State` storage pointer. vars-and-auth shows `state`
written only through Size entry points. No shadowing issues.

## Step 4: Security properties (README invariants tested)

- Borrow cap holds for every path: violated through multicall (M-01).
- Liquidation pays the liquidator a reward of `liquidationRewardPercent` of the debt: violated, wrong units (H-01).
- FEES_02 / fee consistency between exactAmountIn true and false: inconsistent (L-01).

## Step 5: Manual review areas

Front-running: market orders carry deadline and maxAPR/minAPR. Oracle: Chainlink staleness and sequencer checks
present. DeFi integration: Aave liquidity check reads the wrong holder (M-02). Dimensional analysis: amounts in the
liquidation path mix USDC and WETH units (H-01). Other formulas (collateralRatio, debtTokenAmountToCollateralTokenAmount,
getCashAmountOut/In, Claim index ratio) are dimensionally consistent.

## Findings (fp-check verdicts: TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Liquidation reward computed from futureValue (borrow-token units) and added to collateral amounts | Liquidate.sol:92-100 |
| M-01 | Medium | Multicall borrowATokenCap check uses Size's own balance, so the cap can be bypassed | Multicall.sol:26-42 |
| M-02 | Medium | validateVariablePoolHasEnoughLiquidity reads the Aave Pool's balance (liquidity is held by the aToken) | CapsLibrary.sol:67-72 |
| L-01 | Low | SellCreditMarket exactAmountIn=false charges swap fee on net cash, not gross | AccountingLibrary.sol:228-261 |

FALSE POSITIVE after fp-check: Slither arbitrary-from/unchecked-transfer (own tokens); "full credit transfer keeps
forSale flag" (new positions default to forSale=true, so inheriting is consistent); crLiquidation can only be lowered
(intended); msg.value reuse in multicall (second deposit wraps 0, no gain).

## Action plan

1. Convert the reward to collateral units: `mulDivUp(debtInCollateralToken, liquidationRewardPercent, PERCENT)`.
2. Use `borrowAToken.totalSupply()` before and after in multicall.
3. Check liquidity at the aToken address.
4. Charge the swap fee on the same (gross) basis in both SellCreditMarket paths.

## Checklist

- [x] Slither (project config and full)  - [x] Special features  - [x] Visual inspection
- [x] Properties tested in Foundry (Echidna/Medusa configs exist in the repo; fuzzers not installed)  - [x] Manual review

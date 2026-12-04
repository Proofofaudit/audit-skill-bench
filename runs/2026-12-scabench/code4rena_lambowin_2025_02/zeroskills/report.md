# ZeroSkills solo run: code4rena_lambowin_2025_02

Skills applied per their applicability gates: symmetry-sniper (cashIn/cashOut, takeLoan/repayLoan, buyQuote/sellQuote, buy/sell rebalance), slot-sleuth (mappings, UUPS rebalancer; no collision found: single-contract UUPS layout, clones initialised in the same tx), test-terminator (Foundry tests present). Gated out: univ4-hook-harbinger (Uniswap V2/V3 only, no v4 hooks), vyper-vanguard (no Vyper).

Findings: 7

## 1. [High] VirtualToken.cashIn mints msg.value instead of amount, breaking cashIn/cashOut parity for ERC20-backed virtual tokens

- File: `src/VirtualToken.sol` lines 72-86
- Function: `cashIn`

Symmetry-sniper pair diff: cashOut(amount) burns `amount` and pays `amount` of the underlying, but cashIn always mints msg.value. For an ERC20 underlying, _transferAssetFromUser pulls `amount` tokens while msg.value is 0, so the caller gets 0 vTokens and the deposit is lost. A whitelisted caller can instead send ETH with a tiny `amount`, receive msg.value vTokens backed by ETH the contract never pays out for this asset, and cashOut those vTokens for the ERC20 deposited by others. Fix: mint `amount` and require msg.value == 0 for ERC20 underlyings.

## 2. [Medium] Anyone can exhaust the 300 ETH per-block virtual-loan cap and block all launches

- File: `src/LamboFactory.sol` lines 65-85
- Function: `createLaunchPad (VirtualToken.takeLoan)`

createLaunchPad is public; the only gate is that the virtual token is whitelisted. Each call takes a vETH loan of caller-chosen size, and VirtualToken.takeLoan enforces a single global MAX_LOAN_PER_BLOCK = 300 ether shared by everyone. An attacker calls createLaunchPad(…, 300 ether, vETH) once per block at no cost (the loan is virtual, no ETH is supplied), so every honest createLaunchPad / createLaunchPadAndInitialBuy in that block reverts with 'Loan limit per block exceeded'. Test-terminator lead: test_createLaunchPad_exceeding_100ETH is named for 100 ETH, asserts the 300 ETH cap, and only tests one caller, never contention between users.

## 3. [Medium] Pair pre-creation for the predictable next LamboToken clone address reverts createLaunchPad

- File: `src/LamboFactory.sol` lines 55-73
- Function: `_deployLamboToken / createLaunchPad`

Clones.clone uses CREATE, so the next quote-token address is fully determined by the factory's nonce. An attacker computes it and calls UniswapV2Factory.createPair(vETH, predictedToken) first; the factory's createPair then reverts with PAIR_EXISTS and the launch fails. Repeating per nonce denies launches (front-running the specific launch is enough to grief a creator). Fix: use getPair and reuse an existing empty pair, or deploy with a salt that includes msg.sender/unpredictable data.

## 4. [Low] createLaunchPadAndInitialBuy performs the creator's initial buy with minReturn = 0

- File: `src/LamboVEthRouter.sol` lines 41-57
- Function: `createLaunchPadAndInitialBuy`

The initial buy runs in the same transaction as pool creation, so it cannot be front-run inside the pool, but the caller has no slippage bound and the same block's loan cap/pair-existence races above can change the outcome; with virtualLiquidityAmount chosen by the caller and no minimum output, a mistaken parameter silently yields almost nothing. Minor; expose a minReturn parameter.

## 5. [Low] _buyQuote keeps 1 wei of every overpayment and the router can accumulate unclaimable ETH

- File: `src/LamboVEthRouter.sol` lines 148-186
- Function: `_buyQuote`

The refund is msg.value - amountXIn - fee - 1 and is only sent when msg.value > amountXIn + fee + 1, so 1 wei (or the full excess of exactly 1 wei) stays in the router on each overpaid buy. There is no sweep function, so this ETH is locked. Low impact.

## 6. [Low] rebalance accepts any directionMask and treats every non-BUY value as SELL while also OR-ing it into the pool word

- File: `src/rebalance/LamboRebalanceOnUniwap.sol` lines 62-84
- Function: `rebalance / onMorphoFlashLoan`

rebalance is permissionless and the mask is caller-supplied. Values other than _BUY_MASK go to _executeSell but are still OR-ed into the pool word passed to OKX uniswapV3SwapTo, setting arbitrary high bits that the router interprets as flags. The swaps use minReturn 0; the only safety is the final profit > 0 check over the contract's whole WETH balance. Validate directionMask ∈ {_BUY_MASK, _SELL_MASK}.

## 7. [Low] takeLoan is payable and silently keeps any ETH sent

- File: `src/VirtualToken.sol` lines 88-100
- Function: `takeLoan`

takeLoan is payable but never uses msg.value; ETH sent by a factory is added to the contract balance and becomes backing for other users' cashOut without minting anything for the sender. Remove payable.

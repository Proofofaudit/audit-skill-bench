# Security Review — Lambo.win

**Scope:** 7 files, 6 contracts + 1 library (`LamboFactory`, `LamboToken`, `LamboVEthRouter`, `VirtualToken`, `LamboRebalanceOnUniwap`, `LaunchPadUtils`, `UniswapV2Library`)
**Method:** accounting-first review across 12 attack lenses
**Findings:** 0 High · 2 Medium · 3 Low · 1 Info

Lambo.win is a meme-token launchpad. A `LamboFactory` deploys a `LamboToken` clone (fixed supply `TOTAL_AMOUNT_OF_QUOTE_TOKEN`) and pairs it on Uniswap V2 against `vETH` (a `VirtualToken`). The pair is seeded with *virtual* vETH minted by `VirtualToken::takeLoan()`, which records an equal `_debt` against the pool so the loaned (unbacked) vETH can never leave the pool. `vETH` is otherwise minted 1:1 against real ETH via `cashIn()` and redeemed via `cashOut()`. Users trade through `LamboVEthRouter`, which wraps ETH into vETH on buys and unwraps vETH into ETH on sells, charging a fee to `owner()`. A separate `LamboRebalanceOnUniwap` keeper arbitrages the vETH/WETH pool back toward its 1:1 peg using Morpho flash loans.

The solvency model is sound by construction: the `_debt` floor enforced in `VirtualToken::_update()` pins the pool's vETH balance at or above the loaned amount, so only buyer-deposited (ETH-backed) vETH can ever be withdrawn and `cashOut()` stays solvent. The issues below are a backing break on the non-native `cashIn()` path, missing slippage protection on the keeper, and several lower-severity access/dust items.

## Systemic observations

The protocol conflates `amount` (the accounting quantity) with `msg.value` (the ETH actually sent) in `VirtualToken::cashIn()`. The two are only equal on the native-token branch, so the defect is latent for the production (native-ETH) vETH and active for any ERC20-backed deployment the code explicitly supports.

## M-1. `VirtualToken::cashIn()` mints `msg.value` instead of the deposited `amount`, breaking vETH backing for any non-native underlying

**Description:**

`VirtualToken::cashIn()` (src/VirtualToken.sol:72) credits the caller with `_mint(msg.sender, msg.value)`, not `_mint(msg.sender, amount)`. On the native branch this is harmless because `require(msg.value == amount)` is enforced. On the ERC20 branch the function pulls `amount` of `underlyingToken` via `_transferAssetFromUser(amount)` but then mints `msg.value` vETH — typically `0`, since callers of an ERC20-backed vault do not send ETH. The depositor hands over `amount` ERC20 and receives no (or a mismatched amount of) vETH. Conversely a caller who sends ETH `msg.value` alongside an ERC20 deposit mints vETH denominated in ETH-value while the backing asset is the ERC20, so the per-token backing invariant (`every vETH is redeemable for one underlying unit`) no longer holds. The constructor accepts an arbitrary `_underlyingToken` and the ERC20 branch exists, so this is a reachable misconfiguration path, not dead code. Reachability is limited by `onlyWhiteListed`, which is why this is Medium rather than High.

**Recommended Mitigation:**

Mint the quantity that was actually deposited: `_mint(msg.sender, amount)` and `emit CashIn(msg.sender, amount)`. Mint `msg.value` only on the native branch where `msg.value == amount` already holds.

**Fix review:**

## M-2. `LamboRebalanceOnUniwap` swaps with `minReturn = 0` and trusts caller-supplied direction, exposing rebalances to MEV

**Description:**

`rebalance()` (src/rebalance/LamboRebalanceOnUniwap.sol:60) is permissionless and forwards the caller's `directionMask`/`amountIn`/`amountOut` verbatim into `onMorphoFlashLoan()`, which executes the OKX/Uniswap V3 swaps in `_executeBuy`/`_executeSell` with the minimum-out argument hardcoded to `0` (lines 94, 108). The caller's `amountOut` is never used as a slippage bound. The only protection is the terminal `require(profit > 0)` in `rebalance()`, which prevents the contract from taking an outright loss but does not stop a searcher from sandwiching the swap to capture most of the arbitrage the protocol intended to realize for itself, nor from supplying a mismatched `directionMask` that forces a revert (griefing the keeper). Impact is bounded profit leakage to MEV rather than principal loss, hence Medium.

**Recommended Mitigation:**

Derive the swap direction and a real `amountOutMinimum` on-chain from `previewRebalance()` inside `onMorphoFlashLoan()` (or validate the passed `amountOut` against it), and pass that minimum into `uniswapV3SwapTo` instead of `0`.

**Fix review:**

## L-1. `LamboFactory::createLaunchPad()` gates the token, not the caller, so launches are fully permissionless

**Description:**

The `onlyWhiteListed(virtualLiquidityToken)` modifier (src/LamboFactory.sol:40) checks that the *virtual liquidity token* is whitelisted, not that the *caller* is authorized. Any address can call `createLaunchPad()` directly (bypassing `LamboVEthRouter`) with a whitelisted vETH and an attacker-chosen `virtualLiquidityAmount` up to `MAX_LOAN_PER_BLOCK`, setting an arbitrary initial price for the new token. Because the token is freshly minted and worthless at creation and the LP is burned to `address(0)`, there is no direct theft, but the permissionlessness is likely unintended.

**Recommended Mitigation:**

If launches are meant to be mediated, restrict `createLaunchPad()` to registered routers/validated callers; otherwise document that it is intentionally permissionless.

**Fix review:**

## L-2. `LamboVEthRouter::_buyQuote()` retains 1 wei of the buyer's ETH on every buy

**Description:**

The refund branch (src/LamboVEthRouter.sol:180) returns `msg.value - amountXIn - fee - 1`, leaving 1 wei of the buyer's ETH trapped in the router on each buy. It accumulates with no withdrawal path except being swept opportunistically. Dust-scale, no amplification.

**Recommended Mitigation:**

Refund the exact remainder (`msg.value - amountXIn - fee`) or document the retained wei.

**Fix review:**

## L-3. `VirtualToken::cashIn()` does not reject stray `msg.value` on the ERC20 branch

**Description:**

On the non-native branch (src/VirtualToken.sol:72) `msg.value` is neither required to be zero nor refunded, so any ETH sent is silently locked in the contract (and, combined with M-1, mis-minted). Low because it requires a whitelisted caller to send ETH to an ERC20-backed vault.

**Recommended Mitigation:**

`require(msg.value == 0)` on the ERC20 branch.

**Fix review:**

## I-1. `VirtualToken::repayLoan()` is unused, so pool loan debt is permanent

**Description:**

`repayLoan()` is documented as unused, so the `_debt` recorded against each launch pool by `takeLoan()` is never cleared. This is the intended mechanism that keeps the virtual liquidity pinned in the pool and the system solvent; noted only so a future change does not wire up repayment without re-checking the solvency invariant.

**Recommended Mitigation:**

None required. If repayment is ever enabled, re-verify that releasing pool debt cannot let the pool's vETH balance drop below the ETH that backs outstanding vETH.

**Fix review:**

## Unverified leads

- `LamboVEthRouter::createLaunchPadAndInitialBuy` — initial buy passes `minReturn = 0` to `_buyQuote` — could not establish an attack because pool creation and the initial buy are atomic in one transaction, leaving no sandwich window.
- `LamboRebalanceOnUniwap::_getTokenInOut` — `amountIn` for the rebalance is computed from the vETH-side excess but used as the WETH input amount — could not establish a loss because the 1:1 peg target makes the two approximately equal and the `profit > 0` guard blocks any shortfall.

# 🔐 contract-auditor — Lambo.win (code4rena_lambowin_2025_02)

`src/LamboFactory.sol` · `src/LamboToken.sol` · `src/LamboVEthRouter.sol` · `src/VirtualToken.sol` · `src/rebalance/LamboRebalanceOnUniwap.sol` · `src/Utils/LaunchPadUtils.sol` · `src/libraries/UniswapV2Library.sol` · default · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Pre-Created Pair For Predictable Clone Blocks All Launches |
| 2 | High | cashIn Mints msg.value Instead Of Amount For ERC20 Underlying |
| 3 | Medium | Anyone Can Exhaust Per-Block Virtual Loan Cap |
| 4 | Medium | Rebalance Swaps Use Zero Minimum Output |
| 5 | Medium | Arbitrary Direction Mask Corrupts Pool Encoding |
| 6 | Low | Buy Refund Keeps One Wei Per Trade |
| 7 | Low | Owner Fee Push Payment Can Block Trading |
| 8 | Low | Rebalance Implementation Not Locked Against Initialization |
| 9 | Low | Preview Rebalance Computes Amount In Wrong Token Units |
| 10 | Low | takeLoan Is Payable And Traps ETH |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| LamboFactory.sol | 3 / 3 | DFS: createLaunchPad, add/removeVTokenWhiteList |
| LamboToken.sol | 4 / 4 | DFS: initialize, transfer, approve, transferFrom |
| LamboVEthRouter.sol | 4 / 4 | DFS: createLaunchPadAndInitialBuy, buyQuote, sellQuote, updateFeeRate |
| VirtualToken.sol | 7 / 7 | DFS: cashIn, cashOut, takeLoan, repayLoan, updateFactory, add/removeFromWhiteList (+ERC20 _update) |
| LamboRebalanceOnUniwap.sol | 4 / 4 | DFS: initialize, rebalance, onMorphoFlashLoan, extractProfit; OKX/Morpho boundary-check |
| UniswapV2Library.sol / LaunchPadUtils.sol | library | DFS via callers |

---

## [High] 1. Pre-Created Pair For Predictable Clone Blocks All Launches

> attacker computes next `Clones.clone` address (CREATE, factory nonce)
> >   → `UniswapV2Factory.createPair(vETH, predictedToken)`
> >     → `LamboFactory.createLaunchPad()` → `createPair` reverts PAIR_EXISTS → **factory permanently DoSed**

`LamboFactory.createLaunchPad` · guard: **none**

**Precondition** — any EOA; costs one createPair call

**Impact** — no new launchpads can ever be created through this factory, because the reverting call does not advance the factory nonce, so the same address is predicted again

**Description** — `createLaunchPad` deploys the token with plain `Clones.clone` (address derived from the factory nonce) and unconditionally calls `createPair`, which reverts if a pair already exists for that predictable address.

**Assumptions** — UniswapV2 factory allows pair creation for addresses without code (it does).

```diff
- pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(virtualLiquidityToken, quoteToken);
+ pool = IPoolFactory(F).getPair(virtualLiquidityToken, quoteToken);
+ if (pool == address(0)) pool = IPoolFactory(F).createPair(virtualLiquidityToken, quoteToken);
```

---

## [High] 2. cashIn Mints msg.value Instead Of Amount For ERC20 Underlying

> whitelisted caller → `VirtualToken.cashIn(amount)` (ERC20 underlying)
> >   → `_transferAssetFromUser(amount)` pulls tokens
> >     → `_mint(msg.sender, msg.value)` = 0 → **deposited tokens lost**

`VirtualToken.cashIn` · guard: **none**

**Precondition** — VirtualToken deployed with an ERC20 underlying (supported by the else branch)

**Impact** — depositors receive 0 virtual tokens for their ERC20; any ETH sent with the call mints unbacked vTokens

**Description** — `cashIn` always mints `msg.value` and emits `msg.value`, so for non-native underlyings the minted amount ignores `amount` that was actually transferred.

**Assumptions** — assumes an ERC20-backed VirtualToken is deployed; only native vETH is used by the router.

```diff
- _mint(msg.sender, msg.value);
+ _mint(msg.sender, amount);
```

---

## [Medium] 3. Anyone Can Exhaust Per-Block Virtual Loan Cap

> `LamboFactory.createLaunchPad(name, sym, 300 ether, vETH)` every block
> >   → `VirtualToken.takeLoan()` → `loanedAmountThisBlock = MAX` → **other launches revert**

`LamboFactory.createLaunchPad` · guard: **none**

**Precondition** — any EOA; gas per block

**Impact** — legitimate launches (router `createLaunchPadAndInitialBuy`) revert while the attacker keeps filling `MAX_LOAN_PER_BLOCK`; also lets anyone create pools with arbitrary virtual liquidity

**Description** — `createLaunchPad` is public with caller-chosen `virtualLiquidityAmount`, so a single caller can consume the 300-ether per-block loan budget shared by all users.

**Assumptions** — none beyond the precondition

```diff
- ) public onlyWhiteListed(virtualLiquidityToken) nonReentrant returns (address quoteToken, address pool) {
+ ) public onlyWhiteListed(virtualLiquidityToken) onlyRouter nonReentrant returns (address quoteToken, address pool) {
```

---

## [Medium] 4. Rebalance Swaps Use Zero Minimum Output

> attacker skews vETH/WETH pool
>   → `rebalance(mask, amountIn, 0)` (public)
> >     → `uniswapV3SwapTo(..., minReturn 0, pools)` → **sandwich extracts rebalance value**

`LamboRebalanceOnUniwap.rebalance / _executeBuy / _executeSell` · guard: **none**

**Precondition** — any EOA can call `rebalance` with chosen amounts; MEV searcher

**Impact** — rebalancer profit is captured by the sandwicher; only `profit > 0` (1 wei) is enforced

**Description** — `rebalance` is permissionless, ignores the caller's `amountOut`, and both swaps pass `0` as the minimum return, so the only guard is a non-zero WETH gain.

**Assumptions** — none beyond the precondition

```diff
- IDexRouter(OKXRouter).uniswapV3SwapTo(uint256(uint160(address(this))), amountIn, 0, pools);
+ IDexRouter(OKXRouter).uniswapV3SwapTo(uint256(uint160(address(this))), amountIn, amountOut, pools);
```

---

## [Medium] 5. Arbitrary Direction Mask Corrupts Pool Encoding

> `rebalance(directionMask = arbitrary bits, ...)`
> >   → `_v3pool = uint160(pool) | directionMask` → **swap routed through wrong pool/flags**

`LamboRebalanceOnUniwap.onMorphoFlashLoan` · guard: **none**

**Precondition** — any EOA

**Impact** — caller-controlled high bits are OR'ed into the OKX pool word, selecting different router flags while the code takes the sell branch

**Description** — `directionMask` is not restricted to `_BUY_MASK` or `_SELL_MASK`; any other value falls to `_executeSell` but is still OR'ed into the encoded pool.

**Assumptions** — none beyond the precondition

```diff
+ require(directionMask == _BUY_MASK || directionMask == _SELL_MASK, "bad mask");
```

---

## [Low] 6. Buy Refund Keeps One Wei Per Trade

> `buyQuote{value: v}()` → refund `msg.value - amountXIn - fee - 1`

`LamboVEthRouter._buyQuote` · guard: **none**

**Precondition** — user overpays

**Impact** — 1 wei retained per call and exact `msg.value == amountXIn + fee + 1` never refunded

**Description** — the refund condition and amount subtract an extra 1 wei that stays in the router.

---

## [Low] 7. Owner Fee Push Payment Can Block Trading

> `buyQuote()` / `sellQuote()` → `owner().call{value: fee}` must succeed

`LamboVEthRouter._buyQuote / _sellQuote` · guard: **none**

**Precondition** — owner multisig rejects ETH or fee is 0 to a reverting contract

**Impact** — all buys and sells revert

**Description** — fees are pushed to `owner()` inline with `require(success)` instead of being accrued for pull.

---

## [Low] 8. Rebalance Implementation Not Locked Against Initialization

> anyone → `implementation.initialize(attacker, ...)`

`LamboRebalanceOnUniwap.initialize` · guard: **none**

**Precondition** — implementation deployed without `_disableInitializers()`

**Impact** — attacker owns the implementation; with UUPS onlyProxy no direct fund loss, but it is a known footgun

**Description** — the UUPS contract has no constructor calling `_disableInitializers()`.

---

## [Low] 9. Preview Rebalance Computes Amount In Wrong Token Units

> `previewRebalance()` → `_getTokenInOut()`

`LamboRebalanceOnUniwap._getTokenInOut` · guard: **none**

**Precondition** — pool balances unequal

**Impact** — keepers get a size derived from the excess of the other token (vETH excess used as WETH input) and the equal-balance case reverts

**Description** — `amountIn` is the surplus of `tokenOut`, not an input size for `tokenIn`, and is only correct if both tokens trade exactly 1:1.

---

## [Low] 10. takeLoan Is Payable And Traps ETH

> factory → `takeLoan{value: x}()`

`VirtualToken.takeLoan` · guard: **none**

**Precondition** — factory forwards ETH

**Impact** — ETH sent is not minted or recorded and becomes backing nobody owns

**Description** — `takeLoan` is `payable` but never uses `msg.value`.

---

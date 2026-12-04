# QuillShield audit: Lambo.win (code4rena_lambowin_2025_02)

Skill: quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis (BSA, the full-audit plugin) with the layer plugins it references (semantic guard, state invariant, reentrancy, oracle/flash loan, proxy/upgrade, input/arithmetic, external call, signature/replay, DoS/griefing). Output follows the BSA finding format and tiered depth (PoC only for Critical/High).

Scope: src/LamboFactory.sol, src/LamboToken.sol, src/LamboVEthRouter.sol, src/VirtualToken.sol, src/rebalance/LamboRebalanceOnUniwap.sol, src/Utils/LaunchPadUtils.sol, src/libraries/UniswapV2Library.sol.

## Phase 1: Behavioral decomposition

```
Contract: VirtualToken
Type: Token (ERC20, debt-restricted)
States: lastLoanBlock, loanedAmountThisBlock, _debt, whiteList, validFactories
Key Invariants:
  - totalSupply(vETH) backed 1:1 by underlying (ETH or ERC20) except loaned (debt) amount
  - balanceOf(u) >= _debt[u] after every transfer
  - loanedAmountThisBlock <= 300 ether
Privileged Roles: owner (factories, whitelist), valid factory (takeLoan/repayLoan), whitelisted (cashIn/cashOut)
Value Entry/Exit: cashIn, cashOut
Engines: ETE yes, ACTE lite, SITE lite

Contract: LamboFactory
Type: DeFi (launchpad)
Key Invariants: each launch gets new LamboToken + new V2 pair; LP burned
Privileged Roles: owner (vToken whitelist); createLaunchPad is public
Value Entry/Exit: takeLoan to pair, LP to address(0)
Engines: ETE, ACTE, SITE

Contract: LamboVEthRouter
Type: DeFi (DEX router)
Key Invariants: user pays amountXIn+fee, receives refund of rest; sells pay out amount - fee
Privileged Roles: owner (feeRate, fee receiver)
Value Entry/Exit: buyQuote (ETH in), sellQuote (ETH out), createLaunchPadAndInitialBuy
Engines: ETE, ACTE, SITE

Contract: LamboRebalanceOnUniwap
Type: DeFi + Proxy (UUPS)
Key Invariants: rebalance ends with profit > 0 in WETH; only Morpho calls callback
Privileged Roles: owner (upgrade, extractProfit); rebalance is public
Value Entry/Exit: Morpho flash loan, OKX router swap, vETH cashIn/cashOut
Engines: ETE, ACTE, SITE

Contract: LamboToken / LaunchPadUtils / UniswapV2Library
Type: Token / Utility
Engines: LamboToken ETE, ACTE lite, SITE lite; libraries ACTE lite, SITE lite
```

## Phase 2-4: Findings

### [F-1] VirtualToken.cashIn mints msg.value instead of the deposited amount
Severity: High  |  Confidence: 70%
Location: src/VirtualToken.sol#L72-L80, cashIn()
Root Cause: For an ERC20 underlying, `_transferAssetFromUser(amount)` pulls `amount` of the ERC20 but `_mint(msg.sender, msg.value)` mints the attached ETH value. The supply-backing invariant (vETH supply == underlying held) breaks for every non-native VirtualToken.
Exploit:
1. VirtualToken deployed with an ERC20 underlying (e.g. USDC); whitelisted router/user calls `cashIn(1000e6)` with `msg.value = 0`.
2. 1000e6 USDC is pulled, 0 vToken minted; user funds are stuck.
3. Alternatively a whitelisted caller sends ETH with `amount = 0`/small: vTokens are minted against ETH, then `cashOut` pays out the ERC20 underlying belonging to others.
Impact: Total loss of deposited underlying for ERC20-backed virtual tokens, or draining of ERC20 reserves with ETH that the contract cannot redeem.
Fix: `_mint(msg.sender, amount)` and in the ERC20 branch `require(msg.value == 0)`.
PoC:
```solidity
function test_cashInMintsMsgValue() public {
    VirtualToken v = new VirtualToken("vUSDC", "vUSDC", address(usdc));
    v.addToWhiteList(address(this));
    usdc.approve(address(v), 1000e6);
    v.cashIn(1000e6);
    assertEq(v.balanceOf(address(this)), 0); // 1000e6 USDC taken, nothing minted
}
```

### [F-2] Launch creation can be front-run and blocked by pre-creating the Uniswap pair
Severity: High  |  Confidence: 49%
Location: src/LamboFactory.sol#L55-L83, createLaunchPad() / _deployLamboToken()
Root Cause: `Clones.clone` uses CREATE, so the next LamboToken address is predictable from the factory nonce. `createPair(virtualLiquidityToken, quoteToken)` reverts with `PAIR_EXISTS` if anyone created it first. Uniswap V2 allows creating pairs for not-yet-deployed token addresses.
Exploit:
1. Attacker computes `quoteToken = computeCreateAddress(factory, nonce)`.
2. Attacker calls `UniswapV2Factory.createPair(vETH, quoteToken)`.
3. Every `createLaunchPad` / `createLaunchPadAndInitialBuy` reverts while that nonce is next; the nonce never advances because the tx reverts. Launchpad is permanently bricked for that factory.
Impact: Permanent DoS of all token launches from the factory at the cost of one createPair call.
Fix: Use `Clones.cloneDeterministic` with a salt including msg.sender/name, or reuse the pair if it already exists (`getPair` check) and verify its reserves are empty.
PoC:
```solidity
function test_frontrunPair() public {
    address next = vm.computeCreateAddress(address(factory), vm.getNonce(address(factory)));
    IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(address(vETH), next);
    vm.expectRevert();
    router.createLaunchPadAndInitialBuy(address(factory), "A", "A", 10 ether, 0);
}
```

### [F-3] Public createLaunchPad lets anyone exhaust the per-block loan cap
Severity: Medium  |  Confidence: 34%
Location: src/LamboFactory.sol#L65-L83, createLaunchPad(); src/VirtualToken.sol#L88-L100, takeLoan()
Root Cause: `createLaunchPad` is public with a caller-chosen `virtualLiquidityAmount`; `takeLoan` caps total loans at 300 ether per block across all factories.
Exploit:
1. Attacker calls `createLaunchPad(.., 300 ether, vETH)` at the start of each block.
2. All other launches in that block revert with "Loan limit per block exceeded".
Impact: Griefing/DoS of launches for the cost of gas; also unbounded creation of junk virtual-liquidity pools.
Fix: Restrict who can launch, bound `virtualLiquidityAmount` per launch, or charge a fee.

### [F-4] Rebalance swaps use amountOutMin = 0 and only require profit > 0
Severity: Medium  |  Confidence: 34%
Location: src/rebalance/LamboRebalanceOnUniwap.sol#L62-L114, rebalance() / _executeBuy() / _executeSell()
Root Cause: `uniswapV3SwapTo(..., amountIn, 0, pools)` has no minimum output, and the `amountOut` argument passed to `rebalance` is decoded but never enforced. The only check is `profit > 0`.
Exploit:
1. Searcher sees a public `rebalance` tx (callable by anyone).
2. Sandwiches the V3 pool so the rebalance yields 1 wei profit; keeps the arbitrage value.
Impact: Rebalance profit and peg-restoring value extracted by MEV; peg restored less than intended.
Fix: Enforce `amountOut` as min output in the swap and require `profit >= minProfit`.

### [F-5] Rebalance direction and size derived from raw pool token balances
Severity: Medium  |  Confidence: 24%
Location: src/rebalance/LamboRebalanceOnUniwap.sol#L128-L148, _getTokenBalances() / _getTokenInOut(); previewRebalance()
Root Cause: For a Uniswap V3 pool, `balanceOf(pool)` does not reflect the active-range price; it is also donation-manipulable. `amountIn = |balance - (sum/2)|` is not the amount that restores the 1:1 peg.
Exploit:
1. Donate WETH or vETH to the pool to change `previewRebalance` output.
2. Off-chain keeper relying on `previewRebalance` executes a wrong-direction or oversized rebalance.
Impact: Keepers make loss-making or ineffective rebalances; peg drifts.
Fix: Compute the required swap from `slot0` sqrtPrice and liquidity toward the target price.

### [F-6] onMorphoFlashLoan accepts an arbitrary directionMask OR-ed into the pool word
Severity: Low  |  Confidence: 20%
Location: src/rebalance/LamboRebalanceOnUniwap.sol#L71-L87, onMorphoFlashLoan()
Root Cause: Any mask other than `_BUY_MASK` is treated as sell and is OR-ed into the pool word passed to the OKX router, which interprets the upper bits as flags.

### [F-7] Router keeps 1 wei per buy and has no ETH sweep
Severity: Low  |  Confidence: 30%
Location: src/LamboVEthRouter.sol#L148-L188, _buyQuote() / receive()
Root Cause: Refund is `msg.value - amountXIn - fee - 1`, and when `msg.value == amountXIn + fee + 1` nothing is refunded; the router has `receive()` and no withdrawal, so stray ETH is locked.

### [F-8] createLaunchPadAndInitialBuy performs the initial buy with minReturn = 0
Severity: Low  |  Confidence: 15%
Location: src/LamboVEthRouter.sol#L41-L57, createLaunchPadAndInitialBuy()
Root Cause: Slippage is hard-coded to 0 for the creator's initial buy; the pool is created in the same tx so exposure is limited, but there is no user protection.

### [F-9] Uninitialized UUPS implementation and initializable LamboToken implementation
Severity: Low  |  Confidence: 15%
Location: src/rebalance/LamboRebalanceOnUniwap.sol#L18-L53 (no constructor `_disableInitializers()`); src/LamboToken.sol#L34-L42, initialize()
Root Cause: Implementations can be initialized by anyone. OZ v5 `onlyProxy` limits the UUPS impact; LamboToken implementation can be initialized by anyone to mint itself the full supply (cosmetic).

### [F-10] Fee rate can be set to 100% and fee receiver push-payment can block trading
Severity: Low  |  Confidence: 12%
Location: src/LamboVEthRouter.sol#L35-L39, updateFeeRate(); L141, L154 owner() call
Root Cause: `feeRate <= 10000` allows confiscatory fees; fee is pushed to `owner()` with a required success, so a reverting owner blocks buys and sells.

## Engine coverage summary

| Contract | ETE | ACTE | SITE | Notes |
|---|---|---|---|---|
| VirtualToken | F-1 | ok (onlyOwner/whitelist consistent) | ok (debt check in _update) | signature: N/A |
| LamboFactory | F-3 | F-3 (public launch) | F-2 | |
| LamboVEthRouter | F-7, F-8, F-10 | ok | ok (nonReentrant on all entries) | |
| LamboRebalanceOnUniwap | F-4, F-5 | ok (callback sender check) | F-6 | proxy: F-9 |
| LamboToken | N/A | F-9 | ok | |
| Libraries | N/A | N/A | ok (V2 init code hash is canonical) | |

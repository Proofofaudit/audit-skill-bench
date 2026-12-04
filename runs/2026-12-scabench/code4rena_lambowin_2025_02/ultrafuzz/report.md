# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - VirtualToken.cashIn mints msg.value instead of amount for ERC20 underlying tokens](#m-01---virtualtokencashin-mints-msgvalue-instead-of-amount-for-erc20-underlying-tokens) |
| M-02 | [[M-02] - Anyone can exhaust the per-block virtual liquidity loan cap and block launchpad creation](#m-02---anyone-can-exhaust-the-per-block-virtual-liquidity-loan-cap-and-block-launchpad-creation) |
| M-03 | [[M-03] - Pre-creating the Uniswap pair for the next LamboToken clone blocks createLaunchPad](#m-03---pre-creating-the-uniswap-pair-for-the-next-lambotoken-clone-blocks-createlaunchpad) |
| M-04 | [[M-04] - Permissionless rebalance swaps with zero minimum output, so MEV can take the rebalancing profit](#m-04---permissionless-rebalance-swaps-with-zero-minimum-output-so-mev-can-take-the-rebalancing-profit) |
| L-01 | [[L-01] - Rebalance direction is derived from raw V3 pool token balances instead of price](#l-01---rebalance-direction-is-derived-from-raw-v3-pool-token-balances-instead-of-price) |
| L-02 | [[L-02] - buyQuote keeps 1 wei of every overpayment in the router](#l-02---buyquote-keeps-1-wei-of-every-overpayment-in-the-router) |
| L-03 | [[L-03] - Router fee transfer to owner can block all buys and sells](#l-03---router-fee-transfer-to-owner-can-block-all-buys-and-sells) |
| L-04 | [[L-04] - vETH obtained outside the router cannot be redeemed by non-whitelisted holders](#l-04---veth-obtained-outside-the-router-cannot-be-redeemed-by-non-whitelisted-holders) |

The report contains 8 issues, with severity distribution 0 high, 4 medium, and 4 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `scabench-ultrafuzz-lambowin`
- Repository: `unavailable`
- Commit: `unavailable (case src is not a git checkout)`
- Elapsed time: `see run.md`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced: single-agent manual execution of the topology, no fuzz campaign)`

## [M-01] - VirtualToken.cashIn mints msg.value instead of amount for ERC20 underlying tokens

When `underlyingToken` is an ERC20, `cashIn` pulls `amount` of the underlying with `_transferAssetFromUser(amount)` but then calls `_mint(msg.sender, msg.value)` and emits `CashIn(msg.sender, msg.value)`. A non-payable ERC20 deposit has `msg.value == 0`, so the depositor receives no virtual tokens and the underlying stays locked in the contract. A caller can also attach ETH to an ERC20 cash-in and be minted virtual tokens for ETH that is not the underlying.

### Severity

- **Impact**: High: Depositors lose the full ERC20 amount they cash in.
- **Likelihood**: Low: Only VirtualToken deployments with an ERC20 underlying are affected; the vETH deployment uses the native token.
- **Source nodes**: `dynamic:class:accounting.mint-amount-mismatch`, `goal-roaming`

### Proof of Concept

1. Owner deploys VirtualToken with USDC as underlying and whitelists Alice.
2. Alice approves and calls `cashIn(1000e6)` with no ETH.
3. 1,000 USDC moves into VirtualToken and Alice is minted 0 virtual tokens.

### Remediation

Mint `amount` in `cashIn` and require `msg.value == 0` for ERC20 underlyings.

## [M-02] - Anyone can exhaust the per-block virtual liquidity loan cap and block launchpad creation

`createLaunchPad` is public for any whitelisted virtual token, and the caller chooses `virtualLiquidityAmount`, which is minted as debt-backed vETH by `VirtualToken.takeLoan`. `takeLoan` enforces a global `MAX_LOAN_PER_BLOCK = 300 ether`. An attacker can create one launchpad per block with `virtualLiquidityAmount = 300 ether` (costing only gas, since the loan needs no collateral), so every other user's `createLaunchPad` or `createLaunchPadAndInitialBuy` in that block reverts with `Loan limit per block exceeded`.

### Severity

- **Impact**: Medium: The core launch function is unavailable to other users for as long as the attacker keeps spending gas.
- **Likelihood**: Medium: Requires the attacker to pay gas every block; no capital is needed.
- **Source nodes**: `dynamic:threat:factory:loan-cap-griefing`, `market-exhaustion-boundaries`

### Proof of Concept

1. Attacker calls `createLaunchPad('x','x',300 ether, vETH)` at the start of block N.
2. Alice calls `createLaunchPadAndInitialBuy` in block N.
3. `takeLoan` reverts because `loanedAmountThisBlock + amount > 300 ether`.

### Remediation

Bound `virtualLiquidityAmount` per launch and per creator, or restrict who can create launchpads with large virtual liquidity.

## [M-03] - Pre-creating the Uniswap pair for the next LamboToken clone blocks createLaunchPad

`_deployLamboToken` uses `Clones.clone`, which deploys with CREATE, so the next quote token address is predictable from the factory's nonce. `createLaunchPad` then calls `IPoolFactory.createPair(virtualLiquidityToken, quoteToken)`, which reverts with `PAIR_EXISTS` if the pair was already created. An attacker can call the Uniswap V2 factory's `createPair(vETH, predictedClone)` ahead of each launch so the launch transaction reverts.

### Severity

- **Impact**: Medium: Launchpad creation is blocked for the targeted nonce.
- **Likelihood**: Medium: Any account can call the public Uniswap factory and compute the next clone address.
- **Source nodes**: `dynamic:threat:factory:pair-precreation`, `external-dependency-boundaries`

### Proof of Concept

1. Attacker computes the next clone address from the factory nonce.
2. Attacker calls `UniswapV2Factory.createPair(vETH, predicted)`.
3. Alice's `createLaunchPad` reverts in `createPair` with `PAIR_EXISTS`.

### Remediation

Deploy clones with `Clones.cloneDeterministic` using an unpredictable salt, or reuse an existing empty pair when `getPair` is already set.

## [M-04] - Permissionless rebalance swaps with zero minimum output, so MEV can take the rebalancing profit

`rebalance` can be called by anyone with any `directionMask` and `amountIn`; `amountOut` is decoded but never used. Both swap paths call `IDexRouter.uniswapV3SwapTo(..., amountIn, 0, pools)` with a minimum return of 0, and the only protection is `profit > 0` on the WETH balance. A searcher can move the V3 pool, call `rebalance` with a chosen size so the contract trades at the manipulated price while still showing 1 wei of profit, and back-run, capturing almost all of the arbitrage that should accrue to the protocol.

### Severity

- **Impact**: Medium: Protocol rebalancing profit is extracted by third parties.
- **Likelihood**: Medium: Any MEV searcher can sandwich the permissionless call.
- **Source nodes**: `dynamic:threat:rebalance:sandwich`, `router-exact-accounting`

### Proof of Concept

1. Searcher buys vETH in the V3 pool to move its price.
2. Searcher calls `rebalance(_BUY_MASK, amountIn, 0)` sized so profit is just above 0.
3. Searcher sells back, keeping the price difference the rebalancer should have earned.

### Remediation

Pass `amountOut` as the minimum return to `uniswapV3SwapTo` and restrict `rebalance` to a keeper role.

## [L-01] - Rebalance direction is derived from raw V3 pool token balances instead of price

`_getTokenInOut` treats `(wethBalance + vethBalance) / 2` held by the Uniswap V3 pool as the target and sizes `amountIn` from the difference. V3 pool balances include out-of-range liquidity and uncollected fees and do not represent the 1:1 price, so `previewRebalance` returns wrong direction and size, and anyone can skew it by donating tokens to the pool.

### Severity

- **Impact**: Low: Off-chain keepers receive wrong rebalance parameters; funds are protected by the profit check.
- **Likelihood**: High: Every V3 pool with concentrated liquidity.
- **Source nodes**: `externalized-state-accounting`

### Proof of Concept

1. Liquidity providers place most WETH out of range.
2. `previewRebalance` reports an imbalance.
3. The suggested trade moves the price away from 1:1.

### Remediation

Compute the direction and size from `slot0().sqrtPriceX96` and the active liquidity.

## [L-02] - buyQuote keeps 1 wei of every overpayment in the router

The refund condition is `msg.value > amountXIn + fee + 1` and the refund is `msg.value - amountXIn - fee - 1`, so one wei is always withheld from the buyer, and an overpayment of exactly 1 wei is not refunded. The withheld ETH accumulates in the router with no withdrawal function.

### Severity

- **Impact**: Low: Dust loss per transaction.
- **Likelihood**: High: Every overpaying buy.
- **Source nodes**: `boundary-tests`

### Proof of Concept

1. Buyer calls `buyQuote(token, 1 ether, 0)` with 2 ether.
2. Router refunds 1 ether minus 1 wei.
3. 1 wei stays in the router permanently.

### Remediation

Refund `msg.value - amountXIn - fee` whenever it is non-zero.

## [L-03] - Router fee transfer to owner can block all buys and sells

Both trade paths push the fee to `owner()` with a low-level call and `require(success)`. If the owner is a contract that reverts on receiving ETH, for example a multisig without a `receive` function, every buy and sell reverts.

### Severity

- **Impact**: Medium: Trading through the router stops.
- **Likelihood**: Low: Requires the trusted owner to be a contract that rejects ETH.
- **Source nodes**: `admin-config-boundaries`

### Proof of Concept

1. Owner is transferred to a contract without `receive`.
2. Trader calls `sellQuote`.
3. The fee transfer fails and the sale reverts.

### Remediation

Accrue fees in the router and let the owner withdraw them.

## [L-04] - vETH obtained outside the router cannot be redeemed by non-whitelisted holders

`cashOut` is `onlyWhiteListed`. Users who sell LamboToken directly on the Uniswap V2 pair (the pool is public) receive vETH that they can only spend back into pools; they cannot convert it to ETH unless the owner whitelists them, so value is stuck for ordinary users trading outside the router.

### Severity

- **Impact**: Medium: User funds held as vETH cannot be redeemed for ETH.
- **Likelihood**: Low: Requires users to trade the pair directly instead of through the router.
- **Source nodes**: `lifecycle-view-boundaries`

### Proof of Concept

1. Alice sells LamboToken directly through the Uniswap V2 router and receives vETH.
2. Alice calls `cashOut`.
3. The call reverts with `Only WhiteList`.

### Remediation

Allow any holder of fully backed (non-debt) vETH to cash out.

## Non-production records

Records demoted by triage (not counted in the issue totals):

- LamboToken.initialize has no access control (false-positive: the factory initializes each clone atomically and the implementation holds no value).
- createLaunchPadAndInitialBuy buys with minReturn 0 (false-positive: pool creation and buy are atomic in one transaction).

# Security Review — BakerFi MultiStrategyVault

**Scope:** 20 files (core vault, hooks, router, supply & leverage strategies)
**Method:** accounting-first review across 12 attack lenses
**Findings:** 2 High · 4 Medium · 3 Low · 1 Info

BakerFi is an ERC-4626-style vault (`MultiStrategyVault`) that takes a single asset (typically WETH), mints `brETH` shares priced via a Rebase (`totalAssets`/`totalSupply`), and spreads the deposited assets across a weighted set of `IStrategy` contracts. Strategies come in two shapes: simple *supply* strategies (`StrategySupply{AAVEv3,ERC4626,Morpho}`) that park assets in a lending market, and *leverage* strategies (`StrategyLeverage{AAVEv3,MorphoBlue}`) that recursively borrow via a flash loan to amplify yield. Share value is the sum of each strategy's `totalAssets()`. A performance fee mints shares to the treasury on profitable harvests; a withdrawal fee is taken on redemption. A separate `VaultRouter` batches token/vault operations via an encoded command dispatcher.

The vault's solvency rests on one invariant: **`sum(strategy.totalAssets())` and the amount a strategy actually returns on `undeploy()` must both be denominated in the underlying asset.** Two strategy-layer defects break that invariant for the ERC4626 supply strategy, which reports and returns *shares* where the vault expects *assets*. The remaining issues concern oracle freshness on the pricing path, unbounded swap slippage under a zero-slippage config, and a withdrawal division with no zero guard.

## Systemic observations

The three supply strategies implement `_getBalance()` and `_undeploy()` inconsistently. `StrategySupplyAAVEv3` and `StrategySupplyMorpho` return underlying-asset quantities; `StrategySupplyERC4626` returns vault *shares*. The base contract even declares a `WithdrawalValueMismatch` error that is never used — the guard that would have caught this class of desync was planned and left unwired.

## H-1. `StrategySupplyERC4626::_getBalance()` returns vault shares instead of underlying assets, mispricing the whole vault

**Description:**

`StrategySupplyBase::totalAssets()` returns `getBalance()`, which the `MultiStrategyVault` sums as the asset value of the strategy and uses directly to price `brETH` shares (`convertToShares`/`convertToAssets`, deposit, redeem). `StrategySupplyERC4626::_getBalance()` (src/contracts/core/strategies/StrategySupplyERC4626.sol:57) returns `_vault.balanceOf(address(this))` — the strategy's balance of the *downstream ERC4626 share token*, not the underlying asset it represents. For any yield-bearing ERC4626 vault the share-to-asset rate is not 1, and it drifts upward as yield accrues, so the strategy systematically under-reports its asset value. The sibling strategies do this correctly (`StrategySupplyMorpho` uses `expectedSupplyAssets`, `StrategySupplyAAVEv3` reads the rebasing aToken balance). Consequence: `totalAssets()` is wrong whenever an ERC4626 supply strategy is used, so every deposit and redemption is mispriced — late depositors buy shares too cheaply and early redeemers are over- or under-paid relative to the true backing.

**Recommended Mitigation:**

Return the asset value of the held shares: `_vault.convertToAssets(_vault.balanceOf(address(this)))`.

**Fix review:**

## H-2. `StrategySupplyBase::undeploy()` reports the requested amount, not the amount actually withdrawn, and the `WithdrawalValueMismatch` guard is never enforced

**Description:**

`StrategySupplyBase::undeploy()` (src/contracts/core/strategies/StrategySupplyBase.sol:116) transfers `withdrawalValue = _undeploy(amount)` (the real amount pulled from the market) to the vault but then `return amount` — the *requested* amount. `MultiStrategy::_deallocateAssets()` accumulates these return values into `totalUndeployed`, and `VaultBase::_redeemInternal()` pays the redeemer based on that figure while the vault only actually received `withdrawalValue`. When the two differ, the vault credits the user more asset than it holds, drawing down other depositors' funds (insolvency) or reverting the final transfer (withdrawal DoS). The gap is small (rounding) for the Morpho strategy but large for `StrategySupplyERC4626`, whose `_undeploy()` returns `_vault.withdraw(...)` — the ERC4626 *shares* burned, not the assets withdrawn. The declared-but-unused `WithdrawalValueMismatch` error shows the intended invariant (`withdrawalValue == amount`) was never wired in.

**Recommended Mitigation:**

Return `withdrawalValue` from `undeploy()` so the vault accounts for what it actually received, and fix `StrategySupplyERC4626::_undeploy()` to return assets withdrawn rather than shares burned. Optionally enforce the `WithdrawalValueMismatch` check for strategies that must deliver an exact amount.

**Fix review:**

## M-1. `StrategyLeverage::totalAssets()` prices the position with staleness and confidence checks disabled

**Description:**

`StrategyLeverage::totalAssets()` (src/contracts/core/strategies/StrategyLeverage.sol) builds `IOracle.PriceOptions({maxAge: 0, maxConf: 0})` and feeds it into `_toDebt → getSafeLatestPrice`, whereas `harvest()` and `_undeploy()` use the configured `getPriceMaxAge()`/`getPriceMaxConf()`. Because `totalAssets()` is the value the vault uses to price `brETH` on deposit and redemption, a leverage strategy's contribution to share price is read from an oracle with no freshness or confidence bound. If a stale or low-confidence price is accepted here, deposits and withdrawals execute at a wrong share price. (The concrete impact depends on the `IOracle` implementation, which is out of scope, so this is rated Medium.)

**Recommended Mitigation:**

Use the same configured `maxAge`/`maxConf` in `totalAssets()` as in `harvest()`/`_undeploy()`.

**Fix review:**

## M-2. Leverage strategy swaps run with `amountOutMinimum = 0` when `getMaxSlippage()` is zero

**Description:**

In `StrategyLeverage::_convertToCollateral()` and `_convertToDebt()` the slippage floor is computed only inside `if (getMaxSlippage() > 0)`; otherwise `amountOutMinimum` stays `0`. With a zero-slippage configuration, the Uniswap/Aerodrome swaps that every deploy and undeploy performs run with no minimum-out, so a searcher can sandwich them and extract value from vault funds (not from a user who chose the swap). The guard is inverted from what is safe: a zero setting should be rejected, not treated as "no protection".

**Recommended Mitigation:**

Treat `getMaxSlippage() == 0` as invalid (or always derive `amountOutMinimum` from the oracle), so a swap can never execute with a zero minimum.

**Fix review:**

## M-3. `MultiStrategy::_deallocateAssets()` divides by `totalAssets` with no zero guard, bricking withdrawals in a total-loss state

**Description:**

`_deallocateAssets()` (src/contracts/core/MultiStrategy.sol) computes `fractAmount = (amount * currentAssets[i]) / totalAssets` where `totalAssets` is the summed strategy balance. If every strategy reports zero (total loss, or before any deploy) while `brETH` shares still exist, the division reverts and all withdrawals/redemptions revert — depositors cannot exit even for the residual. The proportional rounding-down can also leave `totalUndeployed` slightly below the requested `withdrawAmount`.

**Recommended Mitigation:**

Guard `totalAssets == 0` (return early or distribute by weight) so redemption degrades gracefully instead of reverting.

**Fix review:**

## M-4. Leverage `harvest()` does not report profit/loss when a debt adjustment occurs

**Description:**

In `StrategyLeverage::harvest()`, profit/loss is only computed and returned (`balanceChange`) inside the `if (deltaDebt == 0)` branch. When the harvest triggers an LTV rebalance (`deltaDebt != 0`), `_deployedAssets` is still updated to `newDeployedAmount` but `balanceChange` stays `0`, so `MultiStrategy::_harvestStrategies()` reports no change and `VaultBase::_harvestAndMintFees()` mints no performance fee for the profit realized in that harvest. The treasury silently loses fees on any harvest that also rebalances.

**Recommended Mitigation:**

Compute and return the profit/loss regardless of whether `deltaDebt` is zero.

**Fix review:**

## L-1. `MultiStrategy::removeStrategy()` emits `RemoveStrategy` with the wrong address

**Description:**

After the swap-and-pop, `removeStrategy()` emits `RemoveStrategy(address(_strategies[lastIndex]))`, but `_strategies[lastIndex]` is the surviving strategy that was just moved into the removed slot, not the strategy being removed. Off-chain consumers tracking strategy membership are misled.

**Recommended Mitigation:**

Cache the removed strategy's address before overwriting and emit that.

**Fix review:**

## L-2. Per-wallet deposit cap is trivially bypassable

**Description:**

`VaultBase::_depositInternal()` enforces `getMaxDeposit()` against `balanceOf(msg.sender)`, but shares are transferable and deposits can name any `receiver`, so a user can bypass the cap by depositing to fresh addresses or moving shares out between deposits. The cap provides no real limit.

**Recommended Mitigation:**

If a per-identity cap is intended, track cumulative deposited assets per account independently of share balance; otherwise document that the cap is advisory.

**Fix review:**

## L-3. `VaultBase::_redeemInternal()` uses `transfer()` and ignores the return value on the ERC20 asset branch

**Description:**

The non-ETH redemption branch calls `IERC20Upgradeable(_asset()).transfer(receiver, amount - fee)` and `.transfer(getFeeReceiver(), fee)` without `SafeERC20` and without checking the boolean. For a non-standard asset (no return value, or no-revert-on-failure) a failed transfer is treated as success, and the shares are already burned — the redeemer loses the assets.

**Recommended Mitigation:**

Use `safeTransfer` for both payouts.

**Fix review:**

## I-1. `StrategySupplyBase::harvest()` is permissionless

**Description:**

`harvest()` on the supply strategies carries no access control or reentrancy guard; anyone can call it. It only recomputes `_deployedAmount` from `getBalance()` and emits events, so impact is limited to accounting bookkeeping, but it is inconsistent with the owner-gated `deploy`/`undeploy`.

**Recommended Mitigation:**

Restrict `harvest()` to the owner/vault if the accounting sync is meant to be controlled.

**Fix review:**

## Unverified leads

- `VaultBase::_harvestAndMintFees` — performance-fee share math (`feeInEth.mulDivUp(totalSupply, currentPosition * PERCENTAGE_PRECISION)`) — could not establish a concrete over/under-mint without the `PERCENTAGE_PRECISION`/fee-scale constants, which resolve consistently across the reviewed files.
- `VaultRouter` command dispatcher — `inputMapping`/`outputMapping` are masked with `uint16(... & THIRTY_TWO_BITS_MASK)` (a 32-bit mask truncated to 16 bits) — possible mapping-index truncation, but no asset-loss path established because the router holds only transient, caller-supplied funds within a single `execute`.

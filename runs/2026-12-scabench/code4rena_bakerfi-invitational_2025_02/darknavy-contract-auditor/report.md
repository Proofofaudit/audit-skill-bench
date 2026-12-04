# 🔐 contract-auditor — BakerFi (code4rena_bakerfi-invitational_2025_02)

`contracts/core/MultiCommand.sol` · `contracts/core/MultiStrategy.sol` · `contracts/core/MultiStrategyVault.sol` · `contracts/core/Vault.sol` · `contracts/core/VaultBase.sol` · `contracts/core/VaultRouter.sol` · `contracts/core/hooks/UseLeverage.sol` · `contracts/core/hooks/UseOracle.sol` · `contracts/core/hooks/UsePermitTransfers.sol` · `contracts/core/hooks/UseTokenActions.sol` · `contracts/core/hooks/UseIERC4626.sol` · `contracts/core/hooks/swappers/UseUnifiedSwapper.sol` · `contracts/core/router/Commands.sol` · `contracts/core/strategies/StrategyLeverage.sol` · `contracts/core/strategies/StrategyLeverageAAVEv3.sol` · `contracts/core/strategies/StrategyLeverageMorphoBlue.sol` · `contracts/core/strategies/StrategySupplyAAVEv3.sol` · `contracts/core/strategies/StrategySupplyBase.sol` · `contracts/core/strategies/StrategySupplyERC4626.sol` · `contracts/core/strategies/StrategySupplyMorpho.sol` · default · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Router Pull/Push-From Commands Spend Any User's Approval |
| 2 | High | Router Vault Redeem/Withdraw Accepts Arbitrary Share Owner |
| 3 | High | ERC4626 Supply Strategy Reports Vault Shares As Assets |
| 4 | Medium | Permissionless Supply Strategy Harvest Erases Performance Fees |
| 5 | Medium | Supply Strategy Undeploy Never Reduces Deployed Baseline |
| 6 | Medium | Supply Strategy Undeploy Returns Requested Not Withdrawn Amount |
| 7 | Medium | Added Strategies Lack Vault Allowance So Deposits Revert |
| 8 | Medium | Withdrawals Revert When Any Strategy Holds Zero Assets |
| 9 | Medium | Max Deposit Cap Checks Caller Not Receiver |
| 10 | Medium | Vault Mint And Withdraw Round In User's Favor |
| 11 | Medium | Leverage Swaps Have No Minimum Output When Slippage Unset |
| 12 | Medium | Supply Strategies Mix Native And 18-Decimal Units |
| 13 | Low | ERC4626 Max Functions Ignore Pause And Deposit Cap |
| 14 | Low | Unchecked ERC20 Transfer In Redemption |
| 15 | Low | Pull Token Dispatch Compares Full Action Word |
| 16 | Low | Excess ETH Sent To Router Is Claimable By Anyone |
| 17 | Low | Performance Fee Uses Pre-Harvest Assets And Skips Profit On Debt Adjust |
| 18 | Low | Leverage totalAssets Uses Unbounded-Age Oracle Price |
| 19 | Low | Disabling One Route Revokes Approvals Shared By Others |
| 20 | Low | Rebalance Deploys Zero Amount When Vault Balance Empty |
| 21 | Low | Removing Last Weighted Strategy Divides By Zero |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| VaultBase.sol | 11 / 11 | DFS: deposit/mint/withdraw/redeem/native paths, pause |
| Vault.sol | 2 / 2 | DFS: initialize, rebalance |
| MultiStrategyVault.sol | 2 / 2 | DFS: initialize, rebalance |
| MultiStrategy.sol | 3 / 3 | DFS: setWeights, addStrategy, removeStrategy (+internal alloc paths) |
| VaultRouter.sol / MultiCommand.sol | 2 / 2 | DFS: initialize, execute and every dispatch handler |
| UseIERC4626.sol | 2 / 2 | DFS: approve/unapproveTokenForVault |
| UseUnifiedSwapper.sol | 2 / 2 | DFS: enableRoute, disableRoute, swap; Uni/Aerodrome libraries boundary-check |
| UseTokenActions/UsePermitTransfers/Commands/UseLeverage/UseOracle | internal | DFS of internal helpers via callers |
| StrategyLeverage.sol (+AAVEv3, MorphoBlue) | 7 / 7 | DFS: deploy, undeploy, harvest, onFlashLoan, setDebtOracle, initialize x2; Settings/FlashLender boundary-check |
| StrategySupplyBase.sol (+AAVEv3, ERC4626, Morpho) | 3 / 3 | DFS: deploy, undeploy, harvest |

---

## [Critical] 1. Router Pull/Push-From Commands Spend Any User's Approval

> `VaultRouter.execute([PULL_TOKEN_FROM(token, victim, amt), SWEEP_TOKENS(token, attacker)])`
> >   → `_handlePullTokenFrom()` → `pullTokenFrom(token, from, amount)`
> >     → `safeTransferFrom(victim, router, amount)` → **victim approval drained to attacker**

`VaultRouter._handlePullTokenFrom / _handlePushTokenFrom` · guard: **none**

**Precondition** — victim has an outstanding ERC20 allowance to VaultRouter (required for normal router deposits); attacker is any EOA

**Impact** — every token balance a user approved to the router can be stolen up to the allowance; with max approvals this is the user's full wallet balance

**Description** — `pullTokenFrom` and `pushTokenFrom` take `from` from attacker-controlled calldata and only check `token.allowance(from, address(this))`, never that `from == msg.sender`, so anyone can move a victim's approved tokens into the router (then `SWEEP_TOKENS` to self) or directly to any `to`.

**Assumptions** — assumes users grant standing approvals to the router as the UI flow requires; confirmed no whitelist on `execute`.

```diff
- if (token.allowance(from, address(this)) < amount) revert NotEnoughAllowance();
+ if (from != msg.sender) revert NotEnoughAllowance(); // only pull from the caller
```

---

## [High] 2. Router Vault Redeem/Withdraw Accepts Arbitrary Share Owner

> `VaultRouter.execute([ERC4626_VAULT_REDEEM(vault, shares, attacker, victim)])`
> >   → `redeemVault(vault, shares, receiver, owner)`
> >     → `Vault.redeem(shares, attacker, victim)` (msg.sender = router) → **victim's shares redeemed to attacker**

`VaultRouter._handleVaultRedeem / _handleVaultWithdraw` · guard: **none**

**Precondition** — victim approved vault shares to the router (needed to redeem through the router)

**Impact** — attacker redeems the victim's vault position up to the share allowance and receives the underlying assets

**Description** — `owner` is decoded from caller calldata and passed straight to `vault.redeem/withdraw`; the vault checks `allowance(holder, router)`, which the victim granted to the router, so any caller can spend it for their own `receiver`.

**Assumptions** — router must be whitelisted on the vault (it has to be for router flows to work).

```diff
- uint256 assets = redeemVault(vault, shares, receiver, owner);
+ if (owner != msg.sender) revert InvalidOwner();
+ uint256 assets = redeemVault(vault, shares, receiver, owner);
```

---

## [High] 3. ERC4626 Supply Strategy Reports Vault Shares As Assets

> `Vault.deposit()` / `Vault.redeem()`
> >   → `StrategySupplyERC4626.totalAssets()` → `_vault.balanceOf(this)` **(shares)**
> >     → `VaultBase` share price from wrong unit → **mispriced deposits and withdrawals**

`StrategySupplyERC4626._getBalance / _deploy / _undeploy` · guard: **none**

**Precondition** — underlying ERC4626 vault share price != 1 (any yield-bearing vault)

**Impact** — BakerFi vault `totalAssets` is understated by the underlying share price; depositors get too many shares and existing holders are diluted, profit never registers in `harvest`, and `_deploy` returns shares so `_deployedAmount` is in shares

**Description** — `_getBalance` returns `_vault.balanceOf(address(this))` and `_deploy` returns `_vault.deposit(...)` (shares) while `undeploy` and the BakerFi vault treat these values as asset amounts; `convertToAssets` is never applied.

**Assumptions** — assumes the integrated vault accrues yield (share price above 1).

```diff
- return _vault.balanceOf(address(this));
+ return _vault.convertToAssets(_vault.balanceOf(address(this)));
```

---

## [Medium] 4. Permissionless Supply Strategy Harvest Erases Performance Fees

> `StrategySupplyBase.harvest()` (any caller)
> >   → `_deployedAmount = newBalance`
> >     → later `Vault.rebalance(HARVEST)` sees balanceChange 0 → **no performance fee minted**

`StrategySupplyBase.harvest` · guard: **none**

**Precondition** — any EOA; strategy has accrued yield

**Impact** — protocol performance fee on all accrued yield is lost each time someone front-runs the manager's harvest; cost is gas only

**Description** — `harvest` has no `onlyOwner`, so anyone can reset the `_deployedAmount` baseline to the current balance, and the vault's later `_harvestAndMintFees` receives `balanceChange == 0`.

**Assumptions** — vault relies on strategy `harvest` return for fees (confirmed in VaultBase L139).

```diff
- function harvest() external returns (int256 balanceChange) {
+ function harvest() external onlyOwner returns (int256 balanceChange) {
```

---

## [Medium] 5. Supply Strategy Undeploy Never Reduces Deployed Baseline

> `Vault.redeem()` → `StrategySupplyBase.undeploy(amount)`
> >   → `balance -= amount` (local only); `_deployedAmount` unchanged
> >     → next `harvest()` reports withdrawal as loss → **yield netted away, fees lost**

`StrategySupplyBase.undeploy` · guard: **none**

**Precondition** — normal user withdrawals between harvests

**Impact** — withdrawn principal is counted as a strategy loss, so real yield is offset and performance fees are under-collected; loss events/accounting are wrong

**Description** — `undeploy` decrements only a local `balance` copy and emits it, leaving `_deployedAmount` at its pre-withdrawal value, while `harvest` computes `newBalance - _deployedAmount`.

**Assumptions** — none beyond the precondition

```diff
- balance -= amount;
+ _deployedAmount = _deployedAmount > amount ? _deployedAmount - amount : 0;
```

---

## [Medium] 6. Supply Strategy Undeploy Returns Requested Not Withdrawn Amount

> `Vault.redeem()` → `_undeploy(withdrawAmount)`
> >   → `StrategySupplyBase.undeploy()` transfers `withdrawalValue` but `return amount`
> >     → `VaultBase._redeemInternal` transfers `amount` → **revert or pays from other users' idle balance**

`StrategySupplyBase.undeploy` · guard: **none**

**Precondition** — underlying market returns less than requested (rounding in Morpho/ERC4626 withdraw, ERC4626 share return)

**Impact** — redeems revert, or in MultiStrategyVault the shortfall is paid from idle vault funds belonging to others

**Description** — `undeploy` sends `withdrawalValue` to the vault yet returns the input `amount`, so callers account for assets they did not receive.

**Assumptions** — none beyond the precondition

```diff
- return amount;
+ return withdrawalValue;
```

---

## [Medium] 7. Added Strategies Lack Vault Allowance So Deposits Revert

> `MultiStrategyVault.addStrategy(s)` → `setWeights([...,w>0])`
> >   → `Vault.deposit()` → `_allocateAssets()`
> >     → `s.deploy()` → `safeTransferFrom(vault, s)` fails → **all deposits revert**

`MultiStrategy.addStrategy` · guard: **none**

**Precondition** — manager adds a strategy and gives it weight (normal operation)

**Impact** — deposits into the multi-strategy vault are DoSed until the strategy is removed; rebalances to that strategy also revert

**Description** — `MultiStrategyVault.initialize` grants `type(uint256).max` approval only to initial strategies, and `addStrategy` neither approves nor checks `asset()`, so a new strategy's `deploy` cannot pull assets.

**Assumptions** — none beyond the precondition

```diff
  _strategies.push(strategy);
+ IERC20(strategy.asset()).approve(address(strategy), type(uint256).max);
```

---

## [Medium] 8. Withdrawals Revert When Any Strategy Holds Zero Assets

> `MultiStrategyVault.redeem()` → `_deallocateAssets(amount)`
> >   → `fractAmount = amount * 0 / total = 0`
> >     → `StrategySupplyBase.undeploy(0)` → `ZeroAmount` → **all withdrawals revert**

`MultiStrategy._deallocateAssets` · guard: **none**

**Precondition** — any strategy has zero balance (newly added, weight 0, or rounding to 0 for small withdrawals)

**Impact** — users cannot withdraw until the manager rebalances or removes the strategy

**Description** — `_deallocateAssets` calls `undeploy(fractAmount)` for every strategy without skipping `fractAmount == 0`, and strategies revert on zero amounts.

**Assumptions** — none beyond the precondition

```diff
- totalUndeployed += IStrategy(_strategies[i]).undeploy(fractAmount);
+ if (fractAmount > 0) totalUndeployed += IStrategy(_strategies[i]).undeploy(fractAmount);
```

---

## [Medium] 9. Max Deposit Cap Checks Caller Not Receiver

> `Vault.deposit(assets, receiver)` repeatedly from fresh caller or to other receiver
> >   → `balanceOf(msg.sender)` used for cap → **per-wallet cap bypassed**

`VaultBase._depositInternal` · guard: **none**

**Precondition** — maxDeposit configured; any whitelisted user

**Impact** — per-wallet deposit limit is ineffective; one wallet can accumulate unlimited shares

**Description** — the cap reads `balanceOf(msg.sender)` but shares go to `receiver`, so depositing to a receiver (or through the router, whose balance is 0) never hits the limit.

**Assumptions** — none beyond the precondition

```diff
- uint256 depositInAssets = (balanceOf(msg.sender) * _ONE) / tokenPerAsset();
+ uint256 depositInAssets = (balanceOf(receiver) * _ONE) / tokenPerAsset();
```

---

## [Medium] 10. Vault Mint And Withdraw Round In User's Favor

> `VaultBase.withdraw(assets)` → `convertToShares(assets)` rounds down
> >   → burns fewer shares than assets withdrawn → **value leaks from other holders**

`VaultBase.mint / withdraw / previewMint / previewWithdraw` · guard: **none**

**Precondition** — any whitelisted user; share price > 1

**Impact** — each withdraw/mint extracts rounding dust from other holders and violates ERC4626 (previewMint/previewWithdraw must round up); `mint` mints shares from deployed amount, not the requested `shares`

**Description** — `withdraw`, `withdrawNative`, `mint`, `previewMint` and `previewWithdraw` use `toBase/toElastic(..., false)` (round down) where ERC4626 requires rounding up against the user, and `mint` does not guarantee `shares` minted.

**Assumptions** — none beyond the precondition

```diff
- shares = this.convertToShares(assets);
+ shares = Rebase(totalAssets(), totalSupply()).toBase(assets, true);
```

---

## [Medium] 11. Leverage Swaps Have No Minimum Output When Slippage Unset

> `Vault.deposit()` → `StrategyLeverage.deploy()` → `onFlashLoan` → `_supplyBorrow()`
> >   → `_convertToCollateral()` with `amountOutMinimum = 0`
> >     → `swap()` → **sandwich extracts deposit value**

`StrategyLeverage._convertToCollateral / _convertToDebt` · guard: **none**

**Precondition** — `getMaxSlippage() == 0` (default unless governor sets it); MEV searcher

**Impact** — deposits and withdrawals of leveraged amounts can be sandwiched for the full swap value

**Description** — when `maxSlippage` is 0 the code sets `amountOutMinimum = 0` instead of requiring the oracle quote, so the strategy swaps with no protection.

**Assumptions** — initial maxSlippage setting not verified in StrategyLeverageSettings.

```diff
- uint256 amountOutMinimum = 0;
- if (getMaxSlippage() > 0) {
+ uint256 amountOutMinimum;
+ {
```

---

## [Medium] 12. Supply Strategies Mix Native And 18-Decimal Units

> `Vault.deposit(USDC)` → `StrategySupplyAAVEv3.deploy()` adds native amount to `_deployedAmount`
> >   → `_getBalance()` scales aToken balance to 18 decimals
> >     → `harvest()` / `undeploy()` compare mismatched units → **fake profit fees / broken withdrawals**

`StrategySupplyAAVEv3._getBalance` · guard: **none**

**Precondition** — asset with decimals != 18 (USDC, USDT, WBTC)

**Impact** — first harvest reports ~1e12x profit and mints near-total fee shares; `totalAssets` in 18 decimals misprices vault shares vs native-unit deposits

**Description** — `_getBalance` converts the aToken balance to `SYSTEM_DECIMALS` while `deploy`, `undeploy` and the vault use native token units.

**Assumptions** — assumes a non-18-decimal asset is deployed; Morpho supply strategy does not scale, showing inconsistency.

```diff
- reserveBalance = reserveBalance.toDecimals(reserveDecimals, SYSTEM_DECIMALS);
+ // keep native asset decimals
```

---

## [Low] 13. ERC4626 Max Functions Ignore Pause And Deposit Cap

> integrator → `maxDeposit()` returns `type(uint256).max` while paused / capped

`VaultBase.maxDeposit / maxMint / maxWithdraw / maxRedeem` · guard: **none**

**Precondition** — vault paused or maxDeposit set

**Impact** — ERC4626 integrators attempt operations that revert

**Description** — the `max*` views do not account for `paused()`, whitelist or `getMaxDeposit()`, violating ERC4626.

---

## [Low] 14. Unchecked ERC20 Transfer In Redemption

> `Vault.redeem()` → `IERC20(_asset()).transfer(receiver, amount)`

`VaultBase._redeemInternal` · guard: **none**

**Precondition** — asset returns false or no bool (USDT)

**Impact** — silent failed payouts after shares are burned, or revert for tokens without return values

**Description** — redemption uses raw `transfer` instead of `safeTransfer` despite importing SafeERC20.

---

## [Low] 15. Pull Token Dispatch Compares Full Action Word

> `execute([action = PULL_TOKEN | inputMapping<<32])`

`VaultRouter.dispatch` · guard: **none**

**Precondition** — caller uses an input mapping with PULL_TOKEN

**Impact** — PULL_TOKEN cannot use call-stack inputs; command reverts InvalidCommand

**Description** — `dispatch` checks `action == Commands.PULL_TOKEN` instead of `actionToExecute`, so mapping bits break the match; mappings are also truncated with `uint16(...)`.

---

## [Low] 16. Excess ETH Sent To Router Is Claimable By Anyone

> `execute{value: x}` without matching WRAP_ETH
> >   → later caller `WRAP_ETH` + `SWEEP_TOKENS` → **takes leftover ETH**

`MultiCommand.execute` · guard: **none**

**Precondition** — user overpays or leaves residual ETH/tokens in router

**Impact** — residual funds in the router are taken by the next caller

**Description** — `execute` is payable but never reconciles `msg.value` against `WRAP_ETH` usage or refunds remainder.

---

## [Low] 17. Performance Fee Uses Pre-Harvest Assets And Skips Profit On Debt Adjust

> `Vault.rebalance(HARVEST)` → `_harvestAndMintFees()`

`VaultBase._harvestAndMintFees` · guard: **none**

**Precondition** — strategy reports profit

**Impact** — fee share count computed against `currentPosition` taken before harvest; StrategyLeverage.harvest returns 0 change when `deltaDebt > 0`, dropping that profit from fees

**Description** — `sharesToMint` divides by pre-harvest `currentPosition`, and `StrategyLeverage.harvest` (L452-466) updates `_deployedAssets` without reporting profit when it adjusts debt.

---

## [Low] 18. Leverage totalAssets Uses Unbounded-Age Oracle Price

> `Vault.deposit()` → `totalAssets()` → `_toDebt(maxAge: 0)`

`StrategyLeverage.totalAssets` · guard: **none**

**Precondition** — oracle stale

**Impact** — share price for deposits/withdrawals uses stale price while undeploy uses fresh-price checks

**Description** — `totalAssets` passes `PriceOptions({maxAge: 0, maxConf: 0})`, disabling staleness checks for the vault's pricing input.

---

## [Low] 19. Disabling One Route Revokes Approvals Shared By Others

> `disableRoute(A,B)` → `approve(router, 0)` for A and B

`UseUnifiedSwapper.disableRoute` · guard: **none**

**Precondition** — two routes share token and router

**Impact** — remaining enabled routes revert on swap until re-enabled

**Description** — `disableRoute` zeroes token approvals for the router without checking other routes using the same token/router pair.

---

## [Low] 20. Rebalance Deploys Zero Amount When Vault Balance Empty

> `rebalance(REBALANCE_STRATEGIES)` with positive delta before matching undeploy

`MultiStrategy._rebalanceStrategies` · guard: **none**

**Precondition** — positive delta processed while vault idle balance is 0

**Impact** — rebalance reverts (`deploy(0)`); duplicate `indexes` are not rejected

**Description** — `amount` is capped to `balanceOf` and may be 0, and `deploy` reverts on zero; indexes are not checked for duplicates or bounds before use.

---

## [Low] 21. Removing Last Weighted Strategy Divides By Zero

> `removeStrategy(i)` where `_weights[i] == _totalWeight`
> >   → `_allocateAssets()` → `/ _totalWeight (0)`

`MultiStrategy.removeStrategy` · guard: **none**

**Precondition** — manager removes the only weighted strategy

**Impact** — removal reverts; if undeploy returns less than `strategyAssets`, reallocation over-deploys and reverts

**Description** — `removeStrategy` reduces `_totalWeight` before `_allocateAssets(strategyAssets)` and uses the pre-withdraw estimate instead of the amount actually received.

---

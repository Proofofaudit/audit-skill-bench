# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - VaultRouter PULL_TOKEN_FROM and PUSH_TOKEN_FROM let any caller move tokens of any address that approved the router](#h-01---vaultrouter-pulltokenfrom-and-pushtokenfrom-let-any-caller-move-tokens-of-any-address-that-approved-the-router) |
| H-02 | [[H-02] - VaultRouter ERC4626 redeem and withdraw commands accept an arbitrary owner, letting anyone redeem shares approved to the router](#h-02---vaultrouter-erc4626-redeem-and-withdraw-commands-accept-an-arbitrary-owner-letting-anyone-redeem-shares-approved-to-the-router) |
| H-03 | [[H-03] - StrategySupplyERC4626 reports vault shares as asset amounts](#h-03---strategysupplyerc4626-reports-vault-shares-as-asset-amounts) |
| H-04 | [[H-04] - MultiStrategy withdrawals revert when any strategy holds zero assets](#h-04---multistrategy-withdrawals-revert-when-any-strategy-holds-zero-assets) |
| H-05 | [[H-05] - StrategySupplyAAVEv3 scales the aToken balance to 18 decimals while deposits use native decimals](#h-05---strategysupplyaavev3-scales-the-atoken-balance-to-18-decimals-while-deposits-use-native-decimals) |
| M-01 | [[M-01] - StrategySupplyBase.undeploy never reduces _deployedAmount and returns the requested amount instead of the amount withdrawn](#m-01---strategysupplybaseundeploy-never-reduces-deployedamount-and-returns-the-requested-amount-instead-of-the-amount-withdrawn) |
| M-02 | [[M-02] - Leverage strategies pass 18-decimal normalised amounts to Aave and Morpho withdraw calls](#m-02---leverage-strategies-pass-18-decimal-normalised-amounts-to-aave-and-morpho-withdraw-calls) |
| M-03 | [[M-03] - addStrategy does not approve the new strategy to pull the vault asset](#m-03---addstrategy-does-not-approve-the-new-strategy-to-pull-the-vault-asset) |
| M-04 | [[M-04] - Per-wallet maximum deposit is checked against msg.sender instead of the receiver](#m-04---per-wallet-maximum-deposit-is-checked-against-msgsender-instead-of-the-receiver) |
| L-01 | [[L-01] - removeStrategy can divide by zero and reallocates the reported rather than the received amount](#l-01---removestrategy-can-divide-by-zero-and-reallocates-the-reported-rather-than-the-received-amount) |
| L-02 | [[L-02] - ERC4626 withdraw and mint round in the user's favour](#l-02---erc4626-withdraw-and-mint-round-in-the-users-favour) |
| L-03 | [[L-03] - ERC4626 max and preview functions ignore pause, deposit limits and withdrawal fees](#l-03---erc4626-max-and-preview-functions-ignore-pause-deposit-limits-and-withdrawal-fees) |
| L-04 | [[L-04] - Performance fee is only charged on manager rebalance, so yield is not harvested before deposits and withdrawals](#l-04---performance-fee-is-only-charged-on-manager-rebalance-so-yield-is-not-harvested-before-deposits-and-withdrawals) |
| L-05 | [[L-05] - StrategyLeverage.harvest drops profit or loss when it also rebalances debt](#l-05---strategyleverageharvest-drops-profit-or-loss-when-it-also-rebalances-debt) |
| L-06 | [[L-06] - PULL_TOKEN command is matched on the full action word, so input mappings make it revert](#l-06---pulltoken-command-is-matched-on-the-full-action-word-so-input-mappings-make-it-revert) |
| L-07 | [[L-07] - Vault pays out with unchecked IERC20.transfer](#l-07---vault-pays-out-with-unchecked-ierc20transfer) |

The report contains 16 issues, with severity distribution 5 high, 4 medium, and 7 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `scabench-ultrafuzz-bakerfi`
- Repository: `unavailable`
- Commit: `unavailable (case src is not a git checkout)`
- Elapsed time: `see run.md`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced: single-agent manual execution of the topology, no fuzz campaign)`

## [H-01] - VaultRouter PULL_TOKEN_FROM and PUSH_TOKEN_FROM let any caller move tokens of any address that approved the router

`VaultRouter.execute` is public and the `PULL_TOKEN_FROM` and `PUSH_TOKEN_FROM` commands take an arbitrary `from` address from calldata. `UseTokenActions.pullTokenFrom` and `pushTokenFrom` only check `token.allowance(from, address(this))` and then call `safeTransferFrom(from, ...)`; they never require `from == msg.sender`. Users must approve the router to use it, so any attacker can submit `PUSH_TOKEN_FROM(token, victim, attacker, allowance)` (or `PULL_TOKEN_FROM` followed by `SWEEP_TOKENS`) and take every token a victim has approved to the router, including unlimited approvals.

### Severity

- **Impact**: High: Direct theft of any token balance a user approved to the router.
- **Likelihood**: High: Any external account can call `execute`; approving the router is the normal usage flow.
- **Source nodes**: `dynamic:threat:router:arbitrary-from`, `admin-config-boundaries`

### Proof of Concept

1. Victim approves VaultRouter for 1,000 WETH to deposit through it.
2. Attacker calls `execute([{action: PUSH_TOKEN_FROM, data: abi.encode(WETH, victim, attacker, 1000e18)}])`.
3. The allowance check passes against the victim's approval and 1,000 WETH moves to Attacker.

### Remediation

Require `from == msg.sender` in `pullTokenFrom` and `pushTokenFrom`, or remove the `*_FROM` commands from `VaultRouter.dispatch`.

## [H-02] - VaultRouter ERC4626 redeem and withdraw commands accept an arbitrary owner, letting anyone redeem shares approved to the router

`_handleVaultRedeem` and `_handleVaultWithdraw` decode `owner` and `receiver` from calldata and call `vault.redeem(shares, receiver, owner)` / `vault.withdraw(assets, receiver, owner)` with the router as `msg.sender`. The vault checks only the owner's allowance to the router. A user who approves the router for vault shares (needed to redeem through it) can have all those shares redeemed by any caller to a receiver of the caller's choice.

### Severity

- **Impact**: High: Vault shares approved to the router are redeemed and the assets sent to the attacker.
- **Likelihood**: High: Reachable by any external caller through the public `execute` entrypoint.
- **Source nodes**: `dynamic:threat:router:share-theft`, `goal-roaming`

### Proof of Concept

1. Victim approves VaultRouter to spend its BakerFi vault shares.
2. Attacker calls `execute` with `ERC4626_VAULT_REDEEM(vault, victimShares, attacker, victim)`.
3. Vault burns Victim's shares and sends the underlying assets to Attacker.

### Remediation

Force `owner = msg.sender` in the router's redeem and withdraw handlers.

## [H-03] - StrategySupplyERC4626 reports vault shares as asset amounts

`_getBalance` returns `_vault.balanceOf(address(this))`, which is a share count, and `_deploy` returns the shares minted by `deposit` and `_undeploy` returns the shares burned by `withdraw`. `StrategySupplyBase` and the BakerFi vaults treat all three values as asset amounts. As soon as the target vault's share price differs from 1, `totalAssets()`, `_deployedAmount`, harvest profit and BakerFi share minting are wrong; yield accrued in the target vault is never reported, and `undeploy` checks `amount > balance` against shares, so withdrawals revert or pay the wrong amount.

### Severity

- **Impact**: High: Mispriced BakerFi shares let depositors gain or lose value and can block withdrawals.
- **Likelihood**: Medium: Any ERC4626 target with accrued yield (share price above 1) triggers it.
- **Source nodes**: `dynamic:class:accounting.share-asset-confusion`, `externalized-state-accounting`

### Proof of Concept

1. Target ERC4626 vault has share price 1.1 assets per share.
2. BakerFi deposits 110 assets through the strategy and receives 100 shares; `deploy` returns 100.
3. `totalAssets()` reports 100 instead of 110, so BakerFi mints shares as if 10% of the deposit had vanished.

### Remediation

Return `_vault.convertToAssets(_vault.balanceOf(address(this)))` from `_getBalance`, return `amount` from `_deploy`, and return the withdrawn `amount` from `_undeploy`.

## [H-04] - MultiStrategy withdrawals revert when any strategy holds zero assets

`_deallocateAssets` computes `fractAmount = amount * currentAssets[i] / totalAssets` for every strategy and always calls `undeploy(fractAmount)`. For a strategy with zero assets (for example one just added with `addStrategy`, which pushes weight 0, or one whose weight was set to 0) `fractAmount` is 0, and `StrategySupplyBase.undeploy` reverts with `ZeroAmount` while `StrategyLeverage._undeploy` reverts in `_calcDeltaPosition` with `InvalidPercentageValue`. Every `withdraw`/`redeem` of the MultiStrategyVault then reverts until the manager funds or removes that strategy, freezing user funds.

### Severity

- **Impact**: High: All user withdrawals are blocked.
- **Likelihood**: Medium: Happens after the routine `addStrategy` call or a weight change that leaves a strategy empty; small withdrawals also round a small strategy's share to 0.
- **Source nodes**: `dynamic:threat:multistrategy:withdraw-dos`, `state-machine-boundaries`

### Proof of Concept

1. Manager calls `addStrategy(newStrategy)`; it has weight 0 and no assets.
2. Depositor calls `redeem(shares, depositor, depositor)`.
3. `_deallocateAssets` calls `newStrategy.undeploy(0)` which reverts, so the redeem reverts.

### Remediation

Skip strategies whose computed `fractAmount` is 0 in `_deallocateAssets`.

## [H-05] - StrategySupplyAAVEv3 scales the aToken balance to 18 decimals while deposits use native decimals

`_getBalance` converts the aToken balance with `toDecimals(reserveDecimals, SYSTEM_DECIMALS)`, but `deploy`, `undeploy`, `_deployedAmount` and the vault's asset transfers all use native token units. For a 6-decimal asset such as USDC, `totalAssets()` is 1e12 times larger than the real balance: the first harvest reports a huge profit and mints performance-fee shares, the vault share price is inflated, and `undeploy` asks Aave to withdraw 18-decimal amounts that do not exist.

### Severity

- **Impact**: High: Share pricing, fees and withdrawals are wrong by 1e12 for non-18-decimal assets.
- **Likelihood**: Medium: Requires the strategy to be deployed for a non-18-decimal asset such as USDC, a supported configuration.
- **Source nodes**: `dynamic:class:arithmetic.decimal-mismatch`, `boundary-tests`

### Proof of Concept

1. Vault uses USDC (6 decimals) with StrategySupplyAAVEv3.
2. Depositor deposits 1,000 USDC; `_deployedAmount` is 1e9.
3. `totalAssets()` returns 1e21, so share price and harvested profit are 1e12 times too high.

### Remediation

Return the aToken balance in native decimals from `_getBalance` so it matches the units used by `deploy` and `undeploy`.

## [M-01] - StrategySupplyBase.undeploy never reduces _deployedAmount and returns the requested amount instead of the amount withdrawn

`undeploy` transfers `withdrawalValue` to the vault but only decrements a local `balance` copy, so `_deployedAmount` keeps the withdrawn principal. The next `harvest` computes `getBalance() - _deployedAmount` as a loss, which hides real yield and, in `MultiStrategy._harvestStrategies`, cancels profit from other strategies so no performance fee is minted. It also returns `amount` rather than `withdrawalValue`; when the lending market returns less (Morpho rounds down), the vault transfers the larger figure to the user from other funds or reverts.

### Severity

- **Impact**: Medium: Performance fees and profit reporting are wrong; payouts can exceed what was withdrawn.
- **Likelihood**: High: Every user withdrawal through a supply strategy triggers it.
- **Source nodes**: `externalized-state-accounting`, `dynamic:class:accounting.stale-state`

### Proof of Concept

1. Vault deploys 100 into a supply strategy; `_deployedAmount` = 100.
2. Depositor withdraws 60; the strategy balance is 40 plus yield, `_deployedAmount` stays 100.
3. Manager harvests: the strategy reports a loss of about 60 and no fee is minted.

### Remediation

Subtract the withdrawn amount from `_deployedAmount` in `undeploy` and return `withdrawalValue`.

## [M-02] - Leverage strategies pass 18-decimal normalised amounts to Aave and Morpho withdraw calls

`getBalances` in StrategyLeverageAAVEv3 and StrategyLeverageMorphoBlue normalises collateral and debt to `SYSTEM_DECIMALS`, and `_undeploy` derives `deltaDebt` and `deltaCollateralAmount` from those values. `_repayAndWithdraw` then passes them unchanged to `_repay` and `_withdraw`, which call the lending market in native token units. With a non-18-decimal debt or collateral token the strategy repays or withdraws amounts off by the decimal difference, so undeploys revert or move the wrong amounts.

### Severity

- **Impact**: Medium: Withdrawals from the leverage strategy revert or settle wrong amounts for non-18-decimal markets.
- **Likelihood**: Medium: Only markets with non-18-decimal tokens are affected.
- **Source nodes**: `dynamic:class:arithmetic.decimal-mismatch`

### Proof of Concept

1. Strategy uses a 6-decimal debt token.
2. Vault calls `undeploy`; `deltaDebt` is computed in 18 decimals.
3. `_repay(deltaDebt)` asks the market to repay 1e12 times the intended debt and reverts.

### Remediation

Convert normalised amounts back to native decimals before calling `_repay` and `_withdraw`.

## [M-03] - addStrategy does not approve the new strategy to pull the vault asset

`MultiStrategyVault.initialize` gives each initial strategy an unlimited allowance, but `addStrategy` only pushes the strategy with weight 0. Strategies pull funds with `safeTransferFrom(msg.sender, ...)` in `deploy`, so once the manager gives an added strategy a non-zero weight, every deposit (`_allocateAssets`) and every rebalance or `removeStrategy` reallocation that deploys to it reverts.

### Severity

- **Impact**: Medium: Deposits and rebalances revert, blocking the vault's main function.
- **Likelihood**: High: Any strategy added after initialisation and then weighted triggers it.
- **Source nodes**: `admin-config-boundaries`, `lifecycle-view-boundaries`

### Proof of Concept

1. Manager calls `addStrategy(S)` and `setWeights` giving S weight 5,000.
2. Depositor calls `deposit`.
3. `S.deploy` calls `transferFrom(vault, S, amount)` without allowance and the deposit reverts.

### Remediation

Approve the vault asset for the new strategy inside `addStrategy` after checking `strategy.asset() == _asset()`.

## [M-04] - Per-wallet maximum deposit is checked against msg.sender instead of the receiver

The `getMaxDeposit()` cap is evaluated with `balanceOf(msg.sender)`, while shares are minted to `receiver`. A whitelisted user can deposit repeatedly with a fresh receiver, or have shares transferred, and accumulate any amount above the per-wallet limit.

### Severity

- **Impact**: Medium: A protocol risk limit is bypassed.
- **Likelihood**: High: Any whitelisted depositor can choose the receiver.
- **Source nodes**: `admin-config-boundaries`

### Proof of Concept

1. Max deposit is 10 ETH.
2. Depositor calls `deposit(10 ether, secondAddress)` repeatedly with new receivers.
3. Each check reads Depositor's own (zero) share balance and passes, so the receivers accumulate shares above the cap.

### Remediation

Use `balanceOf(receiver)` in the max-deposit check.

## [L-01] - removeStrategy can divide by zero and reallocates the reported rather than the received amount

`removeStrategy` subtracts the removed weight from `_totalWeight`; if that strategy held all the weight, `_allocateAssets` divides by zero and the removal reverts. It also ignores the value returned by `undeploy` and reallocates `strategyAssets`, so a shortfall makes deploys revert and a surplus stays idle in the vault. The emitted `RemoveStrategy` names the last strategy instead of the removed one.

### Severity

- **Impact**: Medium: The manager cannot remove a failing strategy in some states.
- **Likelihood**: Low: Requires removal of the only weighted strategy or a lossy undeploy.
- **Source nodes**: `state-machine-boundaries`

### Proof of Concept

1. Vault has strategies A (weight 10,000) and B (weight 0).
2. Manager calls `removeStrategy(0)`.
3. `_allocateAssets` computes `amount * w / 0` and reverts.

### Remediation

Reallocate the amount returned by `undeploy`, skip allocation when `_totalWeight` is 0, and emit the removed strategy's address.

## [L-02] - ERC4626 withdraw and mint round in the user's favour

`mint` charges `convertToAssets(shares)` rounded down and `withdraw`/`withdrawNative` burn `convertToShares(assets)` rounded down. ERC4626 requires both to round up in favour of the vault. Each call can extract a rounding unit from other holders, and `withdraw` also delivers the requested assets minus the withdrawal fee instead of burning more shares.

### Severity

- **Impact**: Low: Dust-level value transfer per call and ERC4626 non-compliance for integrators.
- **Likelihood**: High: Any user calling `mint` or `withdraw`.
- **Source nodes**: `rounding-direction-audit`

### Proof of Concept

1. Share price is not an integer.
2. User calls `withdraw(assets)`; shares burned are rounded down.
3. User receives `assets` while burning slightly fewer shares than their value.

### Remediation

Round up in `mint`, `previewMint`, `withdraw` and `previewWithdraw`.

## [L-03] - ERC4626 max and preview functions ignore pause, deposit limits and withdrawal fees

`maxDeposit` and `maxMint` return `type(uint256).max` even when the vault is paused, the caller is not whitelisted or `getMaxDeposit()` is set, and the preview functions do not deduct the withdrawal fee. Integrations that rely on ERC4626 views get wrong values and revert or receive less than previewed.

### Severity

- **Impact**: Low: View-only non-compliance.
- **Likelihood**: High: Every integration reading these views.
- **Source nodes**: `lifecycle-view-boundaries`

### Proof of Concept

1. Pauser pauses the vault.
2. Integrator reads `maxDeposit(user)` = max uint.
3. The integrator's deposit reverts.

### Remediation

Return 0 from max functions when paused or not whitelisted, apply `getMaxDeposit()`, and deduct the withdrawal fee in previews.

## [L-04] - Performance fee is only charged on manager rebalance, so yield is not harvested before deposits and withdrawals

Fees are minted only when the manager calls `rebalance` with `HARVEST_VAULT`. Users who withdraw before a harvest take accrued yield without paying the performance fee, and users who deposit just before a harvest are diluted by fee shares minted on yield they did not earn.

### Severity

- **Impact**: Low: Fee leakage and small dilution between users.
- **Likelihood**: Medium: Depends on harvest cadence.
- **Source nodes**: `time-warp-sequences`

### Proof of Concept

1. Yield accrues for a week without harvest.
2. Depositor A redeems and takes the yield without fee.
3. Depositor B deposits; the next harvest mints fee shares that dilute B.

### Remediation

Harvest and mint fees at the start of deposit and withdrawal paths.

## [L-05] - StrategyLeverage.harvest drops profit or loss when it also rebalances debt

When the LTV is above `getMaxLoanToValue()`, `harvest` calls `_adjustDebt` and then reports `balanceChange = 0` because the profit/loss branch runs only when `deltaDebt == 0`, while still overwriting `_deployedAssets`. Profit earned since the last harvest is never reported, so no performance fee is minted for it. `newDeployedAmount` is also computed before the adjustment and ignores the flash-loan fee and swap cost.

### Severity

- **Impact**: Low: Lost protocol fees and stale accounting.
- **Likelihood**: Medium: Occurs whenever harvest coincides with a deleveraging.
- **Source nodes**: `externalized-state-accounting`

### Proof of Concept

1. Position gains value and LTV rises above max.
2. Manager harvests.
3. `_adjustDebt` runs, `balanceChange` stays 0 and the profit disappears from fee accounting.

### Remediation

Compute the balance change after `_adjustDebt` and report it in both branches.

## [L-06] - PULL_TOKEN command is matched on the full action word, so input mappings make it revert

Every other command compares `actionToExecute` (the low 32 bits) but `PULL_TOKEN` compares `action == Commands.PULL_TOKEN`. When a caller sets an input mapping to feed the amount from the call stack, the action word no longer equals 0x02 and dispatch reverts with `InvalidCommand`. Separately, `inputMapping` and `outputMapping` are truncated to `uint16`, limiting mappings to two positions.

### Severity

- **Impact**: Low: Router feature unusable; no funds at risk.
- **Likelihood**: High: Any use of a mapped PULL_TOKEN.
- **Source nodes**: `packed-action-parity`

### Proof of Concept

1. User builds a PULL_TOKEN command with input mapping 1.
2. Router compares the full action word.
3. Dispatch reverts with `InvalidCommand`.

### Remediation

Compare `actionToExecute == Commands.PULL_TOKEN` and cast mappings to `uint32`.

## [L-07] - Vault pays out with unchecked IERC20.transfer

`_redeemInternal` sends assets and fees with `IERC20Upgradeable.transfer` and ignores the return value, although `SafeERC20Upgradeable` is imported. Tokens that return false or no value (USDT) either silently fail, burning the user's shares without payment, or revert.

### Severity

- **Impact**: Medium: Shares burned without payment for false-returning tokens.
- **Likelihood**: Low: Requires a non-standard vault asset.
- **Source nodes**: `external-dependency-boundaries`

### Proof of Concept

1. Vault asset returns false on failed transfer.
2. User redeems.
3. Shares burn while no tokens move.

### Remediation

Use `safeTransfer` for the receiver and fee receiver transfers.

## Non-production records

Records demoted by triage (not counted in the issue totals):

- Router WRAP_ETH / SWEEP_TOKENS leave ETH and tokens sent to the router claimable by any caller (defensive-hardening: router is designed to be stateless between transactions).
- Vault._deploy uses `safeApprove`, which reverts on a non-zero residual allowance if a strategy ever pulls less than approved (undetermined: current strategies pull the full amount).
- StrategyLeverage.totalAssets reads the oracle with `maxAge: 0` (spec-gated: depends on the oracle's interpretation of 0).

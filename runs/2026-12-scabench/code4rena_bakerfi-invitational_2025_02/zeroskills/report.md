# ZeroSkills solo run: code4rena_bakerfi-invitational_2025_02

Skills applied per their SKILL.md applicability gates: symmetry-sniper (applies: deposit/withdraw, mint/redeem, deploy/undeploy, add/remove, single vs multicall router), slot-sleuth (applies: structs/arrays/mappings, upgradeable proxies), test-terminator (applies: Hardhat test suite). Not applicable: univ4-hook-harbinger (no IHooks/BaseHook/PoolKey; the `hooks/` folder holds mixins, not Uniswap v4 hooks), vyper-vanguard (no Vyper).

Findings: 15

## 1. [High] VaultRouter lets any caller spend token approvals given to the router (PULL_TOKEN_FROM / PUSH_TOKEN_FROM with arbitrary `from`)

- File: `contracts/core/VaultRouter.sol` lines 186-253
- Function: `_handlePullTokenFrom / _handlePushTokenFrom (UseTokenActions.pullTokenFrom / pushTokenFrom)`

Symmetry-sniper authorization parity: PULL_TOKEN (pullToken) only moves msg.sender's tokens, but its sibling commands PULL_TOKEN_FROM and PUSH_TOKEN_FROM take `from` from calldata and only check token.allowance(from, router). `execute` is public with no caller check. Users must approve the router to use it, so an attacker calls execute([PUSH_TOKEN_FROM(token, victim, attacker, allowance)]) or PULL_TOKEN_FROM(victim) followed by SWEEP_TOKENS to attacker, stealing every outstanding approval (often max). Fix: require from == msg.sender, or remove these commands.

## 2. [High] VaultRouter ERC4626 redeem/withdraw accept arbitrary `owner`, letting anyone burn a victim's vault shares to themselves

- File: `contracts/core/VaultRouter.sol` lines 409-465
- Function: `_handleVaultRedeem / _handleVaultWithdraw`

Deposit/mint commands act for the caller, but the paired redeem/withdraw commands decode `owner` and `receiver` from calldata. The vault checks allowance(owner, msg.sender) where msg.sender is the router, so any user who approved the router for vault shares (needed for router redeems) can have those shares redeemed by anyone, with `receiver` set to the attacker. Fix: force owner == msg.sender.

## 3. [High] StrategySupplyBase.undeploy returns the requested amount instead of the amount withdrawn and never decreases _deployedAmount

- File: `contracts/core/strategies/StrategySupplyBase.sol` lines 110-129
- Function: `undeploy`

deploy() adds the deployed amount to _deployedAmount; its mirror undeploy() only decrements a local `balance` copy (lost write: the storage counter is never updated) and returns `amount` although only `withdrawalValue` was transferred to the vault. The vault (VaultBase._redeemInternal and MultiStrategy._deallocateAssets) trusts the returned value and transfers `amount` to the user; if the protocol returned less (rounding, ERC4626 share return, Aave/Morpho rounding) the vault pays the difference out of other users' idle funds or reverts. Because _deployedAmount stays at the pre-withdraw value, the next harvest() reports withdrawals as losses and later deposits/yield are misreported, corrupting performance-fee accounting. Fix: return withdrawalValue and subtract it from _deployedAmount.

## 4. [Medium] StrategySupplyBase.harvest is permissionless, so anyone can reset _deployedAmount and erase the profit the vault would charge fees on

- File: `contracts/core/strategies/StrategySupplyBase.sol` lines 90-105
- Function: `harvest`

deploy/undeploy are onlyOwner but harvest() has no access control, although it writes _deployedAmount. Any account can call strategy.harvest() directly right before the vault manager's rebalance(HARVEST_VAULT); the strategy records the profit and sets _deployedAmount = newBalance, so the vault's own harvest sees balanceChange = 0 and mints no performance fee. Repeating this permanently denies protocol fees. Fix: add onlyOwner.

## 5. [High] StrategySupplyERC4626 mixes vault shares with assets in deploy, undeploy and balance

- File: `contracts/core/strategies/StrategySupplyERC4626.sol` lines 43-59
- Function: `_deploy / _undeploy / _getBalance`

_deploy returns _vault.deposit(), which is shares, and _undeploy returns _vault.withdraw(), which is shares burned, while StrategySupplyBase treats both as asset amounts and transfers `withdrawalValue` of the asset token. _getBalance returns _vault.balanceOf(this) (shares) and is used as totalAssets(). Whenever the underlying ERC4626 share price differs from 1, the BakerFi vault's totalAssets and share pricing are wrong (deposits minted at wrong rate, yield never shown or shown as loss), and undeploy transfers a share-denominated amount of assets. Fix: use convertToAssets(balanceOf) and return asset amounts.

## 6. [High] Supply/leverage strategies report balances scaled to 18 decimals while deploy/undeploy use native token units

- File: `contracts/core/strategies/StrategySupplyAAVEv3.sol` lines 57-64
- Function: `_getBalance (also StrategyLeverageAAVEv3.getBalances / StrategyLeverageMorphoBlue.getBalances)`

_getBalance converts the aToken balance to SYSTEM_DECIMALS (18), so for a 6-decimal asset such as USDC totalAssets() is 1e12 times larger than the token amounts passed to deploy()/undeploy(). The vault computes shares and withdraw amounts from totalAssets, and harvest compares the scaled balance with the native-unit _deployedAmount, producing a huge fake profit and performance-fee mint. Withdrawals request scaled amounts the pool cannot pay. The leverage strategies do the same with getBalances() while flash-loan/deploy amounts stay in native units. Fix: keep one unit system (native decimals) across deploy, undeploy and totalAssets.

## 7. [Medium] MultiStrategy withdrawals revert when any strategy holds zero assets

- File: `contracts/core/MultiStrategy.sol` lines 160-175
- Function: `_deallocateAssets`

_deallocateAssets calls undeploy(fractAmount) on every strategy, including ones where currentAssets[i] == 0 (newly added strategy, weight set to 0 and rebalanced out). fractAmount is 0 and StrategySupplyBase.undeploy reverts with ZeroAmount (StrategyLeverage also reverts via _calcDeltaPosition with percentage 0). Every withdraw/redeem from the MultiStrategyVault then reverts until the manager redeploys or removes the strategy, locking user funds. Small withdrawals also hit this when rounding makes a fractAmount 0. Fix: skip strategies with fractAmount == 0, as _allocateAssets already does.

## 8. [Medium] addStrategy does not approve the vault asset nor check the strategy asset

- File: `contracts/core/MultiStrategy.sol` lines 107-112
- Function: `addStrategy`

MultiStrategyVault.initialize checks istrategies[i].asset() == iAsset and grants each initial strategy a max allowance, because strategies pull funds with safeTransferFrom(vault). The paired addStrategy path does neither. Once weights are set for a newly added strategy, every deposit (_allocateAssets) and rebalance deploy to it reverts for lack of allowance, blocking deposits; a strategy with a different asset would also be accepted and break totalAssets. Fix: mirror the initialize checks and approval in addStrategy.

## 9. [Medium] Per-wallet max deposit is checked against msg.sender, not the receiver

- File: `contracts/core/VaultBase.sol` lines 245-254
- Function: `_depositInternal`

The cap uses balanceOf(msg.sender) while shares are minted to `receiver`. A user deposits repeatedly with receiver set to a second address (or transfers shares away, or uses the VaultRouter, whose own balance is ~0), so the per-wallet limit configured by getMaxDeposit() never applies. Fix: check the receiver's balance (and decide how router deposits are attributed).

## 10. [Medium] mint and withdraw round in the user's favour (ERC4626 rounding asymmetry)

- File: `contracts/core/VaultBase.sol` lines 174-183, 323-330
- Function: `mint / withdraw / withdrawNative / previewMint / previewWithdraw`

deposit/redeem round down in the vault's favour, but their mirrors mint() charges convertToAssets(shares) rounded down and withdraw() burns convertToShares(assets) rounded down. ERC4626 requires rounding up in both. A user can mint shares for fewer assets and withdraw assets for fewer shares; repeated small round-trips drain value from other holders, and integrators relying on previewMint/previewWithdraw get wrong bounds. Fix: round up in mint/withdraw and their previews.

## 11. [Low] Vault pays withdrawals with raw ERC20 transfer and ignores the return value

- File: `contracts/core/VaultBase.sol` lines 412-422
- Function: `_redeemInternal`

Deposits use safeTransferFrom but the paired withdrawal path uses IERC20.transfer without checking the result. For tokens that return false (or USDT-style tokens with no return value, which make the call revert under the IERC20 ABI), shares are burned while the asset is not delivered, or withdrawals revert. Fix: use safeTransfer.

## 12. [Low] dispatch compares the full action word for PULL_TOKEN and truncates input/output mappings to 16 bits

- File: `contracts/core/VaultRouter.sol` lines 85-100
- Function: `dispatch`

Every command matches on actionToExecute except PULL_TOKEN, which compares `action == Commands.PULL_TOKEN`; a PULL_TOKEN with any input mapping falls through to InvalidCommand, so chained pulls cannot use call-stack values. inputMapping/outputMapping are cast through uint16, discarding mapping slots 3-4 that the documentation says are encoded in 32 bits. Multi-step router flows built on the documented encoding revert or read the wrong parameter.

## 13. [Low] StrategyLeverage.harvest drops profit/loss whenever it adjusts debt

- File: `contracts/core/strategies/StrategyLeverage.sol` lines 410-467
- Function: `harvest`

When LTV exceeds the max, harvest repays debt (deltaDebt > 0) and then sets _deployedAssets = newDeployedAmount computed from pre-adjustment balances, but balanceChange stays 0 because profit/loss is only computed when deltaDebt == 0. Accrued yield since the last harvest is written into _deployedAssets without the vault minting performance fees, and losses are hidden; newDeployedAmount also ignores the flash-loan fee and swap cost just paid.

## 14. [Low] removeStrategy can divide by zero and emits the wrong strategy address

- File: `contracts/core/MultiStrategy.sol` lines 251-279
- Function: `removeStrategy`

After `_totalWeight -= _weights[index]`, removing the only weighted strategy leaves _totalWeight = 0 and _allocateAssets divides by zero, so the manager cannot remove that strategy while it holds assets. The RemoveStrategy event logs _strategies[lastIndex], which after the swap is the strategy that was kept, not the removed one, misleading off-chain monitoring.

## 15. [Low] Upgradeable MultiStrategy has no storage gap before MultiStrategyVault state

- File: `contracts/core/MultiStrategyVault.sol` lines 50-55
- Function: `(storage layout)`

Slot-sleuth upgrade-layout check: MultiStrategyVault is a proxied implementation that inherits VaultBase (gapped) and MultiStrategy (no __gap), then declares _strategyAsset. Adding any variable to MultiStrategy in a future upgrade shifts _strategyAsset and corrupts the vault asset address. Upgrade-safety risk, no current collision.

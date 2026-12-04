# Security audit report: BakerFi (vaults, multi-strategy, router)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark snapshot, scope.txt)
- **Chain:** Ethereum / Base / Arbitrum
- **Auditor:** gebug (gebug-brainstorm + gebug-work), focused mode `audit-only`
- **Bounty platform:** Code4rena

## Executive summary

- Scope: 20 files, 4291 lines.
- **Raw findings produced by vuln-hunter**: 0 Critical + 3 High + 5 Medium + 4 Low + 0 Info.
- **Findings surviving skeptical-triager (Phase 6.5)**: 12 (8 Medium+ AFFIRM; Low skip 6.5).
- **Findings surviving PoC severity recalibration (Phase 8)**: n/a, `audit-only` mode (poc_status NOT_BUILT, severity capped at HIGH pending PoC).
- **Findings recommended for bounty submission (K3)**: 0 by the strict K3 rule (requires a PASSING PoC); all Medium+ recommended for PoC.
- No headline exploit: no PoC was built in `audit-only` mode, so `exploit/` is empty.

Coverage: code-walked VaultBase, Vault, MultiStrategy, MultiStrategyVault, VaultRouter, MultiCommand, Commands, all hooks in scope, StrategyLeverage (+AAVEv3, MorphoBlue), StrategySupplyBase (+AAVEv3, ERC4626, Morpho). PARTIAL: no fuzzing and no PoCs, so every finding is a HYPOTHESIS with poc_status NOT_BUILT. Swap libraries and flash lenders outside scope were read only at the interface level.

Attack-vector docs loaded: `lst-lrt.md` (ERC4626 vault), `lending.md`, `amm.md`, `oracle-integration.md`.

## Findings summary

| # | Severity | Title | Contract | PoC status |
|---|---|---|---|---|
| 1 | High | VaultRouter PULL_TOKEN_FROM / PUSH_TOKEN_FROM let anyone spend any user's router approval | contracts/core/hooks/UseTokenActions.sol | NOT_BUILT |
| 2 | High | Router ERC4626 redeem/withdraw accepts arbitrary owner, so anyone can redeem shares approved to the router | contracts/core/VaultRouter.sol | NOT_BUILT |
| 3 | High | StrategySupplyERC4626 reports vault shares as assets | contracts/core/strategies/StrategySupplyERC4626.sol | NOT_BUILT |
| 4 | Medium | StrategySupplyBase.harvest is permissionless, letting anyone reset _deployedAmount and erase performance fees | contracts/core/strategies/StrategySupplyBase.sol | NOT_BUILT |
| 5 | Medium | StrategySupplyBase.undeploy never reduces _deployedAmount and returns the requested amount instead of the withdrawn amount | contracts/core/strategies/StrategySupplyBase.sol | NOT_BUILT |
| 6 | Medium | MultiStrategyVault.addStrategy does not approve the new strategy, so deposits revert once it has weight | contracts/core/MultiStrategy.sol | NOT_BUILT |
| 7 | Medium | removeStrategy re-allocates the full totalAssets figure and divides by a possibly zero total weight | contracts/core/MultiStrategy.sol | NOT_BUILT |
| 8 | Medium | Decimal mismatch: strategies return 18-decimal balances but act on native-decimal amounts | contracts/core/strategies/StrategySupplyAAVEv3.sol | NOT_BUILT |
| 9 | Low | Whitelisted VaultRouter lets any address bypass the vault whitelist and per-account max deposit | contracts/core/VaultBase.sol | NOT_BUILT |
| 10 | Low | ERC4626 rounding and limits are not compliant (withdraw/mint round in the user's favor, maxDeposit ignores caps and pause) | contracts/core/VaultBase.sol | NOT_BUILT |
| 11 | Low | VaultRouter PULL_TOKEN only matches when no input mapping is set, and mappings are truncated to 16 bits | contracts/core/VaultRouter.sol | NOT_BUILT |
| 12 | Low | Vault._deploy uses safeApprove, which reverts if a previous approval was not fully consumed | contracts/core/Vault.sol | NOT_BUILT |

## Detailed findings

### 1. [HIGH] VaultRouter PULL_TOKEN_FROM / PUSH_TOKEN_FROM let anyone spend any user's router approval

- **Contract:** contracts/core/hooks/UseTokenActions.sol
- **Function:** pullTokenFrom / pushTokenFrom (via VaultRouter._handlePullTokenFrom / _handlePushTokenFrom)
- **Line:** L54-94
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

VaultRouter.execute is public (MultiCommand.sol L72) and the PULL_TOKEN_FROM and PUSH_TOKEN_FROM commands decode `from` straight from calldata (VaultRouter.sol L186-L252). pullTokenFrom/pushTokenFrom only check token.allowance(from, router) (UseTokenActions.sol L58, L91) and never check that from == msg.sender. Users must approve the router to deposit, often with unlimited allowance, so an attacker can call execute([PUSH_TOKEN_FROM(token, victim, attacker, allowance)]) and transfer the victim's tokens to themselves. Slither arbitrary-send-erc20 flags both functions. Fix: require from == msg.sender (or remove the *_FROM commands).

### 2. [HIGH] Router ERC4626 redeem/withdraw accepts arbitrary owner, so anyone can redeem shares approved to the router

- **Contract:** contracts/core/VaultRouter.sol
- **Function:** _handleVaultRedeem / _handleVaultWithdraw
- **Line:** L409-458
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

_handleVaultRedeem and _handleVaultWithdraw take `owner` and `receiver` from calldata (L419-L424, L448-L453) and call vault.redeem/withdraw(shares, receiver, owner) (UseIERC4626.sol L126-L153). In VaultBase._redeemInternal the vault only checks allowance(holder, msg.sender) where msg.sender is the router (VaultBase.sol L384-L387). Any user who approved vault shares to the router (needed for router-based withdrawals) can have those shares redeemed by anyone with receiver = attacker. Fix: force owner == msg.sender in the router.

### 3. [HIGH] StrategySupplyERC4626 reports vault shares as assets

- **Contract:** contracts/core/strategies/StrategySupplyERC4626.sol
- **Function:** _deploy / _getBalance
- **Line:** L43-59
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

_getBalance returns _vault.balanceOf(address(this)) (L58), which is a share count, and _deploy returns the shares minted by deposit (L44), while _undeploy withdraws `amount` in assets (L51). totalAssets() of the strategy, and therefore the BakerFi vault share price, the harvest profit and the undeploy balance check (StrategySupplyBase.sol L114-L115), are all wrong whenever the underlying vault's share price is not 1. Depositors get mispriced shares and withdrawals can revert or pay out the wrong amount. Fix: return _vault.convertToAssets(balanceOf) and the deposited asset amount.

### 4. [MEDIUM] StrategySupplyBase.harvest is permissionless, letting anyone reset _deployedAmount and erase performance fees

- **Contract:** contracts/core/strategies/StrategySupplyBase.sol
- **Function:** harvest
- **Line:** L90-105
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

harvest() has no onlyOwner (L90) and sets _deployedAmount = newBalance (L104). Accrued yield is only charged a performance fee when the vault calls _harvestAndMintFees (VaultBase.sol L134-L148) and receives a positive balanceChange. Anyone can call strategy.harvest() directly beforehand, so the vault's later harvest sees zero change and mints no fee shares. Fix: add onlyOwner.

### 5. [MEDIUM] StrategySupplyBase.undeploy never reduces _deployedAmount and returns the requested amount instead of the withdrawn amount

- **Contract:** contracts/core/strategies/StrategySupplyBase.sol
- **Function:** undeploy
- **Line:** L110-129
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

undeploy decrements a local `balance` (L124) but not _deployedAmount, so after withdrawals the next harvest computes newBalance - _deployedAmount as a loss and yield since the last harvest is not charged fees (or a real loss is hidden). It also returns `amount` (L128) although it transferred withdrawalValue (L118-L122). VaultBase._redeemInternal then transfers `amount` to the user (VaultBase.sol L393-L421); if the protocol returned less (rounding in Aave/Morpho/ERC4626), the shortfall is paid from other users' idle assets or the call reverts. Fix: track _deployedAmount -= amount and return withdrawalValue.

### 6. [MEDIUM] MultiStrategyVault.addStrategy does not approve the new strategy, so deposits revert once it has weight

- **Contract:** contracts/core/MultiStrategy.sol
- **Function:** addStrategy
- **Line:** L107-112
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

MultiStrategyVault only approves strategies passed to initialize (MultiStrategyVault.sol L94-L99). addStrategy pushes a new strategy with weight 0 (L107-L112) but never approves it. StrategySupplyBase.deploy pulls funds with safeTransferFrom(msg.sender) (StrategySupplyBase.sol L73), so as soon as setWeights gives the new strategy weight, every deposit (_allocateAssets L143-L153) and every rebalance deploy to it reverts. Fix: approve the asset to the strategy in addStrategy and revoke in removeStrategy.

### 7. [MEDIUM] removeStrategy re-allocates the full totalAssets figure and divides by a possibly zero total weight

- **Contract:** contracts/core/MultiStrategy.sol
- **Function:** removeStrategy
- **Line:** L251-279
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

removeStrategy undeploys strategyAssets and calls _allocateAssets(strategyAssets) (L263-L265) instead of using the amount actually received, so any rounding shortfall makes the re-deploy revert. If the removed strategy held all the weight, _totalWeight becomes 0 (L259) and _allocateAssets divides by zero (L146), so the strategy cannot be removed. Leftover allowance to the removed strategy is not revoked. Fix: allocate the returned amount and require remaining weight > 0.

### 8. [MEDIUM] Decimal mismatch: strategies return 18-decimal balances but act on native-decimal amounts

- **Contract:** contracts/core/strategies/StrategySupplyAAVEv3.sol
- **Function:** _getBalance
- **Line:** L57-64
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

StrategySupplyAAVEv3._getBalance converts the aToken balance to SYSTEM_DECIMALS (L62), and StrategyLeverageAAVEv3/MorphoBlue.getBalances do the same (StrategyLeverageAAVEv3.sol L76-L77, StrategyLeverageMorphoBlue.sol L125-L126). The vault, however, deposits, withdraws and transfers in the asset's native decimals (VaultBase.sol L227, L390-L421) and the leverage paths pass 18-decimal results of _toCollateral/_calcDeltaPosition into _withdraw/_repay (StrategyLeverage.sol L541-L556, L602-L608). For a 6-decimal asset like USDC, totalAssets is inflated by 1e12, shares are mispriced and withdrawals revert or over-withdraw. Fix: keep all strategy accounting in the asset's native decimals.

### 9. [LOW] Whitelisted VaultRouter lets any address bypass the vault whitelist and per-account max deposit

- **Contract:** contracts/core/VaultBase.sol
- **Function:** onlyWhiteListed / _depositInternal
- **Line:** L62-65, 249-254
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

onlyWhiteListed checks msg.sender (L63) and the max-deposit check uses balanceOf(msg.sender) (L251), not the receiver. When the router is whitelisted, any address deposits through it with receiver = self, and the max-deposit limit is applied to the router's own (zero) share balance, so neither control holds. Depositing directly with receiver = another address also bypasses the per-account cap.

### 10. [LOW] ERC4626 rounding and limits are not compliant (withdraw/mint round in the user's favor, maxDeposit ignores caps and pause)

- **Contract:** contracts/core/VaultBase.sol
- **Function:** withdraw / mint / maxDeposit / maxMint
- **Line:** L155-200, 323-330
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

withdraw computes shares with convertToShares rounding down (L328) and mint computes assets with convertToAssets rounding down (L179), both favoring the caller over the vault; EIP-4626 requires rounding up there. maxDeposit and maxMint always return type(uint256).max (L155-L157, L188-L190) even when the max-deposit cap or pause applies. Integrators relying on EIP-4626 semantics get wrong limits and small value can be extracted per call.

### 11. [LOW] VaultRouter PULL_TOKEN only matches when no input mapping is set, and mappings are truncated to 16 bits

- **Contract:** contracts/core/VaultRouter.sol
- **Function:** dispatch
- **Line:** L85-100
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

dispatch compares the full `action` word to Commands.PULL_TOKEN (L99) while every other command compares actionToExecute, so PULL_TOKEN with any input/output mapping reverts InvalidCommand. inputMapping and outputMapping are also cast through uint16 (L88, L91), dropping slots 3-4 of the 32-bit mapping.

### 12. [LOW] Vault._deploy uses safeApprove, which reverts if a previous approval was not fully consumed

- **Contract:** contracts/core/Vault.sol
- **Function:** _deploy
- **Line:** L122-127
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

safeApprove reverts when changing a non-zero allowance to another non-zero value (L124). If a strategy's deploy ever pulls less than `assets`, the leftover allowance makes every later deposit revert until governance intervenes.

## Fuzzing summary

Not run in this benchmark run (reduced mode, see run.md). Invariants that would be asserted: convertToShares(convertToAssets(x)) <= x; strategy totalAssets equals assets withdrawable; router holds no user tokens after execute; sum of strategy assets == vault totalAssets.

## Methodology

- Static analysis: Slither (in-scope build; arbitrary-send-erc20 on pullTokenFrom/pushTokenFrom confirmed as finding 1; unchecked-transfer in _redeemInternal noted (assets are standard ERC20s); strict-equality and reentrancy hits on governor-only paths rejected). Aderyn not installed.
- Manual: vuln-hunter checklist and attack-vector docs applied inline per subsystem.
- Skeptical-triager checks applied to Medium+ candidates (Defense Inventory incomplete, so Check 3 passes with note).
- PoC: not built (the skill requires mainnet-fork PoCs and no RPC was available).

## Honest negative notes

- onFlashLoan authenticates initiator, lender and an args hash (StrategyLeverage.sol L303-L313), so external flash-loan callbacks cannot trigger actions (code-path falsifier).
- First-depositor inflation: _depositInternal enforces a 1000-share minimum on the first mint and totalAssets is strategy-reported, not balanceOf(vault) (VaultBase.sol L262-L264).
- Governor-only setDebtOracle and route management are trusted roles (bounty scope).

## Cite verification

All file:line citations were checked against the source in `src/`.

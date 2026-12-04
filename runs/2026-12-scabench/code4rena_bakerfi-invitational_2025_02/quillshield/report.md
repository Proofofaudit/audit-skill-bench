# QuillShield audit: BakerFi invitational (code4rena_bakerfi-invitational_2025_02)

Skill: quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis (BSA) with the layer plugins it references (semantic guard, state invariant, reentrancy, oracle/flash loan, proxy/upgrade, input/arithmetic, external call, signature/replay, DoS/griefing). BSA finding format and tiered depth (PoC sketch only for Critical/High).

Scope: the 20 files in scope.txt (contracts/core/{MultiCommand, MultiStrategy, MultiStrategyVault, Vault, VaultBase, VaultRouter}.sol, hooks/*, router/Commands.sol, strategies/*).

## Phase 1: Behavioral decomposition

```
Contract: VaultBase / Vault / MultiStrategyVault
Type: DeFi (ERC4626-like vault)
States: totalSupply, strategy positions, settings (fees, maxDeposit, whitelist), paused
Key Invariants:
  - shares * totalAssets / totalSupply == redeemable assets; rounding favors the vault
  - per-account deposit <= maxDeposit
  - performance fee minted only on real profit
Privileged Roles: ADMIN, VAULT_MANAGER (rebalance, strategies, weights), PAUSER
Value Entry/Exit: deposit, depositNative, mint, withdraw, withdrawNative, redeem, redeemNative
Engines: ETE, ACTE, SITE

Contract: MultiStrategy
Type: DeFi (allocator)
Key Invariants: Σ allocations == deposited amount; every strategy can receive funds; weights sum to _totalWeight
Engines: ETE, ACTE, SITE

Contract: StrategyLeverage (+AAVEv3, MorphoBlue)
Type: DeFi (leveraged lending loop via flash loans)
Key Invariants: equity = collateral*price - debt; _deployedAssets tracks equity; units consistent (18 dec system vs native)
Engines: ETE, ACTE, SITE

Contract: StrategySupplyBase (+AAVEv3, ERC4626, Morpho)
Type: DeFi (supply strategy)
Key Invariants: getBalance in asset units; _deployedAmount tracks principal; harvest only by owner vault
Engines: ETE, ACTE, SITE

Contract: VaultRouter / MultiCommand / Commands / hooks
Type: Utility router holding user approvals
Key Invariants: router only moves tokens of msg.sender
Engines: ETE, ACTE, SITE
```

## Phase 2-4: Findings

### [F-1] VaultRouter lets anyone move tokens from any address that approved the router
Severity: Critical  |  Confidence: 70%
Location: contracts/core/VaultRouter.sol#L186-L251, _handlePullTokenFrom() / _handlePushTokenFrom(); contracts/core/hooks/UseTokenActions.sol#L54-L94, pullTokenFrom() / pushTokenFrom()
Root Cause: `from` is decoded from user calldata and only the allowance of `from` to the router is checked. There is no `from == msg.sender` check.
Exploit:
1. Victim approves VaultRouter for USDC (needed for normal deposits) and leaves residual or infinite allowance.
2. Attacker calls `execute([PUSH_TOKEN_FROM(USDC, victim, attacker, balance)])`.
3. Victim's USDC is transferred to the attacker.
Impact: Theft of all tokens any user has approved to the router.
Fix: Remove `from` parameters or require `from == msg.sender`.
PoC:
```solidity
function test_pushTokenFromSteals() public {
    vm.prank(victim); usdc.approve(address(router), type(uint256).max);
    Command[] memory c = new Command[](1);
    c[0] = Command(Commands.PUSH_TOKEN_FROM, abi.encode(address(usdc), victim, attacker, usdc.balanceOf(victim)));
    vm.prank(attacker); router.execute(c);
    assertEq(usdc.balanceOf(victim), 0);
}
```

### [F-2] VaultRouter redeem/withdraw accept an arbitrary share owner
Severity: Critical  |  Confidence: 70%
Location: contracts/core/VaultRouter.sol#L409-L457, _handleVaultRedeem() / _handleVaultWithdraw(); contracts/core/hooks/UseIERC4626.sol#L126-L153
Root Cause: `owner` comes from calldata; the vault checks the allowance of `owner` to the router (msg.sender), so any share allowance granted to the router can be spent by anyone with any `receiver`.
Exploit:
1. Victim approves router for vault shares to use a redeem flow.
2. Attacker calls `execute([ERC4626_VAULT_REDEEM(vault, shares, attacker, victim)])`.
3. Vault transfers victim's shares to the router, burns them and sends assets to attacker.
Impact: Theft of vault positions of every user who approved shares to the router.
Fix: Force `owner = msg.sender` in the router.
PoC:
```solidity
function test_redeemOthersShares() public {
    vm.prank(victim); vault.approve(address(router), type(uint256).max);
    Command[] memory c = new Command[](1);
    c[0] = Command(Commands.ERC4626_VAULT_REDEEM, abi.encode(address(vault), vault.balanceOf(victim), attacker, victim));
    vm.prank(attacker); router.execute(c);
    assertEq(vault.balanceOf(victim), 0);
}
```

### [F-3] StrategySupplyERC4626 reports and tracks vault shares as assets
Severity: High  |  Confidence: 49%
Location: contracts/core/strategies/StrategySupplyERC4626.sol#L43-L59, _deploy() / _undeploy() / _getBalance()
Root Cause: `_deploy` returns `vault.deposit()` (shares), `_getBalance` returns `vault.balanceOf()` (shares), but `undeploy`/`withdraw(amount)` treat amounts as assets. totalAssets of the BakerFi vault is in shares of the underlying vault.
Exploit:
1. Underlying ERC4626 share price grows to 1.1.
2. BakerFi `totalAssets()` stays at share count, so yield is invisible to harvest; withdrawals request `withdraw(assets)` sized by share count.
3. Depositors redeem fewer assets than owed, or (price < 1) more than exists and later users cannot withdraw.
Impact: Mispricing of every deposit/withdraw for vaults using this strategy; yield lost or bank-run insolvency.
Fix: `_getBalance` -> `_vault.convertToAssets(_vault.balanceOf(this))`; `_deploy` returns `amount` (assets).
PoC:
```solidity
function test_sharesAsAssets() public {
    underlying4626.setSharePrice(1.1e18);
    strategy.deploy(100e18);
    assertEq(strategy.totalAssets(), underlying4626.balanceOf(address(strategy))); // shares, not 110e18 assets
}
```

### [F-4] Supply/leverage strategies normalize balances to 18 decimals while vault and lending calls use native decimals
Severity: High  |  Confidence: 34%
Location: contracts/core/strategies/StrategySupplyAAVEv3.sol#L57-L64, _getBalance(); contracts/core/strategies/StrategyLeverageAAVEv3.sol#L69-L78, getBalances(); contracts/core/strategies/StrategyLeverageMorphoBlue.sol#L115-L127, getBalances(); contracts/core/strategies/StrategyLeverage.sol#L517-L570, _undeploy()
Root Cause: `toDecimals(reserveDecimals, SYSTEM_DECIMALS)` scales a 6-decimal USDC balance to 18 decimals; deposits, undeploy amounts, and `_withdraw/_repay` use token-native units. Equity, percentages to burn and the amounts passed to AAVE/Morpho are mixed.
Exploit:
1. Vault over USDC with StrategySupplyAAVEv3: deposit 1000e6.
2. `totalAssets()` returns 1000e18; next depositor receives ~1e-12 of fair shares; `undeploy(1000e18)` reverts or `harvest` reports 1e12x profit and mints huge performance fees.
Impact: Broken share pricing and fee minting for any non-18-decimal asset.
Fix: Keep strategy accounting in the asset's native decimals, or convert consistently at every boundary.

### [F-5] StrategySupplyBase.harvest is callable by anyone and resets the profit baseline
Severity: Medium  |  Confidence: 49%
Location: contracts/core/strategies/StrategySupplyBase.sol#L90-L105, harvest()
Root Cause: Semantic guard inconsistency: `deploy` and `undeploy` are `onlyOwner nonReentrant`; `harvest` has no guard and sets `_deployedAmount = newBalance`.
Pattern Evidence: deploy() onlyOwner ✓; undeploy() onlyOwner ✓; harvest() ✗ (2/3 state writers of _deployedAmount guarded).
Exploit:
1. Before the manager runs `rebalance(HARVEST_VAULT)`, anyone calls `strategy.harvest()`.
2. The vault's harvest sees `balanceChange = 0`; no performance fee is minted.
Impact: Protocol loses all performance fees on supply strategies.
Fix: Add `onlyOwner` to harvest.

### [F-6] StrategySupplyBase.undeploy never reduces _deployedAmount and returns the requested amount
Severity: Medium  |  Confidence: 49%
Location: contracts/core/strategies/StrategySupplyBase.sol#L110-L129, undeploy()
Root Cause: `balance -= amount` updates a local; `_deployedAmount` keeps the pre-withdraw principal. The function returns `amount` instead of `withdrawalValue`.
Exploit:
1. Users withdraw 50% of the strategy.
2. Next harvest computes `newBalance - _deployedAmount` as a large loss and resets; profits earned before the next harvest are netted against the phantom loss.
3. For Morpho/ERC4626, `withdrawalValue` can be lower than `amount`; the vault transfers `amount` it does not hold, reverting withdrawals or using other users' idle funds.
Impact: Performance fees lost and withdrawal accounting drift.
Fix: `_deployedAmount -= amount` (bounded) and return `withdrawalValue`.

### [F-7] MultiStrategy.addStrategy does not approve the new strategy or check its asset
Severity: Medium  |  Confidence: 49%
Location: contracts/core/MultiStrategy.sol#L107-L116, addStrategy(); contracts/core/MultiStrategyVault.sol#L94-L99, initialize()
Root Cause: Max approval to strategies happens only in `initialize`. Strategies pull funds with `safeTransferFrom(msg.sender)`, so any `deploy` to an added strategy reverts. The asset match check is also only done at init.
Exploit:
1. Manager adds strategy S and gives it weight via `setWeights`.
2. Every deposit calls `_allocateAssets` -> `S.deploy()` -> transferFrom fails; deposits are bricked.
Impact: DoS of deposits after adding a strategy; wrong-asset strategy can be added.
Fix: Approve in `addStrategy` and verify `strategy.asset() == _asset()`.

### [F-8] Withdrawals revert when any strategy holds zero assets
Severity: Medium  |  Confidence: 34%
Location: contracts/core/MultiStrategy.sol#L160-L178, _deallocateAssets(); contracts/core/strategies/StrategySupplyBase.sol#L110-L111
Root Cause: `_deallocateAssets` calls `undeploy(fractAmount)` for every strategy, including those with `currentAssets[i] == 0`; `undeploy(0)` reverts with `ZeroAmount`. If all strategies are empty, it divides by zero.
Exploit:
1. Manager adds a strategy with weight 0 (or rebalances one to 0).
2. All withdraw/redeem calls revert.
Impact: Funds locked until the manager intervenes.
Fix: Skip strategies with `fractAmount == 0`.

### [F-9] removeStrategy breaks when the removed strategy carries all weight and re-allocates the requested, not received, amount
Severity: Medium  |  Confidence: 24%
Location: contracts/core/MultiStrategy.sol#L251-L279, removeStrategy()
Root Cause: After `_totalWeight -= _weights[index]`, `_totalWeight` can be 0 and `_allocateAssets` divides by zero. `_allocateAssets(strategyAssets)` uses the pre-withdraw figure rather than the return of `undeploy`, which can differ (slippage, decimals).
Impact: Strategy removal reverts or leaves funds idle and unaccounted (not in totalAssets).
Fix: Require remaining weight > 0, and allocate the actual undeployed amount.

### [F-10] Allocation rounding dust stays idle in the vault and is excluded from totalAssets
Severity: Low  |  Confidence: 24%
Location: contracts/core/MultiStrategy.sol#L143-L155, _allocateAssets(); L181-L189, _totalAssets()
Root Cause: `amount * w / total` truncation and weights below 10000 leave assets in the vault that `_totalAssets` does not count; depositors receive shares only for `totalDeployed`.

### [F-11] maxDeposit limit checks msg.sender instead of receiver
Severity: Medium  |  Confidence: 34%
Location: contracts/core/VaultBase.sol#L237-L268, _depositInternal()
Root Cause: The per-account cap uses `balanceOf(msg.sender)`; deposits for another receiver, or via VaultRouter (which holds no shares), bypass the cap.
Exploit:
1. User deposits repeatedly with `receiver = self` from fresh addresses or through the router.
2. Receiver ends above `getMaxDeposit()`.
Impact: Deposit limit (a launch-risk control) is ineffective.
Fix: Check `balanceOf(receiver)`.

### [F-12] withdraw() rounds shares down and mint() rounds assets down in the user's favor
Severity: Medium  |  Confidence: 24%
Location: contracts/core/VaultBase.sol#L323-L330 (withdraw), L296-L302 (withdrawNative), L174-L182 (mint), L442-L455 (convertToShares/convertToAssets)
Root Cause: `withdraw` burns `convertToShares(assets)` rounded down; `mint` charges `convertToAssets(shares)` rounded down and then mints shares computed from deployed amount, not `shares`. ERC4626 requires rounding up in both cases.
Impact: Repeated small withdrawals/mints extract value from other holders; integrators relying on ERC4626 semantics get wrong amounts.
Fix: Use round-up conversions in withdraw/mint/previewWithdraw/previewMint.

### [F-13] Performance fee shares computed against pre-harvest assets
Severity: Low  |  Confidence: 20%
Location: contracts/core/VaultBase.sol#L134-L152, _harvestAndMintFees()
Root Cause: `sharesToMint = fee * totalSupply / currentPosition` uses the position before profit, and does not account for the dilution from the minted shares; the fee receiver gets more than `performanceFee` of profit.

### [F-14] Leverage totalAssets uses an unchecked oracle price while deploy/undeploy use the safe price
Severity: Medium  |  Confidence: 24%
Location: contracts/core/strategies/StrategyLeverage.sol#L213-L218, totalAssets(); L705-L727, _toDebt()/_toCollateral()
Root Cause: `totalAssets()` passes `maxAge: 0, maxConf: 0` (no freshness/confidence checks); vault share pricing (deposit/redeem) therefore uses a possibly stale price.
Exploit:
1. Market price of collateral drops; oracle not yet updated.
2. Attacker redeems at the stale higher totalAssets, leaving the loss to remaining holders (or deposits when stale-low).
Impact: Value extraction from vault holders during oracle lag.
Fix: Use the same max age/conf as harvest/undeploy for share pricing.

### [F-15] Leverage harvest skips profit/loss reporting whenever debt is adjusted
Severity: Low  |  Confidence: 20%
Location: contracts/core/strategies/StrategyLeverage.sol#L410-L466, harvest()
Root Cause: When `deltaDebt != 0`, `balanceChange` stays 0 but `_deployedAssets` is overwritten with `newDeployedAmount` computed before the adjustment (ignoring the flash fee/slippage). Profit is never charged and the baseline is off.

### [F-16] Router assets (stray tokens/ETH) can be swept or swapped by anyone
Severity: Low  |  Confidence: 20%
Location: contracts/core/VaultRouter.sol#L140-L155 _handleSwap(), L260-L313 _handleSweepTokens()/_handleWrapETH()/_handleUnwrapETH(); contracts/core/MultiCommand.sol#L72-L87
Root Cause: Commands act on the router's whole balance with user-supplied recipients; leftover amounts from another user's multi-step flow are claimable by the next caller.

### [F-17] Permit pull can be front-run to revert the user's multicall
Severity: Low  |  Confidence: 20%
Location: contracts/core/hooks/UsePermitTransfers.sol#L21-L35, pullTokensWithPermit()
Root Cause: `permit` is not wrapped in try/catch; a front-runner submitting the same signature makes the user's `execute` revert.

### [F-18] PULL_TOKEN dispatch compares the full action word, and mapping fields are truncated to 16 bits
Severity: Low  |  Confidence: 15%
Location: contracts/core/VaultRouter.sol#L85-L101, dispatch()
Root Cause: `action == Commands.PULL_TOKEN` fails when input mapping bits are set; `uint16(...)` truncates the 32-bit mapping fields so slots 3-4 are ignored.

### [F-19] Swap paths with maxSlippage = 0 use amountOutMinimum = 0
Severity: Low  |  Confidence: 15%
Location: contracts/core/strategies/StrategyLeverage.sol#L640-L695, _convertToCollateral() / _convertToDebt()
Root Cause: If governor sets max slippage to 0, swaps run with no minimum output and are sandwichable.

### [F-20] Unsafe ERC20 transfer and approve patterns
Severity: Low  |  Confidence: 15%
Location: contracts/core/VaultBase.sol#L405-L424 (raw `transfer`); contracts/core/hooks/swappers/UseUnifiedSwapper.sol#L66-L93 (approve non-zero to non-zero); contracts/core/hooks/UseIERC4626.sol#L29-L41 (`_approvedVaults` set but never enforced)
Root Cause: Tokens without return values (USDT) break withdrawals; re-enabling a route for USDT-like tokens reverts; approved-vault list is not checked by router deposits.

## Engine coverage summary

| Contract | ETE | ACTE | SITE | Notes |
|---|---|---|---|---|
| VaultBase / Vault / MultiStrategyVault | F-11, F-12, F-13 | ok (roles consistent) | ok (nonReentrant on entries) | proxy: _disableInitializers present, gaps present |
| MultiStrategy | F-10 | ok | F-7, F-8, F-9 | |
| StrategyLeverage (+AAVE, Morpho) | F-14, F-15, F-19 | ok (flash-loan args hash, initiator check) | F-4 | reentrancy via flash callback guarded |
| StrategySupply* | F-3, F-4 | F-5 | F-6 | |
| VaultRouter / hooks | F-16 | F-1, F-2 | F-18 | signature: F-17 |

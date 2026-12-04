# Smart Contract Security Audit Report (auditmos skills)

**Project:** BakerFi (code4rena invitational 2025-02)
**Files Analyzed:** contracts/core/MultiCommand.sol, contracts/core/MultiStrategy.sol, contracts/core/MultiStrategyVault.sol, contracts/core/Vault.sol, contracts/core/VaultBase.sol, contracts/core/VaultRouter.sol, contracts/core/hooks/UseLeverage.sol, contracts/core/hooks/UseOracle.sol, contracts/core/hooks/UsePermitTransfers.sol, contracts/core/hooks/UseTokenActions.sol, contracts/core/hooks/UseIERC4626.sol, contracts/core/hooks/swappers/UseUnifiedSwapper.sol, contracts/core/router/Commands.sol, contracts/core/strategies/StrategyLeverage.sol, contracts/core/strategies/StrategyLeverageAAVEv3.sol, contracts/core/strategies/StrategyLeverageMorphoBlue.sol, contracts/core/strategies/StrategySupplyAAVEv3.sol, contracts/core/strategies/StrategySupplyBase.sol, contracts/core/strategies/StrategySupplyERC4626.sol, contracts/core/strategies/StrategySupplyMorpho.sol
**Skills applied:** audit-state-validation, audit-reentrancy, audit-math-precision, audit-slippage, audit-oracle, audit-signature, audit-staking, audit-lending
**Vulnerabilities Found:** Critical: 2 | High: 3 | Medium: 8 | Low: 3

---

## [CRITICAL] 1. VaultRouter lets anyone pull or push tokens from any address that approved the router
**Skill:** audit-state-validation  
**Pattern:** #6 (Missing Access Control)  
**File:** `contracts/core/VaultRouter.sol`  
**Lines:** 186-252  
**Function:** `_handlePullTokenFrom / _handlePushTokenFrom (execute)`

### Description
PULL_TOKEN_FROM and PUSH_TOKEN_FROM take an arbitrary `from` address from calldata and only check that `from` has given the router an allowance (UseTokenActions.pullTokenFrom/pushTokenFrom). They never check that `from == msg.sender`. Users must approve the router to use it, so any attacker can call execute() with PUSH_TOKEN_FROM(token, victim, attacker, allowance) and move the victim's tokens to themselves.

### Vulnerable Code
```solidity
186:     function _handlePullTokenFrom(
187:         bytes calldata data,
188:         uint256[] memory callStack,
189:         uint32 inputMapping
190:     ) private returns (bytes memory) {
191:         IERC20 token;
192:         address from;
193:         uint256 amount;
194:         assembly {
195:             token := calldataload(data.offset)
196:             from := calldataload(add(data.offset, 0x20))
197:             amount := calldataload(add(data.offset, 0x40))
198:         }
199:         amount = Commands.pullInputParam(callStack, amount, inputMapping, 1);
200:         pullTokenFrom(token, from, amount);
201:         return "";
202:     }
203:     /**
204:      * @notice Handles the push token command.
205:      * @param data The encoded push token parameters.
206:      * @param callStack The call stack.
207:      * @param inputMapping The input mapping.
208:      * @return output The encoded output values.
209:      */
210:     function _handlePushToken(
211:         bytes calldata data,
212:         uint256[] memory callStack,
213:         uint32 inputMapping
214:     ) private returns (bytes memory) {
215:         IERC20 token;
216:         address to;
217:         uint256 amount;
218:         assembly {
219:             token := calldataload(data.offset)
220:             to := calldataload(add(data.offset, 0x20))
221:             amount := calldataload(add(data.offset, 0x40))
222:         }
223:         amount = Commands.pullInputParam(callStack, amount, inputMapping, 1);
224:         pushToken(token, to, amount);
225:         return "";
```

### Impact
Attack Vector: Direct, by any non-privileged caller. Every user's approved balance (often max approval) for every token can be stolen.

### Proof of Concept
```solidity
// victim: token.approve(router, type(uint256).max) earlier
Command[] memory c = new Command[](1);
c[0] = Command(Commands.PUSH_TOKEN_FROM, abi.encode(token, victim, attacker, token.balanceOf(victim)));
vm.prank(attacker); router.execute(c);
assertEq(token.balanceOf(attacker), victimBalance);
```

### Remediation
Remove the `from` parameter and always use msg.sender, or require(from == msg.sender).

---

## [CRITICAL] 2. VaultRouter ERC4626 redeem/withdraw uses caller-supplied owner, letting anyone redeem vault shares approved to the router
**Skill:** audit-state-validation  
**Pattern:** #6 (Missing Access Control)  
**File:** `contracts/core/VaultRouter.sol`  
**Lines:** 409-458  
**Function:** `_handleVaultRedeem / _handleVaultWithdraw`

### Description
The `owner` argument passed to vault.redeem/withdraw comes from calldata. When a user has approved the router to spend their vault shares (needed to redeem through the router), any attacker can call ERC4626_VAULT_REDEEM with owner=victim and receiver=attacker. The vault's allowance check passes because msg.sender is the router.

### Vulnerable Code
```solidity
409:     function _handleVaultRedeem(
410:         bytes calldata data,
411:         uint256[] memory callStack,
412:         uint32 inputMapping,
413:         uint32 outputMapping
414:     ) private returns (bytes memory) {
415:         IERC4626 vault;
416:         uint256 shares;
417:         address receiver;
418:         address owner;
419:         assembly {
420:             vault := calldataload(data.offset)
421:             shares := calldataload(add(data.offset, 0x20))
422:             receiver := calldataload(add(data.offset, 0x40))
423:             owner := calldataload(add(data.offset, 0x60))
424:         }
425:         shares = Commands.pullInputParam(callStack, shares, inputMapping, 1);
426:         uint256 assets = redeemVault(vault, shares, receiver, owner);
427:         Commands.pushOutputParam(callStack, assets, outputMapping, 1);
428:         return abi.encodePacked(assets);
429:     }
430:     /**
431:      * @notice Handles the withdraw from vault command.
432:      * @param data The encoded withdraw from vault parameters.
433:      * @param callStack The call stack.
434:      * @param inputMapping The input mapping.
435:      * @param outputMapping The output mapping.
436:      * @return output The encoded output values.
437:      */
438:     function _handleVaultWithdraw(
439:         bytes calldata data,
440:         uint256[] memory callStack,
441:         uint32 inputMapping,
442:         uint32 outputMapping
443:     ) private returns (bytes memory) {
444:         IERC4626 vault;
445:         uint256 assets;
446:         address receiver;
447:         address owner;
448:         assembly {
```

### Impact
Attack Vector: Direct. All vault shares approved to the router can be redeemed to an attacker-chosen receiver.

### Proof of Concept
```solidity
// victim: vault.approve(router, shares)
c[0] = Command(Commands.ERC4626_VAULT_REDEEM, abi.encode(vault, shares, attacker, victim));
vm.prank(attacker); router.execute(c); // attacker receives the victim's assets
```

### Remediation
Force owner = msg.sender for redeem/withdraw commands.

---

## [HIGH] 3. Anyone can call StrategySupplyBase.harvest and reset _deployedAmount, so the vault never charges performance fees
**Skill:** audit-state-validation  
**Pattern:** #6 (Missing Access Control)  
**File:** `contracts/core/strategies/StrategySupplyBase.sol`  
**Lines:** 90-105  
**Function:** `harvest()`

### Description
harvest() has no onlyOwner modifier, unlike deploy/undeploy. It overwrites _deployedAmount with the current balance. If anyone calls it before the vault's rebalance(HARVEST_VAULT), the vault's subsequent harvest sees balanceChange == 0 and mints no performance fee.

### Vulnerable Code
```solidity
90:     function harvest() external returns (int256 balanceChange) {
91:         // Get Balance
92:         uint256 newBalance = getBalance();
93: 
94:         balanceChange = int256(newBalance) - int256(_deployedAmount);
95: 
96:         if (balanceChange > 0) {
97:             emit StrategyProfit(uint256(balanceChange));
98:         } else if (balanceChange < 0) {
99:             emit StrategyLoss(uint256(-balanceChange));
100:         }
101:         if (balanceChange != 0) {
102:             emit StrategyAmountUpdate(newBalance);
103:         }
104:         _deployedAmount = newBalance;
105:     }
```

### Impact
Attack Vector: Direct, permissionless. Protocol fee revenue on every supply strategy can be wiped by a front-run call; harvest events/accounting become attacker-controlled.

### Proof of Concept
```solidity
vm.warp(block.timestamp + 30 days); // interest accrued
strategy.harvest(); // attacker
vm.prank(manager); vault.rebalance(harvestCmd);
assertEq(vault.balanceOf(feeReceiver), 0);
```

### Remediation
Add onlyOwner to harvest().

---

## [HIGH] 4. StrategySupplyBase.undeploy never lowers _deployedAmount, so the next harvest reports withdrawals as losses
**Skill:** audit-math-precision  
**Pattern:** #5 (Mismatched accounting)  
**File:** `contracts/core/strategies/StrategySupplyBase.sol`  
**Lines:** 110-129  
**Function:** `undeploy()`

### Description
undeploy() decrements only the local `balance` variable (line 124); the storage variable _deployedAmount keeps the pre-withdrawal value. The next harvest() computes getBalance() - _deployedAmount, which counts every user withdrawal as a strategy loss and hides real yield.

### Vulnerable Code
```solidity
110:     function undeploy(uint256 amount) external nonReentrant onlyOwner returns (uint256 undeployedAmount) {
111:         if (amount == 0) revert ZeroAmount();
112: 
113:         // Get Balance
114:         uint256 balance = getBalance();
115:         if (amount > balance) revert InsufficientBalance();
116: 
117:         // Transfer assets back to caller
118:         uint256 withdrawalValue = _undeploy(amount);
119: 
120:         // Check withdrawal value matches the initial amount
121:         // Transfer assets to user
122:         ERC20(_asset).safeTransfer(msg.sender, withdrawalValue);
123: 
124:         balance -= amount;
125:         emit StrategyUndeploy(msg.sender, withdrawalValue);
126:         emit StrategyAmountUpdate(balance);
127: 
128:         return amount;
129:     }
```

### Impact
Performance fees are under-charged (profit netted against fake losses); off-chain consumers see false losses. Also undeploy returns `amount` instead of the `withdrawalValue` actually transferred, so the vault pays users from an amount that may not have been received.

### Proof of Concept
```solidity
vault.deposit(100e18); vault.redeem(shares/2); // _deployedAmount stays 100e18
accrue 1e18 yield; strategy.harvest(); // returns ~ -49e18 instead of +1e18
```

### Remediation
Set _deployedAmount -= amount (or = getBalance()) in undeploy and return withdrawalValue.

---

## [HIGH] 5. StrategySupplyERC4626 counts vault shares as assets
**Skill:** audit-math-precision  
**Pattern:** #3/5 (No/Mismatched Precision Scaling)  
**File:** `contracts/core/strategies/StrategySupplyERC4626.sol`  
**Lines:** 43-59  
**Function:** `_deploy / _undeploy / _getBalance`

### Description
_deploy returns the shares minted by vault.deposit, _undeploy returns shares burned by vault.withdraw, and _getBalance returns _vault.balanceOf(this), i.e. shares. The BakerFi vault treats all three as asset amounts. Once the underlying ERC4626 share price differs from 1, totalAssets, deployed amounts and undeploy limits are wrong.

### Vulnerable Code
```solidity
43:     function _deploy(uint256 amount) internal override returns (uint256) {
44:         return _vault.deposit(amount, address(this));
45:     }
46: 
47:     /**
48:      * @inheritdoc StrategySupplyBase
49:      */
50:     function _undeploy(uint256 amount) internal override returns (uint256) {
51:         return _vault.withdraw(amount, address(this), address(this));
52:     }
53: 
54:     /**
55:      * @inheritdoc StrategySupplyBase
56:      */
57:     function _getBalance() internal view override returns (uint256) {
58:         return _vault.balanceOf(address(this));
59:     }
```

### Impact
Share price of the BakerFi vault is mis-stated by the underlying vault's exchange rate: depositors are minted wrong share amounts, withdrawals revert with InsufficientBalance or overpay, yield is never recognised.

### Proof of Concept
```solidity
// underlying vault price = 1.1 assets/share
strategy.deploy(110e18); // returns 100e18 'assets'
assertEq(strategy.totalAssets(), 100e18); // true value 110e18
```

### Remediation
Use _vault.convertToAssets(balanceOf) in _getBalance, return `amount` from _deploy, and return assets withdrawn from _undeploy.

---

## [MEDIUM] 6. MultiStrategyVault.addStrategy does not approve the new strategy, so deposits revert once it gets weight
**Skill:** audit-state-validation  
**Pattern:** #4 (Unchecked state transition / missing setup)  
**File:** `contracts/core/MultiStrategy.sol`  
**Lines:** 107-112  
**Function:** `addStrategy()`

### Description
initialize() approves each initial strategy for type(uint256).max, but addStrategy only pushes the strategy. Strategies pull funds with safeTransferFrom(msg.sender), so after setWeights gives the new strategy weight, every _allocateAssets call reverts on allowance.

### Vulnerable Code
```solidity
107:     function addStrategy(IStrategy strategy) external onlyRole(VAULT_MANAGER_ROLE) {
108:         if (address(strategy) == address(0)) revert InvalidStrategy();
109:         _strategies.push(strategy);
110:         _weights.push(0);
111:         emit AddStrategy(address(strategy));
112:     }
```

### Impact
All deposits (and removeStrategy reallocation) DoS until the vault is upgraded; added strategies are unusable.

### Proof of Concept
```solidity
vault.addStrategy(s3); vault.setWeights([3000,3000,4000]);
vm.expectRevert(); vault.deposit(1e18, user);
```

### Remediation
Approve the asset for the new strategy in addStrategy (MultiStrategyVault override).

---

## [MEDIUM] 7. removeStrategy can divide by zero and redeploy into the strategy being removed
**Skill:** audit-math-precision  
**Pattern:** #2 (Rounding/zero edge)  
**File:** `contracts/core/MultiStrategy.sol`  
**Lines:** 251-279  
**Function:** `removeStrategy()`

### Description
_totalWeight is reduced before _allocateAssets runs. If the removed strategy held all weight, _totalWeight becomes 0 and `amount * w / _totalWeight` reverts. Otherwise, the amount returned by undeploy is ignored and strategyAssets (pre-undeploy value) is reallocated, which reverts or uses vault balance when the strategy returned less. The emitted event names the last strategy instead of the removed one.

### Vulnerable Code
```solidity
251:     function removeStrategy(uint256 index) external onlyRole(VAULT_MANAGER_ROLE) {
252:         // Validate the index to ensure it is within bounds
253:         if (index >= _strategies.length) revert InvalidStrategyIndex(index);
254: 
255:         // Retrieve the total assets managed by the strategy to be removed
256:         uint256 strategyAssets = _strategies[index].totalAssets();
257: 
258:         // Update the total weight and mark the weight of the removed strategy as zero
259:         _totalWeight -= _weights[index];
260:         _weights[index] = 0;
261: 
262:         // If the strategy has assets, undeploy them and allocate accordingly
263:         if (strategyAssets > 0) {
264:             IStrategy(_strategies[index]).undeploy(strategyAssets);
265:             _allocateAssets(strategyAssets);
266:         }
267: 
268:         // Move the last strategy to the index of the removed strategy to maintain array integrity
269:         uint256 lastIndex = _strategies.length - 1;
270:         if (index < lastIndex) {
271:             _strategies[index] = _strategies[lastIndex];
272:             _weights[index] = _weights[lastIndex];
273:         }
274: 
275:         emit RemoveStrategy(address(_strategies[lastIndex]));
276:         // Remove the last strategy and weight from the arrays
277:         _strategies.pop();
278:         _weights.pop();
279:     }
```

### Impact
Strategy removal DoS in edge cases; funds stuck in a strategy the manager wants to exit.

### Proof of Concept
```solidity
weights=[10000,0]; vm.expectRevert(); vault.removeStrategy(0);
```

### Remediation
Use the undeploy return value, skip allocation or route to remaining weights when _totalWeight == 0, and emit the removed address.

---

## [MEDIUM] 8. withdraw() and mint() round in the user's favour
**Skill:** audit-math-precision  
**Pattern:** #7 (Rounding Leaks Value From Protocol)  
**File:** `contracts/core/VaultBase.sol`  
**Lines:** 174-182  
**Function:** `mint() / withdraw()`

### Description
mint() charges this.convertToAssets(shares), which rounds down, and withdraw() burns this.convertToShares(assets), which also rounds down (lines 323-330). ERC4626 requires rounding up in both cases. A user can mint shares for less than their value or withdraw assets while burning fewer shares.

### Vulnerable Code
```solidity
174:     function mint(
175:         uint256 shares,
176:         address receiver
177:     ) external override nonReentrant whenNotPaused onlyWhiteListed returns (uint256 assets) {
178:         if (shares == 0) revert InvalidAmount();
179:         assets = this.convertToAssets(shares);
180:         IERC20Upgradeable(_asset()).safeTransferFrom(msg.sender, address(this), assets);
181:         _depositInternal(assets, receiver);
182:     }
```

### Impact
Small per-call value leak from remaining depositors; repeated calls with chosen amounts extract the rounding; integrators relying on ERC4626 rounding get wrong results.

### Proof of Concept
```solidity
// totalAssets=3, totalSupply=2 scaled
uint a = vault.convertToAssets(1); // rounds down
vault.mint(1, me); // pays a < true value
```

### Remediation
Use toElastic(shares, true) in mint/previewMint and toBase(assets, true) in withdraw/previewWithdraw.

---

## [MEDIUM] 9. Max-deposit limit checks msg.sender's balance but mints to receiver
**Skill:** audit-state-validation  
**Pattern:** #3 (Unexpected inputs bypass validation)  
**File:** `contracts/core/VaultBase.sol`  
**Lines:** 249-254  
**Function:** `_depositInternal()`

### Description
The per-account cap uses balanceOf(msg.sender) while shares go to `receiver`. A user can deposit repeatedly with a fresh receiver (or transfer shares away) and exceed getMaxDeposit for one beneficiary.

### Vulnerable Code
```solidity
249:         uint256 maxDepositLocal = getMaxDeposit();
250:         if (maxDepositLocal > 0) {
251:             uint256 depositInAssets = (balanceOf(msg.sender) * _ONE) / tokenPerAsset();
252:             uint256 newBalance = assets + depositInAssets;
253:             if (newBalance > maxDepositLocal) revert MaxDepositReached();
254:         }
```

### Impact
Deposit cap is ineffective; whitelisted accounts can concentrate unlimited deposits.

### Proof of Concept
```solidity
vault.deposit(max, alt1); vault.deposit(max, alt2); // both pass; alts transfer to one address
```

### Remediation
Check the receiver's balance (and/or a global cap).

---

## [MEDIUM] 10. Withdrawals use raw ERC20 transfer without checking the return value
**Skill:** audit-state-validation  
**Pattern:** #4 (Unchecked Return Values)  
**File:** `contracts/core/VaultBase.sol`  
**Lines:** 413-421  
**Function:** `_redeemInternal()`

### Description
The vault imports SafeERC20Upgradeable but sends withdrawn assets and fees with IERC20.transfer and ignores the result. For tokens that return false (or do not return a value), shares are burned while no assets are delivered, or the call reverts for USDT-like tokens.

### Vulnerable Code
```solidity
413:                 IERC20Upgradeable(_asset()).transfer(receiver, amount - fee);
414:                 IERC20Upgradeable(_asset()).transfer(getFeeReceiver(), fee);
415:             }
416:         } else {
417:             if (shouldRedeemETH) {
418:                 unwrapETH(amount);
419:                 payable(receiver).sendValue(amount);
420:             } else {
421:                 IERC20Upgradeable(_asset()).transfer(receiver, amount);
```

### Impact
Silent loss of user withdrawals on non-reverting tokens; withdraw DoS on tokens without a bool return.

### Proof of Concept
```solidity
// asset = token whose transfer returns false
vault.redeem(shares, me, me); // shares burned, balance unchanged
```

### Remediation
Use safeTransfer.

---

## [MEDIUM] 11. Pausing blocks all withdrawals and redemptions
**Skill:** audit-state-validation  
**Pattern:** #8 (Improper Pause Mechanism)  
**File:** `contracts/core/VaultBase.sol`  
**Lines:** 296-362  
**Function:** `withdraw / redeem / withdrawNative / redeemNative`

### Description
Every exit path carries whenNotPaused, so a pause traps users in leveraged positions while the strategy may still be exposed to price moves and liquidation on AAVE/Morpho.

### Vulnerable Code
```solidity
296:     function withdrawNative(
297:         uint256 assets
298:     ) external override nonReentrant whenNotPaused onlyWhiteListed returns (uint256 shares) {
299:         if (_asset() != wETHA()) revert InvalidAsset();
300:         shares = this.convertToShares(assets);
301:         _redeemInternal(shares, msg.sender, msg.sender, true);
302:     }
303: 
304:     /**
305:      * @dev Redeems native ETH from the vault for the specified number of shares.
306:      * @param shares The number of shares to redeem.
307:      * @return assets The amount of assets withdrawn.
308:      */
309:     function redeemNative(
310:         uint256 shares
311:     ) external override nonReentrant whenNotPaused onlyWhiteListed returns (uint256 assets) {
312:         if (_asset() != wETHA()) revert InvalidAsset();
313:         assets = _redeemInternal(shares, msg.sender, msg.sender, true);
314:     }
315: 
316:     /**
317:      * @dev Withdraws the specified amount of assets from the vault.
318:      * @param assets The amount of assets to withdraw.
319:      * @param receiver The address of the receiver.
320:      * @param holder The owner of the assets to withdraw.
321:      * @return shares The number of shares burned for the withdrawal.
322:      */
323:     function withdraw(
324:         uint256 assets,
325:         address receiver,
326:         address holder
327:     ) external override nonReentrant whenNotPaused onlyWhiteListed returns (uint256 shares) {
328:         shares = this.convertToShares(assets);
329:         return _redeemInternal(shares, receiver, holder, false);
330:     }
331: 
332:     /**
333:      * @dev Returns the maximum number of shares that can be redeemed by a shareholder.
334:      * @param shareHolder The address of the shareholder.
335:      * @return maxShares The maximum number of shares that can be redeemed.
```

### Impact
Users cannot de-risk during an incident; losses from strategy liquidation fall on users who wanted to exit.

### Proof of Concept
```solidity
vm.prank(pauser); vault.pause(); vm.expectRevert(); vault.redeem(s, me, me);
```

### Remediation
Allow withdrawals while paused, or add a separate deposit-only pause.

---

## [MEDIUM] 12. Leverage strategy swaps run with zero minimum output when maxSlippage is 0
**Skill:** audit-slippage  
**Pattern:** #1 (No Slippage Parameter)  
**File:** `contracts/core/strategies/StrategyLeverage.sol`  
**Lines:** 640-695  
**Function:** `_convertToCollateral / _convertToDebt`

### Description
amountOutMinimum stays 0 unless getMaxSlippage() > 0. With the default/zero setting, every deploy and undeploy swap (debt->collateral and back) can be sandwiched without limit. Users cannot pass their own minimum through deposit/redeem.

### Vulnerable Code
```solidity
640:     function _convertToCollateral(uint256 amount) internal virtual returns (uint256) {
641:         uint256 amountOutMinimum = 0;
642: 
643:         if (getMaxSlippage() > 0) {
644:             uint256 wsthETHAmount = _toCollateral(
645:                 IOracle.PriceOptions({maxAge: getPriceMaxAge(), maxConf: getPriceMaxConf()}),
646:                 amount,
647:                 false
648:             );
649:             amountOutMinimum = (wsthETHAmount * (PERCENTAGE_PRECISION - getMaxSlippage())) / PERCENTAGE_PRECISION;
650:         }
651:         // 1. Swap Debt Token -> Collateral Token
652:         (, uint256 amountOut) = swap(
653:             ISwapHandler.SwapParams(
654:                 _debtToken, // Asset In
655:                 _collateralToken, // Asset Out
656:                 ISwapHandler.SwapType.EXACT_INPUT, // Swap Mode
657:                 amount, // Amount In
658:                 amountOutMinimum, // Amount Out
659:                 bytes("") // User Payload
660:             )
661:         );
662:         return amountOut;
663:     }
664: 
665:     /**
666:      * @dev Internal function to convert the specified amount to Debt Token from the underlying collateral.
667:      *
668:      * This function is virtual and intended to be overridden in derived contracts for customized implementation.
669:      *
670:      * @param amount The amount to convert to Debt Token.
671:      * @return uint256 The converted amount in Debt Token.
672:      */
673:     function _convertToDebt(uint256 amount) internal virtual returns (uint256) {
674:         uint256 amountOutMinimum = 0;
675:         if (getMaxSlippage() > 0) {
676:             uint256 ethAmount = _toDebt(
677:                 IOracle.PriceOptions({maxAge: getPriceMaxAge(), maxConf: getPriceMaxConf()}),
678:                 amount,
679:                 false
```

### Impact
MEV sandwich on each user deposit/withdrawal of the leverage vault; loss up to pool depth.

### Proof of Concept
```solidity
attacker front-runs vault.deposit by moving the WETH/wstETH pool; strategy swap accepts any output; attacker back-runs
```

### Remediation
Always enforce an oracle-based minimum (revert if maxSlippage unset) and/or accept user min-shares/min-assets.

---

## [MEDIUM] 13. UniV2 swaps use an on-chain quote as minimum and block.timestamp as deadline
**Skill:** audit-slippage  
**Pattern:** #7, 9 (On-Chain Slippage, block.timestamp deadline)  
**File:** `contracts/libraries/UniV2Library.sol`  
**Lines:** 43-91  
**Function:** `swapUniV2()`

### Description
When amountOut is 0 the minimum is taken from router.getAmountsOut in the same transaction, which reflects an already-manipulated pool. Deadlines for V2 and Aerodrome are block.timestamp, which gives no protection.

### Vulnerable Code
```solidity
43:         if (params.mode == ISwapHandler.SwapType.EXACT_INPUT) {
44:             // Allow the Uniswap router to spend the specified amount of the input token
45:             if (!IERC20(params.underlyingIn).approve(address(router), params.amountIn))
46:                 revert FailedToApproveAllowance();
47: 
48:             // Determine the minimum amount of output tokens to receive
49:             uint256 amountOutMin = 0;
50:             if (params.amountOut > 0) {
51:                 amountOutMin = params.amountOut; // Use the specified minimum amount if provided
52:             } else {
53:                 // Calculate the expected output amount based on the input amount
54:                 uint256[] memory amountsOut = router.getAmountsOut(params.amountIn, path);
55:                 amountOutMin = amountsOut[amountsOut.length - 1]; // Get the last amount in the array as the minimum output
56:             }
57: 
58:             // Execute the swap on Uniswap V2
59:             amountIn = params.amountIn; // Set the amountIn to the input amount
60:             uint256[] memory amounts = router.swapExactTokensForTokens(
61:                 amountIn,
62:                 amountOutMin,
63:                 path,
64:                 address(this), // Send the output tokens to this contract
65:                 block.timestamp // Set the deadline for the swap to the current block timestamp
66:             );
67:             amountOut = amounts[amounts.length - 1]; // Get the actual output amount from the swap
68: 
69:             // Handle the case for Exact Output swaps
70:         } else if (params.mode == ISwapHandler.SwapType.EXACT_OUTPUT) {
71:             amountOut = params.amountOut; // Set the expected output amount
72:             uint256 amountInMax = 0; // Initialize the maximum input amount
73: 
74:             // If no input amount is specified, calculate the required input amount for the desired output
75:             if (params.amountIn == 0) {
76:                 uint256[] memory amountsIn = router.getAmountsIn(amountOut, path);
77:                 amountInMax = amountsIn[0]; // Get the required input amount from the calculation
78:             } else {
79:                 amountInMax = params.amountIn; // Use the specified maximum input amount
80:             }
81: 
82:             // Allow the Uniswap router to spend the maximum input amount
```

### Impact
Router users and strategies that pass 0 get no sandwich protection; pending transactions can be executed later at bad prices.

### Proof of Concept
```solidity
swap(params{amountOut:0}) after attacker moves reserves: getAmountsOut returns the manipulated quote, swap succeeds
```

### Remediation
Require a caller-supplied minimum and deadline.

---

## [LOW] 14. Router dispatch compares PULL_TOKEN against the full action word
**Skill:** audit-state-validation  
**Pattern:** #3 (Unexpected inputs)  
**File:** `contracts/core/VaultRouter.sol`  
**Lines:** 99-100  
**Function:** `dispatch()`

### Description
Every branch compares actionToExecute except PULL_TOKEN, which compares `action`. A PULL_TOKEN command carrying an input mapping in the upper bits falls through to InvalidCommand, so PULL_TOKEN cannot take its amount from the call stack.

### Vulnerable Code
```solidity
99:         } else if (action == Commands.PULL_TOKEN) {
100:             output = _handlePullToken(data, callStack, inputMapping);
```

### Impact
Command composition breaks for pull-with-mapping; integrations revert.

### Proof of Concept
```solidity
execute([Command(Commands.PULL_TOKEN | (1<<32), data)]) // reverts InvalidCommand
```

### Remediation
Compare actionToExecute == Commands.PULL_TOKEN.

---

## [LOW] 15. Input/output mappings are truncated to 16 bits
**Skill:** audit-math-precision  
**Pattern:** #6 (Downcast Overflow)  
**File:** `contracts/core/VaultRouter.sol`  
**Lines:** 85-91  
**Function:** `dispatch()`

### Description
inputMapping and outputMapping are masked to 32 bits and then cast through uint16, dropping slots 3 and 4. Mappings for positions above 2 silently read the literal value instead of the call stack.

### Vulnerable Code
```solidity
85:         uint32 actionToExecute = uint32(action & Commands.THIRTY_TWO_BITS_MASK);
86: 
87:         // Extract input mapping from bits 32-63 by right shifting 32 bits and masking
88:         uint32 inputMapping = uint16((action >> 32) & Commands.THIRTY_TWO_BITS_MASK);
89: 
90:         // Extract output mapping from bits 64-95 by right shifting 64 bits and masking
91:         uint32 outputMapping = uint16(((action >> 64) & Commands.THIRTY_TWO_BITS_MASK));
```

### Impact
Mis-routed amounts in multi-step router commands.

### Proof of Concept
```solidity
inputMapping 0x01020304 -> uint16 0x0304; positions 3,4 lost
```

### Remediation
Cast to uint32.

---

## [LOW] 16. withdrawVault lacks the zero-address check present in the other vault helpers
**Skill:** audit-state-validation  
**Pattern:** #3 (Unexpected Empty Inputs)  
**File:** `contracts/core/hooks/UseIERC4626.sol`  
**Lines:** 126-134  
**Function:** `withdrawVault()`

### Description
All other helpers revert with InvalidVaultAddress for address(0); withdrawVault calls vault.withdraw directly.

### Vulnerable Code
```solidity
126:     function withdrawVault(
127:         IERC4626 vault,
128:         uint256 assets,
129:         address receiver,
130:         address owner
131:     ) internal virtual returns (uint256 shares) {
132:         // Call the withdraw function of the vault to withdraw assets
133:         shares = vault.withdraw(assets, receiver, owner);
134:     }
```

### Impact
Inconsistent validation; low impact (call to address(0) reverts on decode).

### Proof of Concept
```solidity
router command ERC4626_VAULT_WITHDRAW with vault=0 -> generic revert instead of InvalidVaultAddress
```

### Remediation
Add the same check.

---

## Summary

### Critical / High Issues Requiring Immediate Attention
1. VaultRouter lets anyone pull or push tokens from any address that approved the router (Critical)
2. VaultRouter ERC4626 redeem/withdraw uses caller-supplied owner, letting anyone redeem vault shares approved to the router (Critical)
3. Anyone can call StrategySupplyBase.harvest and reset _deployedAmount, so the vault never charges performance fees (High)
4. StrategySupplyBase.undeploy never lowers _deployedAmount, so the next harvest reports withdrawals as losses (High)
5. StrategySupplyERC4626 counts vault shares as assets (High)

### Checklist verification (always-checklist.md + per-skill checklist.md)
Reentrancy: vault entry points carry nonReentrant; strategies use nonReentrant + onlyOwner; flash-loan callback authenticated by args hash (no finding). Token compatibility: VaultBase uses raw transfer (finding), fee-on-transfer not supported (shares minted on requested amount; documented WETH/stable assets, not flagged). Access control: router *From commands and StrategySupplyBase.harvest lack access control (findings); Ownable2Step not used for GovernableOwnable (admin-only, Low per skill FP rules, not flagged). Signature: permit path uses token's own EIP-712 nonce/deadline; a front-run permit makes PULL_TOKEN_WITH_PERMIT revert (griefing only, not flagged). Oracle: staleness/confidence handled by getSafeLatestPrice(maxAge,maxConf); oracle contracts out of scope. Slippage: findings below.

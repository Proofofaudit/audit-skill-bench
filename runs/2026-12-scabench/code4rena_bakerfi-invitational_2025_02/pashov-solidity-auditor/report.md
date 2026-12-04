# 🔐 Security Review — code4rena_bakerfi-invitational_2025_02

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `contracts/core/MultiCommand.sol` · `contracts/core/MultiStrategy.sol` · `contracts/core/MultiStrategyVault.sol`<br>`contracts/core/Vault.sol` · `contracts/core/VaultBase.sol` · `contracts/core/VaultRouter.sol`<br>`contracts/core/hooks/UseLeverage.sol` · `contracts/core/hooks/UseOracle.sol` · `contracts/core/hooks/UsePermitTransfers.sol`<br>`contracts/core/hooks/UseTokenActions.sol` · `contracts/core/hooks/UseIERC4626.sol` · `contracts/core/hooks/swappers/UseUnifiedSwapper.sol`<br>`contracts/core/router/Commands.sol` · `contracts/core/strategies/StrategyLeverage.sol` · `contracts/core/strategies/StrategyLeverageAAVEv3.sol`<br>`contracts/core/strategies/StrategyLeverageMorphoBlue.sol` · `contracts/core/strategies/StrategySupplyAAVEv3.sol` · `contracts/core/strategies/StrategySupplyBase.sol`<br>`contracts/core/strategies/StrategySupplyERC4626.sol` · `contracts/core/strategies/StrategySupplyMorpho.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[100] **1. Any caller pulls tokens from any user who approved the router**

`VaultRouter._handlePullTokenFrom` · Confidence: 100

**Description**
Any caller sends `PULL_TOKEN_FROM` with a victim as `from`, so the router takes the approved tokens of the victim and a `SWEEP_TOKENS` gives them to the caller.

**Fix**

```diff
-        pullTokenFrom(token, from, amount);
+        if (from != msg.sender) revert InvalidSender();
+        pullTokenFrom(token, from, amount);
```

---

[100] **2. Any caller moves tokens of any user who approved the router**

`VaultRouter._handlePushTokenFrom` · Confidence: 100

**Description**
Any caller sends `PUSH_TOKEN_FROM` with a victim as `from` and the caller as `to`, so the caller takes all tokens the victim approved to the router.

**Fix**

```diff
-        pushTokenFrom(token, from, to, amount);
+        if (from != msg.sender) revert InvalidSender();
+        pushTokenFrom(token, from, to, amount);
```

---

[90] **3. Any caller redeems vault shares of a user who approved the router**

`VaultRouter._handleVaultRedeem` · Confidence: 90

**Description**
Any caller sends `ERC4626_VAULT_REDEEM` with a victim as `owner` and the caller as `receiver`, so the vault spends the router allowance and pays the caller.

**Fix**

```diff
-        uint256 assets = redeemVault(vault, shares, receiver, owner);
+        if (owner != msg.sender) revert InvalidOwner();
+        uint256 assets = redeemVault(vault, shares, receiver, owner);
```

---

[90] **4. Any caller withdraws vault assets of a user who approved the router**

`VaultRouter._handleVaultWithdraw` · Confidence: 90

**Description**
Any caller sends `ERC4626_VAULT_WITHDRAW` with a victim as `owner` and the caller as `receiver`, so the caller gets the assets of the victim.

**Fix**

```diff
-        uint256 shares = withdrawVault(vault, assets, receiver, owner);
+        if (owner != msg.sender) revert InvalidOwner();
+        uint256 shares = withdrawVault(vault, assets, receiver, owner);
```

---

[85] **5. The ERC4626 strategy reports vault shares as assets**

`StrategySupplyERC4626._getBalance` · Confidence: 85

**Description**
`_getBalance`, `_deploy` and `_undeploy` return share counts and not asset amounts, so the vault prices its shares wrong and pays the wrong amount on withdrawal.

**Fix**

```diff
-        return _vault.balanceOf(address(this));
+        return _vault.convertToAssets(_vault.balanceOf(address(this)));
```

---

[80] **6. One empty strategy blocks every withdrawal from the multi-strategy vault**

`MultiStrategy._deallocateAssets` · Confidence: 80

**Description**
`_deallocateAssets` calls `undeploy(0)` on a strategy with no assets, and `StrategySupplyBase.undeploy` reverts with `ZeroAmount`, so all redeems revert.

**Fix**

```diff
-            totalUndeployed += IStrategy(_strategies[i]).undeploy(fractAmount);
+            if (fractAmount > 0) totalUndeployed += IStrategy(_strategies[i]).undeploy(fractAmount);
```

---

[80] **7. Any caller resets the supply strategy profit before the vault harvests**

`StrategySupplyBase.harvest` · Confidence: 80

**Description**
`harvest` has no access control, so any caller sets `_deployedAmount` to the current balance and the vault harvest then sees no profit and mints no fee.

**Fix**

```diff
-    function harvest() external returns (int256 balanceChange) {
+    function harvest() external onlyOwner returns (int256 balanceChange) {
```

---

[75] **8. The AAVE supply strategy scales its balance to 18 decimals**

`StrategySupplyAAVEv3._getBalance` · Confidence: 75

**Description**
For a 6-decimal asset `_getBalance` returns the balance times 1e12, so the vault share price and the undeploy balance check use the wrong unit.

**Fix**

```diff
-        reserveBalance = reserveBalance.toDecimals(reserveDecimals, SYSTEM_DECIMALS);
         return reserveBalance;
```

---

[75] **9. Undeploy does not lower the deployed amount, so harvest records a loss**

`StrategySupplyBase.undeploy` · Confidence: 75

**Description**
`undeploy` lowers a local `balance` and not `_deployedAmount`, so every withdrawal shows as a loss at harvest and real yield earns no fee.

**Fix**

```diff
-        balance -= amount;
+        _deployedAmount = _deployedAmount > amount ? _deployedAmount - amount : 0;
+        balance -= amount;
-        return amount;
+        return withdrawalValue;
```

---

[75] **10. A user passes the deposit limit with a second receiver**

`VaultBase._depositInternal` · Confidence: 75

**Description**
The max deposit check reads `balanceOf(msg.sender)` and not the receiver, so a user deposits again and again to another address without a limit.

**Fix**

```diff
-            uint256 depositInAssets = (balanceOf(msg.sender) * _ONE) / tokenPerAsset();
+            uint256 depositInAssets = (balanceOf(receiver) * _ONE) / tokenPerAsset();
```

---

[65] **11. A strategy added after initialize gets no token approval**

`MultiStrategy.addStrategy` · Confidence: 65

**Description**
`initialize` approves each strategy but `addStrategy` does not, so when the new strategy gets a weight every deposit reverts in `safeTransferFrom`.

---

[65] **12. Harvest reports no change when it adjusts the debt**

`StrategyLeverage.harvest` · Confidence: 65

**Description**
When `deltaDebt` is above zero, `balanceChange` stays zero but `_deployedAssets` changes, so the profit of that period earns no fee and a loss is hidden.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [100] | Any caller pulls tokens from any user who approved the router |
| 2 | [100] | Any caller moves tokens of any user who approved the router |
| 3 | [90] | Any caller redeems vault shares of a user who approved the router |
| 4 | [90] | Any caller withdraws vault assets of a user who approved the router |
| 5 | [85] | The ERC4626 strategy reports vault shares as assets |
| 6 | [80] | One empty strategy blocks every withdrawal from the multi-strategy vault |
| 7 | [80] | Any caller resets the supply strategy profit before the vault harvests |
| 8 | [75] | The AAVE supply strategy scales its balance to 18 decimals |
| 9 | [75] | Undeploy does not lower the deployed amount, so harvest records a loss |
| 10 | [75] | A user passes the deposit limit with a second receiver |
| | | **Below Confidence Threshold** |
| 11 | [65] | A strategy added after initialize gets no token approval |
| 12 | [65] | Harvest reports no change when it adjusts the debt |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Remove strategy reallocates the reported balance, not the received amount** — `MultiStrategy.removeStrategy` — Code smells: the return value of `undeploy` is ignored and `_allocateAssets(strategyAssets)` uses the earlier figure. — If the strategy returns less, the reallocation reverts or uses idle funds. The size of the difference is not shown.
- **The leverage strategy uses 18-decimal values as token amounts** — `StrategyLeverage._undeploy` — Code smells: `getBalances` scales to `SYSTEM_DECIMALS` but `_withdraw` and the flash loan take the result as token units. — For a non-18-decimal token, the strategy withdraws and borrows the wrong amount. Current deployments may use only 18-decimal tokens.
- **Redeem uses a plain transfer for the asset** — `VaultBase._redeemInternal` — Code smells: `IERC20Upgradeable(_asset()).transfer` with the return value not checked. — A token that returns false keeps the funds and the shares are already burned. The asset list of the deployed vaults is not known.
- **Withdraw rounds the share count down** — `VaultBase.withdraw` — Code smells: `convertToShares` rounds down for `withdraw` and `previewWithdraw`. — The user gets less than the asked asset amount, which breaks ERC-4626. No profit path is proven.
- **The dispatcher compares PULL_TOKEN against the full action word** — `VaultRouter.dispatch` — Code smells: `action == Commands.PULL_TOKEN` and not `actionToExecute`; the input mapping is also cut to 16 bits. — A `PULL_TOKEN` with an input mapping reverts as an invalid command. The effect on users is not proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

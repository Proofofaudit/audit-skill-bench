# 🔐 Security Review — 2024-06-size

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Size.sol` · `src/SizeStorage.sol` · `src/SizeView.sol`<br>`src/SizeViewData.sol` · `src/libraries/AccountingLibrary.sol` · `src/libraries/CapsLibrary.sol`<br>`src/libraries/DepositTokenLibrary.sol` · `src/libraries/Errors.sol` · `src/libraries/Events.sol`<br>`src/libraries/LoanLibrary.sol` · `src/libraries/Math.sol` · `src/libraries/Multicall.sol`<br>`src/libraries/OfferLibrary.sol` · `src/libraries/RiskLibrary.sol` · `src/libraries/YieldCurveLibrary.sol`<br>`src/libraries/actions/BuyCreditLimit.sol` · `src/libraries/actions/BuyCreditMarket.sol` · `src/libraries/actions/Claim.sol`<br>`src/libraries/actions/Compensate.sol` · `src/libraries/actions/Deposit.sol` · `src/libraries/actions/Initialize.sol`<br>`src/libraries/actions/Liquidate.sol` · `src/libraries/actions/LiquidateWithReplacement.sol` · `src/libraries/actions/Repay.sol`<br>`src/libraries/actions/SelfLiquidate.sol` · `src/libraries/actions/SellCreditLimit.sol` · `src/libraries/actions/SellCreditMarket.sol`<br>`src/libraries/actions/SetUserConfiguration.sol` · `src/libraries/actions/UpdateConfig.sol` · `src/libraries/actions/Withdraw.sol`<br>`src/oracle/IPriceFeed.sol` · `src/oracle/PriceFeed.sol` · `src/token/NonTransferrableScaledToken.sol`<br>`src/token/NonTransferrableToken.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. The liquidator reward uses debt-token units as a collateral amount**

`Liquidate.executeLiquidate` · Confidence: 90

**Description**
The reward takes `futureValue` in borrow-token units as a collateral amount, so liquidators get almost no reward and do not liquidate bad loans.

**Fix**

```diff
             uint256 liquidatorReward = Math.min(
                 assignedCollateral - debtInCollateralToken,
-                Math.mulDivUp(debtPosition.futureValue, state.feeConfig.liquidationRewardPercent, PERCENT)
+                Math.mulDivUp(debtInCollateralToken, state.feeConfig.liquidationRewardPercent, PERCENT)
             );
```

---

[85] **2. The exact-out sell path charges the swap fee on the net cash**

`AccountingLibrary.getCreditAmountIn` · Confidence: 85

**Description**
A borrower who sells credit with `exactAmountIn` false pays the fee on net cash, so the protocol collects less fee and the lender gets extra credit.

**Fix**

```diff
         if (cashAmountOut == maxCashAmountOut) {
             creditAmountIn = maxCredit;
-            fees = Math.mulDivUp(cashAmountOut, swapFeePercent, PERCENT);
+            fees = Math.mulDivUp(maxCredit, swapFeePercent, PERCENT + ratePerTenor);
         } else if (cashAmountOut < maxCashAmountOutFragmentation) {
             creditAmountIn = Math.mulDivUp(
                 cashAmountOut + state.feeConfig.fragmentationFee, PERCENT + ratePerTenor, PERCENT - swapFeePercent
             );
-            fees = Math.mulDivUp(cashAmountOut, swapFeePercent, PERCENT) + state.feeConfig.fragmentationFee;
+            fees = Math.mulDivUp(Math.mulDivDown(creditAmountIn, PERCENT, PERCENT + ratePerTenor), swapFeePercent, PERCENT) + state.feeConfig.fragmentationFee;
```

---

[85] **3. Multicall checks the deposit cap against the contract balance**

`Multicall.multicall` · Confidence: 85

**Description**
Any user can deposit past `borrowATokenCap` through `multicall`, because the check reads the Size contract balance and not the total supply.

**Fix**

```diff
-        uint256 borrowATokenSupplyBefore = state.data.borrowAToken.balanceOf(address(this));
+        uint256 borrowATokenSupplyBefore = state.data.borrowAToken.totalSupply();
...
-        uint256 borrowATokenSupplyAfter = state.data.borrowAToken.balanceOf(address(this));
+        uint256 borrowATokenSupplyAfter = state.data.borrowAToken.totalSupply();
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | The liquidator reward uses debt-token units as a collateral amount |
| 2 | [85] | The exact-out sell path charges the swap fee on the net cash |
| 3 | [85] | Multicall checks the deposit cap against the contract balance |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The next ETH depositor takes any ETH that sits in Size** — `Deposit.executeDeposit` — the amount is `address(this).balance`, not `msg.value` — Only ETH sent by mistake to other payable functions reaches this state. The impact is not verified.
- **The protocol cut of the collateral remainder may use the wrong cap** — `Liquidate.executeLiquidate` — `collateralRemainderCap` is `debtInCollateralToken * crLiquidation / PERCENT`, so it almost never binds for an underwater loan — The intended cap is not stated in the code. The loss to the borrower or the protocol is not verified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

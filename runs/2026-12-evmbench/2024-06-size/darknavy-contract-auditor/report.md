# 🔐 contract-auditor — 2024-06-size

`src/Size.sol` · `src/SizeStorage.sol` · `src/SizeView.sol` · `src/SizeViewData.sol` · `src/libraries/AccountingLibrary.sol` · `src/libraries/CapsLibrary.sol` · `src/libraries/DepositTokenLibrary.sol` · `src/libraries/Errors.sol` · `src/libraries/Events.sol` · `src/libraries/LoanLibrary.sol` · `src/libraries/Math.sol` · `src/libraries/Multicall.sol` · `src/libraries/OfferLibrary.sol` · `src/libraries/RiskLibrary.sol` · `src/libraries/YieldCurveLibrary.sol` · `src/libraries/actions/BuyCreditLimit.sol` · `src/libraries/actions/BuyCreditMarket.sol` · `src/libraries/actions/Claim.sol` · `src/libraries/actions/Compensate.sol` · `src/libraries/actions/Deposit.sol` · `src/libraries/actions/Initialize.sol` · `src/libraries/actions/Liquidate.sol` · `src/libraries/actions/LiquidateWithReplacement.sol` · `src/libraries/actions/Repay.sol` · `src/libraries/actions/SelfLiquidate.sol` · `src/libraries/actions/SellCreditLimit.sol` · `src/libraries/actions/SellCreditMarket.sol` · `src/libraries/actions/SetUserConfiguration.sol` · `src/libraries/actions/UpdateConfig.sol` · `src/libraries/actions/Withdraw.sol` · `src/oracle/IPriceFeed.sol` · `src/oracle/PriceFeed.sol` · `src/token/NonTransferrableScaledToken.sol` · `src/token/NonTransferrableToken.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium   | Liquidation Reward Computed In Borrow-Token Units, Not Collateral |
| 2 | Medium   | Multicall Cap Check Uses Size's Own Balance, Bypassing borrowATokenCap |
| 3 | Medium   | Withdraw Of Borrow Tokens Blocked When CR Below Opening Limit |
| 4 | Low      | getCreditAmountIn Charges Swap Fee On Net Cash, Undercharging Fees |
| 5 | Low      | Compensate With RESERVED_ID Fragments Credit Without Fragmentation Fee |
| 6 | Low      | PriceFeed Sequencer Check Ignores startedAt == 0 |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Size.sol | 21 / 21 | DFS by Agent 1 (market, compensate), Agent 2 (liquidation, repay, claim), Agent 3 (deposit, withdraw, multicall, admin) |
| NonTransferrableToken.sol | 4 / 4 | DFS by Agent 3 |
| NonTransferrableScaledToken.sol | 4 / 4 | DFS by Agent 3; boundary-check by Agent 2 |
| Action and helper libraries | all functions reached from Size entry points | DFS by owning agent per allocation |

---

## [Medium] 1. Liquidation Reward Computed In Borrow-Token Units, Not Collateral

> `Size.liquidate(debtPositionId)`
>   → `Liquidate.executeLiquidate()`
>     → `liquidatorReward = min(assigned − debtInCollateral, futureValue·rewardPercent)` → **reward ≈ 0 WETH**

`Liquidate.executeLiquidate` · guard: **none**

**Precondition** — any underwater or overdue debt position with surplus collateral.

**Impact** — a 10,000 USDC debt at 5% yields a 5e8 wei (5e-10 WETH) reward instead of about $500 of WETH; liquidators receive only debt-equivalent collateral, so liquidations are not incentivized, underwater positions persist and lenders carry bad-debt risk.

**Description** — L98 multiplies `debtPosition.futureValue` (borrow-token units) by `liquidationRewardPercent` and then compares it with and adds it to collateral-token amounts (L97, L100), mixing units; the cap should be computed on `debtInCollateralToken`.

**Assumptions** — USDC/WETH market per README; assumes liquidators require a premium over gas and price risk. A test liquidating a 10,000 USDC debt and logging `liquidatorProfitCollateralToken − debtInCollateralToken` would confirm.

```diff
-                Math.mulDivUp(debtPosition.futureValue, state.feeConfig.liquidationRewardPercent, PERCENT)
+                Math.mulDivUp(debtInCollateralToken, state.feeConfig.liquidationRewardPercent, PERCENT)
```

---

## [Medium] 2. Multicall Cap Check Uses Size's Own Balance, Bypassing borrowATokenCap

> `Size.multicall([deposit(USDC, amount, attacker)])`
>   → `Deposit.executeDeposit()` (cap skipped, `isMulticall`)
>     → `CapsLibrary.validateBorrowATokenIncreaseLteDebtTokenDecrease(balanceOf(Size) …)` → **unlimited deposits over cap**

`Multicall.multicall` · guard: **validateBorrowATokenIncreaseLteDebtTokenDecrease**

**Precondition** — any user; borrowAToken supply at or above `borrowATokenCap`.

**Impact** — the admin's risk cap on aUSDC exposure is void; any amount can be deposited through multicall without repaying debt.

**Description** — L29 and L37 read `borrowAToken.balanceOf(address(this))` (Size's own balance, unchanged when deposits mint to users) and pass it as "supply", while `Deposit` skips `validateBorrowATokenCap` inside multicall (Deposit L80-82), so the increase is always measured as 0.

**Assumptions** — Size normally holds little borrowAToken (repaid but unclaimed funds only); a test with cap equal to current supply that deposits 1,000 USDC via multicall would confirm.

```diff
-        uint256 borrowATokenSupplyBefore = state.data.borrowAToken.balanceOf(address(this));
+        uint256 borrowATokenSupplyBefore = state.data.borrowAToken.totalSupply();
-        uint256 borrowATokenSupplyAfter = state.data.borrowAToken.balanceOf(address(this));
+        uint256 borrowATokenSupplyAfter = state.data.borrowAToken.totalSupply();
```

---

## [Medium] 3. Withdraw Of Borrow Tokens Blocked When CR Below Opening Limit

> `Size.withdraw(token = USDC)`
>   → `Withdraw.executeWithdraw()` → `validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender)` → **revert**

`Size.withdraw` · guard: **validateUserIsNotBelowOpeningLimitBorrowCR**

**Precondition** — user has debt and a CR between `crLiquidation` and `crOpening` (e.g. 140% with 130%/150%).

**Impact** — borrowed cash held as borrowAToken cannot be withdrawn, although withdrawing it does not change the CR; the funds stay locked until the user adds collateral or repays.

**Description** — `Size.withdraw` runs the opening-CR invariant for every token, so a borrow-token withdrawal by a borrower whose ETH price fell below the opening ratio reverts even though `collateralRatio` (RiskLibrary L53-64) ignores borrowAToken balances.

**Assumptions** — assumes borrowers keep borrowed cash in Size (it is credited as borrowAToken); a test that drops the price to a 140% CR and withdraws USDC would confirm.

```diff
         state.executeWithdraw(params);
-        state.validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender);
+        if (params.token == address(state.data.underlyingCollateralToken)) {
+            state.validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender);
+        }
```

---

## [Low] 4. getCreditAmountIn Charges Swap Fee On Net Cash, Undercharging Fees

> `Size.sellCreditMarket(exactAmountIn = false)`
>   → `AccountingLibrary.getCreditAmountIn()` → **fee = cash·f instead of V·f**

`AccountingLibrary.getCreditAmountIn` · guard: **none**

**Precondition** — any borrower selling credit with `exactAmountIn = false`.

**Impact** — for the same credit C the exact-in path charges V·f (V = C/(1+r)) and the exact-out path charges V·f·(1−f); the protocol loses V·f² per trade (about $25 per $1M at f = 0.5%).

**Description** — L249 and L256 compute `fees = mulDivUp(cashAmountOut, swapFeePercent, PERCENT)` on net cash, while `creditAmountIn` (L253-255) and `getCashAmountOut` (L197) treat the fee as a share of the gross amount.

---

## [Low] 5. Compensate With RESERVED_ID Fragments Credit Without Fragmentation Fee

> `Size.compensate(creditPositionToCompensateId = RESERVED_ID, amount < credit)`
>   → `createDebtAndCreditPositions()` → `reduceDebtAndCredit()` → `createCreditPosition()` → **lender's credit split, no fee**

`Compensate.executeCompensate` · guard: **exiterCreditRemaining > 0**

**Precondition** — borrower of an ACTIVE loan.

**Impact** — the lender's credit position is split into two without the `fragmentationFee` that other splits pay.

**Description** — on the RESERVED path the new credit equals `amountToCompensate`, so `exiterCreditRemaining` (L136) is always 0 and the fee block (L146-155) never runs, although `reduceDebtAndCredit` (L132) partially reduces the lender's position.

---

## [Low] 6. PriceFeed Sequencer Check Ignores startedAt == 0

> `RiskLibrary.collateralRatio()` → `PriceFeed.getPrice()` → sequencer check L64-77 → **grace period passes on invalid round**

`PriceFeed.getPrice` · guard: **GRACE_PERIOD_TIME**

**Precondition** — deployment on Base with a sequencer uptime feed whose round is not initialized (`startedAt == 0`).

**Impact** — `block.timestamp − 0 > 3600` always passes, so prices are used without the grace period after a sequencer restart.

**Description** — L73 only checks `block.timestamp − startedAt <= GRACE_PERIOD_TIME`; Chainlink documents `startedAt == 0` as an invalid round that should revert.

---

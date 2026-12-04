# Smart Contract Security Audit Report (2024-06-size)

## Executive Summary

**Contract:** in-scope files of `2024-06-size` (scope.txt)
**Audit Date:** 2026-12-04
**Auditor:** auditmos/skills (c958b3a), run by Kiro (model: Kiro Auto default)

**Skills triggered ("Complete security audit" per README):** audit-lending, audit-liquidation, audit-liquidation-calculation, audit-liquidation-dos, audit-unfair-liquidation, audit-math-precision, audit-oracle, audit-state-validation, audit-reentrancy, audit-slippage

**Findings Overview:**
- Critical: 0
- High: 2
- Medium: 5
- Low: 5

Method: the skills declare `allowed-tools: Read, Grep, Glob`, so the audit was done by reading and grepping the
code against each skill's reference.md patterns, example.md and checklist.md, plus skills/always-checklist.md.
PoCs were not compiled or run (the skills do not ask for execution); attack flows are given in each finding.

## Findings

---

### [HIGH] Finding #1: Liquidator reward is computed from futureValue in borrow-token units but paid in collateral-token units

**Pattern / skill:** audit-liquidation-calculation pattern #1 (incorrect decimal precision) and audit-liquidation pattern #1 (no liquidation incentive)

**Location:** `src/libraries/actions/Liquidate.sol:95-100` (executeLiquidate)

**Description and attack flow:**

audit-liquidation-calculation pattern #1 (incorrect decimal precision) and audit-liquidation pattern #1 (no liquidation incentive). liquidatorReward = min(assignedCollateral - debtInCollateralToken, mulDivUp(debtPosition.futureValue, liquidationRewardPercent, PERCENT)). futureValue is denominated in the borrow token (e.g. USDC, 6 decimals) while the reward is added to debtInCollateralToken and transferred as collateral (e.g. WETH, 18 decimals). For USDC/WETH the cap is ~1e-12 of the intended value and the reward is effectively zero; for other pairs it is mispriced by the price ratio. Liquidators receive no bonus, so trustless liquidation of underwater positions is unprofitable after gas and bad debt accumulates. The reward should be computed on debtInCollateralToken.

**Vulnerable Code:**

```solidity
        if (assignedCollateral > debtInCollateralToken) {
            uint256 liquidatorReward = Math.min(
                assignedCollateral - debtInCollateralToken,
                Math.mulDivUp(debtPosition.futureValue, state.feeConfig.liquidationRewardPercent, PERCENT)
            );
            liquidatorProfitCollateralToken = debtInCollateralToken + liquidatorReward;
```

---

### [HIGH] Finding #2: validateVariablePoolHasEnoughLiquidity reads the underlying balance of the Aave Pool instead of the aToken

**Pattern / skill:** audit-state-validation pattern #4/#5 (wrong state used in validation)

**Location:** `src/libraries/CapsLibrary.sol:67-72` (validateVariablePoolHasEnoughLiquidity)

**Description and attack flow:**

audit-state-validation pattern #4/#5 (wrong state used in validation). The check uses underlyingBorrowToken.balanceOf(address(variablePool)). In Aave v3 the Pool contract does not hold reserves; supplied underlying sits in the aToken contract (reserveData.aTokenAddress). On a real Aave deployment the Pool balance is about 0, so buyCreditMarket, sellCreditMarket and liquidateWithReplacement (Size.sol 184, 194, 243) revert with NOT_ENOUGH_BORROW_ATOKEN_LIQUIDITY for any non-zero amount, blocking all market lending and borrowing. Conversely, the check gives no real protection.

**Vulnerable Code:**

```solidity
    function validateVariablePoolHasEnoughLiquidity(State storage state, uint256 amount) public view {
        uint256 liquidity = state.data.underlyingBorrowToken.balanceOf(address(state.data.variablePool));
        if (liquidity < amount) {
            revert Errors.NOT_ENOUGH_BORROW_ATOKEN_LIQUIDITY(liquidity, amount);
        }
    }
```

---

### [MEDIUM] Finding #3: Multicall cap check uses Size's own borrowAToken balance instead of total supply, so deposits inside multicall bypass borrowATokenCap

**Pattern / skill:** audit-state-validation (state consistency)

**Location:** `src/libraries/Multicall.sol:29-42` (multicall)

**Description and attack flow:**

audit-state-validation (state consistency). Deposit skips validateBorrowATokenCap when isMulticall is true and relies on the end-of-multicall check. Multicall records borrowAToken.balanceOf(address(this)) (the protocol's escrow balance) as 'supply before/after', not borrowAToken.totalSupply(). A user deposit mints to the user, not to Size, so borrowATokenSupplyAfter does not change and is usually below the cap, and validateBorrowATokenIncreaseLteDebtTokenDecrease never reverts. Any user can wrap deposit in multicall and exceed the borrow aToken cap without repaying any debt.

**Vulnerable Code:**

```solidity
        uint256 borrowATokenSupplyBefore = state.data.borrowAToken.balanceOf(address(this));
        uint256 debtTokenSupplyBefore = state.data.debtToken.totalSupply();

        results = new bytes[](data.length);
        for (uint256 i = 0; i < data.length; i++) {
            results[i] = Address.functionDelegateCall(address(this), data[i]);
        }

        uint256 borrowATokenSupplyAfter = state.data.borrowAToken.balanceOf(address(this));
        uint256 debtTokenSupplyAfter = state.data.debtToken.totalSupply();

        state.validateBorrowATokenIncreaseLteDebtTokenDecrease(
            borrowATokenSupplyBefore, debtTokenSupplyBefore, borrowATokenSupplyAfter, debtTokenSupplyAfter
        );
```

---

### [MEDIUM] Finding #4: Withdrawing borrow aTokens is blocked when the account is below the opening CR, freezing cash unrelated to collateral

**Pattern / skill:** audit-state-validation pattern #8 / audit-unfair-liquidation (users prevented from self-protection)

**Location:** `src/Size.sol:159-163` (withdraw)

**Description and attack flow:**

audit-state-validation pattern #8 / audit-unfair-liquidation (users prevented from self-protection). withdraw always calls validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender), even when the token withdrawn is the borrow token. Borrow aTokens are not counted in collateralRatio, so withdrawing them cannot lower CR, yet a borrower whose CR sits between crLiquidation and crOpening (or below a self-set openingLimitBorrowCR) cannot withdraw any of their cash, e.g. to use it elsewhere or to move it, although it has no effect on their solvency.

**Vulnerable Code:**

```solidity
    function withdraw(WithdrawParams calldata params) external payable override(ISize) whenNotPaused {
        state.validateWithdraw(params);
        state.executeWithdraw(params);
        state.validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender);
    }
```

---

### [MEDIUM] Finding #5: Repayment and liquidation pause together, but there is no grace period after unpause: loans that became overdue while paused are liquidated immediately

**Pattern / skill:** audit-lending pattern #6 and audit-unfair-liquidation pattern #2/#3

**Location:** `src/Size.sol:132-139, 198-220` (pause / unpause / repay / liquidate)

**Description and attack flow:**

audit-lending pattern #6 and audit-unfair-liquidation pattern #2/#3. repay is whenNotPaused, so borrowers cannot repay during a pause. Loan status becomes OVERDUE purely by block.timestamp > dueDate (LoanLibrary.getLoanStatus), and isDebtPositionLiquidatable treats OVERDUE as liquidatable. When the PAUSER unpauses, every loan whose due date passed during the pause can be liquidated in the same block, and the borrower loses overdueCollateralProtocolPercent plus the liquidator reward without having had any chance to repay.

**Vulnerable Code:**

```solidity
    function pause() public override(ISizeAdmin) onlyRole(PAUSER_ROLE) {
        _pause();
    }

    /// @inheritdoc ISizeAdmin
    function unpause() public override(ISizeAdmin) onlyRole(PAUSER_ROLE) {
        _unpause();
    }
```

---

### [MEDIUM] Finding #6: Partial compensate with RESERVED_ID fragments the creditor's position without charging the fragmentation fee

**Pattern / skill:** audit-math-precision / fee bypass

**Location:** `src/libraries/actions/Compensate.sol:119-155` (executeCompensate)

**Description and attack flow:**

audit-math-precision / fee bypass. With creditPositionToCompensateId == RESERVED_ID a new debt/credit pair of exactly amountToCompensate is created, so exiterCreditRemaining is 0 and no fragmentation fee is taken. If amountToCompensate is less than creditPositionWithDebtToRepay.credit, the original credit is reduced and a new credit position is created for the same lender, i.e. a fragmentation happens and the protocol bears the extra claim/repay cost without the fee that sellCreditMarket/buyCreditMarket would charge for the same split.

**Vulnerable Code:**

```solidity
        if (params.creditPositionToCompensateId == RESERVED_ID) {
            creditPositionToCompensate = state.createDebtAndCreditPositions({
                lender: msg.sender,
                borrower: msg.sender,
                futureValue: amountToCompensate,
                dueDate: debtPositionToRepay.dueDate
            });
        } else {
            creditPositionToCompensate = state.getCreditPosition(params.creditPositionToCompensateId);
            amountToCompensate = Math.min(amountToCompensate, creditPositionToCompensate.credit);
        }

        // debt and credit reduction
        state.reduceDebtAndCredit(
            creditPositionWithDebtToRepay.debtPositionId, params.creditPositionWithDebtToRepayId, amountToCompensate
        );

        uint256 exiterCreditRemaining = creditPositionToCompensate.credit - amountToCompensate;

        // credit emission
        state.createCreditPosition({
            exitCreditPositionId: params.creditPositionToCompensateId == RESERVED_ID
                ? state.data.nextCreditPositionId - 1
                : params.creditPositionToCompensateId,
            lender: creditPositionWithDebtToRepay.lender,
            credit: amountToCompensate
        });
        if (exiterCreditRemaining > 0) {
            // charge the fragmentation fee in collateral tokens, capped by the user balance
            uint256 fragmentationFeeInCollateral = Math.min(
                state.debtTokenAmountToCollateralTokenAmount(state.feeConfig.fragmentationFee),
```

---

### [MEDIUM] Finding #7: Underwater positions where collateral is below debt are unprofitable to liquidate and there is no bad-debt mechanism

**Pattern / skill:** audit-liquidation pattern #4 (no bad debt mechanism)

**Location:** `src/libraries/actions/Liquidate.sol:113-118` (executeLiquidate)

**Description and attack flow:**

audit-liquidation pattern #4 (no bad debt mechanism). When assignedCollateral <= debtInCollateralToken, the liquidator must still transfer the full futureValue in borrow aTokens and receives only assignedCollateral, a guaranteed loss. No insurance fund or debt socialization exists; only individual lenders can selfLiquidate their own credit positions. Positions that gap through CR 100% stay open, and other borrowers' collateral pro-rata assignments are unaffected but lenders of that debt absorb the loss individually.

**Vulnerable Code:**

```solidity
        } else {
            // unprofitable liquidation
            liquidatorProfitCollateralToken = assignedCollateral;
        }

        state.data.borrowAToken.transferFrom(msg.sender, address(this), debtPosition.futureValue);
```

---

### [LOW] Finding #8: Price feed has no min/max circuit-breaker check and a reverting feed blocks liquidations

**Pattern / skill:** audit-oracle patterns #6, #8 and #11

**Location:** `src/oracle/PriceFeed.sol:63-94` (getPrice / _getPrice)

**Description and attack flow:**

audit-oracle patterns #6, #8 and #11. _getPrice checks price > 0 and staleness but not Chainlink minAnswer/maxAnswer, so during a crash the bound price is used to value collateral. latestRoundData is not wrapped in try/catch and there is no fallback oracle; any feed revert or staleness revert makes collateralRatio revert, blocking liquidate, selfLiquidate, withdraw and borrowing. The sequencer check also does not reject startedAt == 0 (uninitialized round).

**Vulnerable Code:**

```solidity
    function getPrice() external view returns (uint256) {
        if (address(sequencerUptimeFeed) != address(0)) {
            // slither-disable-next-line unused-return
            (, int256 answer, uint256 startedAt,,) = sequencerUptimeFeed.latestRoundData();

            if (answer == 1) {
                // sequencer is down
                revert Errors.SEQUENCER_DOWN();
            }

            if (block.timestamp - startedAt <= GRACE_PERIOD_TIME) {
                // time since up
                revert Errors.GRACE_PERIOD_NOT_OVER();
            }
        }

        return Math.mulDivDown(
            _getPrice(base, baseStalePriceInterval), 10 ** decimals, _getPrice(quote, quoteStalePriceInterval)
        );
    }

    function _getPrice(AggregatorV3Interface aggregator, uint256 stalePriceInterval) internal view returns (uint256) {
        // slither-disable-next-line unused-return
        (, int256 price,, uint256 updatedAt,) = aggregator.latestRoundData();

        if (price <= 0) revert Errors.INVALID_PRICE(address(aggregator), price);
        if (block.timestamp - updatedAt > stalePriceInterval) {
            revert Errors.STALE_PRICE(address(aggregator), updatedAt);
        }

        return SafeCast.toUint256(price);
```

---

### [LOW] Finding #9: Deposit with msg.value wraps the whole contract ETH balance, not msg.value

**Pattern / skill:** audit-state-validation pattern #3

**Location:** `src/libraries/actions/Deposit.sol:64-74` (executeDeposit)

**Description and attack flow:**

audit-state-validation pattern #3. When msg.value > 0, amount = address(this).balance. Any ETH sent to Size by mistake (or force-sent) is credited to the next ETH depositor. In multicall, msg.value persists across delegatecalls, so validation passes for each deposit entry even though only the first one receives ETH.

**Vulnerable Code:**

```solidity
    function executeDeposit(State storage state, DepositParams calldata params) public {
        address from = msg.sender;
        uint256 amount = params.amount;
        if (msg.value > 0) {
            // do not trust msg.value (see `Multicall.sol`)
            amount = address(this).balance;
            // slither-disable-next-line arbitrary-send-eth
            state.data.weth.deposit{value: amount}();
            state.data.weth.forceApprove(address(this), amount);
            from = address(this);
        }
```

---

### [LOW] Finding #10: Scaled-token transferFrom rounds the scaled amount down, so protocol escrow receives slightly less than futureValue

**Pattern / skill:** audit-math-precision pattern #7 (rounding leaks value from protocol)

**Location:** `src/token/NonTransferrableScaledToken.sol:76-85` (transferFrom)

**Description and attack flow:**

audit-math-precision pattern #7 (rounding leaks value from protocol). transferFrom converts value to scaled units with mulDivDown. In repay and liquidate the payer transfers futureValue to Size, but Size is credited value rounded down, while Claim later pays credit * index / indexAtRepayment to lenders. Repeated across many positions the escrow can be short by dust and the last claimer's transfer can revert.

**Vulnerable Code:**

```solidity
    function transferFrom(address from, address to, uint256 value) public virtual override onlyOwner returns (bool) {
        uint256 scaledAmount = Math.mulDivDown(value, WadRayMath.RAY, liquidityIndex());

        _burn(from, scaledAmount);
        _mint(to, scaledAmount);

        emit TransferUnscaled(from, to, value);

        return true;
    }
```

---

### [LOW] Finding #11: crLiquidation can only be lowered and UpdateConfig accepts any priceFeed / fee values without bounds

**Pattern / skill:** audit-state-validation (admin-only parameter validation)

**Location:** `src/libraries/actions/UpdateConfig.sol:86-149` (executeUpdateConfig)

**Description and attack flow:**

audit-state-validation (admin-only parameter validation). Setting crLiquidation reverts when the new value is >= the current one, so governance can never raise it. liquidationRewardPercent, fragmentationFee and priceFeed can be set to arbitrary values (fragmentationFee larger than minimumCreditBorrowAToken makes partial sells revert). Admin-only, so Low per the skill's severity rules.

**Vulnerable Code:**

```solidity
    function executeUpdateConfig(State storage state, UpdateConfigParams calldata params) external {
        if (Strings.equal(params.key, "crOpening")) {
            state.riskConfig.crOpening = params.value;
        } else if (Strings.equal(params.key, "crLiquidation")) {
            if (params.value >= state.riskConfig.crLiquidation) {
                revert Errors.INVALID_COLLATERAL_RATIO(params.value);
            }
            state.riskConfig.crLiquidation = params.value;
        } else if (Strings.equal(params.key, "minimumCreditBorrowAToken")) {
            state.riskConfig.minimumCreditBorrowAToken = params.value;
        } else if (Strings.equal(params.key, "borrowATokenCap")) {
            state.riskConfig.borrowATokenCap = params.value;
        } else if (Strings.equal(params.key, "minTenor")) {
            if (
                state.feeConfig.swapFeeAPR != 0
                    && params.value >= Math.mulDivDown(YEAR, PERCENT, state.feeConfig.swapFeeAPR)
            ) {
                revert Errors.VALUE_GREATER_THAN_MAX(
                    params.value, Math.mulDivDown(YEAR, PERCENT, state.feeConfig.swapFeeAPR)
                );
            }
            state.riskConfig.minTenor = params.value;
        } else if (Strings.equal(params.key, "maxTenor")) {
            if (
                state.feeConfig.swapFeeAPR != 0
                    && params.value >= Math.mulDivDown(YEAR, PERCENT, state.feeConfig.swapFeeAPR)
            ) {
                revert Errors.VALUE_GREATER_THAN_MAX(
                    params.value, Math.mulDivDown(YEAR, PERCENT, state.feeConfig.swapFeeAPR)
                );
            }
```

---

### [LOW] Finding #12: Offers validated against minTenor/maxTenor only at creation become unusable or out of range after config changes

**Pattern / skill:** audit-state-validation pattern #5

**Location:** `src/libraries/YieldCurveLibrary.sol:50-78, 115-143` (validateYieldCurve / getAPR)

**Description and attack flow:**

audit-state-validation pattern #5. Loan and borrow offers are validated against the current minTenor/maxTenor when posted; later admin changes are not re-applied, and getAPR reverts (STALE_RATE) for any curve with a non-zero marketRateMultiplier when the borrow-rate updater is late, blocking all orders against those offers.

**Vulnerable Code:**

```solidity
    function validateYieldCurve(YieldCurve memory self, uint256 minTenor, uint256 maxTenor) internal pure {
        if (self.tenors.length == 0 || self.aprs.length == 0 || self.marketRateMultipliers.length == 0) {
            revert Errors.NULL_ARRAY();
        }
        if (self.tenors.length != self.aprs.length || self.tenors.length != self.marketRateMultipliers.length) {
            revert Errors.ARRAY_LENGTHS_MISMATCH();
        }

        // validate aprs
        // N/A

        // validate tenors
        uint256 lastTenor = type(uint256).max;
        for (uint256 i = self.tenors.length; i != 0; i--) {
            if (self.tenors[i - 1] >= lastTenor) {
                revert Errors.TENORS_NOT_STRICTLY_INCREASING();
            }
            lastTenor = self.tenors[i - 1];
        }
        if (self.tenors[0] < minTenor) {
            revert Errors.TENOR_OUT_OF_RANGE(self.tenors[0], minTenor, maxTenor);
        }
        if (self.tenors[self.tenors.length - 1] > maxTenor) {
            revert Errors.TENOR_OUT_OF_RANGE(self.tenors[self.tenors.length - 1], minTenor, maxTenor);
        }

        // validate marketRateMultipliers
        // N/A
    }
```

---

## Checklist Results

audit-lending
- [x] Liquidation timing after due date: ✓ (OVERDUE = block.timestamp > dueDate)
- [x] Symmetric pause: ✓ (repay and liquidate both whenNotPaused)
- [x] Grace period after unpause: ✗ (Finding: no grace period)
- [x] Minimum loan size: ✓ (minimumCreditBorrowAToken on open and reduce)
- [x] Loan closure requires repayment: ✓
- [x] Repayment routing: ✓ (escrowed in Size, claimed by credit holders)

audit-liquidation / audit-liquidation-calculation
- [x] Liquidation reward exceeds gas costs: ✗ (reward computed in wrong token units)
- [x] Reward scaled to collateral decimals: ✗
- [x] Bad debt handling: ✗ (only lender self-liquidation)
- [x] Partial liquidation: n/a (per debt position)
- [x] Liquidator slippage protection: ✓ (minimumCollateralProfit)

audit-liquidation-dos
- [x] No unbounded loops: ✓
- [x] Callback isolation: ✓ (internal non-transferrable tokens)
- [x] Oracle revert fallback: ✗ (PriceFeed revert blocks liquidation, Low)
- [x] Zero-transfer / deny lists: ✓ (internal accounting tokens)

audit-unfair-liquidation
- [x] L2 sequencer grace period: ✓ (PriceFeed GRACE_PERIOD_TIME)
- [x] Fee updates before check: ✓ (fixed-rate futureValue)
- [x] LTV gap: ✓ (crOpening > crLiquidation enforced)
- [x] Users can self-protect: ✗ (withdraw blocked below opening CR; repay blocked while paused)

audit-math-precision
- [x] Rounding favors protocol: ✗ (scaled token transferFrom rounds down)
- [x] Decimal scaling: ✗ (liquidation reward)
- [x] Fee bypass via rounding/fragmentation: ✗ (compensate with RESERVED_ID)

audit-oracle
- [x] Staleness checks per feed: ✓
- [x] Sequencer check: ✓ (startedAt == 0 not rejected)
- [x] Min/max circuit breaker: ✗
- [x] Revert handling: ✗

audit-state-validation
- [x] Validation reads the right state: ✗ (variable pool liquidity check, multicall cap check)
- [x] Inputs validated (msg.value): ✗ (deposit wraps whole ETH balance)
- [x] Admin parameter bounds: ✗ (Low, admin-only)

audit-reentrancy: ✓ All token movements use protocol-owned non-transferrable tokens or SafeERC20 on the configured underlying; Aave supply/withdraw are trusted. No finding.
audit-slippage: ✓ Market orders carry deadline, minAPR/maxAPR and exact-in/out amounts. No finding.

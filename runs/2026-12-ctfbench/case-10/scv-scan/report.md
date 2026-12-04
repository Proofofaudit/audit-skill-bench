# SCV Scan report: case-10

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### Interest is truncated to zero: rate is divided by the scale it is already expressed in

**File:** `src/Contract.sol` L61-75
**Severity:** High
**Class:** Lack of Precision

**Description:** INTEREST_RATE_PER_SECOND (3170979198) is a 1e18-scaled per-second rate, so INTEREST_RATE_PER_SECOND * timeElapsed is already a 1e18-scaled fraction. Dividing it by `scale` turns x into an unscaled integer that is 0 for any realistic loan (one year gives 3170979198*31536000/1e18 = 0). x2 and x3 are then 0 too, expApprox == 1e18 and debt == principal forever. Borrowers never pay interest and the lender loses all yield.

**Code:**
```solidity
uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed / scale;
uint256 x2 = (x * x) / scale;
uint256 x3 = (x2 * x) / scale;
uint256 expApprox = scale + x + (x2 / 2) + (x3 / 6);
```

**Recommendation:** Keep x in 1e18 fixed point: `uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;` (multiply first, divide only after the multiplications that need rescaling).

### Liquidation condition is inverted: loans become liquidatable only after collateral is worth less than the debt

**File:** `src/Contract.sol` L91-98
**Severity:** High
**Class:** Requirement Violation

**Description:** A position should be liquidatable when collateral value falls below 110% of the debt (collateralValue*100 < debt*110). The code instead requires debt*100 >= collateralValue*110, i.e. debt >= 1.1 x collateral value. A loan opened at 150% can fall all the way to ~91% collateralisation before anyone may liquidate, so every liquidation happens on an already-underwater position, liquidators need to pay more than they receive and the protocol accrues bad debt.

**Code:**
```solidity
return (debt * 100) >= (collateralValue * LIQUIDATION_THRESHOLD);
```

**Recommendation:** Use `collateralValue * 100 < debt * LIQUIDATION_THRESHOLD`.

### Stray closing brace ends the contract early; the file does not compile

**File:** `src/Contract.sol` L88-111
**Severity:** Low
**Class:** Requirement Violation (code correctness)

**Description:** Line 89 has an extra `}` that closes `contract MinimalLending` right after repayLoan. isLiquidatable and liquidate become free functions that reference `loans`, `oracle` and `getCurrentDebt`, and line 111 has an unmatched `}`, so compilation fails. As written the contract cannot be deployed; if the brace is removed, the findings above apply.

**Code:**
```solidity
        require(success, "ETH refund failed");
    }
    }
```

**Recommendation:** Remove the extra `}` on line 89.

### Raw IERC20 transfer/transferFrom wrapped in require breaks with non-compliant tokens

**File:** `src/Contract.sol` L40-42, 58, 85, 106
**Severity:** Low
**Class:** Inadherence to Standards

**Description:** All token movements use `require(token.transfer(...))` / `require(token.transferFrom(...))`. Tokens that return no bool (USDT-style) make every call revert, and fee-on-transfer tokens make the contract receive less than `debt`. The token is set once by the deployer, so this only matters if such a token is chosen.

**Code:**
```solidity
require(token.transferFrom(msg.sender, address(this), debt), "Token transfer failed");
```

**Recommendation:** Use OpenZeppelin SafeERC20 (safeTransfer / safeTransferFrom).

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 2 |
| Medium | 0 |
| Low | 2 |
| Info | 0 |

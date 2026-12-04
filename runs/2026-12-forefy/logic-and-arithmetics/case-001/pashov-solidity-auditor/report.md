# 🔐 Security Review — logic-and-arithmetics-case-001

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/LendingCore.sol` · `./src/PriceAccumulator.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. getPrice divides a sum of all updates by a fixed 10**

`PriceAccumulator.getPrice` · Confidence: 95

**Description**
Any caller runs update in 20 blocks at spot P, so getPrice returns 2P, because _cumulativePrice grows forever and TWAP_WINDOW is a constant divisor.

**Fix**

```diff
-        return _cumulativePrice / TWAP_WINDOW;
+        // keep a ring buffer of the last TWAP_WINDOW (price, block) samples
+        return (_cumulativePrice - _cumulativeAt[windowStart]) / (block.number - windowStart);
```

---

[90] **2. liquidate gives all collateral to the caller and takes no repayment**

`LendingCore.liquidate` · Confidence: 90

**Description**
Any caller liquidates an unhealthy borrower, takes all collateral and pays nothing, because liquidate deletes the debt and transfers no loan token in.

**Fix**

```diff
         uint256 seized = collateralBalances[borrower];
+        uint256 debt = borrowedAmounts[borrower];
+        if (!loanToken.transferFrom(msg.sender, address(this), debt)) revert TransferFailed();
+        seized = debt * 1e18 / price * (BASIS_POINTS + LIQUIDATION_BONUS_BPS) / BASIS_POINTS;
```

---

[85] **3. The price comes from the token balances of the oracle**

`PriceAccumulator.update` · Confidence: 85

**Description**
An attacker sends tokens or WETH to the oracle and calls update, so the recorded price moves and the attacker liquidates healthy borrowers.

**Fix**

```diff
-        uint256 tokenBal = IERC20(token).balanceOf(address(this));
-        uint256 wethBal = IERC20(weth).balanceOf(address(this));
+        (uint256 tokenBal, uint256 wethBal) = pair.getReserves(); // and read only a time-weighted value
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | getPrice divides a sum of all updates by a fixed 10 |
| 2 | [90] | liquidate gives all collateral to the caller and takes no repayment |
| 3 | [85] | The price comes from the token balances of the oracle |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **borrow and repay move no tokens** — `LendingCore.repay` — Code smells: borrow only increases borrowedAmounts; repay only decreases it; no loan token exists — A borrower calls repay with no payment and then withdraws all collateral. The loss depends on how borrowedAmounts is used outside this contract.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

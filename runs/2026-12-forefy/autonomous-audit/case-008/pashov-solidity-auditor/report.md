# 🔐 Security Review — autonomous-audit-case-008

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/FeeDistributor.sol` · `./src/LiquidityPool.sol` · `./src/PriceLib.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. claimFees pays fees that were earned before the caller held LP tokens**

`FeeDistributor.claimFees` · Confidence: 95

**Description**
An attacker buys or borrows LP tokens, claims all past fees, moves the tokens to a new address and claims again, because the snapshot ignores LP balance changes.

**Fix**

```diff
-        uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender];
+        // checkpoint rewardDebt on every LP mint, burn and transfer (hook in LiquidityPool._update)
+        uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - rewardDebtA[msg.sender];
```

---

[90] **2. distributeFees sends swap fees out but leaves them in the reserves**

`LiquidityPool.distributeFees` · Confidence: 90

**Description**
Any caller runs distributeFees after swaps, so reserveA is above the real balance and the last LP cannot remove liquidity because the transfer fails.

**Fix**

```diff
-        reserveA += amountAIn;
+        reserveA += amountAIn - feeA;
```

---

[85] **3. Fees sent to FeeDistributor are never added to accFeesPerLp**

`LiquidityPool.distributeFees` · Confidence: 85

**Description**
distributeFees transfers tokens straight to FeeDistributor and never calls depositFees, so no LP can claim them and the fees stay locked.

**Fix**

```diff
-        if (feesA > 0) tokenA.transfer(feeDistributor, feesA);
-        if (feesB > 0) tokenB.transfer(feeDistributor, feesB);
+        tokenA.approve(feeDistributor, feesA);
+        tokenB.approve(feeDistributor, feesB);
+        FeeDistributor(feeDistributor).depositFees(feesA, feesB);
```

---

[80] **4. Swaps have no minimum output, so a searcher sandwiches them**

`LiquidityPool.swapAForB` · Confidence: 80

**Description**
A searcher trades before and after a user swap, because swapAForB and swapBForA take no minimum output, so the user gets fewer tokens and the searcher keeps the difference.

**Fix**

```diff
-    function swapAForB(uint256 amountAIn) external nonReentrant returns (uint256 amountBOut) {
+    function swapAForB(uint256 amountAIn, uint256 minOut) external nonReentrant returns (uint256 amountBOut) {
         if (amountAIn == 0) revert ZeroAmount();
         amountBOut = PriceLib.getAmountOut(amountAIn, reserveA, reserveB, FEE_BPS);
+        require(amountBOut >= minOut, "slippage");
```

---

[75] **5. addLiquidity keeps the excess token of an unbalanced deposit**

`LiquidityPool.addLiquidity` · Confidence: 75

**Description**
A first depositor sets an extreme ratio, then a victim adds liquidity at another ratio, gets the minimum LP amount, and the extra tokens go to the first depositor.

**Fix**

```diff
-    function addLiquidity(uint256 amountA, uint256 amountB) external nonReentrant returns (uint256 lpTokens) {
+    function addLiquidity(uint256 amountA, uint256 amountB, uint256 minLp) external nonReentrant returns (uint256 lpTokens) {
+        // pull only the optimal amounts from quoteProportional
+        require(lpTokens >= minLp, "slippage");
```

---

[60] **6. The pool and the distributor ignore token transfer results**

`LiquidityPool.swapAForB` · Confidence: 60

**Description**
With a token that returns false, a caller swaps or adds liquidity without a transfer and the pool still credits the reserves.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | claimFees pays fees that were earned before the caller held LP tokens |
| 2 | [90] | distributeFees sends swap fees out but leaves them in the reserves |
| 3 | [85] | Fees sent to FeeDistributor are never added to accFeesPerLp |
| 4 | [80] | Swaps have no minimum output, so a searcher sandwiches them |
| 5 | [75] | addLiquidity keeps the excess token of an unbalanced deposit |
| | | **Below Confidence Threshold** |
| 6 | [60] | The pool and the distributor ignore token transfer results |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **claimFees reverts after the caller's LP balance goes down** — `FeeDistributor.claimFees` — Code smells: pending = lpBalance * acc - lastSnapshot underflows when lpBalance is lower than at the last claim — A holder who claims and then removes part of the LP position cannot claim again. The loss amount depends on later fee deposits.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

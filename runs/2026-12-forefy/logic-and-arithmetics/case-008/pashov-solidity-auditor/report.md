# 🔐 Security Review — logic-and-arithmetics-case-008

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/DEXRouter.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[85] **1. swapWithPermit runs only after the deadline has passed**

`DEXRouter.swapWithPermit` · Confidence: 85

**Description**
A swap with a valid future deadline reverts and a swap with an expired deadline runs, because the check is block.timestamp >= deadline.

**Fix**

```diff
-        require(block.timestamp >= deadline, "not ready");
+        require(block.timestamp <= deadline, "expired");
```

---

[80] **2. swapWithPermitAndSig pays back tokenIn and ignores the path**

`DEXRouter.swapWithPermitAndSig` · Confidence: 80

**Description**
A user who swaps tokenIn for path[last] gets tokenIn back minus the fee, because the function never calls a pair and pays out with IERC20Permit(tokenIn).transfer.

**Fix**

```diff
-        if (!IERC20Permit(tokenIn).transfer(to, amountOut)) revert TransferFailed();
+        require(tokenIn == path[0], "bad path");
+        amountOut = _swapAlongPath(amountIn - fee, path, to); // call liquidityPairs and check amountOutMin on the real output
```

---

[75] **3. Any caller raises accumulatedFees with no tokens, and one counter covers all tokens**

`DEXRouter.swapExactTokensForTokens` · Confidence: 75

**Description**
Any caller calls swapExactTokensForTokens with a huge amountIn and pays nothing, so accumulatedFees exceeds every balance and collectFees reverts for the owner.

**Fix**

```diff
-        uint256 fee = amountIn - amountOut;
-        accumulatedFees += fee;
+        if (!IERC20(path[0]).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
+        uint256 fee = amountIn - amountOut;
+        accumulatedFees[path[0]] += fee;
```

---

[70] **4. A front-run permit call makes swapWithPermitAndSig revert**

`DEXRouter.swapWithPermitAndSig` · Confidence: 70

**Description**
An attacker copies the permit signature from the mempool and calls permit first, so the nonce is used and the user swap reverts.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [85] | swapWithPermit runs only after the deadline has passed |
| 2 | [80] | swapWithPermitAndSig pays back tokenIn and ignores the path |
| 3 | [75] | Any caller raises accumulatedFees with no tokens, and one counter covers all tokens |
| | | **Below Confidence Threshold** |
| 4 | [70] | A front-run permit call makes swapWithPermitAndSig revert |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Fees kept by swapWithPermitAndSig are never counted** — `DEXRouter.collectFees` — Code smells: swapWithPermitAndSig keeps amountIn - amountOut but does not add it to accumulatedFees; swapWithPermit moves no tokens at all — Real fees stay in the router with no counter, while the counter holds fees that were never paid. The owner loss is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

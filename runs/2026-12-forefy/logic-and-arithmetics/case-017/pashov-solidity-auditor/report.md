# 🔐 Security Review — logic-and-arithmetics-case-017

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/PermitSwapRouter.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[85] **1. swapWithPermit and multiHopSwap take no protocol fee**

`PermitSwapRouter.swapWithPermit` · Confidence: 85

**Description**
Any user swaps through swapWithPermit or multiHopSwap instead of swapExact, because only swapExact deducts feeBps, so the protocol gets no fee.

**Fix**

```diff
         IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn);
-        amountOut = dex.swap(tokenIn, tokenOut, amountIn, minAmountOut, msg.sender);
+        uint256 fee = amountIn * feeBps / 10_000;
+        accumulatedFees += fee;
+        amountOut = dex.swap(tokenIn, tokenOut, amountIn - fee, minAmountOut, msg.sender);
```

---

[75] **2. A front-run permit call makes swapWithPermit revert**

`PermitSwapRouter.swapWithPermit` · Confidence: 75

**Description**
An attacker copies the permit signature from the mempool and calls permit first, so the nonce is used and the user swap reverts.

**Fix**

```diff
-        IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s);
+        try IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s) {} catch {}
```

---

[70] **3. swapWithPermit ignores the transferFrom result**

`PermitSwapRouter.swapWithPermit` · Confidence: 70

**Description**
With a token that returns false, a caller swaps the router balance of tokenIn, for example accrued fees, without a transfer of its own.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [85] | swapWithPermit and multiHopSwap take no protocol fee |
| 2 | [75] | A front-run permit call makes swapWithPermit revert |
| | | **Below Confidence Threshold** |
| 3 | [70] | swapWithPermit ignores the transferFrom result |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **One fee counter covers every token** — `PermitSwapRouter.collectFees` — Code smells: accumulatedFees is one uint for all tokenIn values; collectFees takes the token as a parameter — Fees paid in a cheap token are withdrawn as the same number of an expensive token, or collectFees reverts. It needs an owner call.
- **The router never approves the dex** — `PermitSwapRouter.swapExact` — Code smells: no approve before dex.swap; IDex behaviour is out of scope — If dex.swap pulls tokens with transferFrom, every swap reverts. The dex implementation is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

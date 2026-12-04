# 🔐 Security Review — code4rena_lambowin_2025_02

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/LamboFactory.sol` · `src/LamboToken.sol` · `src/LamboVEthRouter.sol`<br>`src/VirtualToken.sol` · `src/rebalance/LamboRebalanceOnUniwap.sol` · `src/Utils/LaunchPadUtils.sol`<br>`src/libraries/UniswapV2Library.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[85] **1. An attacker blocks every new launch pad with a pre-created pair**

`LamboFactory.createLaunchPad` · Confidence: 85

**Description**
An attacker computes the next `Clones.clone` address from the factory nonce and calls `createPair` first, so every `createLaunchPad` call reverts with `PAIR_EXISTS`.

**Fix**

```diff
-        quoteToken = Clones.clone(lamboTokenImplementation);
+        quoteToken = Clones.cloneDeterministic(lamboTokenImplementation, keccak256(abi.encode(msg.sender, name, tickname, block.number)));
-        pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(virtualLiquidityToken, quoteToken);
+        pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).getPair(virtualLiquidityToken, quoteToken);
+        if (pool == address(0)) pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(virtualLiquidityToken, quoteToken);
```

---

[75] **2. Any caller uses the whole loan cap of a block**

`VirtualToken.takeLoan` · Confidence: 75

**Description**
Any caller calls `createLaunchPad` with `virtualLiquidityAmount` of 300 ether, so the per-block cap is full and other creators revert in that block.

**Fix**

```diff
-        require(loanedAmountThisBlock + amount <= MAX_LOAN_PER_BLOCK, "Loan limit per block exceeded");
+        require(amount <= MAX_LOAN_PER_LAUNCH, "Loan too large");
+        require(loanedAmountThisBlock + amount <= MAX_LOAN_PER_BLOCK, "Loan limit per block exceeded");
```

---

[70] **3. cashIn mints msg.value and not the ERC20 amount it takes**

`VirtualToken.cashIn` · Confidence: 70

**Description**
When the underlying token is an ERC20, `cashIn` takes `amount` tokens from the caller and mints `msg.value` vTokens, so the caller gets zero vTokens.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [85] | An attacker blocks every new launch pad with a pre-created pair |
| 2 | [75] | Any caller uses the whole loan cap of a block |
| | | **Below Confidence Threshold** |
| 3 | [70] | cashIn mints msg.value and not the ERC20 amount it takes |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The buy mask assumes that WETH is token1 of the pool** — `LamboRebalanceOnUniwap._getQuoteAndDirection` — Code smells: `_BUY_MASK` sets the one-for-zero bit for every WETH input, whatever the token order of the pool. — If vETH sorts above WETH, the buy swap goes the wrong way and every rebalance reverts. The deployed vETH address is not known.
- **The rebalance accepts any direction mask and ORs it into the pool word** — `LamboRebalanceOnUniwap.onMorphoFlashLoan` — Code smells: caller-supplied `directionMask` is not checked against `_BUY_MASK` or `_SELL_MASK`; it sets high flag bits of the OKX pool word. — Any caller can set OKX flag bits on the pool word. The effect of each flag inside the OKX router is not verified.
- **The rebalance swaps with a minimum output of zero** — `LamboRebalanceOnUniwap.rebalance` — Code smells: `amountOut` is decoded and never used; both swaps pass `0` as the minimum return. — A sandwich bot can take the rebalance profit down to 1 wei. The size of the loss for the contract is not proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

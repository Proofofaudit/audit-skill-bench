# 🔐 Security Review — case-07 (OracleFlashToken)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. mint trusts a Uniswap spot price, so a manipulated price mints excess tokens**

`OracleFlashToken.mint` · Confidence: 90

**Description**
mint sets the minted amount from uniswapOracle.getEthToTokenInputPrice read in the same transaction, so an attacker who moves the pool price before minting receives far more tokens than the ETH is worth.

**Fix**

```diff
-        uint256 tokenAmount = uniswapOracle.getEthToTokenInputPrice(msg.value);
-        require(tokenAmount > 0, "Oracle returned zero tokens");
+        // use a manipulation-resistant price source, e.g. a TWAP, instead of
+        // the single-block spot price returned by the pool
+        uint256 tokenAmount = twapOracle.consult(msg.value);
+        require(tokenAmount > 0, "Oracle returned zero tokens");
```

---

[78] **2. flashLoan mints tokens and makes an attacker-controlled call with no fee**

`OracleFlashToken.flashLoan` · Confidence: 78

**Description**
flashLoan mints the requested amount to an attacker target and calls arbitrary calldata before the burn, so the attacker holds a large free balance in one transaction to manipulate the price that mint reads.

**Fix**

```diff
-    function flashLoan(uint256 amount, address target, bytes calldata data) external {
-        uint256 balanceBefore = balanceOf(address(this));
-        _mint(target, amount);
-        (bool success, ) = target.call(data);
-        require(success, "Flashloan callback failed");
-        uint256 balanceAfter = balanceOf(address(this));
-        require(balanceAfter >= balanceBefore + amount, "Flashloan not repaid");
-        _burn(address(this), amount);
-    }
+    function flashLoan(uint256 amount, address target, bytes calldata data) external nonReentrant {
+        uint256 balanceBefore = balanceOf(address(this));
+        _mint(target, amount);
+        (bool success, ) = target.call(data);
+        require(success, "Flashloan callback failed");
+        require(balanceOf(address(this)) >= balanceBefore + amount, "Flashloan not repaid");
+        _burn(address(this), amount);
+    }
```

---

### Analysis

- **Economic / periphery:** `mint` reads `getEthToTokenInputPrice(msg.value)` from the Uniswap pool at call time and mints exactly that many tokens. The spot price is readable and movable in the same block, so an attacker raises the quoted token amount (for example with the contract's own `flashLoan` or a pool swap), mints at the inflated rate, and keeps tokens worth far more than the ETH paid.
- **Execution-trace / first-principles:** `flashLoan` mints `amount` to an arbitrary `target`, runs arbitrary `data`, and only requires repayment by balance comparison. There is no fee and no reentrancy guard, so the loan supplies the temporary capital that makes the `mint` manipulation free.
- The ERC20Burnable base behaves as expected; the repayment check itself is arithmetically sound (it burns `amount` after confirming the balance returned).

The two findings chain: `flashLoan` provides the capital, `mint` converts the manipulated price into permanent supply.

---

## Leads

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.

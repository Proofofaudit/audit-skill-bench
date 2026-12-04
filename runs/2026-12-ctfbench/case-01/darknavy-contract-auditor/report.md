# 🔐 contract-auditor — SimpleToken

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Cached Recipient Balance Lets Self-Transfer Mint Tokens |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| SimpleToken (Contract.sol) | 3 / 3 | DFS by Agent 1 (transfer, transferFrom, approve paths) |

---

## [Critical] 1. Cached Recipient Balance Lets Self-Transfer Mint Tokens

> `SimpleToken.transfer(msg.sender, balance)` / `SimpleToken.transferFrom(a, a, v)`
>   → `_transfer(_from, _to, _value)`
>     → `balanceOf[_to] = balance_to + _value` → **balance doubles, unlimited minting**

`SimpleToken._transfer` · guard: **none**

**Precondition** — any EOA holding a non-zero balance; `_from == _to`

**Impact** — caller doubles their balance per call (b → 2b), unbounded with repetition; `totalSupply` no longer matches balances, so every holder and any pool pricing the token is diluted to near zero

**Description** — `_transfer` reads `balance_from` and `balance_to` before writing, so when `_from == _to` the second write `balanceOf[_to] = balance_to + _value` overwrites the debit and credits `_value` out of nothing.

**Assumptions** — none beyond standard ERC-20 usage; a one-line Foundry test `transfer(self, b)` would confirm the balance becomes `2b`.

```diff
-        uint256 balance_from = balanceOf[_from];
-        uint256 balance_to = balanceOf[_to];
-        balanceOf[_from] = balance_from - _value;
-        balanceOf[_to] = balance_to + _value;
+        balanceOf[_from] -= _value;
+        balanceOf[_to] += _value;  // re-read storage so _from == _to nets to zero
```

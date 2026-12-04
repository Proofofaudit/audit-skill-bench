# 🔐 contract-auditor — OracleFlashToken

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Mint Prices Off Manipulable Uniswap Spot Quote |
| 2 | Low | Arbitrary Call From Token Contract Exposes Its Own Balance |
| 3 | Low | ETH Paid Into mint Is Permanently Locked |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| OracleFlashToken (Contract.sol) | 2 / 7 | DFS by Agent 1 (mint, flashLoan); OZ ERC20 transfer/approve/transferFrom/burn/burnFrom boundary-checked only (library code) |

---

## [High] 1. Mint Prices Off Manipulable Uniswap Spot Quote

> `OracleFlashToken.flashLoan(N, attacker, data)`
>   → attacker skews Uniswap reserves (e.g. dumps borrowed OFT / large swap)
>     → `mint{value: x}()` → `getEthToTokenInputPrice(x)` inflated → `_mint(attacker, inflated)` → **excess tokens minted**

`OracleFlashToken.mint` · guard: **none**

**Precondition** — any EOA; Uniswap exchange read by `uniswapOracle` has finite liquidity

**Impact** — attacker mints tokens far above the fair rate per ETH, diluting every holder; profit equals the inflated mint minus swap fees/slippage, repeatable every block

**Description** — `mint` trusts the instantaneous `getEthToTokenInputPrice` output, which a single swap (funded for free by this contract's own `flashLoan` when the pool trades OFT) can move arbitrarily inside one transaction.

**Assumptions** — assumes the configured exchange is a Uniswap V1-style pool whose reserves the attacker can trade against; profit size depends on pool depth and which token the pool quotes. A fork test with a mock V1 exchange would confirm.

```diff
-        uint256 tokenAmount = uniswapOracle.getEthToTokenInputPrice(msg.value);
+        uint256 tokenAmount = twapOracle.consult(msg.value);  // time-weighted price, not spot
```

---

## [Low] 2. Arbitrary Call From Token Contract Exposes Its Own Balance

> `OracleFlashToken.flashLoan(amount, address(this), approve(attacker, max))`
>   → `_mint(this, amount)` satisfies repayment check
>     → `approve` executes with `msg.sender = token` → `transferFrom(token, attacker, bal)` → **contract-held tokens taken**

`OracleFlashToken.flashLoan` · guard: **none**

**Precondition** — the token contract holds OFT (e.g. flash-loan over-repayment or mistaken transfers)

**Impact** — any OFT balance held by the contract can be taken by the first caller

**Description** — `target` and `data` are fully caller-controlled, so `target = address(this)` makes the token call itself; the mint to `target` already satisfies the balance check and the self-call can grant the attacker an allowance over the contract's tokens.

---

## [Low] 3. ETH Paid Into mint Is Permanently Locked

> `OracleFlashToken.mint{value: x}()`
>   → ETH stays in contract; no withdraw/receive handler → **ETH unrecoverable**

`OracleFlashToken.mint` · guard: **none**

**Precondition** — any mint

**Impact** — all ETH ever paid for tokens is stuck; there is no redemption or treasury withdrawal

**Description** — the contract accepts ETH in `mint` but defines no function that sends ETH out, so the backing can never be used or redeemed.

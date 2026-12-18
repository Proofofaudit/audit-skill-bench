# 🔐 contract-auditor — Loop PrelaunchPoints

`src/PrelaunchPoints.sol` · filename · 2026-12-17

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | ERC20 Claims Sweep Unrelated Contract ETH |
| 2 | Low | Fee-on-Transfer Tokens Break Lock Accounting |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| PrelaunchPoints (`src/PrelaunchPoints.sol`) | 14 / 14 | DFS by inline Pass 1 (ETH/WETH lock, ETH claim, withdraw, conversion, direct ETH) and inline Pass 2 (ERC20 lock/claim, swap validation, claim-and-stake, recovery, configuration). No coverage gaps; boundary checks covered lpETH, lpETHVault, WETH, ERC20, and 0x exchange calls. |

---

## [Medium] 1. ERC20 Claims Sweep Unrelated Contract ETH

> `PrelaunchPoints.claim(token, percentage, exchange, data)`
>   → `_claim(...)`
>     → `_fillQuote(...)` → `lpETH.deposit{value: address(this).balance}(receiver)` → **unrelated ETH converted for caller**

`PrelaunchPoints._claim` · guard: **none**

**Precondition** — Claims are active; the attacker has any nonzero balance of a whitelisted ERC20; and ETH not belonging to the attacker's current swap is present in the contract, for example ETH sent through `receive` or forced with `selfdestruct` after conversion.

**Impact** — The caller receives lpETH for the entire contract ETH balance, not just the proceeds of their token sale. An ETH sender or other owner of that residual balance loses it to the caller; with a nonzero claim percentage the attacker also receives the fair value of the tokens they choose to sell.

**Description** — `_fillQuote` measures the swap's ETH delta at lines 493-501, but `_claim` ignores that measurement and deposits `address(this).balance` at lines 264-265, allowing any ERC20 claimant to capture residual or subsequently received ETH in addition to the proceeds of their token sale.

**Assumptions** — The residual ETH must already be present or arrive before the claim; normal protocol operation converts all pre-claim ETH in `convertAllETH`, so this is not a drain of the ETH-staker principal accounted by `totalSupply`. The caller still needs a valid 0x swap and receives that swap's proceeds as well, so the residual capture is additive to their normal claim.

```diff
+ uint256 balanceBeforeSwap = address(this).balance;
  _fillQuote(IERC20(_token), userClaim, _data);

  // Convert swapped ETH to lpETH (1 to 1 conversion)
- claimedAmount = address(this).balance;
+ claimedAmount = address(this).balance - balanceBeforeSwap; // only this claim's ETH proceeds
  lpETH.deposit{value: claimedAmount}(_receiver);
```

---

## [Low] 2. Fee-on-Transfer Tokens Break Lock Accounting

> `PrelaunchPoints.lock(token, amount, referral)` / `lockFor(token, amount, for, referral)`
>   → `_processLock(...)`
>     → `safeTransferFrom(..., amount)` → `balances[receiver][token] += amount` → **recorded balance exceeds receipt**

`PrelaunchPoints._processLock` · guard: **none**

**Precondition** — The owner has whitelisted a token whose transfer deducts a fee or otherwise delivers less than `_amount`, and users lock that token.

**Impact** — Aggregate recorded balances exceed the tokens held; early withdrawers can be paid in full while later withdrawers' `safeTransfer` calls revert, leaving the final claimants unable to recover their recorded principal.

**Description** — `_processLock` credits the requested `_amount` at lines 186-193 without measuring the contract's token balance before and after `safeTransferFrom`, so a fee-on-transfer token creates an accounting shortfall that is socialized across depositors.
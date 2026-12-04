# 🔐 contract-auditor — case-008

`FeeDistributor.sol` · `LiquidityPool.sol` · `PriceLib.sol` · `interfaces/ILiquidityPool.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Transferable LP With Absolute Snapshot Enables Repeated Fee Claims |
| 2 | High | New LPs Claim Fees Accrued Before They Joined |
| 3 | High | Distributed Fees Are Never Removed From Pool Reserves |
| 4 | Medium | Swaps And Liquidity Operations Lack Slippage Protection |
| 5 | Low | Fee Claim Underflows After LP Balance Decreases |
| 6 | Low | distributeFees Bypasses depositFees Accounting |
| 7 | Low | Unchecked ERC20 Return Values |
| 8 | Low | Imbalanced addLiquidity Keeps Excess Tokens |
| 9 | Info | getAmountIn Reverts When amountOut Reaches Reserve |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| LiquidityPool.sol | 6 / 6 | DFS by Agent 1 (AMM pool); boundary-check of FeeDistributor |
| FeeDistributor.sol | 2 / 2 | DFS by Agent 2 (fee distribution); boundary-check of LP balances |
| PriceLib.sol | 0 / 0 (library, all 6 functions read) | DFS by Agent 1 |

---

## [Critical] 1. Transferable LP With Absolute Snapshot Enables Repeated Fee Claims

> `FeeDistributor.claimFees()` (account A)
>   → `LiquidityPool.transfer(B, lp)` → `FeeDistributor.claimFees()` (account B, snapshot 0)
>     → `tokenA.transfer(B, lp * accFeesPerLpA / 1e18)` → **same fees paid again; repeat to drain**

`FeeDistributor.claimFees` · guard: **nonReentrant**

**Precondition** — attacker holds any LP tokens and the distributor holds fees

**Impact** — every token in FeeDistributor is drained by cycling the same LP tokens through fresh addresses; honest LPs' fees are stolen

**Description** — `claimFees` pays `lpBalance * accFeesPerLp / PRECISION - lastSnapshot[msg.sender]` (L54-55) using the caller's current LP balance, and snapshots are per address and never updated on LP transfer, so each new holder of the same shares is paid the full historical accrual again.

**Assumptions** — LP token is the standard transferable ERC20 of LiquidityPool (L9); confirmed by code.

```diff
-        uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender];
+        // track staked LP inside the distributor (stake/unstake) and settle rewardDebt on every balance change
```

---

## [High] 2. New LPs Claim Fees Accrued Before They Joined

> `LiquidityPool.addLiquidity(a, b)` → `FeeDistributor.claimFees()`
>   → `pendingA = lpBalance * accFeesPerLpA / 1e18 - 0` → **historical fees paid to newcomer**

`FeeDistributor.claimFees` · guard: **none**

**Precondition** — fees have been deposited before the attacker becomes an LP

**Impact** — a late LP (or flash-minted LP position) takes fees owed to earlier LPs, up to the distributor balance

**Description** — no snapshot is taken when LP tokens are minted (LiquidityPool L66) because FeeDistributor has no hook, so `lastSnapshot` starts at 0 and the whole `accFeesPerLp` history is claimable by any new position.

**Assumptions** — attacker can add and remove liquidity around a claim; cost is the AMM's rounding only.

```diff
+    // require LPs to stake into FeeDistributor; on stake set rewardDebt = amount * accFeesPerLp / PRECISION
```

---

## [High] 3. Distributed Fees Are Never Removed From Pool Reserves

> `LiquidityPool.swapAForB(amountIn)` → `accumulatedFeesA += fee; reserveA += amountIn`
>   → `distributeFees()` → `tokenA.transfer(feeDistributor, feesA)` → **reserveA > actual balance**

`LiquidityPool.distributeFees` · guard: **nonReentrant**

**Precondition** — swaps have occurred and anyone calls `distributeFees`

**Impact** — pool becomes insolvent by the cumulative fee amount: the last LPs' `removeLiquidity` and large swaps revert, and remaining LPs absorb the shortfall

**Description** — swaps add the full `amountIn` (fee included) to `reserveA/B` (L94, L108) and also count the fee in `accumulatedFees` (L90-91, L104-105), and `distributeFees` transfers those fees out (L120-121) without subtracting them from the reserves, so the fee is double counted.

**Assumptions** — none.

```diff
-        reserveA += amountAIn;
+        reserveA += amountAIn - feeA;
```

---

## [Medium] 4. Swaps And Liquidity Operations Lack Slippage Protection

> `LiquidityPool.swapAForB(amountIn)` (sandwiched)
>   → `PriceLib.getAmountOut(amountIn, reserveA, reserveB, FEE_BPS)` → **output set by attacker's front-run**

`LiquidityPool.swapAForB` · guard: **none**

**Precondition** — public mempool; MEV searcher front-runs a victim swap

**Impact** — victim receives far less than quoted; sandwich profit taken from every unprotected trade; `addLiquidity`/`removeLiquidity` similarly mispriced

**Description** — `swapAForB`, `swapBForA`, `addLiquidity` and `removeLiquidity` (L48, L70, L86, L100) take no `minOut` or deadline, so outputs depend on whatever reserves exist at execution.

**Assumptions** — standard sandwich conditions on public chains.

```diff
-    function swapAForB(uint256 amountAIn) external nonReentrant returns (uint256 amountBOut) {
+    function swapAForB(uint256 amountAIn, uint256 minOut) external nonReentrant returns (uint256 amountBOut) {
```

---

## [Low] 5. Fee Claim Underflows After LP Balance Decreases

> `FeeDistributor.claimFees()` after LP balance drops
>   → `lpBalance * acc / 1e18 - lastSnapshotA` → **panic revert**

`FeeDistributor.claimFees` · guard: **none**

**Precondition** — LP claimed, then removed or transferred part of their LP

**Impact** — the LP cannot claim newer fees until their balance grows back; `pendingFees` also reverts

**Description** — the snapshot is an absolute value (L57-58), so a smaller balance makes the subtraction at L54-55 underflow.

---

## [Low] 6. distributeFees Bypasses depositFees Accounting

> `LiquidityPool.distributeFees()`
>   → `tokenA.transfer(feeDistributor, feesA)` → **accFeesPerLpA unchanged**

`LiquidityPool.distributeFees` · guard: **nonReentrant**

**Precondition** — none (normal flow)

**Impact** — fees sent by the pool are not credited to LPs; they only become claimable through the snapshot bugs above

**Description** — the pool sends tokens with a plain `transfer` (L120-121) instead of calling `FeeDistributor.depositFees`, which is the only function that increases `accFeesPerLp` (L41, L46).

---

## [Low] 7. Unchecked ERC20 Return Values

> `addLiquidity()` / `removeLiquidity()` / swaps / `distributeFees()` / `depositFees()` / `claimFees()`
>   → `transfer` / `transferFrom` → **false return ignored**

`LiquidityPool.swapAForB` · guard: **none**

**Precondition** — tokenA or tokenB returns `false` on failure

**Impact** — reserves and LP shares credited for tokens never received

**Description** — every token call in LiquidityPool (L50-51, L81-82, L93, L96, L107, L110, L120-121) and FeeDistributor (L40, L45, L59-60) ignores the return value.

---

## [Low] 8. Imbalanced addLiquidity Keeps Excess Tokens

> `LiquidityPool.addLiquidity(a, b)` with ratio ≠ reserves
>   → `lpTokens = min(a*S/rA, b*S/rB)` → `reserveA += a; reserveB += b` → **excess gifted to existing LPs**

`LiquidityPool.addLiquidity` · guard: **nonReentrant**

**Precondition** — user supplies tokens off the current ratio (e.g. after a front-run)

**Impact** — the excess side is donated to existing LPs

**Description** — LP tokens are minted on the smaller ratio (L57-60) but the full amounts are added to reserves (L64-65) with no refund or optimal-amount calculation.

---

## [Informational] 9. getAmountIn Reverts When amountOut Reaches Reserve

> `PriceLib.getAmountIn(amountOut >= reserveOut)`
>   → `(reserveOut - amountOut) * (10000 - feeBps)` → **underflow or division by zero**

`PriceLib.getAmountIn` · guard: **none**

**Precondition** — none (code concern; function is currently unused)

**Impact** — any future caller reverts with a panic instead of a clear error

**Description** — `getAmountIn` (L30) does not check `amountOut < reserveOut`.

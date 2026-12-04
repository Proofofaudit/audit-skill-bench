# ZeroSkills report: autonomous-audit case-008

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/LiquidityPool.sol`, `src/FeeDistributor.sol`, `src/PriceLib.sol`, `src/interfaces/ILiquidityPool.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Reserve, fee and per-user snapshot storage updated on value paths. |
| symmetry-sniper | PASS | Pairs: `addLiquidity`/`removeLiquidity`, `swapAForB`/`swapBForA`, `distributeFees`/`depositFees`, `depositFees`/`claimFees`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | Not a Uniswap v4 hook (standalone constant-product pool). |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] Swap fees are counted in reserves and also paid out, so reserves exceed the real balance (symmetry-sniper, conservation)

- File: `LiquidityPool.sol`, lines 86-123, functions `swapAForB`, `swapBForA`, `distributeFees`
- Each swap adds the full `amountIn` (fee included) to `reserveA`/`reserveB` and also adds `fee` to `accumulatedFees`. `distributeFees` then transfers those fees out of the pool without lowering the reserves.
- Sequence: after swaps with total fee F, `distributeFees` sends F tokens away. `reserveA` still counts F. `removeLiquidity` pays pro rata of `reserveA`, so the last LPs to exit find the pool short by F and their `transfer` fails (or, for false-returning tokens, they get nothing).
- Impact: pool insolvency growing with volume; last LPs lose funds; prices are quoted from inflated reserves.
- Fix: add only `amountIn - fee` to reserves, or do not separately distribute fees that already accrue to LPs.

### [H-2] `FeeDistributor.claimFees` snapshots are per address and ignore LP transfers, so fees can be claimed again by moving LP tokens (slot-sleuth phase 5 / symmetry-sniper)

- File: `FeeDistributor.sol`, lines 52-62, function `claimFees`
- Pending fees are `lpBalance * accFeesPerLp - lastSnapshot[user]`, using the current LP balance. A new address has snapshot 0, and LP token transfers do not update snapshots.
- Exploit: Alice claims, transfers her LP tokens to a fresh address, which claims `lpBalance * accFeesPerLp` again (all historical fees), and repeats. Likewise, anyone who buys LP after fees accrued claims fees deposited before they held LP.
- Impact: theft of all fees in the distributor from legitimate LPs.
- Fix: a reward-debt model hooked into LP transfers (`_update` in the LP token), or staking LP in the distributor.

### [M-1] `claimFees` reverts permanently after a user's LP balance drops (slot-sleuth, phase 5)

- File: `FeeDistributor.sol`, lines 52-68, functions `claimFees`, `pendingFees`
- If `lpBalance * accFeesPerLp / PRECISION` falls below `lastSnapshot` (the user sold or removed part of their LP after claiming), the subtraction underflows and both `claimFees` and `pendingFees` revert until new fees catch up.
- Impact: fees deposited later are locked for that user.

### [M-2] `distributeFees` sends tokens to the distributor without crediting `accFeesPerLp` (symmetry-sniper, pair diff)

- Files: `LiquidityPool.sol` lines 114-123; `FeeDistributor.sol` lines 37-50
- The distributor only updates accounting in `depositFees`, which pulls tokens from `msg.sender`. The pool pushes fees with a plain `transfer`, so `accFeesPerLp` never increases for them and they cannot be claimed.
- Impact: all swap fees sent by the pool are stuck in the distributor.

### [M-3] No slippage or deadline protection on swaps and liquidity operations

- File: `LiquidityPool.sol`, lines 48-112, functions `addLiquidity`, `removeLiquidity`, `swapAForB`, `swapBForA`
- No `minAmountOut`, `minLp` or deadline. Swappers and LPs can be sandwiched for the full price impact.

### [L-1] `addLiquidity` keeps the excess of the unbalanced side without refund

- File: `LiquidityPool.sol`, lines 48-68, function `addLiquidity`
- LP minted is the minimum of the two ratios but both full amounts are added to reserves; the excess is donated to existing LPs.

# ZeroSkills report: logic-and-arithmetics case-001

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/LendingCore.sol`, `src/PriceAccumulator.sol`, `src/interfaces/IOracle.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Per-user collateral/debt mappings; oracle accumulator storage. |
| symmetry-sniper | PASS | Pairs: `depositCollateral`/`withdrawCollateral`, `borrow`/`repay`, `borrow` / `liquidate` thresholds, `update`/`getPrice`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `getPrice` divides an unbounded running sum by a constant, so the price grows with every update (symmetry-sniper, update/getPrice diff)

- File: `PriceAccumulator.sol`, lines 48-61, functions `update`, `getPrice`
- `update` adds the spot price to `_cumulativePrice` once per block and never subtracts old observations or weights by time. `getPrice` returns `_cumulativePrice / TWAP_WINDOW` (10). After N updates at a constant spot P the reported price is `N * P / 10`.
- Exploit: `update` is permissionless. An attacker calls it in consecutive blocks; after 20 blocks the price is 2x spot, after 100 blocks 10x. `LendingCore.borrow` and `withdrawCollateral` then let the attacker borrow up to `0.75 * collateral * inflatedPrice` and withdraw collateral against inflated value. Before 10 updates the price is below spot, so healthy borrowers become liquidatable.
- Impact: any borrower position can be over-borrowed or wrongly liquidated; full insolvency of the lending pool.
- Fix: a real TWAP: store `(cumulative, timestamp)` checkpoints and divide the cumulative delta by elapsed time over the window.

### [H-2] Spot price comes from the oracle contract's own token balances (symmetry-sniper / donation)

- File: `PriceAccumulator.sol`, lines 41-46, function `_spotPrice`; used by `getPrice` line 59 and `update` line 49
- `_spotPrice` is `weth.balanceOf(this) / token.balanceOf(this)`. Anyone can transfer WETH or tokens to the oracle. Before the first update `getPrice` returns this spot directly; afterwards each `update` adds the manipulated spot to the sum.
- Exploit: donate WETH to the oracle, call `update` (or rely on `_lastUpdateBlock == 0`), borrow against the inflated price, or donate `token` to crash the price and liquidate others.
- Fix: use a manipulation-resistant external price source.

### [H-3] `liquidate` seizes all collateral and erases the debt without the liquidator paying anything (symmetry-sniper, liquidate/repay diff)

- File: `LendingCore.sol`, lines 100-111, function `liquidate`
- `repay` reduces debt, `liquidate` also clears debt, but neither takes payment. In `liquidate` the caller receives the borrower's entire `collateralBalances` and sets debt to 0, regardless of how far below the threshold the position is.
- Exploit: as soon as debt exceeds 85 % of collateral value (reachable through H-1/H-2 price moves), any address calls `liquidate` and takes 100 % of the collateral for free.
- Impact: borrowers lose all collateral; the protocol recovers nothing.
- Fix: require the liquidator to repay debt and seize only debt value plus a bonus.

### [M-1] `borrow` and `repay` move no tokens; repaying is free (symmetry-sniper, asset-movement diff)

- File: `LendingCore.sol`, lines 71-86, functions `borrow`, `repay`
- `borrow` increases `borrowedAmounts` without sending a borrow asset, and `repay` reduces it without pulling one. Debt is a pure number that anyone can zero for themselves via `repay`.
- Impact: the debt ledger has no economic meaning; a user can `repay` for free and then withdraw all collateral, so debt never constrains withdrawals.
- Fix: transfer the borrow asset out in `borrow` and in through `transferFrom` in `repay`.

### [L-1] `_lastPrice` is written but never read

- File: `PriceAccumulator.sol`, line 54

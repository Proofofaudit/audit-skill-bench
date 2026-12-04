# ZeroSkills report: logic-and-arithmetics case-006

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/StableLending.sol`, `src/CollateralOracle.sol`, `src/interfaces/IStableLending.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `collateral`, `debt`, `totalDebt` storage on value paths. |
| symmetry-sniper | PASS | Pairs: `depositCollateral`/`withdrawCollateral`, `borrow`/`repay`, `borrow`/`liquidate` thresholds, `CollateralOracle.setPrice`/`getPrice`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [M-1] `StableLending` never reads `CollateralOracle`; collateral and debt are compared 1:1 (symmetry-sniper, pair diff)

- Files: `StableLending.sol` lines 54-104; `CollateralOracle.sol` lines 29-39
- The oracle maintains a fresh price with a staleness check, but `borrow`, `withdrawCollateral`, `liquidate` and `healthFactor` value collateral at `collateral * 100 / 150` with no price. The staleness guard has no effect.
- Impact: collateral value never changes, so solvency checks ignore market moves. A borrower whose collateral has lost value (in the stable unit the oracle prices) keeps their loan and is never liquidatable; if the debt is intended to be stable-denominated, borrowers can take out as much as `2/3` of the raw collateral amount regardless of price.
- Fix: value collateral as `collateral * oracle.getPrice() / 1e18` in every check.

### [M-2] `liquidate` pays the liquidator all collateral and clears debt without repayment (symmetry-sniper, liquidate/repay diff)

- File: `StableLending.sol`, lines 82-93, function `liquidate`
- `repay` requires ETH in for each unit of debt; `liquidate` clears the full debt and sends the entire collateral to `msg.sender` without taking any payment.
- Impact: once a position is liquidatable (for example once price is integrated, see M-1), any caller takes 100 % of the collateral for free, the borrower loses the excess over debt, and the protocol never recovers the borrowed ETH (`totalDebt` is reduced, but the ETH that was lent is gone).
- Fix: require `msg.value >= debt` (or a partial close factor) and seize only debt value plus a bonus.

### [L-1] `repay` reverts on overpayment instead of capping

- File: `StableLending.sol`, lines 65-70
- A repayment that races with another repayment or uses a stale `debt` read reverts; repaying on behalf of another user is not possible.

### [L-2] `CollateralOracle.transferOwnership` accepts `address(0)`

- File: `CollateralOracle.sol`, lines 41-44
- Transferring to the zero address freezes the price; after one hour `getPrice` reverts permanently with `StalePrice`.

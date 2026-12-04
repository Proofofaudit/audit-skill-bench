# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-001

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | LendingCore.depositCollateral, borrow, repay, withdrawCollateral, liquidate; PriceAccumulator.update |
| Role-restricted | LendingCore.setPaused (owner) |
| Restricted (review required) | LendingCore.repay: reduces debt without receiving any payment; liquidate: liquidator pays nothing |
| Contract-only | none |

## Step 1: Slither (13 results, 100 detectors, 5 contracts)

Triage: divide-before-multiply in collateral value and health factor (precision, informational), reentrancy (FP, nonReentrant everywhere), incorrect-equality on price == 0 (FP), missing zero-checks in constructors, solc-version (informational). No Slither result is a finding on its own.

## Step 2: Special features

No upgradeability. Not a token. Token integration: collateral is one ERC20 with checked return values; the debt asset is never transferred (borrow only records a number). Oracle: PriceAccumulator reads its own token balances.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: borrowedAmounts is decreased by repay and liquidate with no value received; _cumulativePrice only grows.

## Step 4: Security properties

- Debt decreases only when the debt is paid: violated (repay takes no payment).
- Oracle price stays within the range of recent spot prices: violated (getPrice = cumulative sum / 10 grows without bound).
- The oracle price cannot be moved within one transaction: violated (spot from balanceOf, donation).
- Liquidation repays the debt and seizes at most debt plus bonus: violated (liquidator repays nothing and seizes all collateral).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

DeFi: the oracle is the main risk (spot from balances, broken TWAP). Front-running: liquidations can be sniped, which is acceptable. No signatures or randomness.

## Dimensional analysis

dimensional-analysis (inline): collateralBalances D18{tok}, price D18{WETH/tok}, collateralValue D18{WETH}, borrowedAmounts treated as D18{WETH}. getPrice returns D18{WETH/tok}*N/10, where N is the number of blocks with an update: the dimension is a sum of prices, not a price (H-01).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | repay reduces debt without collecting any payment | src/LendingCore.sol:81-86 (`repay`) |
| H-01 | High | getPrice divides an ever-growing cumulative sum by a constant, so the price inflates without bound | src/PriceAccumulator.sol:48-61 (`update, getPrice`) |
| H-02 | High | Spot price derived from the oracle contract's own token balances can be manipulated by donation | src/PriceAccumulator.sol:41-46 (`_spotPrice`) |
| H-03 | High | Liquidation seizes all collateral without the liquidator repaying any debt | src/LendingCore.sol:100-111 (`liquidate`) |
| M-01 | Medium | Liquidation threshold is applied in the wrong direction relative to the collateral factor | src/LendingCore.sol:103-105 (`liquidate`) |
| I-01 | Informational | Collateral value rounds down per step (divide before multiply) | src/LendingCore.sol:74-75, 92-93, 103-104, 117-118 (`borrow, withdrawCollateral, liquidate, healthFactor`) |

### C-01: repay reduces debt without collecting any payment

Severity: Critical. Location: src/LendingCore.sol:81-86, `repay`.

repay subtracts the requested amount from borrowedAmounts but never transfers tokens from the caller. Any borrower clears its debt for free and then withdraws all its collateral, so debt and solvency checks mean nothing.

Recommendation: Pull repayAmount of the debt asset from msg.sender before reducing the debt.

### H-01: getPrice divides an ever-growing cumulative sum by a constant, so the price inflates without bound

Severity: High. Location: src/PriceAccumulator.sol:48-61, `update, getPrice`.

update adds the spot price to _cumulativePrice once per block and getPrice returns _cumulativePrice / TWAP_WINDOW (10). There is no window and no division by elapsed time. After 10 updates the price equals the sum of 10 spots; after 100 updates it is about 10x the real price. Anyone can call update every block, inflating collateral value so borrowers can borrow far beyond their collateral and healthy positions never become liquidatable. Before 10 updates the price is understated, making every borrower liquidatable.

Recommendation: Store (cumulative, timestamp) observations and return (cum_now - cum_then) / (t_now - t_then) over a fixed window.

### H-02: Spot price derived from the oracle contract's own token balances can be manipulated by donation

Severity: High. Location: src/PriceAccumulator.sol:41-46, `_spotPrice`.

The spot price is wethBal / tokenBal of the PriceAccumulator itself. Anyone can transfer WETH (or the token) to it to move the price, then call update, and before the first update getPrice returns the spot price directly. An attacker can inflate collateral value to borrow, or deflate it to liquidate others.

Recommendation: Use a manipulation-resistant oracle (Chainlink, Uniswap v3 TWAP) instead of balances.

### H-03: Liquidation seizes all collateral without the liquidator repaying any debt

Severity: High. Location: src/LendingCore.sol:100-111, `liquidate`.

liquidate sets the borrower's debt and collateral to 0 and transfers all collateral to msg.sender, who pays nothing. Combined with the manipulable oracle, an attacker can push a position over the threshold and take all of its collateral; even with a correct price the borrower loses 100% of collateral for a marginal shortfall.

Recommendation: Require the liquidator to repay (part of) the debt and seize only debt value plus a bonus.

### M-01: Liquidation threshold is applied in the wrong direction relative to the collateral factor

Severity: Medium. Location: src/LendingCore.sol:103-105, `liquidate`.

A position is liquidatable only when debt > 85% of collateral value, while borrowing allows 75%. This is the usual convention, but with full-collateral seizure and no bonus cap the 85% threshold leaves just 15% buffer before bad debt; with a price drop beyond that, positions become undercollateralised with no incentive structure. Recorded as a design risk tied to H-03.

Recommendation: Define a liquidation bonus and partial close factor.

### I-01: Collateral value rounds down per step (divide before multiply)

Severity: Informational. Location: src/LendingCore.sol:74-75, 92-93, 103-104, 117-118, `borrow, withdrawCollateral, liquidate, healthFactor`.

collateral * price / 1e18 is truncated and then multiplied by the factor; the rounding favours the protocol in borrow but the borrower in liquidate by at most a few wei.

Recommendation: Multiply before dividing (mulDiv).

## fp-check: FALSE POSITIVE

- Reentrancy: every state-changing LendingCore function is nonReentrant and the collateral token is fixed.
- withdrawCollateral underflow: checked arithmetic reverts on amount > balance.

## fp-check summary

6 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Pull repayAmount of the debt asset from msg.sender before reducing the debt.
2. [High] H-01: Store (cumulative, timestamp) observations and return (cum_now - cum_then) / (t_now - t_then) over a fixed window.
3. [High] H-02: Use a manipulation-resistant oracle (Chainlink, Uniswap v3 TWAP) instead of balances.
4. [High] H-03: Require the liquidator to repay (part of) the debt and seize only debt value plus a bonus.
5. [Medium] M-01: Define a liquidation bonus and partial close factor.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

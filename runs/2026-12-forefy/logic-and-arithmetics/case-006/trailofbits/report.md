# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-006

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | StableLending.depositCollateral (payable), borrow, repay (payable), withdrawCollateral, liquidate, receive |
| Role-restricted | StableLending.setDebtCeiling (owner); CollateralOracle.setPrice, transferOwnership (owner) |
| Restricted (review required) | StableLending.liquidate: liquidator pays nothing |
| Contract-only | none |

## Step 1: Slither (9 results, 100 detectors, 3 contracts)

Triage: low-level calls (informational, checked), reentrancy (FP, nonReentrant, state first), divide-before-multiply (FP), missing zero-check in transferOwnership (TP, I-01), timestamp in getPrice (intended), solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token; native ETH for collateral and debt. Oracle: CollateralOracle exists but StableLending never reads it.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: debt and collateral are both raw wei; no price variable is read anywhere in StableLending.

## Step 4: Security properties

- Borrow capacity reflects the collateral's price: violated (collateral and debt compared 1:1).
- A position becomes liquidatable only through price movement or interest: neither exists, so liquidation is unreachable.
- Liquidation repays debt: violated (liquidator pays nothing; full collateral seized).
- totalDebt <= debtCeiling: holds for new borrows; lowering the ceiling does not affect existing debt.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

DeFi: the oracle is disconnected; no interest model. Front-running: none. No signatures.

## Dimensional analysis

dimensional-analysis (inline): collateral D18{ETH}, debt D18{stable} per the contract name and IStableLending, oracle price D?{stable/ETH}. maxBorrow = collateral * 100 / 150 is D18{ETH} compared with D18{stable}: a unit mismatch, the price factor is missing (H-01). borrow then pays the debt amount out as ETH.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Collateral is valued without the oracle price (unit mismatch between collateral and debt) | src/StableLending.sol:54-63, 72-84, 95-104 (`borrow, withdrawCollateral, liquidate, healthFactor, maxBorrowable`) |
| H-02 | High | Liquidation seizes all collateral and the liquidator repays nothing | src/StableLending.sol:82-93 (`liquidate`) |
| I-01 | Informational | CollateralOracle.transferOwnership accepts the zero address | src/CollateralOracle.sol:41-44 (`transferOwnership`) |
| I-02 | Informational | Oracle owner can set any price with no bounds | src/CollateralOracle.sol:29-34 (`setPrice`) |

### H-01: Collateral is valued without the oracle price (unit mismatch between collateral and debt)

Severity: High. Location: src/StableLending.sol:54-63, 72-84, 95-104, `borrow, withdrawCollateral, liquidate, healthFactor, maxBorrowable`.

All solvency checks compare debt with collateral * 100 / 150 in raw wei. CollateralOracle (with staleness checks) is never used. If debt is denominated in a stable unit, borrowing capacity ignores the ETH price: when ETH falls, positions are never liquidatable and bad debt accrues; when it rises, users can borrow far less than intended. Since borrow pays out ETH from the pool, the pool effectively lends other users' collateral at a fixed 1:1 rate.

Recommendation: Value collateral with oracle.getPrice() in borrow, withdrawCollateral, liquidate and the views.

### H-02: Liquidation seizes all collateral and the liquidator repays nothing

Severity: High. Location: src/StableLending.sol:82-93, `liquidate`.

liquidate clears the borrower's debt and sends all its collateral to msg.sender with no payment. The protocol absorbs the whole debt as a loss, and the borrower loses 100% of collateral for any shortfall. Once a price is wired in (H-01) this lets anyone take collateral of slightly unhealthy positions for free.

Recommendation: Require msg.value covering the debt (or part of it) and seize debt value plus a bonus.

### I-01: CollateralOracle.transferOwnership accepts the zero address

Severity: Informational. Location: src/CollateralOracle.sol:41-44, `transferOwnership`.

Ownership can be transferred to address(0), after which the price can never be updated and getPrice reverts as stale after one hour.

Recommendation: Reject address(0) and use two-step ownership.

### I-02: Oracle owner can set any price with no bounds

Severity: Informational. Location: src/CollateralOracle.sol:29-34, `setPrice`.

A single key sets the price with no deviation limit; once integrated, a compromised key can make any position liquidatable.

Recommendation: Use a decentralised feed or deviation checks.

## fp-check: FALSE POSITIVE

- Reentrancy in borrow/withdraw/liquidate: nonReentrant and state is written before the call.

## fp-check summary

4 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Value collateral with oracle.getPrice() in borrow, withdrawCollateral, liquidate and the views.
2. [High] H-02: Require msg.value covering the debt (or part of it) and seize debt value plus a bonus.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

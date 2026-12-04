# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - Liquidation reward is computed in borrow-token units and paid in collateral-token units](#m-01) |
| M-02 | [[M-02] - multicall checks borrowAToken.balanceOf(Size) instead of totalSupply, so deposits bypass borrowATokenCap](#m-02) |
| M-03 | [[M-03] - withdraw enforces the opening collateral ratio even when only borrow tokens are withdrawn](#m-03) |
| L-01 | [[L-01] - Exact-cash-out sells charge the swap fee on net cash instead of gross cash](#l-01) |

The report contains 4 issues, with severity distribution 0 high, 3 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `solo-2024-06-size`
- Repository: unavailable (local copy of case src)
- Commit: unavailable (case src is not a git checkout)
- Elapsed time: about 4m wall clock for this case (06:26 to 06:30 UTC)
- Models used: Kiro Auto (workflow default; exact backing model not visible)
- Tokens used: unavailable
- Estimated spend: unavailable
- Audit profile: `default` topology, reduced and emulated (see "Run fidelity")

## Run fidelity

The Ultrafuzz orchestrator could not run here. It needs an agent CLI (Codex `gpt-5.5` by default, or Claude Code, Kimi, OpenCode or Pi) with credentials, and none of these exist in this sandbox. It also needs `pnpm install` and `references sync` from the network. The Kiro Auto agent instead followed the Ultrafuzz prompt sequence by hand: setup, threat model, threat and class goal hunters plus the roaming goal, Foundry PoCs, dedupe, triage (done as one reviewer, not a 4-pass quorum), the Impact x Likelihood matrix, and this report shape. JSON schema validation, the OWASP SCS reference database, property lenses and stateful-invariant campaigns were not run.

Generated tests: `test/ultrafuzz/UltrafuzzPoC.t.sol`, 3 PoCs, all pass under `forge test`. A copy sits next to this report.

## [M-01] - Liquidation reward is computed in borrow-token units and paid in collateral-token units

A liquidator who liquidates an underwater borrower receives almost no reward. `executeLiquidate` (src/libraries/actions/Liquidate.sol:96-101) caps the reward at `mulDivUp(debtPosition.futureValue, liquidationRewardPercent, PERCENT)`. `futureValue` is in USDC units (6 decimals), but the reward is added to a WETH amount (18 decimals).

### Severity

- **Impact**: Medium: there is no liquidation incentive, so underwater debt stays open and the protocol builds up bad debt.
- **Likelihood**: High: every profitable liquidation hits this.
- **Source nodes**: `dynamic:threat:liquidation:incentive`, `rounding-direction-audit`

### Proof of Concept

1. Bob borrows 50 USDC (51.5 USDC future value) against 100 WETH.
2. The price drops to 0.6, which puts Bob's CR at about 1.16.
3. The liquidator liquidates. The reward is 2,587,940 wei of WETH, while 5% of the debt is about 4.31 WETH (`test_liquidationRewardUsesWrongUnits`).

### Remediation

Compute the reward cap from `debtInCollateralToken`: `Math.mulDivUp(debtInCollateralToken, liquidationRewardPercent, PERCENT)`.

## [M-02] - multicall checks borrowAToken.balanceOf(Size) instead of totalSupply, so deposits bypass borrowATokenCap

Any user can deposit borrow tokens past `borrowATokenCap` by wrapping `deposit` in `multicall`. Deposit skips the cap check when `isMulticall` is set. `Multicall.multicall` (src/libraries/Multicall.sol:29,37) then measures `borrowAToken.balanceOf(address(this))`, which a deposit to a user does not change.

### Severity

- **Impact**: Medium: the supply cap risk control does not work.
- **Likelihood**: High: any user can do it.
- **Source nodes**: `batch-atomicity-unsupported-actions`, `admin-config-boundaries`

### Proof of Concept

`test_multicallBypassesBorrowATokenCap`: with the cap at 1,000 USDC, a direct 10,000 USDC deposit reverts. The same deposit inside `multicall` succeeds and total supply ends above the cap.

### Remediation

Use `state.data.borrowAToken.totalSupply()` for the before and after values in `multicall`.

## [M-03] - withdraw enforces the opening collateral ratio even when only borrow tokens are withdrawn

A borrower whose CR is between `crLiquidation` and `crOpening` cannot withdraw deposited cash. `Size.withdraw` (src/Size.sol:162) always runs `validateUserIsNotBelowOpeningLimitBorrowCR`, but withdrawing borrow tokens does not change the collateral ratio.

### Severity

- **Impact**: Medium: user cash stays locked until the user adds collateral or repays.
- **Likelihood**: Medium: it needs a borrower in the 1.3 to 1.5 CR band.
- **Source nodes**: `state-machine-boundaries`

### Proof of Concept

`test_withdrawCashBlockedBelowOpeningCR`: Bob's CR is about 1.37, he is not underwater, and withdrawing 50 USDC of cash reverts.

### Remediation

Apply the opening-CR check only when the collateral token is withdrawn.

## [L-01] - Exact-cash-out sells charge the swap fee on net cash instead of gross cash

When a borrower sells credit for an exact cash amount, the fee recipient collects less than in the same trade done as exact-in. `getCreditAmountIn` (src/libraries/AccountingLibrary.sol:249,256) sets the borrower's credit to `cash*(1+r)/(1-f)` but takes `fees = cash*f` instead of `cash*f/(1-f)`. The gap is about f² of each trade. Evidence is analytic only. No test was written.

### Severity

- **Impact**: Low.
- **Likelihood**: High.
- **Source nodes**: `router-exact-accounting`

### Remediation

Compute exact-out fees from the gross amount, `cashAmountOut * PERCENT / (PERCENT - swapFeePercent) - cashAmountOut`.

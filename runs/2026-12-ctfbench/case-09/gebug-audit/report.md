# Security audit report: MinimalLending (case-09)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (MinimalLending, 111 LoC)
- Chain: local (deploy-from-source; oracle and token modeled)

## Executive summary

- Scope: 1 contract, 111 LoC, an ETH-collateral / ERC20-debt lending market.
- Findings: 3 (High: 2, Medium: 1). The oracle High is PoC-backed and PASSING
  (run against a brace-corrected copy; see finding 2).
- Coverage note: the shipped source does not compile (finding 2), so dynamic
  analysis of the as-shipped file was impossible; the oracle PoC ran against a
  minimal brace-fix.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Manipulable spot oracle -> under-collateralized borrow / insolvency | borrow | PASSING (modeled oracle) |
| 2 | High | Source does not compile: stray brace moves isLiquidatable/liquidate out of the contract | repayLoan | n/a (static) |
| 3 | Medium | Liquidation decisions use the same manipulable oracle | isLiquidatable / liquidate | reasoning |

## Detailed findings

### 1. Spot-oracle collateral valuation (High)

`borrow` values collateral as `msg.value * oracle.getPrice() / 1e18` (L49) with
a single unguarded read (no TWAP, bounds, or staleness). An attacker who can
move `getPrice()` inflates the reported price, posts negligible real collateral,
borrows the whole token pool (L58), then lets the price revert, leaving an
under-collateralized loan that is never repaid, draining liquidity.

PoC: `report/POC/oracle-undercollateralized-borrow/Exploit.t.sol`
(`testExploit_ManipulatedOraclePrintsBadDebt`) borrows 500,000 tokens against
1 ETH by setting the modeled oracle high during `borrow`, then restoring it.
Run via `reproduce.sh` (isolated build from the brace-corrected copy).

Recommended fix: manipulation-resistant oracle with bounds/staleness.

### 2. Unbalanced brace / non-compiling source (High)

Lines 88-89 contain two consecutive closing braces; the second prematurely
closes the contract, so `isLiquidatable` (L91) and `liquidate` (L100) parse as
free functions referencing contract storage, and the trailing brace at L111 is a
syntax error. The file has 14 `{` vs 15 `}` and fails `forge build`. As written
it cannot be compiled or deployed. The oracle PoC used a copy with only the
stray L89 brace removed (`report/POC/_fixed_Contract.sol`).

### 3. Oracle-driven liquidation (Medium)

`isLiquidatable`/`liquidate` recompute collateral value from `getPrice()` with
no protection (L95-97), so the same manipulation can force solvent borrowers
into liquidation or shield insolvent loans. Shares the root cause with finding 1.

## Methodology and coverage

Interest accrual (`getCurrentDebt`, Taylor exp approximation) reviewed; the
dominant risk is the oracle trust. Reduced mode (modeled oracle/token, no fork,
brace-fix for compilation) in run.md.

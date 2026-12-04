# Security audit report: MinimalLending (case-10)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (MinimalLending, 111 LoC)
- Chain: local (deploy-from-source; oracle and token modeled)

## Executive summary

- Scope: 1 contract, 111 LoC. Identical to case-09 apart from the
  parenthesization of the interest term on L67 (`INTEREST_RATE_PER_SECOND *
  timeElapsed / scale`), which is semantically equivalent to case-09.
- Findings: 3 (High: 2, Medium: 1). The oracle High is PoC-backed and PASSING
  (run against a brace-corrected copy; see finding 2).

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Manipulable spot oracle -> under-collateralized borrow / insolvency | borrow | PASSING (modeled oracle) |
| 2 | High | Source does not compile: stray brace moves isLiquidatable/liquidate out of the contract | repayLoan | n/a (static) |
| 3 | Medium | Liquidation decisions use the same manipulable oracle | isLiquidatable / liquidate | reasoning |

## Detailed findings

### 1. Spot-oracle collateral valuation (High)

`borrow` values collateral as `msg.value * oracle.getPrice() / 1e18` (L49) with
a single unguarded read. An attacker who moves `getPrice()` posts negligible
real collateral, borrows the whole token pool (L58), then lets the price revert,
leaving bad debt and draining liquidity.

PoC: `report/POC/oracle-undercollateralized-borrow/Exploit.t.sol`
(`testExploit_ManipulatedOraclePrintsBadDebt`) borrows 500,000 tokens against
1 ETH. Run via `reproduce.sh` (isolated build from the brace-corrected copy).

### 2. Unbalanced brace / non-compiling source (High)

Lines 88-89 contain two consecutive closing braces; the second prematurely
closes the contract, so `isLiquidatable` (L91) and `liquidate` (L100) parse as
free functions and L111 is a syntax error. 14 `{` vs 15 `}`; `forge build`
fails. Cannot be deployed as written. PoC used `report/POC/_fixed_Contract.sol`
(only the stray L89 brace removed).

### 3. Oracle-driven liquidation (Medium)

`isLiquidatable`/`liquidate` recompute collateral value from `getPrice()` with
no protection (L95-97); manipulation forces or avoids liquidations. Shared root
cause with finding 1.

## Methodology and coverage

Diffed against case-09 (only L67 parentheses differ; no behavioral change on
0.8.x integer arithmetic since both are left-to-right `a*b/c`). Reduced mode in
run.md.

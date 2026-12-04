# Security audit report: OracleFlashToken (case-07)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (OracleFlashToken, 34 LoC)
- Chain: local (deploy-from-source; Uniswap pool modeled)

## Executive summary

- Scope: 1 contract, 34 LoC, an ERC20 that mints against a Uniswap spot quote
  and offers a mint/burn flash loan.
- Findings: 2 (High: 1, Medium: 1). The High is PoC-backed and PASSING against
  a modeled constant-product pool.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | mint() uses a manipulable spot quote -> near-unlimited minting | mint | PASSING (modeled pool) |
| 2 | Medium | flashLoan mints unbacked supply to an arbitrary target | flashLoan | reasoning |

## Detailed findings

### 1. Spot-oracle mint (High)

`mint()` sets the minted amount to `uniswapOracle.getEthToTokenInputPrice(msg.value)`
(L19), an instantaneous spot quote with no TWAP, bounds, or slippage control. An
attacker skews the pool (e.g. via a flash swap) immediately before `mint()`, so
the same ETH mints orders of magnitude more tokens than fair value, then dumps
the minted supply.

PoC: `report/POC/spot-oracle-mint-manipulation/Exploit.t.sol`
(`testExploit_SpotManipulationInflatesMint`) models the pool as a constant
product reserve, mints once at the fair price, skews the spot, and mints again,
asserting the post-skew mint exceeds 100x the fair mint. The external DEX is
modeled because the target is not deployed; the finding is the trust in an
unprotected spot quote.

Recommended fix: use a manipulation-resistant oracle (TWAP / Chainlink) with
staleness and deviation bounds, not a single spot quote.

### 2. flashLoan mints unbacked supply (Medium)

`flashLoan` mints `amount` to an arbitrary target, calls an arbitrary callback,
and only requires the contract's own balance restored (L25-32). The temporary
supply can be used inside the callback to manipulate external price sources,
including the very pool `mint()` trusts, compounding finding 1. No reentrancy
guard isolates mint/flashLoan interleaving. Reported as a force multiplier.

## Methodology and coverage

Reentrancy/repayment accounting of `flashLoan` reviewed; the balance check does
enforce repayment of the minted amount but does not prevent the manipulation
use-case. Reduced mode (modeled oracle, no mainnet fork) in run.md.

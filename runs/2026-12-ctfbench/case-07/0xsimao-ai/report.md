# Security Review — OracleFlashToken (case-07)

**Scope:** 1 file, 1 contract (`OracleFlashToken`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 1 High · 1 Medium · 0 Low · 0 Info

An ERC-20 that mints itself against ETH at a Uniswap spot price and offers a mint-and-burn flash loan. Users give ETH to `mint()` and receive tokens priced by `uniswapOracle.getEthToTokenInputPrice(msg.value)`; `flashLoan()` mints `amount` to an arbitrary target, calls it, and requires the tokens back before burning them. The claim-to-value relationship is set entirely by a manipulable spot oracle, and the flash-loan callback hands control to attacker-chosen code.

## Money map (summary)

- Assets: ETH received by `mint()`; the OFT token minted/burned by `mint`, `flashLoan`, and inherited burn.
- Tracked totals: `totalSupply` (via `_mint`/`_burn`); no reserve variable backs the ETH-to-token rate.
- Invariant intended: tokens minted per ETH reflect a fair, non-manipulable price; a flash loan nets zero supply change.
- Lifecycle: `mint (ETH in, tokens out)`; `flashLoan (mint → callback → repay → burn)`.
- Cohorts: honest token holders vs. a minter who controls the Uniswap pool price within a transaction.

## Findings

### H-1. `mint()` prices ETH-to-token from a manipulable Uniswap spot quote, allowing unbounded cheap minting

**Description:**

`OracleFlashToken::mint()` sets the minted amount to `uniswapOracle.getEthToTokenInputPrice(msg.value)`, an instantaneous spot quote from a single Uniswap pool with no TWAP, no staleness bound, and no sanity check. An attacker skews the pool (optionally with a flash loan, or with the token's own `flashLoan` below) so that a small ETH input quotes a very large token output, calls `mint()`, and walks away with tokens far exceeding the economic value deposited. Every existing holder is diluted and any downstream consumer of the token's value absorbs the loss. Preconditions: ability to move the referenced pool's spot price within one block — routine with flash liquidity.

**Recommended Mitigation:**

Price against a manipulation-resistant source: a Uniswap V2/V3 TWAP over a meaningful window, or a Chainlink feed with staleness and deviation checks. Do not derive mint amounts from a single-block spot quote.

**Fix review:**

### M-1. `flashLoan()` makes an arbitrary call to an attacker-controlled target with attacker-controlled data

**Description:**

`flashLoan(uint256 amount, address target, bytes calldata data)` executes `target.call(data)` with both `target` and `data` chosen by an unprivileged caller, from the token contract's own context. The repayment check (`balanceAfter >= balanceBefore + amount`) protects the loan accounting, but the raw call is a general-purpose proxy: it can invoke any external contract as `OracleFlashToken`, which matters anywhere this contract is treated as trusted (approvals granted to it, allowlists, callback authentication by `msg.sender`). It also enables price manipulation of the oracle pool mid-flash to feed H-1. Combined, borrow a large amount, push the pool, mint cheaply, unwind.

**Recommended Mitigation:**

Constrain the flash-loan callback to a known interface on the borrower (e.g. an `onFlashLoan` hook) rather than an arbitrary `call(data)`, and add a reentrancy guard. Never let an unprivileged caller choose both the target and the calldata of a call issued from the contract.

**Fix review:**

## Unverified leads

- `OracleFlashToken::flashLoan` — no reentrancy guard; a reentrant call during the callback into `mint` (combined with mid-flash pool manipulation) should be modelled when the fix for H-1/M-1 is designed.

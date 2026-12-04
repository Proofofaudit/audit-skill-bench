# Security Review — CapitalPool / LoanReceiver

**Scope:** 3 files, 2 contracts (CapitalPool.sol, LoanReceiver.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 0 Medium · 2 Low · 1 Info

`CapitalPool` is an ERC-3156-style flash-loan pool over a single ERC20: anyone can `deposit` liquidity, borrowers take a flash loan paying a 30 bps fee, and the pool verifies repayment by balance diff. `LoanReceiver` is a sample borrower. Tracked totals: `totalFeesCollected`, `totalLoansIssued`, with the live token balance as the lendable liquidity. The party left short is any depositor who is not the owner.

## Systemic observations

Liquidity provision is open to everyone but withdrawal is owner-only, so the deposit/withdraw pair is asymmetric.

## H-1. `deposit` is public but `withdraw` is owner-only, stranding every non-owner depositor

**Description:**

`deposit` (CapitalPool.sol:66) is `external` with no access control and pulls tokens from any caller into the pool, but `withdraw` (CapitalPool.sol:72) is `onlyOwner` and sends to `owner`. There is no per-depositor accounting and no depositor-facing withdraw path, so any address other than the owner that deposits can never recover its funds, and the owner can withdraw the entire pool balance — including other parties' deposits and accrued fees — at will.

Attack path: 1. A liquidity provider calls `deposit(1000)`. 2. Their tokens are now in the pool with no record of ownership. 3. Only `owner` can call `withdraw`, so the provider cannot retrieve anything; the owner can sweep it.

Impact: permanent loss / owner seizure of non-owner deposits. High. Victim: any non-owner depositor.

**Recommended Mitigation:**

Track per-depositor balances and provide a depositor `withdraw` that pays back their share (plus their pro-rata fees), rather than an owner-only sweep.

**Fix review:**

## L-1. `flashFee` rounds to zero for small loans

**Description:**

`fee = amount * FEE_BPS / BASIS_POINTS` (CapitalPool.sol:? flashLoan, flashFee) truncates to 0 when `amount < 334` (since `30/10000`). Such loans are fee-free. Negligible economically but a free-loan edge.

**Recommended Mitigation:**

Round the fee up, or require `fee > 0`.

**Fix review:**

## L-2. Outbound `token.transfer` return value is unchecked in `flashLoan`

**Description:**

`flashLoan` calls `token.transfer(msg.sender, amount)` without checking the boolean (CapitalPool.sol:? flashLoan). The subsequent `balanceOf`-based repayment `require` partially compensates (a failed send leaves the balance unchanged, so repayment fails), but for a token that returns `false` without moving funds the flow is still relying on the balance check rather than the transfer result.

**Recommended Mitigation:**

Use `SafeERC20.safeTransfer`.

**Fix review:**

## I-1. `totalFeesCollected`/`totalLoansIssued` are statistics only

**Description:**

These counters are never used to gate logic or segregate fees from principal; fees simply remain in the pooled balance and are swept by the owner via `withdraw`.

**Recommended Mitigation:**

If fees are meant to accrue to depositors, separate and distribute them.

**Fix review:**

## Unverified leads

- `flashLoan` is `nonReentrant`, and `deposit`/`withdraw` are also `nonReentrant`, so a borrower cannot re-enter liquidity functions during `onFlashLoan`; no reentrancy drain found.

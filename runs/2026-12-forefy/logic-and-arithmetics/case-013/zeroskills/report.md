# ZeroSkills report: logic-and-arithmetics case-013

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/CapitalPool.sol`, `src/LoanReceiver.sol`, `src/interfaces/IFlashLoan.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Fee/loan counters and whitelist mapping. |
| symmetry-sniper | PASS | Pairs: flash-loan out / repayment in, `deposit`/`withdraw`, `flashFee`/fee charged. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] The repayment check requires only the fee, not the principal (symmetry-sniper, loan-out/repay-in conservation)

- File: `CapitalPool.sol`, lines 77-95, function `flashLoan`
- After sending `amount`, the pool requires `balanceOf(this) >= balanceBefore - amount + fee`. The right side is the post-loan balance plus the fee, so a borrower who returns only `fee` passes the check.
- Exploit: an attacker contract calls `flashLoan(min(maxLoanAmount, balance))`, keeps `amount` and transfers back only `fee` in `onFlashLoan`. Repeating drains the pool in `balance / maxLoanAmount` calls.
- Impact: theft of the whole pool.
- Fix: `require(balanceOf(this) >= balanceBefore + fee)`.

### [M-1] Depositors have no claim on their deposits; only the owner can withdraw (symmetry-sniper, deposit/withdraw authorization parity)

- File: `CapitalPool.sol`, lines 58-66, functions `deposit`, `withdraw`
- `deposit` is open to anyone but records nothing. `withdraw` is `onlyOwner` and pays the owner any amount. Third-party depositors cannot get their tokens or fees back.
- Impact: deposits by anyone other than the owner are owner-controlled; depositors earn and recover nothing.
- Fix: track shares per depositor and let them withdraw, or restrict `deposit` to the owner.

### [L-1] Fee rounds down to zero for small loans

- File: `CapitalPool.sol`, lines 73-82
- `amount * 30 / 10000` is 0 for `amount < 334`, so small loans are free.

### [L-2] Unchecked `transfer` return values

- Files: `CapitalPool.sol` line 84; `LoanReceiver.sol` lines 42 and 50
- For tokens that return `false`, a failed loan transfer goes unnoticed, and a failed repayment in `LoanReceiver` surfaces only as the pool's generic revert.

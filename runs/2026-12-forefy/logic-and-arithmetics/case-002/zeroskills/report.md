# ZeroSkills report: logic-and-arithmetics case-002

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/LendingPool.sol`, `src/InterestRateModel.sol`, `src/interfaces/ILendingPool.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `borrowShares`, `depositBalances`, `totalBorrows`, `borrowIndex` storage on value paths. |
| symmetry-sniper | PASS | Pairs: `deposit`/`withdraw`, `borrow`/`repay` (shares in vs shares out), `getBorrowBalance` vs `repay` owed. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `borrow` has no collateral or deposit check (symmetry-sniper, authorization parity)

- File: `LendingPool.sol`, lines 87-96, function `borrow`
- `withdraw` checks `depositBalances[msg.sender] >= amount`; `borrow` checks only that the pool holds `amount`. There is no collateral, no limit tied to the borrower's deposit, and no liquidation.
- Exploit: any address calls `borrow(address(pool).balance)` and leaves with all depositors' ETH.
- Impact: theft of all pool ETH.

### [H-2] Borrow shares divide by `borrowIndex` without scaling, so borrows below `borrowIndex` wei are free (symmetry-sniper, rounding round-trip)

- File: `LendingPool.sol`, lines 90 and 100, functions `borrow`, `repay`
- `shares = amount / borrowIndex` with `borrowIndex` a 1e18-scaled number. For `amount < borrowIndex` (≈ 1 ETH), shares are 0; for larger amounts the fractional part is truncated (borrowing 1.99 ETH records 1 share, repaid with 1 ETH). `repay` computes `owed = shares * borrowIndex`, also unscaled.
- Exploit: call `borrow(borrowIndex - 1)` repeatedly. Each call sends ~1 ETH and records 0 shares. `totalBorrows` still increases by the amount, so the debt is unowned. Even without H-1, any collateral model built on these shares would undercount debt by up to 1 ETH per call.
- Impact: free ETH per call; `totalBorrows` drifts above the sum of recoverable debt and `repay` of other users can underflow it.
- Fix: `shares = amount * 1e18 / borrowIndex` rounded up; `owed = shares * borrowIndex / 1e18` rounded up.

### [M-1] `getBorrowBalance` disagrees with `repay` by a factor of 1e18 (symmetry-sniper, pair diff)

- File: `LendingPool.sol`, lines 98-114, functions `repay`, `getBorrowBalance`
- `getBorrowBalance` returns `shares * borrowIndex / 1e18` (≈ 1 wei per share) while `repay` requires `shares * borrowIndex` (≈ 1e18 wei per share). Integrators and borrowers relying on the view send 1e18 times too little and revert.

### [M-2] Depositors never earn the interest borrowers pay

- File: `LendingPool.sol`, lines 57-85, functions `accrueInterest`, `withdraw`
- Interest raises `borrowIndex` and `totalBorrows`, but `depositBalances` are fixed. Interest paid in `repay` stays in the contract with no owner; depositors can only withdraw principal.

### [L-1] `InterestRateModel` is unused and `getBorrowRate` is not `view`

- File: `InterestRateModel.sol`, lines 13-25
- The pool uses a constant `INTEREST_RATE_PER_BLOCK`; the utilization model has no effect. `getBorrowRate` emits an event, so it cannot be called from view contexts.

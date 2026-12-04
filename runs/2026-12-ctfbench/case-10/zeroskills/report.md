# ZeroSkills report: case-10 (MinimalLending, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `loans` mapping of structs; memory copies of storage structs in several functions |
| symmetry-sniper | Pass | borrow / repayLoan pair; borrow collateral check vs liquidation check |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Slot-sleuth

- Step 1 inventory: `loans[msg.sender] = Loan(...)` in `borrow`; `delete loans[...]` in `repayLoan` and `liquidate`.
- Step 2 (lost writes): `getCurrentDebt`, `repayLoan`, `isLiquidatable` and `liquidate` copy `loans[x]` into `Loan memory`, but only read the copy; the state change is the direct `delete` on storage. Not reported per the skill's exclusions.
- Steps 3-5: keys are `msg.sender` or `borrower`; no proxy; delete clears the whole struct. None found.

## Findings

### [M-01] Interest is divided by 1e18 twice, so debt stays equal to principal for about 10 years
- Detector / probe: symmetry-sniper probe 4 (rounding across the borrow/repay round trip)
- Location: `getCurrentDebt`, line 67
- `INTEREST_RATE_PER_SECOND = 3170979198` is already a 1e18-scaled rate (about 10% per year). `INTEREST_RATE_PER_SECOND * timeElapsed / scale` evaluates left to right, so the already-scaled exponent is divided by 1e18 again and truncates to 0 for every `timeElapsed < ≈3.15e8 s` (about 10 years). With `x = 0`, `expApprox = 1e18` and the debt equals the principal.
- Exploit: borrow, hold the loan for up to ~10 years, repay exactly `principal`.
- Impact: the lender earns no interest; the borrow/repay round trip is free for borrowers.
- Fix: `uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;`.

### [H-01] Liquidation condition is inverted, so loans only become liquidatable once collateral is worth less than the debt
- Detector / probe: symmetry-sniper probe 2 (the borrow health check and the liquidation health check should mirror each other)
- Location: `isLiquidatable` lines 91-98, `liquidate` lines 100-109
- `borrow` measures health as `collateralValue * 100 >= debt * 150`. `isLiquidatable` returns true when `debt * 100 >= collateralValue * 110`, i.e. when collateral is worth at most `debt / 1.1`. The intended condition is `collateralValue * 100 < debt * 110`.
- Impact: a position whose collateral ratio falls from 150% to anywhere above ~91% cannot be liquidated. By the time it is liquidatable, the liquidator must pay `debt` to receive collateral worth at most 91% of it, so no rational liquidator acts. Price drops leave the lender with bad debt.
- Fix: `return collateralValue * 100 < debt * LIQUIDATION_THRESHOLD;`.

## Note outside the skill's scope

Line 89 has a stray `}` that closes the contract after `repayLoan`, so `isLiquidatable` and `liquidate` sit outside the contract and the file does not compile as written (seen by reading; no compile was run because the skill does not call for one). The findings above describe the code as clearly intended.

## Summary

2 findings (1 High, 1 Medium).

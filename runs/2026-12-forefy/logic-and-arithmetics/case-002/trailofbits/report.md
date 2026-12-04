# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-002

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | LendingPool.accrueInterest, deposit (payable), withdraw, borrow, repay (payable), receive; InterestRateModel.getBorrowRate (emits) |
| Role-restricted | LendingPool.setPaused (owner) |
| Restricted (review required) | LendingPool.borrow: no collateral requirement at all |
| Contract-only | none |

## Step 1: Slither (10 results, 100 detectors, 3 contracts)

Triage: divide-before-multiply in borrow shares and supply rate (TP, C-01 and I-01), low-level calls (informational, checked), reentrancy (FP, nonReentrant), state-mutability of getBorrowRate (informational), solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token; native ETH. No oracle.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: borrowShares written by borrow/repay; depositBalances never accrues interest; InterestRateModel is not referenced by LendingPool.

## Step 4: Security properties

- A borrower's recorded debt is at least what it borrowed: violated (shares = amount / borrowIndex truncates to 0 for amounts below 1e18).
- Borrowing requires collateral: violated (no collateral exists).
- getBorrowBalance equals what repay demands: violated (repay uses shares * index, the view divides by 1e18 again).
- Depositors receive borrower interest: violated.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

DeFi: no collateral and no price; the pool is an unsecured lender. No signatures or randomness.

## Dimensional analysis

dimensional-analysis (inline): borrowIndex D18{1}, amount D18{ETH}. shares = amount / borrowIndex gives {ETH}/D18 = D0 shares, i.e. whole-ETH units; owed = shares * borrowIndex gives D18{ETH} (consistent with amount). getBorrowBalance = shares * index / 1e18 is D0{ETH}: off by 1e18 (L-02).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | Borrow shares truncate to whole units: borrow up to 1e18-1 wei per call for free | src/LendingPool.sol:87-96 (`borrow`) |
| C-02 | Critical | Borrowing requires no collateral and no limit | src/LendingPool.sol:87-96 (`borrow`) |
| M-01 | Medium | Depositors never earn interest; totalBorrows interest is unbacked accounting | src/LendingPool.sol:57-85 (`accrueInterest, withdraw`) |
| L-01 | Low | totalBorrows -= owed can underflow for the last repayer | src/LendingPool.sol:98-105 (`repay`) |
| L-02 | Low | getBorrowBalance divides by 1e18 twice and reports debt 1e18 times too small | src/LendingPool.sol:112-114 (`getBorrowBalance`) |
| I-01 | Informational | InterestRateModel is unused; getBorrowRate is non-view and supply rate double-truncates | src/InterestRateModel.sol:13-38 (`getBorrowRate, getSupplyRate`) |

### C-01: Borrow shares truncate to whole units: borrow up to 1e18-1 wei per call for free

Severity: Critical. Location: src/LendingPool.sol:87-96, `borrow`.

shares = amount / borrowIndex with borrowIndex starting at 1e18, so borrowing 0.999... ETH records 0 shares and 1.9 ETH records 1 share. The borrower keeps the ETH and owes nothing (or about half). Repeating the call drains every deposit. Even without the rounding, borrow has no collateral check, so anyone can borrow the whole pool balance.

Recommendation: Scale shares as amount * 1e18 / borrowIndex rounded up, and require collateral.

### C-02: Borrowing requires no collateral and no limit

Severity: Critical. Location: src/LendingPool.sol:87-96, `borrow`.

borrow only checks the pool's ETH balance. Any address borrows all deposits and never repays; depositors cannot withdraw.

Recommendation: Add collateral accounting and a borrow limit.

### M-01: Depositors never earn interest; totalBorrows interest is unbacked accounting

Severity: Medium. Location: src/LendingPool.sol:57-85, `accrueInterest, withdraw`.

Interest increases borrowIndex and totalBorrows but depositBalances never changes, so lenders get back exactly their principal and repaid interest is stuck in the contract. utilizationRate (totalBorrows/totalDeposits) is inflated by accrued interest.

Recommendation: Track deposits as shares of (cash + totalBorrows).

### L-01: totalBorrows -= owed can underflow for the last repayer

Severity: Low. Location: src/LendingPool.sol:98-105, `repay`.

totalBorrows and borrowIndex accrue with separate truncations, and borrow adds the full amount while shares are truncated. owed and totalBorrows drift apart, so the final repay can revert on underflow, or totalBorrows keeps phantom debt.

Recommendation: Derive totalBorrows from total shares * index.

### L-02: getBorrowBalance divides by 1e18 twice and reports debt 1e18 times too small

Severity: Low. Location: src/LendingPool.sol:112-114, `getBorrowBalance`.

repay charges borrowShares * borrowIndex, but the view returns borrowShares * borrowIndex / 1e18. Integrators and UIs see a debt of almost 0.

Recommendation: Use one consistent share scale.

### I-01: InterestRateModel is unused; getBorrowRate is non-view and supply rate double-truncates

Severity: Informational. Location: src/InterestRateModel.sol:13-38, `getBorrowRate, getSupplyRate`.

LendingPool uses a fixed INTEREST_RATE_PER_BLOCK and never calls the model. getBorrowRate emits an event, so it cannot be called from views. getSupplyRate divides by SCALE twice in sequence, losing precision.

Recommendation: Wire the model in or remove it; make getBorrowRate view.

## fp-check: FALSE POSITIVE

- Reentrancy in withdraw/borrow/repay: nonReentrant and state written before the calls.
- accrueInterest linear compounding: per-block simple interest is an approximation, not a bug at 1e12 per block.

## fp-check summary

6 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Scale shares as amount * 1e18 / borrowIndex rounded up, and require collateral.
2. [Critical] C-02: Add collateral accounting and a borrow limit.
3. [Medium] M-01: Track deposits as shares of (cash + totalBorrows).

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

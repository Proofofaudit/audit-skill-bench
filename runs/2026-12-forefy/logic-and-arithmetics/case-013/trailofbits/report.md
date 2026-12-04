# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-013

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | CapitalPool.deposit, flashLoan (whitelist optional); LoanReceiver.onFlashLoan (pool only) |
| Role-restricted | CapitalPool.withdraw, setWhitelist, setWhitelistEnabled, setMaxLoan (owner); LoanReceiver.initiateFlashLoan, rescue (owner) |
| Restricted (review required) | CapitalPool.flashLoan: repayment check |
| Contract-only | LoanReceiver.onFlashLoan |

## Step 1: Slither (9 results, 100 detectors, 6 contracts)

Triage: unchecked-transfer in flashLoan and LoanReceiver (TP, M-02), reentrancy around the callback (FP, nonReentrant), arbitrary-send in rescue (FP, owner-only), missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: one ERC20; repayment measured by balanceOf; EIP-3156-like interface without the return-value check.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: no per-depositor accounting exists; only the owner can withdraw.

## Step 4: Security properties

- After a flash loan the pool balance >= balance before + fee: violated (check uses balanceBefore - amount + fee).
- Depositors can withdraw what they deposited: violated (no accounting; owner-only withdraw).
- Every loan pays a non-zero fee: violated for amounts below 334 units.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

DeFi: flash-loan accounting is the core risk. No oracle or signatures.

## Dimensional analysis

dimensional-analysis (inline): all values D?{tok}. Required post-balance = balanceBefore - amount + fee has the right unit but the wrong sign on `amount`: the loan principal is subtracted instead of required back.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | Flash-loan repayment check subtracts the principal; borrowers keep amount - fee | src/CapitalPool.sol:77-95 (`flashLoan`) |
| M-01 | Medium | Deposits are not tracked; depositors cannot withdraw and the owner takes everything | src/CapitalPool.sol:58-66 (`deposit, withdraw`) |
| M-02 | Medium | Unchecked transfer return values in the loan and in LoanReceiver | src/CapitalPool.sol:84 (`flashLoan`) |
| L-01 | Low | Flash fee rounds down to zero for small loans | src/CapitalPool.sol:73-75, 82 (`flashFee, flashLoan`) |
| I-01 | Informational | LoanReceiver does not check who initiated the loan or the token | src/LoanReceiver.sol:33-43 (`onFlashLoan`) |

### C-01: Flash-loan repayment check subtracts the principal; borrowers keep amount - fee

Severity: Critical. Location: src/CapitalPool.sol:77-95, `flashLoan`.

After the callback the pool requires balanceOf(this) >= balanceBefore - amount + fee. Since the transfer out already lowered the balance to balanceBefore - amount, a borrower only needs to send back `fee`. A borrower contract that repays only the fee keeps amount - fee each call and drains the pool up to maxLoanAmount per call.

Recommendation: require(token.balanceOf(this) >= balanceBefore + fee).

### M-01: Deposits are not tracked; depositors cannot withdraw and the owner takes everything

Severity: Medium. Location: src/CapitalPool.sol:58-66, `deposit, withdraw`.

deposit records nothing per depositor, and withdraw is owner-only and sends any amount to the owner. Liquidity providers have no claim on their principal or on fees.

Recommendation: Track deposits as shares and let depositors withdraw.

### M-02: Unchecked transfer return values in the loan and in LoanReceiver

Severity: Medium. Location: src/CapitalPool.sol:84, `flashLoan`.

token.transfer(msg.sender, amount) is unchecked; LoanReceiver.onFlashLoan (LoanReceiver.sol:42) and rescue (LoanReceiver.sol:50) also ignore the result. With a token that returns false, a failed repayment in LoanReceiver goes unnoticed until the pool's balance check.

Recommendation: Use SafeERC20.

### L-01: Flash fee rounds down to zero for small loans

Severity: Low. Location: src/CapitalPool.sol:73-75, 82, `flashFee, flashLoan`.

amount * 30 / 10000 is 0 for amount < 334, so small loans are free and every loan underpays by up to one unit.

Recommendation: Round the fee up.

### I-01: LoanReceiver does not check who initiated the loan or the token

Severity: Informational. Location: src/LoanReceiver.sol:33-43, `onFlashLoan`.

onFlashLoan only checks msg.sender == pool; it does not check the initiator or the token, and ignores data. With this pool only the receiver itself can trigger the callback, but under EIP-3156 any initiator could make the receiver pay fees.

Recommendation: Check an initiator parameter and the token.

## fp-check: FALSE POSITIVE

- Repaying with deposit() during the callback: deposit is nonReentrant.

## fp-check summary

5 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: require(token.balanceOf(this) >= balanceBefore + fee).
2. [Medium] M-01: Track deposits as shares and let depositors withdraw.
3. [Medium] M-02: Use SafeERC20.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

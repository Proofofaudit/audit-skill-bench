=== SECURE DEVELOPMENT WORKFLOW REPORT ===

Project: CTFBench case-09, MinimalLending (ETH collateral, ERC20 loans)  
Platform: Solidity (^0.8.x), compiled with solc 0.8.20, OpenZeppelin 4.9.6 where imported  
Skill: trailofbits/skills @ 149d7b21f406 (secure-workflow-guide, entry-point-analyzer, audit-context-building, fp-check)

## Entry Point Analysis (entry-point-analyzer)

| Function | File | Access |
|---|---|---|
| `borrow(uint256)` | `src/Contract.sol:L44` | Public, payable |
| `repayLoan()` | `src/Contract.sol:L78` | Public (borrower) |
| `liquidate(address)` | `src/Contract.sol:L100` | Public (after stray-brace fix) |
| `depositLiquidity(uint256)` | `src/Contract.sol:L40` | onlyOwner |

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither src/Contract.sol --exclude-dependencies` (raw output in out/).  
On the original file Slither stops with a solc compile error (stray '}' at L89, error reported at L111). On the brace-fixed copy: 18 results: divide-before-multiply (4; one is the interest bug), incorrect-equality on principal == 0 (benign sentinels), timestamp (5), low-level calls (2, CEI respected), should-be-immutable (3), solc version.

## STEP 2: SPECIAL FEATURES

Integrates an external ERC20 through plain IERC20 and an external price oracle. No upgradeability.

## STEP 3: VISUAL SECURITY INSPECTION

Printers run: inheritance, function-summary, vars-and-auth, entry-points (out/printers.txt). Findings from the authorization map are folded into the findings below.

## STEP 4: SECURITY PROPERTIES DOCUMENTED

- debt grows with time at the stated rate
- positions below the liquidation threshold are liquidatable and liquidation is profitable
- collateral is always recoverable by repaying
- the lender can recover liquidity

Echidna/Manticore are not installed in this sandbox; the violated properties were checked as Foundry tests (work/test/PoC.t.sol).

## STEP 5: MANUAL REVIEW AREAS

Privacy: none. Front-running: liquidations are first-come; no slippage concern. Cryptography: none. DeFi: single oracle with no checks; liquidation incentive broken (see findings).

## FINDINGS

### 1. [Low] Source does not compile: a stray closing brace ends the contract before isLiquidatable and liquidate

- Location: `src/Contract.sol` lines 89, `contract body`
- fp-check verdict: TRUE POSITIVE
- PoC: Slither/solc compile error recorded in out/slither.txt (PASS)

Line 89 contains an extra '}' that closes MinimalLending after repayLoan. solc 0.8.20 rejects the file (error at L111), so the contract cannot be built or deployed as written; if the brace is removed differently the liquidation functions could be lost. The remaining findings were analysed on a copy with only that brace removed.

### 2. [Medium] Interest always rounds to zero: x = RATE * t / 1e18

- Location: `src/Contract.sol` lines 61-75, `getCurrentDebt`
- fp-check verdict: TRUE POSITIVE
- PoC: test_interestAlwaysZero: debt == principal after 10 years (PASS)

INTEREST_RATE_PER_SECOND (3170979198) is already a 1e18-scaled rate (about 10% a year). Dividing RATE * timeElapsed by 1e18 again at L67 gives 0 for any timeElapsed below about 3.15e8 seconds (10 years), so x, x2 and x3 are 0 and the debt equals the principal. Borrowers never pay interest and the lender earns nothing.

### 3. [High] Liquidation only triggers once debt exceeds 110% of collateral value, so liquidations are unprofitable and bad debt accrues

- Location: `src/Contract.sol` lines 91-98, `isLiquidatable / liquidate`
- fp-check verdict: TRUE POSITIVE
- PoC: test_liquidationOnlyWhenUnderwater: at 100% collateralisation not liquidatable; at 90.9% liquidatable (PASS)

isLiquidatable returns debt * 100 >= collateralValue * 110, i.e. collateral value <= 91% of debt. Positions between 150% and 91% collateralisation (including 100%) cannot be liquidated, and once they can, the liquidator must pay the full debt to receive collateral worth less than it. Nobody liquidates and the lender absorbs the loss. The intended check is collateralValue * 100 < debt * LIQUIDATION_THRESHOLD.

### 4. [Medium] Lender has no way to withdraw liquidity or repaid tokens

- Location: `src/Contract.sol` lines 40-42, `depositLiquidity`
- fp-check verdict: TRUE POSITIVE

The owner deposits tokens with depositLiquidity but there is no withdraw function; repaid principal and liquidation proceeds also stay in the contract. The owner's capital can only leave through new loans.

### 5. [Low] Oracle price used without any validation

- Location: `src/Contract.sol` lines 48-50, `borrow / isLiquidatable`
- fp-check verdict: TRUE POSITIVE (depends on oracle)

oracle.getPrice() is trusted as is: no zero, staleness or bounds check, and the 1e18 decimals assumption is undocumented. A faulty or manipulable oracle lets users over-borrow or blocks liquidation.

### 6. [Low] borrow(0) with ETH locks the collateral

- Location: `src/Contract.sol` lines 44-59, `borrow`
- fp-check verdict: TRUE POSITIVE
- PoC: test_zeroPrincipalLocksCollateral (PASS)

borrowAmount = 0 passes all checks and stores a loan with principal 0. repayLoan then reverts ('No active loan'), isLiquidatable returns false, and a later borrow overwrites the record, so the ETH is stuck.

### 7. [Low] require(token.transfer/transferFrom(...)) breaks with tokens that do not return a bool

- Location: `src/Contract.sol` lines 41,58,85,106, `depositLiquidity / borrow / repayLoan / liquidate`
- fp-check verdict: TRUE POSITIVE

Non-standard tokens such as USDT revert on the bool decode, making the market unusable. Use SafeERC20.

## FALSE POSITIVE CHECK SUMMARY (fp-check)

- TRUE POSITIVES: 7
- FALSE POSITIVES: 2
  - Reentrancy in repayLoan/liquidate via ETH call: loan deleted before external calls. FALSE POSITIVE.
  - Overflow in x*x / x2*x: x is 0 in practice (see interest finding). FALSE POSITIVE.

## ACTION PLAN

**High**
- [ ] Liquidation only triggers once debt exceeds 110% of collateral value, so liquidations are unprofitable and bad debt accrues
**Medium**
- [ ] Interest always rounds to zero: x = RATE * t / 1e18
- [ ] Lender has no way to withdraw liquidity or repaid tokens
**Low**
- [ ] Source does not compile: a stray closing brace ends the contract before isLiquidatable and liquidate
- [ ] Oracle price used without any validation
- [ ] borrow(0) with ETH locks the collateral
- [ ] require(token.transfer/transferFrom(...)) breaks with tokens that do not return a bool

## WORKFLOW CHECKLIST

- [x] Slither run and triaged (original file does not compile; brace-fixed copy analysed)
- [x] Special features checked
- [x] Visual inspection (text printers)
- [x] Properties documented
- [x] Manual review done

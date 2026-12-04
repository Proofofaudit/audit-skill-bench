# QuillShield BSA Audit — logic-and-arithmetics case-013

Scope: `CapitalPool.sol`, `LoanReceiver.sol`, `interfaces/IFlashLoan.sol`
Layers used: oracle-flashloan (flash-loan atomicity), state-invariant, reentrancy (guarded), external-call, semantic-guard, input-arithmetic. Proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: CapitalPool
Type: DeFi (flash-loan pool) -> ETE Yes, ACTE Yes, SITE Yes
States: whitelist on/off
Key Invariants:
  - balanceAfter >= balanceBefore + fee for every flash loan
  - depositors can recover their deposits
Privileged Roles: owner (withdraw, whitelist, max loan)
Value Entry/Exit Points: deposit (in), flashLoan (out+in), withdraw (out)

Contract: LoanReceiver
Type: Utility (flash borrower) -> ACTE Lite, SITE Lite
Privileged Roles: owner
```

## Findings

### [F-1] Repayment check subtracts the loan: borrowers keep the principal and only pay the fee
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: CapitalPool.sol#L77-L95, flashLoan()
Root Cause: `require(balanceAfter >= balanceBefore - amount + fee)` checks against the balance after the loan left, not `balanceBefore + fee`. The conservation invariant `balanceAfter >= balanceBefore + fee` is never enforced.
Exploit:
1. Attacker contract calls `flashLoan(maxFlashLoan(), "")`.
2. In `onFlashLoan` it transfers back only `fee`.
3. Check passes (`before - amount + fee`); attacker keeps `amount`. Repeat until the pool is empty (whitelist is off by default).
Impact: Entire pool drained.
Fix: `require(token.balanceOf(address(this)) >= balanceBefore + fee)`.
PoC:
```solidity
contract Thief is IFlashBorrower { CapitalPool p; IERC20 t;
  function go() external { p.flashLoan(p.maxFlashLoan(), ""); }
  function onFlashLoan(address, uint256, uint256 fee, bytes calldata) external { t.transfer(address(p), fee); } }
// after go(): token.balanceOf(thief) == amount - fee
```

### [F-2] Deposits are not credited: only the owner can withdraw, depositors cannot recover funds
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: CapitalPool.sol#L58-L66, deposit(), withdraw()
Root Cause: `deposit` records nothing per depositor and `withdraw` is `onlyOwner` for any amount; fees are not shared.
Impact: Every depositor's funds are fully custodial to the owner.
Fix: track deposit shares and let depositors withdraw pro rata.

### [F-3] Unchecked `transfer` of the loan amount
Severity: Low  |  Confidence: 15%
Location: CapitalPool.sol#L84
Root Cause: Return value ignored, unlike other transfers in the contract (semantic-guard deviation). A false-returning token lets a borrower receive nothing yet the loan accounting (`totalLoansIssued`) is updated.
Fix: check the boolean / SafeERC20.

### [F-4] Fee rounds down to zero for small loans
Severity: Low  |  Confidence: 15%
Location: CapitalPool.sol#L73-L75, #L82
Root Cause: `amount * 30 / 10000 == 0` for `amount < 334`.
Fix: round up / minimum fee.

### [F-5] LoanReceiver does not check the flash-loan initiator and ignores the transfer result
Severity: Low  |  Confidence: 15%
Location: LoanReceiver.sol#L33-L43
Root Cause: `onFlashLoan` only checks `msg.sender == pool`; with the pool callback always targeting the borrower this is fine today, but the receiver pays `fee` from its own balance on any pool-initiated call and ignores `transfer`'s return.
Fix: track an `initiated` flag; check transfer result.

### [F-6] `maxLoanAmount` can be set to zero / whitelist toggles without events
Severity: Info  |  Confidence: 10%
Location: CapitalPool.sol#L102-L109

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Repayment check lets borrower keep principal | Critical |
| F-2 | Deposits not credited, owner-only withdraw | Medium |
| F-3 | Unchecked loan transfer | Low |
| F-4 | Zero fee for small loans | Low |
| F-5 | Receiver initiator / return checks | Low |
| F-6 | Config events / bounds | Info |

PoC written for Critical finding, not executed (see run.md).

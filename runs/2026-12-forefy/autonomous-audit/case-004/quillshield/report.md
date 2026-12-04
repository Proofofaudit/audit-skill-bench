# QuillShield BSA Audit — autonomous-audit case-004

Scope: `EscrowVault.sol`, `FeeCollector.sol`, `interfaces/IVault.sol` (unpatched source as shipped)
Layers used: reentrancy, semantic-guard, state-invariant, external-call, input-arithmetic. Oracle, proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: EscrowVault
Type: DeFi (ETH escrow vault) -> ETE Yes, ACTE Yes, SITE Yes
States: deposits[user], recipients[user], _locked
Key Invariants:
  - address(this).balance >= sum(deposits)
  - a deposit is paid out once, either via withdrawTo (minus fee) or cancel
  - fees for withdrawals are paid to FeeCollector and recorded
Privileged Roles: none (per-user)
Value Entry/Exit Points: deposit (in); withdrawTo, cancel (out); fee to FeeCollector

Contract: FeeCollector
Type: Utility (fee config + fee sink) -> ETE Lite, ACTE Yes, SITE Lite
States: feeTierBps, depositorTier, collectedFees
Key Invariants: collectedFees[vault] == fees received from vault
Privileged Roles: admin
Value Entry/Exit Points: receive (in), withdrawFees (out)
```

## Reentrancy call graph (layer 3)

| Function | External call | State write after call | nonReentrant |
|---|---|---|---|
| withdrawTo | `to.call{value: amount - fee}` L43 | `deposits[msg.sender] = 0` L45 | **No** |
| cancel | `msg.sender.call` L57 | none | Yes |
| deposit | none | - | Yes |

## Findings

### [F-1] Reentrancy in `withdrawTo` drains the vault
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: EscrowVault.sol#L39-L51, withdrawTo()
Root Cause: ETH is sent to an arbitrary `to` (L43) before `deposits[msg.sender] = 0` (L45), and `withdrawTo` lacks the `nonReentrant` modifier used on `deposit` and `cancel` (semantic-guard deviation: 2/3 state-changing functions guarded). The guard on `cancel` does not help because `_locked` is never set during `withdrawTo`.
Exploit:
1. Attacker deposits 1 ETH from contract `A`.
2. `A.withdrawTo(A)`; in `receive()` `A` re-enters `withdrawTo(A)` (or `cancel()`), still seeing `deposits[A] == 1 ETH`.
3. Repeat until the vault balance is drained; `deposits[A] = 0` runs only on unwind.
Impact: All ETH of all depositors stolen.
Fix: set `deposits[msg.sender] = 0` before the external calls and add `nonReentrant`.
PoC:
```solidity
contract A { EscrowVault v; constructor(EscrowVault _v){v=_v;}
  function go() external payable { v.deposit{value:msg.value}(payable(address(this))); v.withdrawTo(payable(address(this))); }
  receive() external payable { if (address(v).balance >= 1 ether) v.withdrawTo(payable(address(this))); } }
// victim deposits 10 ETH; a.go{value:1 ether}(); assert(address(v).balance < 1 ether);
```

### [F-2] `withdrawTo` ignores the stored `recipient`; the escrow recipient has no protection
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=3, FP=0.5)
Location: EscrowVault.sol#L32-L37, #L39-L67; withdrawTo(), cancel(), updateRecipient()
Root Cause: `deposit` records `recipients[msg.sender]` and `updateRecipient` maintains it, but no payout reads it. `withdrawTo` pays any `to` chosen by the depositor and `cancel` refunds the depositor at any time.
Exploit: 1. Depositor deposits naming recipient R. 2. Depositor calls `withdrawTo(self)` or `cancel()`. R receives nothing.
Impact: The recipient designation is decorative; the escrow guarantees nothing to the recipient.
Fix: pay `recipients[msg.sender]` in `withdrawTo` (or drop the parameter), and restrict `cancel` by condition/time.

### [F-3] Fees can be avoided with `cancel()`
Severity: Medium  |  Confidence: 34% (E=1.0, F=1.0, I=2, FP=0.6)
Location: EscrowVault.sol#L53-L60, cancel()
Root Cause: `cancel` returns the full deposit with no fee; the depositor can then forward the ETH directly to the recipient.
Impact: Protocol fee revenue can always be bypassed.
Fix: charge the same fee in `cancel`, or limit `cancel` to cases where no withdrawal is possible.

### [F-4] Fees are sent to FeeCollector's `receive()`, so `collectedFees` is never updated
Severity: Low  |  Confidence: 25% (E=1.0, F=1.0, I=2, FP=0.4)
Location: EscrowVault.sol#L46-L49, withdrawTo(); FeeCollector.sol#L54-L59 collectFee()
Root Cause: The vault uses a plain `call{value: fee}("")` instead of `collectFee(depositor, amount)`. `collectFee` is the only writer of `collectedFees` and no FeeCollected event is emitted. Conversely, `collectFee` is permissionless and can be called by anyone (with 0 value) to inflate `collectedFees[caller]`.
Impact: Fee accounting (state-invariant `collectedFees[vault] == fees received`) is broken in both directions.
Fix: call `feeCollector.collectFee{value: fee}(msg.sender, amount)` and in `collectFee` require `msg.value == fee`.

### [F-5] `EscrowVault` constructor converts `address` to a contract with a payable fallback without `payable(...)`; the contract does not compile
Severity: Low  |  Confidence: 20%
Location: EscrowVault.sol#L28-L30, constructor
Root Cause: `FeeCollector` has `receive() external payable`, so Solidity requires `FeeCollector(payable(_feeCollector))` (error 7398).
Impact: Deployment blocked as written.
Fix: `feeCollector = FeeCollector(payable(_feeCollector));`

### [F-6] Fee rounds down to zero for small withdrawals; admin can set 100% fee
Severity: Low  |  Confidence: 12%
Location: FeeCollector.sol#L40-L45 setFeeTier(), #L61-L64 computeFee()
Root Cause: `amount * bps / 10000` is 0 for `amount < 10000/bps` (dust bypass); `bps <= 10000` allows a 100% fee on `withdrawTo`.
Fix: round fee up; cap `bps` to a sane maximum.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Reentrancy in withdrawTo | Critical |
| F-2 | Recipient never used for payouts | Medium |
| F-3 | Fee bypass via cancel | Medium |
| F-4 | collectedFees never updated / collectFee open | Low |
| F-5 | Constructor does not compile (payable conversion) | Low |
| F-6 | Fee dust rounding / 100% fee cap | Low |

PoC code written for Critical finding, not executed (case does not compile as shipped; see run.md).

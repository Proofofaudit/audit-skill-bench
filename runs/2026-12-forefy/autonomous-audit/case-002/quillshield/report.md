# QuillShield BSA Audit — autonomous-audit case-002

Scope: `ConditionalEscrow.sol`, `EscrowFactory.sol` (incl. `ConditionalEscrowMinimal`), `interfaces/IEscrow.sol`
Layers used: semantic-guard, state-invariant, reentrancy, external-call, input-arithmetic, DoS. Oracle, proxy, signature: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: ConditionalEscrow
Type: DeFi (ETH escrow) -> ETE Yes, ACTE Yes, SITE Yes
States: per-escrow {open, disputed, settled}
Key Invariants:
  - Each escrow pays out exactly once (settled)
  - Depositor can only reclaim before the release block (the time lock protects the recipient)
  - A disputed escrow is settled only by the arbitrator
Privileged Roles: arbitrator; per-escrow depositor / recipient
Value Entry/Exit Points: create (in); release, refund, resolveDispute (out)

Contract: EscrowFactory / ConditionalEscrowMinimal
Type: DeFi (ETH escrow clone-less factory) -> ETE Yes, ACTE Yes, SITE Lite
States: open, settled
Key Invariants: refund only before releaseBlock; release only at/after releaseBlock
Privileged Roles: factory admin (unused), depositor
Value Entry/Exit Points: deployEscrow (in), release, refundToDepositor (out)
```

## Guard-State matrix (escrow payout paths)

| Function | settled | releaseBlock | disputed | caller |
|---|---|---|---|---|
| ConditionalEscrow.release | yes | `>=` | **no** | anyone |
| ConditionalEscrow.refund | yes | **no** | **no** | depositor |
| ConditionalEscrow.resolveDispute | yes | n/a | yes | arbitrator |
| ConditionalEscrowMinimal.release | yes | `>=` | n/a | anyone |
| ConditionalEscrowMinimal.refundToDepositor | yes | `<` | n/a | depositor |

The sibling contract applies a `releaseBlock` guard on refund; `ConditionalEscrow.refund` does not. The `disputed` flag is checked by 1/3 payout paths.

## Findings

### [F-1] `refund` has no time lock: depositor can pull funds at any time, including after the release block and during a dispute
Severity: High  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.15)
Location: ConditionalEscrow.sol#L63-L70, refund()
Root Cause: `refund` only checks `msg.sender == depositor` and `!settled`. It lacks `block.number < releaseBlock` (present in `ConditionalEscrowMinimal.refundToDepositor`, EscrowFactory.sol#L75) and `!disputed`.
Exploit:
1. Depositor creates an escrow for the recipient; recipient delivers goods/services relying on the lock.
2. At or after `releaseBlock` (or after the recipient raises a dispute), depositor front-runs `release`/`resolveDispute` with `refund(id)`.
3. Funds return to the depositor; recipient gets nothing.
Impact: Recipient loses the full escrowed amount; the escrow gives no guarantee to the recipient.
Fix: `require(block.number < e.releaseBlock && !e.disputed);`
PoC:
```solidity
function test_refundAfterRelease() public {
  vm.prank(dep); uint id = esc.create{value: 1 ether}(payable(rcp), block.number + 10);
  vm.roll(block.number + 20);              // release block passed
  vm.prank(dep); esc.refund(id);           // succeeds
  vm.expectRevert(); esc.release(id);      // recipient cannot be paid
}
```

### [F-2] `release` ignores the `disputed` flag, so anyone can settle a disputed escrow before the arbitrator rules
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: ConditionalEscrow.sol#L54-L61, release(); #L72-L78 raiseDispute()
Root Cause: `raiseDispute` sets `disputed = true` but neither `release` nor `refund` checks it. `release` is permissionless.
Exploit: 1. Depositor raises a dispute before `releaseBlock`. 2. Block reaches `releaseBlock`. 3. Recipient (or anyone) calls `release(id)` and the funds leave before `resolveDispute`. 4. Arbitrator's call reverts `AlreadySettled`.
Impact: Dispute resolution is ineffective; the side that races first wins the funds.
Fix: `require(!e.disputed, "disputed");` in `release` and `refund`.
PoC:
```solidity
vm.prank(dep); uint id = esc.create{value:1 ether}(payable(rcp), block.number+5);
vm.prank(dep); esc.raiseDispute(id);
vm.roll(block.number+5); esc.release(id);       // passes despite dispute
vm.prank(arb); vm.expectRevert(); esc.resolveDispute(id,false);
```

### [F-3] Payouts use `transfer` (2300 gas), contract recipients/depositors can be unable to receive
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.3)
Location: ConditionalEscrow.sol#L59, #L68, #L86, #L88; EscrowFactory.sol#L69, #L77
Root Cause: `address.transfer` forwards 2300 gas; multisigs / smart wallets with non-trivial `receive` revert.
Exploit: 1. Recipient is a Safe multisig. 2. `release` always reverts. 3. Funds only recoverable by the depositor (ConditionalEscrow) or stuck after releaseBlock (Minimal: refund closed, release reverts).
Impact: Permanent lock of ETH in `ConditionalEscrowMinimal` for contract recipients.
Fix: use `call{value: ...}("")` with success check (state already updated first, CEI is respected).

### [F-4] No zero-address validation for `recipient` and `arbitrator`
Severity: Low  |  Confidence: 15%
Location: ConditionalEscrow.sol#L37-L44 constructor/setArbitrator(), #L46 create(); EscrowFactory.sol#L30 deployEscrow()
Root Cause: `recipient == address(0)` lets `release` burn the ETH; `arbitrator == address(0)` (constructor or `setArbitrator`) makes disputes unresolvable and arbitrator role unrecoverable.
Fix: add `!= address(0)` checks.

### [F-5] Factory admin role has no function
Severity: Info  |  Confidence: 10%
Location: EscrowFactory.sol#L5-L28
Root Cause: `admin`/`transferAdmin` gate nothing; `ConditionalEscrowMinimal` has no dispute path.
Fix: remove the role or document it.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | refund has no release-block / dispute lock | High |
| F-2 | release ignores disputed flag | High |
| F-3 | transfer() 2300-gas payouts | Medium |
| F-4 | Missing zero-address checks | Low |
| F-5 | Unused factory admin | Info |

PoC code written for High findings, not executed (see run.md).

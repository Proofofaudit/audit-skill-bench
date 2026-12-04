# scv-scan report: autonomous-audit case-002

Scope: `src/ConditionalEscrow.sol`, `src/EscrowFactory.sol` (incl. `ConditionalEscrowMinimal`), `src/interfaces/IEscrow.sol` (pragma ^0.8.0).

### Insufficient Access Control / Requirement Violation: refund has no time or dispute check

**File:** `ConditionalEscrow.sol` L63-L70
**Severity:** High

**Description:** `refund` only checks that the caller is the depositor and that the escrow is not settled. It does not require `block.number < e.releaseBlock` and does not check `e.disputed`. The depositor can therefore claw back funds after the release block has passed (front-running the recipient's `release` call, a transaction-ordering race) and while a dispute is pending, bypassing the arbitrator entirely. The recipient never has a guaranteed claim.

**Code:**
```solidity
function refund(uint256 id) external {
    Escrow storage e = escrows[id];
    require(msg.sender == e.depositor, "not depositor");
    require(!e.settled, "settled");
    e.settled = true;
    e.depositor.transfer(e.amount);
```

**Recommendation:** Add `require(block.number < e.releaseBlock)` and `require(!e.disputed)` (the minimal escrow in `EscrowFactory.sol` already enforces the time bound).

### Insufficient Access Control: release ignores pending disputes

**File:** `ConditionalEscrow.sol` L55-L61
**Severity:** High

**Description:** `release` is permissionless and checks only `settled` and the release block. A disputed escrow can still be released to the recipient by anyone once `releaseBlock` is reached, so the dispute mechanism and the arbitrator's decision can be bypassed by the recipient (or anyone) front-running `resolveDispute`.

**Code:**
```solidity
function release(uint256 id) external {
    Escrow storage e = escrows[id];
    if (e.settled) revert AlreadySettled();
    require(block.number >= e.releaseBlock, "not ready");
    e.settled = true;
    e.recipient.transfer(e.amount);
```

**Recommendation:** Add `require(!e.disputed, "disputed")` so disputed escrows can only be settled through `resolveDispute`.

### DoS with Unexpected Revert / Unsupported Opcodes: ETH paid with `.transfer()` (2300 gas)

**File:** `ConditionalEscrow.sol` L59, L68, L86, L88; `EscrowFactory.sol` L69, L77
**Severity:** Medium

**Description:** All payouts use `.transfer()`, which forwards a 2300 gas stipend and reverts if the receiver is a contract whose `receive` needs more gas (smart-contract wallets, multisigs) or on chains with different gas costs (zkSync Era). In `ConditionalEscrowMinimal` the recipient path is the only path after `releaseBlock` (refund is blocked), so such a recipient permanently locks the escrowed ETH; in `ConditionalEscrow` a reverting recipient blocks `release` and the arbitrator's resolution in its favour.

**Code:**
```solidity
recipient.transfer(address(this).balance);
```

**Recommendation:** Use `(bool ok,) = to.call{value: amount}(""); require(ok);` with CEI already in place, or a pull-payment pattern.

### Insufficient Access Control: missing zero-address validation for arbitrator and recipient

**File:** `ConditionalEscrow.sol` L37-L44, L46-L52; `EscrowFactory.sol` L30-L42
**Severity:** Low

**Description:** The constructor and `setArbitrator` accept `address(0)`, after which `setArbitrator` and `resolveDispute` can never be called again, leaving disputed escrows without a resolver. `create`/`deployEscrow` accept a zero recipient, so a release burns the ETH.

**Code:**
```solidity
function setArbitrator(address _arbitrator) external onlyArbitrator {
    arbitrator = _arbitrator;
```

**Recommendation:** Revert on `address(0)` for arbitrator and recipient.

## Discarded candidates

- Reentrancy on payouts: state (`settled`) is set before every `.transfer()` (CEI followed, 2300 gas stipend).
- Block number dependence for release: uses block numbers over multi-block windows, not tight windows.
- `deployedEscrows` growth: only read by index, no unbounded loop.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 2     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 0     |

# scv-scan report: autonomous-audit case-004

Scope: `src/EscrowVault.sol`, `src/FeeCollector.sol`, `src/interfaces/IVault.sol` (pragma ^0.8.0).

### Reentrancy in withdrawTo

**File:** `EscrowVault.sol` L39-L51
**Severity:** Critical

**Description:** `withdrawTo` sends `amount - fee` to a caller-chosen `to` with a full-gas `.call` before setting `deposits[msg.sender] = 0`, and it has no `nonReentrant` modifier. An attacker deposits once, calls `withdrawTo(attackerContract)`, and re-enters `withdrawTo` from `receive()` while its deposit is still recorded, draining every depositor's ETH. Because `withdrawTo` never takes the `_locked` lock, the attacker can also re-enter `cancel` (cross-function) and get the full amount again.

**Code:**
```solidity
uint256 fee = feeCollector.computeFee(msg.sender, amount);
(bool ok,) = to.call{value: amount - fee}("");
require(ok, "failed");
deposits[msg.sender] = 0;
```

**Recommendation:** Zero `deposits[msg.sender]` before any external call and add `nonReentrant` to `withdrawTo`.

### Insufficient Access Control: designated recipient is never enforced and fees are bypassable

**File:** `EscrowVault.sol` L32-L37, L39-L51, L53-L60, L62-L67
**Severity:** Medium

**Description:** `deposit` and `updateRecipient` record a recipient, but `withdrawTo` lets the depositor send funds to any `to` and never reads `recipients[msg.sender]`, so the escrow gives the recipient no protection. Also `cancel` returns the full deposit without charging the tier fee, so every depositor can avoid the `FeeCollector` fee by calling `cancel` and paying the recipient directly.

**Code:**
```solidity
function withdrawTo(address payable to) external {
    ...
    (bool ok,) = to.call{value: amount - fee}("");
```

**Recommendation:** Pay `recipients[msg.sender]` in `withdrawTo` (or restrict `to`), and decide whether `cancel` must be time-locked or charge the fee.

### FeeCollector cast from address does not compile

**File:** `EscrowVault.sol` L28-L30
**Severity:** Low

**Description:** `FeeCollector` has a payable `receive()`, so the explicit conversion `FeeCollector(_feeCollector)` from a non-payable `address` is rejected by the compiler (error 7398). The vault cannot be deployed as written.

**Code:**
```solidity
feeCollector = FeeCollector(_feeCollector);
```

**Recommendation:** `feeCollector = FeeCollector(payable(_feeCollector));`.

### Insufficient Access Control: collectFee is callable by anyone

**File:** `FeeCollector.sol` L54-L59
**Severity:** Low

**Description:** `collectFee` is permissionless and increments `collectedFees[msg.sender]` from a caller-supplied `withdrawalAmount` without receiving any ETH, so the `collectedFees` accounting and `FeeCollected` events can be spoofed by any address. The vault itself never calls it (it sends fees with a bare call to `receive`), so the accounting never reflects real fees.

**Code:**
```solidity
function collectFee(address depositor, uint256 withdrawalAmount) external payable returns (uint256 fee) {
    ...
    collectedFees[msg.sender] += fee;
```

**Recommendation:** Restrict `collectFee` to registered vaults and require `msg.value == fee`, or remove it.

## Discarded candidates

- `cancel` reentrancy: state zeroed before the call and `nonReentrant` applied (but see the cross-function path from `withdrawTo` above).
- `FeeCollector.withdrawFees` uses `address(this).balance` with `>`; admin-only, no strict equality.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 0     |
| Medium   | 1     |
| Low      | 2     |
| Info     | 0     |

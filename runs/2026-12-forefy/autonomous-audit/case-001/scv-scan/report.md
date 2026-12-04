# scv-scan report: autonomous-audit case-001

Scope: `src/BatchTransfer.sol`, `src/OperatorRegistry.sol`, `src/interfaces/IBatchTransfer.sol` (pragma ^0.8.0).

### Authorization Through tx.origin

**File:** `BatchTransfer.sol` L71-L84
**Severity:** High

**Description:** `batchSend` authorizes the caller with `operators[tx.origin]` instead of `msg.sender`. If any operator interacts with a malicious contract, that contract can call `batchSend` with attacker-chosen recipients and amounts, and the check passes because `tx.origin` is the operator, draining the vault's primary token (up to the per-batch spending limit, repeatable across batches).

**Code:**
```solidity
function batchSend(address[] calldata recipients, uint256[] calldata amounts) external {
    require(operators[tx.origin], "not operator");
```

**Recommendation:** Replace `tx.origin` with `msg.sender` (`if (!operators[msg.sender]) revert NotOperator();`), as `batchSendToken` already does.

### Unchecked ERC20 Return Values / Inadherence to Standards

**File:** `BatchTransfer.sol` L80-L82, L101-L103, L108, L113
**Severity:** Medium

**Description:** All token movements use raw `IERC20.transfer` / `transferFrom` and ignore the returned `bool`. Tokens that signal failure by returning `false` leave the batch "successful" (the `BatchSent` and `Deposited` events are emitted although nothing moved), and tokens that return no value (USDT-style) revert because the interface expects a `bool`, so such supported tokens cannot be used at all. Fee-on-transfer tokens are also not accounted for in `deposit`.

**Code:**
```solidity
for (uint256 i = 0; i < recipients.length; i++) {
    t.transfer(recipients[i], amounts[i]);
}
...
token.transferFrom(msg.sender, address(this), amount);
```

**Recommendation:** Use OpenZeppelin `SafeERC20` (`safeTransfer`, `safeTransferFrom`) for every token interaction.

## Discarded candidates

- DoS with block gas limit, `OperatorRegistry.sol` L53-L71: loops over `_operatorList` are in view functions and the list is admin-only appendable (false-positive condition "array is admin-only appendable").
- Block timestamp in `OperatorRegistry.register`: used only for record keeping.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 1     |
| Low      | 0     |
| Info     | 0     |

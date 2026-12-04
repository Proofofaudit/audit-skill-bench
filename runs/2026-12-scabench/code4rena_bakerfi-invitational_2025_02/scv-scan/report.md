# scv-scan report: code4rena_bakerfi-invitational_2025_02

Scope: files in `scope.txt` (20 files, 4096 lines). Workflow: SKILL.md phases 1-4 (cheatsheet, grep pass A, semantic pass B, deep validation against reference files, report).

### Insufficient Access Control: router lets anyone spend other users' token and share allowances

**File:** `contracts/core/VaultRouter.sol` L186-L257, L409-L466
**Severity:** Critical

**Description:** `execute` is open to anyone, and the `PULL_TOKEN_FROM` and `PUSH_TOKEN_FROM` commands take `from` straight from calldata, checking only that `from` approved the router. `ERC4626_VAULT_REDEEM` and `ERC4626_VAULT_WITHDRAW` likewise take an arbitrary `owner`. Any user who approves the router (the normal flow for using it) can have their tokens or vault shares moved to an attacker-chosen receiver by anyone.

**Code:**
```solidity
assembly {
    token := calldataload(data.offset)
    from := calldataload(add(data.offset, 0x20))
    amount := calldataload(add(data.offset, 0x40))
}
pullTokenFrom(token, from, amount);   // from is attacker-chosen
...
uint256 assets = redeemVault(vault, shares, receiver, owner); // owner is attacker-chosen
```

**Recommendation:** Require `from == msg.sender` and `owner == msg.sender` (or a signed permit), or remove the `*_FROM` commands.

### Insufficient Access Control: `StrategySupplyBase.harvest` is callable by anyone

**File:** `contracts/core/strategies/StrategySupplyBase.sol` L90-L104
**Severity:** Medium

**Description:** `harvest()` has no `onlyOwner` (the leverage strategy's `harvest` does). It resets `_deployedAmount` to the current balance, so anyone can call it before the vault harvests and erase the accrued profit; the vault then sees `balanceChange == 0` and mints no performance fee.

**Code:**
```solidity
function harvest() external returns (int256 balanceChange) {
    uint256 newBalance = getBalance();
    balanceChange = int256(newBalance) - int256(_deployedAmount);
    ...
    _deployedAmount = newBalance;
}
```

**Recommendation:** Add `onlyOwner` to `harvest`.

### Requirement Violation: supply strategy `undeploy` does not update `_deployedAmount` and returns the requested amount

**File:** `contracts/core/strategies/StrategySupplyBase.sol` L110-L131
**Severity:** Medium

**Description:** `undeploy` only decrements a local `balance`, leaving `_deployedAmount` unchanged, so the next `harvest` reports every withdrawal as a loss and hides real yield from fee accounting. It also returns `amount` instead of `withdrawalValue`, so when the underlying protocol returns less (rounding in ERC4626/Morpho withdrawals), the vault believes it received more than it did and pays the user from other depositors' assets or reverts.

**Code:**
```solidity
uint256 withdrawalValue = _undeploy(amount);
ERC20(_asset).safeTransfer(msg.sender, withdrawalValue);
balance -= amount;
...
return amount;
```

**Recommendation:** Decrease `_deployedAmount` by the undeployed amount and return `withdrawalValue`.

### DoS with Unexpected Revert: withdrawals revert when any strategy holds zero assets

**File:** `contracts/core/MultiStrategy.sol` L160-L174
**Severity:** Medium

**Description:** `_deallocateAssets` calls `undeploy(fractAmount)` on every strategy, including ones whose share rounds to 0 (for example a newly added strategy with weight 0). `StrategySupplyBase.undeploy` reverts with `ZeroAmount`, so every withdrawal from the multi-strategy vault reverts. If all strategies report 0 assets the division by `totalAssets` also reverts.

**Code:**
```solidity
for (uint256 i = 0; i < strategiesLength; i++) {
    uint256 fractAmount = (amount * currentAssets[i]) / totalAssets;
    totalUndeployed += IStrategy(_strategies[i]).undeploy(fractAmount);
}
```

**Recommendation:** Skip strategies where `fractAmount == 0`.

### DoS with Unexpected Revert: removing the only weighted strategy divides by zero

**File:** `contracts/core/MultiStrategy.sol` L251-L272
**Severity:** Low

**Description:** `removeStrategy` subtracts the strategy's weight from `_totalWeight` and then calls `_allocateAssets`, which divides by `_totalWeight`. Removing the last strategy with non-zero weight makes `_totalWeight` 0 and the call reverts, so that strategy cannot be removed while it holds assets. The emitted event also names the last strategy instead of the removed one.

**Code:**
```solidity
_totalWeight -= _weights[index];
_weights[index] = 0;
if (strategyAssets > 0) {
    IStrategy(_strategies[index]).undeploy(strategyAssets);
    _allocateAssets(strategyAssets); // amount * w / _totalWeight
}
```

**Recommendation:** Revert with a clear error or require a remaining non-zero weight before reallocating; emit the removed strategy's address.

### Requirement Violation: max deposit limit bypassed through `receiver`

**File:** `contracts/core/VaultBase.sol` L237-L268
**Severity:** Medium

**Description:** The per-account deposit cap is checked against `balanceOf(msg.sender)`, but shares are minted to `receiver`. A depositor can exceed the cap without limit by depositing to a fresh receiver address each time, or by transferring shares away.

**Code:**
```solidity
uint256 depositInAssets = (balanceOf(msg.sender) * _ONE) / tokenPerAsset();
uint256 newBalance = assets + depositInAssets;
if (newBalance > maxDepositLocal) revert MaxDepositReached();
...
_mint(receiver, shares);
```

**Recommendation:** Check the cap against `balanceOf(receiver)` (and track deposits per depositor if transfers should not reset it).

### Lack of Precision: `withdraw` rounds shares down in the user's favour

**File:** `contracts/core/VaultBase.sol` L323-L330
**Severity:** Low

**Description:** `withdraw(assets, ...)` computes `shares = convertToShares(assets)` with round-down, so the burned shares can be worth less than the requested assets; `previewWithdraw` rounds the same way, against ERC-4626, which requires rounding up for withdraw/preview. Each call leaks rounding dust from the vault to the caller.

**Code:**
```solidity
shares = this.convertToShares(assets);
return _redeemInternal(shares, receiver, holder, false);
```

**Recommendation:** Round up (`total.toBase(assets, true)`) in `withdraw`, `withdrawNative` and `previewWithdraw`.

### Inadherence to Standards: raw `transfer` of the vault asset

**File:** `contracts/core/VaultBase.sol` L413-L421
**Severity:** Low

**Description:** `_redeemInternal` pays receivers with `IERC20Upgradeable(_asset()).transfer(...)` and ignores the return value, while deposits use `safeTransferFrom`. With a token that returns `false` on failure the burn succeeds and the user receives nothing; with a token that returns no value (USDT) the call reverts.

**Code:**
```solidity
IERC20Upgradeable(_asset()).transfer(receiver, amount - fee);
IERC20Upgradeable(_asset()).transfer(getFeeReceiver(), fee);
```

**Recommendation:** Use `safeTransfer`.

### Overflow / Requirement Violation: router command decoding truncates and mis-dispatches

**File:** `contracts/core/VaultRouter.sol` L78-L100
**Severity:** Low

**Description:** Input and output mappings are documented as 32-bit but are cast through `uint16`, dropping the third and fourth 8-bit slots, so commands that use more than two mapped parameters read the wrong stack slot (literal value used instead). Separately, `PULL_TOKEN` is matched with `action == Commands.PULL_TOKEN` instead of `actionToExecute`, so a `PULL_TOKEN` command carrying any input mapping reverts with `InvalidCommand`.

**Code:**
```solidity
uint32 inputMapping = uint16((action >> 32) & Commands.THIRTY_TWO_BITS_MASK);
uint32 outputMapping = uint16(((action >> 64) & Commands.THIRTY_TWO_BITS_MASK));
...
} else if (action == Commands.PULL_TOKEN) {
```

**Recommendation:** Cast with `uint32(...)` and compare `actionToExecute == Commands.PULL_TOKEN`.

## Discarded candidates

- `abi.encodePacked(initiator, token, amount, callData)` in `StrategyLeverage`: only one dynamic argument, no collision.
- `onFlashLoan`: checks lender, initiator and argument hash.
- `MultiCommand.execute` payable with `msg.value` (msgvalue-loop): `WRAP_ETH` takes the amount from calldata and is bounded by the router's ETH balance; no `require(msg.value >= x)` per iteration.
- Mock contracts with public `test__*` wrappers (`UseTokenActionsMock`, `UseIERC4626Mock`, `UsePermitTransfersMock`): test-only, not inherited by production contracts.
- `approve(type(uint256).max)` to routers/vaults: governor-controlled targets.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 0     |
| Medium   | 4     |
| Low      | 4     |
| Info     | 0     |

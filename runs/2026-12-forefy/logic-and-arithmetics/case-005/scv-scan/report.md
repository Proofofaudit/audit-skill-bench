# scv-scan report: logic-and-arithmetics case-005

Scope: `src/YieldVault.sol`, `src/VaultRegistry.sol`, `src/interfaces/IVault.sol` (pragma ^0.8.0).

### Insufficient Access Control: shares are not tracked per user, so anyone can redeem everything

**File:** `YieldVault.sol` L123-L143
**Severity:** Critical

**Description:** `deposit` only increases the global `totalShares`, and the vault has no per-user share balance. `redeem(shares)` never checks that the caller owns those shares. It lowers `totalShares` and pays out `shares * balance / totalShares`. Anyone, including an address that never deposited, can call `redeem(totalShares)` and take the whole vault.

**Code:**
```solidity
totalShares += shares;            // deposit: no owner recorded
...
assets = shares * asset.balanceOf(address(this)) / totalShares;   // redeem: no ownership check
totalShares -= shares;
```

**Recommendation:** Keep `balanceOf[user]` (ERC-4626/ERC20 shares), check it and decrease it in `redeem`.

### Share inflation (first depositor / donation) attack: price uses raw balanceOf

**File:** `YieldVault.sol` L123-L131, L149-L153
**Severity:** High

**Description:** `totalAssets` is `asset.balanceOf(this)`. The first depositor deposits 1 wei (1 share), then donates a large amount directly to the vault. Later deposits get `assets * 1 / hugeBalance`, which rounds down to 0 and reverts (`ZeroShares`). Deposits just above the threshold get 1 share and lose up to half their value to the attacker through rounding down.

**Recommendation:** Track assets internally, use virtual shares/assets (OpenZeppelin ERC4626 offset), or seed dead shares.

### Accumulated fees stay in the balance used for share pricing

**File:** `YieldVault.sol` L133-L143, L160-L165
**Severity:** Medium

**Description:** `redeem` records the fee in `accumulatedFees` but keeps the tokens in the vault, and the share price still counts them through `balanceOf`. Until `collectFees` runs, fees owed to the owner are paid out to redeeming users as share value. When the owner then collects, the remaining holders' assets drop. If shares have been redeemed against the fee tokens, `collectFees` can fail or take other users' principal. The last redeemer can also be unable to withdraw.

**Code:**
```solidity
assets = shares * asset.balanceOf(address(this)) / totalShares;
...
accumulatedFees += fee;
```

**Recommendation:** Price shares with `balanceOf - accumulatedFees` (or internal accounting).

### Unchecked fee-on-transfer / deposit ordering

**File:** `YieldVault.sol` L123-L131
**Severity:** Low

**Description:** Shares are minted for the nominal `assets` before the `transferFrom`, and the vault never checks how many tokens actually arrived. Fee-on-transfer tokens give the depositor more shares than the assets received, diluting other holders.

**Recommendation:** Measure the balance before and after the transfer, and mint shares for the received amount.

### VaultRegistry: deactivated vaults cannot be re-registered and getActiveVaults is unbounded

**File:** `VaultRegistry.sol` L36-L60
**Severity:** Informational

**Description:** `deactivateVault` leaves `isRegistered` true, so a vault can never be reactivated. `getActiveVaults` loops over all entries, but only in view calls, and only the owner can add entries.

**Recommendation:** Add a reactivation path if needed.

## Discarded candidates

- Reentrancy: `nonReentrant` on all user functions.
- Unchecked return values: token return values are checked.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 1     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 1     |

# scv-scan Audit Report

- **Audit ID:** 2024-02-althea-liquid-infrastructure
- **Entry:** scv-scan
- **Skill commit:** 114985581450cfed35c277831a065c6478e2c328
- **Configured model:** amazon-ergo
- **Attempt:** 1
- **Scope:** `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`
- **Build recipe:** case Dockerfile (clone-only); project Hardhat 2.19.2 configuration under `source/liquid-infrastructure`

## Summary

| Severity | Count |
|---|---:|
| Critical | 0 |
| High | 1 |
| Medium | 2 |
| Low | 1 |
| Informational | 0 |

The existing test suite passed (6 tests). Five targeted local PoC tests passed: two for holder-registry corruption, two for non-standard ERC20 integration, and one for duplicate managed-NFT entries.

## Findings

### 1. Duplicate holder entries corrupt distribution accounting and can block distributions

**Severity:** High  
**File:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol` L142-L145, L214-L231  
**Function:** `_beforeTokenTransfer`, `distribute`

**Description:** `_beforeTokenTransfer` treats a zero pre-transfer balance as proof that `to` is not already in `holders`. An approved holder can transfer zero tokens to an approved zero-balance address, which appends that address, and then transfer or mint a nonzero balance to it, appending it again. `distribute` pays every array entry `erc20EntitlementPerUnit[j] * balanceOf(recipient)`, so the same balance can be counted multiple times. With a normal ERC20 whose failed transfers revert, aggregate claims can exceed the contract balance and every `distribute` call reverts. `LastDistribution` then cannot advance, so minting and burning remain blocked after the minimum period. With a token that reports failure by returning `false` instead of reverting, distribution continues and a duplicated holder can be paid repeatedly at later holders' expense.

**Code:**
```solidity
bool exists = (this.balanceOf(to) != 0);
if (!exists) {
    holders.push(to);
}
```

```solidity
uint256 entitlement = erc20EntitlementPerUnit[j] *
    this.balanceOf(recipient);
if (toDistribute.transfer(recipient, entitlement)) {
    receipts[j] = entitlement;
}
```

**PoC/Test Status:** Confirmed. The first test in `poc.test.js` creates duplicate entries for an approved holder, then verifies that distribution repeatedly reverts with `ERC20: transfer amount exceeds balance` and that minting and burning revert with `must distribute before minting or burning`. Final result: 1 passing test in `poc.test.js`.

**Recommendation:** Track holder membership explicitly (for example, a holder-index mapping or enumerable set), handle zero-balance recipients consistently, and ensure each holder is paid at most once. Also consider isolating failed recipient transfers so they cannot halt the entire distribution.

### 2. Burns append the zero address to the holder array, enabling gas griefing

**Severity:** Medium  
**File:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol` L142-L145, L169-L178  
**Function:** `_beforeTokenTransfer`, `_afterTokenTransfer`

**Description:** On every burn, `to` is `address(0)`. Since `balanceOf(address(0))` is zero, the `_beforeTokenTransfer` membership check pushes the zero address into `holders`. `_afterTokenTransfer` only removes `from`, so these zero entries persist. A caller holding a nonzero dust balance can call `burn(0)` repeatedly during the mint/burn-enabled window, adding entries without reducing its balance. The growing array increases gas for distributions, mints, and full-balance exits. In particular, `distributeToAllHolders`, `mintAndDistribute`, and `burnAndDistribute` eventually exceed the block gas limit, and `_afterTokenTransfer` must scan the inflated array whenever a sender's balance becomes zero. Batched `distribute` calls reduce the impact but do not remove the underlying state-bloat and gas-griefing vector.

**Code:**
```solidity
if (from == address(0) || to == address(0)) {
    _beforeMintOrBurn();
}
bool exists = (this.balanceOf(to) != 0);
if (!exists) {
    holders.push(to); // pushes address(0) for burns, including burn(0)
}
```

**PoC/Test Status:** Confirmed. The second test in `poc.test.js` calls `burn(0)` twice and demonstrates that distribution now requires three one-recipient batches for one real holder plus two zero-address entries. Final result: included in the 2 passing tests in `poc.test.js`.

**Recommendation:** Never append `address(0)` during burns. Prefer an explicit holder set/mapping with correct removal, and make swap-and-pop removal recheck the index after moving the last element.

### 3. Raw `IERC20.transfer` integration breaks on non-standard ERC20s

**Severity:** Medium  
**Files:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol` L224; `liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol` L179-L180  
**Functions:** `distribute`, `_withdrawBalancesTo`

**Description:** Both contracts call `IERC20.transfer` directly rather than using `SafeERC20`. A token whose `transfer` returns no boolean (the USDT-style behavior) causes Solidity's return-data decoding to revert. In `LiquidInfrastructureERC20`, one such configured token prevents every distribution from completing; `LastDistribution` cannot advance and minting/burning become blocked after the minimum period. In `LiquidInfrastructureNFT`, the same behavior makes `_withdrawBalancesTo` revert, leaving that token's NFT balance without a withdrawal path; other tokens can still be withdrawn by omitting it from the array. Tokens that return `false` instead are treated as a zero receipt in `distribute`, while the NFT path reverts on `require(result)`.

**Code:**
```solidity
if (toDistribute.transfer(recipient, entitlement)) {
    receipts[j] = entitlement;
}
```

```solidity
bool result = IERC20(erc20).transfer(destination, balance);
require(result, "unsuccessful withdrawal");
```

**PoC/Test Status:** Confirmed with a temporary USDT-like test token. `nonstandard-token.test.js` verifies both that distribution cannot complete and that the NFT cannot withdraw the token. Final result: 2 passing tests. The temporary token source was removed from the audited project after the run; a copy is retained beside the PoC.

**Recommendation:** Use OpenZeppelin `SafeERC20.safeTransfer` for token transfers. For distribution, also consider per-recipient failure handling or a pull-payment design so one incompatible or reverting recipient cannot stop all payouts.

### 4. Duplicate managed-NFT entries can leave stale state that blocks withdrawals

**Severity:** Low (owner-configuration precondition)  
**File:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol` L394-L401, L421-L431  
**Functions:** `addManagedNFT`, `releaseManagedNFT`, `withdrawFromManagedNFTs`

**Description:** `addManagedNFT` does not reject duplicates, while `releaseManagedNFT` removes only the first matching array entry. Its subsequent `require(true, "unable to find released NFT in ManagedNFTs")` is a no-op, so it cannot detect a stale entry. If an NFT is added twice and then released, one entry remains after ownership has moved away from the ERC20 contract. A later `withdrawFromManagedNFTs` call reaches that stale entry and reverts when the NFT rejects the ERC20 contract as caller; `nextWithdrawal` cannot advance, blocking managed-NFT withdrawals. The owner cannot simply repeat `releaseManagedNFT` while no longer owning the NFT; recovery requires the current NFT owner to return it and the stale entry to be removed.

**Code:**
```solidity
ManagedNFTs.push(nftContract); // no duplicate check
```

```solidity
ManagedNFTs[i] = ManagedNFTs[ManagedNFTs.length - 1];
ManagedNFTs.pop();
break; // leaves any additional duplicate behind
...
require(true, "unable to find released NFT in ManagedNFTs");
```

**PoC/Test Status:** Confirmed. `managed-nft.test.js` adds the same NFT twice, releases it, observes one stale entry remain, and verifies that both `withdrawFromManagedNFTs` and a repeated release revert. Final result: 1 passing test.

**Recommendation:** Reject duplicate `ManagedNFTs` entries at insertion. On release, track whether the NFT was found, remove all matching entries or maintain an indexed set, and revert with a meaningful error if the NFT was not managed. Consider adding an explicit recovery path for stale entries.

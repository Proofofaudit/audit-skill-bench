# scv-scan report: autonomous-audit case-010

Scope: `src/NFTMinter.sol`, `src/MintPass.sol`, `src/interfaces/` (pragma ^0.8.0, OpenZeppelin v5 ERC721/ERC2981/ERC20/Ownable/MerkleProof).

### Insufficient Access Control: minter can burn any holder's passes

**File:** `MintPass.sol` L38-L44
**Severity:** Medium

**Description:** `burnFrom` calls `_burn(from, amount)` with no allowance check, so the minter can destroy passes that users bought for ETH. The owner can set any address as minter at any time with `setMinter`, so a compromised or malicious owner can wipe holders' paid balances. `mintTo` also lets the minter create unlimited passes for free, which dilutes paid passes.

**Code:**
```solidity
function burnFrom(address from, uint256 amount) external onlyMinter {
    _burn(from, amount);
}
```

**Recommendation:** Use `_spendAllowance(from, msg.sender, amount)` before burning, and cap or time-lock minter changes.

### Unit mismatch between purchase and mintTo/burnFrom

**File:** `MintPass.sol` L31-L44
**Severity:** Low

**Description:** `purchase(amount)` mints `amount * 1e18` units (whole passes with 18 decimals), while `mintTo` and `burnFrom` work in raw units. An integration that burns "1 pass" with `burnFrom(user, 1)` burns only 1 wei of a pass, and a minter that grants "1 pass" grants 1e-18 of one. Pass accounting between paid and granted passes is inconsistent.

**Recommendation:** Use one unit convention: either 0 decimals, or scale in `mintTo`/`burnFrom`.

### Wallet cap only counts addresses, so it is easy to bypass

**File:** `NFTMinter.sol` L138-L149
**Severity:** Low

**Description:** `MAX_PER_WALLET` is enforced through `mintedCount[msg.sender]`. One buyer can use several addresses, or contracts that mint and transfer the NFTs on, to mint far more than 5. During the whitelist phase the cap and price are the same as in the public sale, so the whitelist gives no real priority.

**Recommendation:** Accept this as a soft limit, or use signed per-user allowances.

### MintPass is not used by NFTMinter

**File:** `MintPass.sol`; `NFTMinter.sol` L124-L149
**Severity:** Informational

**Description:** `NFTMinter` never checks or burns `MintPass` tokens. Passes bought for 0.01 ETH give no minting right, and the ETH paid is only withdrawable by the owner.

**Recommendation:** Wire the pass into a mint path (burn a pass per mint) or remove it.

## Discarded candidates

- Reentrancy through `_safeMint` (`onERC721Received`): `mintedCount` and `totalMinted` are updated before the mint loop, so a re-entrant mint sees the updated counters.
- Merkle leaf `keccak256(abi.encodePacked(msg.sender))`: a 20-byte leaf cannot collide with a 64-byte internal node.
- Royalty bounds: OpenZeppelin `_setDefaultRoyalty` reverts above the denominator.
- `uint8(48 + value % 10)`: bounded.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 1     |
| Low      | 2     |
| Info     | 1     |

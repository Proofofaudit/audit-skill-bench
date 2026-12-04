# 🔐 contract-auditor — case-010

`MintPass.sol` · `NFTMinter.sol` · `interfaces/INFTMinter.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Sequential Ids And safeMint Callback Allow Rarity Sniping |
| 2 | Low | Per-Wallet Cap Bypassed With Multiple Addresses |
| 3 | Low | MintPass Minter Burns Holders' Passes Without Allowance |
| 4 | Info | Whitelist Has No Reserved Supply Or Separate Cap |
| 5 | Info | MintPass Is Never Used By NFTMinter |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| NFTMinter.sol | 8 / 8 | DFS by Agent 1 (NFT sale) |
| MintPass.sol | 6 / 6 | DFS by Agent 2 (mint pass) |

---

## [Medium] 1. Sequential Ids And safeMint Callback Allow Rarity Sniping

> `NFTMinter.reveal(baseURI)` (mint still open) → `Attacker.publicMint(1)`
>   → `_mintChecked()` → `_safeMint(attacker, startId)`
>     → `Attacker.onERC721Received()` → `revert` unless `startId` is rare → **attacker only keeps rare ids**

`NFTMinter._mintChecked` · guard: **none**

**Precondition** — owner reveals before the collection sells out (nothing prevents it), or traits are otherwise known per id

**Impact** — attacker collects the rarest tokens at mint price; honest minters receive the remaining common ones

**Description** — ids are assigned sequentially from `totalMinted` (L92-95) and `_safeMint` calls the receiver's `onERC721Received`, so a contract can inspect the id it is about to get (metadata already public after `reveal`, L65-70) and revert the whole mint when it is not rare, paying only gas.

**Assumptions** — requires reveal before sell-out; `reveal` does not check `totalMinted == MAX_SUPPLY` or close sales.

```diff
     function reveal(string calldata newBaseURI) external onlyOwner {
         if (revealed) revert AlreadyRevealed();
+        require(!publicSaleOpen && !whitelistSaleOpen, "close sale first");
```

---

## [Low] 2. Per-Wallet Cap Bypassed With Multiple Addresses

> `NFTMinter.publicMint(5)` from address 1..N
>   → `mintedCount[msg.sender] + amount <= MAX_PER_WALLET` → **cap per address only**

`NFTMinter._mintChecked` · guard: **MAX_PER_WALLET**

**Precondition** — public sale open

**Impact** — one actor mints any share of the supply by using fresh addresses (or minting, transferring and minting again does not help since the cap counts mints, but fresh addresses do)

**Description** — `mintedCount` (L89-91) is keyed by `msg.sender`, so the 5-per-wallet limit does not bound per-person minting in the public phase.

---

## [Low] 3. MintPass Minter Burns Holders' Passes Without Allowance

> `MintPass.burnFrom(victim, amount)`
>   → `_burn(victim, amount)` → **passes destroyed without consent**

`MintPass.burnFrom` · guard: **onlyMinter**

**Precondition** — minter key (owner-appointed) acts maliciously or is compromised

**Impact** — holders lose passes they bought for 0.01 ETH each; the minter can also mint unlimited passes via `mintTo` (L38-40), diluting buyers

**Description** — `burnFrom` (L42-44) skips `_spendAllowance`, so the minter can burn any balance.

---

## [Informational] 4. Whitelist Has No Reserved Supply Or Separate Cap

> `NFTMinter.publicMint()` / `whitelistMint()`
>   → shared `totalMinted` and `mintedCount` → **whitelist gets no guaranteed allocation**

`NFTMinter.whitelistMint` · guard: **whitelistSaleOpen**

**Precondition** — both phases open, or public opened first

**Impact** — whitelisted users pay the same `PRICE` and share the same supply and per-wallet cap as the public

**Description** — `whitelistMint` and `publicMint` both use `_mintChecked` (L76, L82) with no whitelist-specific limit or price.

---

## [Informational] 5. MintPass Is Never Used By NFTMinter

> `MintPass.purchase()` → passes minted
>   → (no link) → `NFTMinter` → **passes grant nothing**

`MintPass.purchase` · guard: **none**

**Precondition** — none (code concern)

**Impact** — users who buy passes receive no mint right or discount

**Description** — NFTMinter never references MintPass, and MintPass's `minter` is never set to NFTMinter.

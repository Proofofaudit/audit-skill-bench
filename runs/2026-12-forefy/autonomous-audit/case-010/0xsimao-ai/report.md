# Security Review — NFTMinter / MintPass

**Scope:** 2 files, 2 contracts (NFTMinter.sol, MintPass.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 1 Medium · 1 Low · 2 Info

`NFTMinter` is an ERC721 sale with a whitelist (merkle) phase and a public phase, a fixed `PRICE`, a `MAX_PER_WALLET` cap, a `MAX_SUPPLY` cap, ERC2981 royalties, and a reveal mechanism; the owner withdraws ETH proceeds. `MintPass` is a separate ERC20 "pass" that users buy at `PASS_PRICE` and that a designated `minter` can mint/burn. The value at stake is the ETH buyers pay; the NFT accounting totals are `totalMinted` and per-wallet `mintedCount`. This target has little pooled accounting, so the money map is short: the mint paths are guarded by exact-payment and cap checks, and the main question is whether the two contracts compose as intended.

## Systemic observations

`NFTMinter` and `MintPass` are never wired together — minting an NFT neither requires nor burns a pass — so the pass economy is disconnected from the sale.

## M-1. `MintPass` is never used by `NFTMinter`, so the pass has no function

**Description:**

`MintPass` exposes `setMinter`, `mintTo`, and `burnFrom` for a `minter`, implying passes should be consumed (burned) to mint NFTs. But `NFTMinter.whitelistMint`/`publicMint` never reference `MintPass`, never check a pass balance, and never burn one. Buyers who purchase passes at `PASS_PRICE` get no mint right from them, and the sale ignores them entirely. If passes were meant to gate or discount minting, that control is missing; as written, pass purchases are ETH collected for nothing redeemable.

**Recommended Mitigation:**

Wire `NFTMinter` to require/burn a `MintPass` on mint (set `NFTMinter` as the pass `minter` and call `burnFrom`), or remove `MintPass` if it is out of scope for the sale.

**Fix review:**

## L-1. `MintPass` unit mismatch between `purchase` and `mintTo`

**Description:**

`MintPass.purchase` mints `amount * 1e18` (MintPass.sol:35) — treating the pass as an 18-decimal token — while `mintTo` mints the raw `amount` (MintPass.sol:40). The two issuance paths use different scales, so a `minter`-granted pass and a purchased pass are not comparable units, which will corrupt any downstream "1 pass" accounting.

**Recommended Mitigation:**

Use a single consistent scale in both `purchase` and `mintTo`.

**Fix review:**

## I-1. `_safeMint` loop makes an external callback mid-mint

**Description:**

`_mintChecked` updates `mintedCount[msg.sender]` and `totalMinted` before the `_safeMint` loop (NFTMinter.sol:94-98), so the caps are already committed when `onERC721Received` fires — checks-effects-interactions is respected and a reentrant `publicMint`/`whitelistMint` still needs its own exact payment, so no free-mint path was found. Flagged only as a surface to keep guarded if the ordering ever changes.

**Recommended Mitigation:**

Keep state updates before `_safeMint`; optionally add a `nonReentrant` guard on the mint entrypoints.

**Fix review:**

## I-2. Whitelist leaf binds only the address, not an allocation

**Description:**

`whitelistMint` verifies `keccak256(abi.encodePacked(msg.sender))` (NFTMinter.sol:80), so the whitelist grants no per-user allocation beyond the shared `MAX_PER_WALLET`. This is acceptable if intended, but a whitelisted address has the same cap as the public cap, so the whitelist confers only early access, not a distinct quota.

**Recommended Mitigation:**

If per-user whitelist allocations are intended, bind the amount into the leaf and check it.

**Fix review:**

## Unverified leads

- `NFTMinter` — `MAX_PER_WALLET` is per-address and trivially bypassed with fresh addresses; standard for NFT mints and not treated as a finding.

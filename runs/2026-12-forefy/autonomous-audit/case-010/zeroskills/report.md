# ZeroSkills report: autonomous-audit case-010

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/NFTMinter.sol`, `src/MintPass.sol`, `src/interfaces/INFTMinter.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `totalMinted`, `mintedCount`, sale flags, ERC20/ERC721 balances. |
| symmetry-sniper | PASS | Pairs: `whitelistMint`/`publicMint` (two variants of one mint path), `MintPass.mintTo`/`burnFrom`, `MintPass.purchase`/(redeem in `NFTMinter`). |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

`_mintChecked` updates `mintedCount` and `totalMinted` before the `_safeMint` callbacks, so re-entry from `onERC721Received` sees updated caps; token ids stay unique. No memory copies, assembly or proxy.

## Findings

### [M-1] `MintPass` sells passes for ETH that `NFTMinter` never accepts or burns (symmetry-sniper, pair diff)

- Files: `MintPass.sol` lines 31-44 (`purchase`, `mintTo`, `burnFrom`); `NFTMinter.sol` lines 72-97
- `MintPass.purchase` takes `0.01 ether` per pass, and the minter-only `burnFrom` is the obvious redemption side. `NFTMinter` has no reference to `MintPass`: it never burns passes, never discounts or allows minting with them, and is not set as `minter`. Each mint path still charges the full `PRICE`.
- Impact: buyers pay ETH for passes with no on-chain use; the pass owner withdraws the ETH. The value promised by the pass is not delivered.
- Fix: add a pass-redemption mint path in `NFTMinter` that calls `burnFrom` and set it as minter.

### [L-1] `MintPass.purchase` mints `amount * 1e18` units while `mintTo`/`burnFrom` take raw units (symmetry-sniper, unit mismatch)

- File: `MintPass.sol`, lines 31-44
- One purchased pass is `1e18` units, but the minter's `mintTo`/`burnFrom` use raw amounts. An integration that burns `1` per pass burns 1e-18 of a pass, letting one purchase be redeemed 1e18 times.

### [L-2] Whitelist and public mints share one per-wallet cap and the same price

- File: `NFTMinter.sol`, lines 72-97, functions `whitelistMint`, `publicMint`, `_mintChecked`
- The whitelist path gives no price or allocation advantage, and a whitelisted user who minted in public has no whitelist allocation left. `MAX_PER_WALLET` is per address and is bypassed by minting from several addresses or by transferring NFTs out.

### [L-3] Emitted `startId` is wrong after re-entrant mints

- File: `NFTMinter.sol`, lines 76-83
- `startId` is computed as `totalMinted - amount` after `_mintChecked`. If the receiver re-enters during `_safeMint`, `totalMinted` has advanced and the event reports wrong ids for off-chain indexers.

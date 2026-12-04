# QuillShield BSA Audit — autonomous-audit case-010

Scope: `NFTMinter.sol`, `MintPass.sol`, `interfaces/INFTMinter.sol`
Layers used: semantic-guard, reentrancy (ERC721 `_safeMint` callback), input-arithmetic, state-invariant, external-call. Oracle, proxy, signature (Merkle only): N/A.

## Phase 1: Behavioral Decomposition

```
Contract: NFTMinter
Type: NFT (ERC721 + ERC2981 sale) -> ETE Yes, ACTE Yes, SITE Lite
States: closed / whitelist open / public open; unrevealed / revealed
Key Invariants:
  - totalMinted <= MAX_SUPPLY
  - mintedCount[user] <= MAX_PER_WALLET
  - every mint pays PRICE * amount
Privileged Roles: owner (sale phases, root, royalty, reveal, withdraw)
Value Entry/Exit Points: whitelistMint, publicMint (ETH in), withdraw (out)

Contract: MintPass
Type: Token (ERC20 pass) -> ETE Yes, ACTE Lite, SITE Lite
States: minter set / unset
Key Invariants: pass supply == passes bought (1e18 per pass) + minter mints
Privileged Roles: owner (minter, withdraw), minter (mintTo, burnFrom)
Value Entry/Exit Points: purchase (ETH in), withdraw (out)
```

## Reentrancy check
`_mintChecked` updates `mintedCount` and `totalMinted` before the `_safeMint` loop, so re-entry from `onERC721Received` sees updated counters (CEI respected). No finding.

## Findings

### [F-1] `MintPass.burnFrom` lets the minter burn any holder's passes without allowance
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: MintPass.sol#L42-L44, burnFrom()
Root Cause: `_burn(from, amount)` with no `_spendAllowance(from, msg.sender, amount)`; passes are bought with ETH, so a compromised or malicious minter destroys paid user assets.
Exploit: 1. Owner sets minter M. 2. M calls `burnFrom(victim, balanceOf(victim))`.
Impact: Users lose passes they paid 0.01 ETH each for.
Fix: require allowance, or only burn from `msg.sender`/during redemption.

### [F-2] Per-wallet cap is trivially bypassed with multiple addresses or by transferring NFTs out
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: NFTMinter.sol#L86-L97, _mintChecked()
Root Cause: `MAX_PER_WALLET` keys on `msg.sender`; in public sale any number of fresh EOAs/contracts can mint 5 each.
Impact: A single actor (bot) can mint the whole supply in the public phase.
Fix: accept the limitation, or gate public sale with signatures/allow-list.

### [F-3] MintPass units are inconsistent: `purchase` mints `amount * 1e18`, `mintTo` mints raw units; the pass is never used by NFTMinter
Severity: Low  |  Confidence: 20%
Location: MintPass.sol#L31-L40; NFTMinter.sol#L72-L97
Root Cause: Paid passes are 1e18 units each, minter-issued passes are whatever raw amount is given (likely 1 wei = 1e-18 pass). No NFTMinter path burns or checks a pass, so buyers pay ETH for a token with no on-chain utility.
Fix: use a single unit convention; integrate pass redemption in NFTMinter or document.

### [F-4] Royalty can be set to 100% and changed at any time
Severity: Low  |  Confidence: 15%
Location: NFTMinter.sol#L60-L63, setRoyalty()
Root Cause: Only ERC2981's `feeBps <= 10000` bound applies.
Fix: cap (e.g. 1000 bps).

### [F-5] Whitelist root can be replaced during an open whitelist sale; reveal is one-shot with no URI fix
Severity: Low  |  Confidence: 10%
Location: NFTMinter.sol#L46-L48 setWhitelistRoot(), #L65-L70 reveal()
Root Cause: No phase check on `setWhitelistRoot`; a wrong `baseURI` in `reveal` can never be corrected.
Fix: lock root while sale is open; allow URI updates until frozen.

### [F-6] Zero-amount `purchase` accepted in MintPass
Severity: Info  |  Confidence: 10%
Location: MintPass.sol#L31-L36
Fix: `require(amount > 0)`.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Minter burns any user's passes | Medium |
| F-2 | Per-wallet cap bypass | Medium |
| F-3 | Pass unit mismatch / unused pass | Low |
| F-4 | Uncapped royalty | Low |
| F-5 | Root change mid-sale / one-shot reveal | Low |
| F-6 | Zero purchase | Info |

No Critical/High findings, so no PoC generated (per skill rules).

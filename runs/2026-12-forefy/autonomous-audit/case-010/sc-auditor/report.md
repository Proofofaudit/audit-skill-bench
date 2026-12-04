# Security Audit Report: forefy autonomous-audit case-010 (NFTMinter, MintPass)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (NFTMinter.sol, MintPass.sol, interfaces/)`.

Summary: 2 proved, 1 confirmed (unproven), 0 detected candidates, 1 design tradeoffs, 2 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [LOW] Re-entrancy through _safeMint's onERC721Received makes mint events report wrong start token ids  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** reentrancy | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/NFTMinter.sol` lines 72-97, `whitelistMint, publicMint, _mintChecked`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

_mintChecked calls _safeMint in a loop, which calls onERC721Received on contract recipients; there is no nonReentrant. The state (mintedCount, totalMinted) is updated before the loop, so caps hold, but whitelistMint/publicMint emit startId = totalMinted - amount after the nested mint changed totalMinted. Off-chain indexers and reveal/allocation logic reading events get the wrong ids.

**Impact:** Incorrect event data; no direct fund loss.

**Exploit sketch:**

1. Contract publicMint(2)
1. In onERC721Received publicMint(3)
1. Outer event reports startId 3 for ids 0-1

Numeric example: test_exploit_HS001.

**Remediation:** Emit the startId captured before minting and add nonReentrant.

### [LOW] MintPass uses inconsistent units: purchase mints amount*1e18 per pass while mintTo and burnFrom operate on raw units  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/MintPass.sol` lines 31-44, `purchase, mintTo, burnFrom`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

purchase(amount) mints amount * 1e18 tokens (one pass = 1e18 units) but mintTo(to, amount) and burnFrom(from, amount) mint/burn `amount` raw units. A minter integration that mints or burns 'one pass' with amount = 1 handles 1 wei, so passes are mis-credited or a burn of one pass barely changes the balance (a holder can redeem many times).

**Impact:** Pass accounting off by 1e18 depending on caller convention.

**Exploit sketch:**

1. purchase(1) -> 1e18
1. mintTo(u, 1) -> 1 wei

Numeric example: test_exploit_HS002.

**Remediation:** Use one unit convention across all functions.

## 2. Confirmed (Unproven)

### [LOW] MintPass is not wired into NFTMinter, and its minter can burn any holder's passes without allowance  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** access_control | **Proof:** none
- **Location:** `src/MintPass.sol` lines 38-44, `mintTo, burnFrom`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

NFTMinter never checks or burns MintPass; buying passes grants nothing on-chain. burnFrom lets the minter burn from any address without approval, so a compromised or misconfigured minter destroys user passes they paid for. Pass ETH goes only to the owner.

**Impact:** Users pay for passes with no enforced utility; passes can be burned unilaterally.

**Remediation:** Integrate pass redemption in NFTMinter and require allowance in burnFrom.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### [LOW] Per-wallet mint cap is per address and trivially bypassed with multiple addresses  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** design_tradeoff | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/NFTMinter.sol` lines 86-91, `_mintChecked`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

mintedCount is keyed by msg.sender; one actor with N addresses mints 5N tokens in the public phase. Whitelist mints share the same counter, so whitelisted users have no reserved quota.

**Impact:** Fair-distribution cap is not enforced.

**Exploit sketch:**

1. 4 fresh addresses each publicMint(5)

Numeric example: 20 minted by one actor (test_exploit_HS003).

**Remediation:** Accept as design or use signatures/allowlists per person.

## 5. Discarded

### [MEDIUM] Re-entrant mint exceeding supply or wallet cap  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/NFTMinter.sol` lines 86-97, `_mintChecked`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Nested mint during the _safeMint callback could exceed caps.

**Dismissal reason:** mintedCount and totalMinted are updated before the loop; nested calls see updated values (shown by HS-001 PoC: ids distinct, caps enforced).

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

### [LOW] abi.encodePacked collision in tokenURI  (HS-005)

- **Status:** discarded | **Confidence:** Possible | **Category:** other | **Proof:** none
- **Location:** `src/NFTMinter.sol` lines 99-103, `tokenURI`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Slither encode-packed-collision.

**Dismissal reason:** Output is a display string, not hashed or used as a key; no collision impact.

DA chain reasoning: ATTACK: Static false positive. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `encode-packed-collision` in tokenURI (abi.encodePacked of baseURI and id string): false positive, the result is only a URI string, not hashed. Low `reentrancy-events` x3 (events after _safeMint): confirmed as wrong event data (HS-001). Informational low-level-calls/pragma/naming. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `NFTMinter` (src/NFTMinter.sol): ERC721 collection (max 10,000, 5 per wallet, 0.05 ETH) with Merkle whitelist and public phases, delayed reveal and ERC2981 royalties.
- `MintPass` (src/MintPass.sol): ERC20 pass sold at 0.01 ETH per pass, with a minter role that can mint and burn.

**Key invariants:**

- INV-001: totalMinted <= MAX_SUPPLY and each wallet mints <= MAX_PER_WALLET.
- INV-002: Each NFT is paid at PRICE.
- INV-003: Mint events report the correct token id range.
- INV-004: One MintPass = 1e18 units consistently.

**Trust assumptions:**

- owner honest
- minters/buyers untrusted, may be contracts

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | callback_liveness | medium | _safeMint onERC721Received allows re-entry into publicMint/whitelistMint |
| HS-002 | semantic_consistency | medium | MintPass units: purchase mints amount*1e18 while mintTo/burnFrom take raw units |
| HS-003 | economic_differential | low | MAX_PER_WALLET counted per address; sybil bypass |
| HS-004 | accounting_entitlement | low | MintPass is not integrated with NFTMinter; minter can burn any holder's passes |
| HS-005 | token_oracle_statefulness | low | encode-packed collision in tokenURI |
| HS-006 | adversarial_deep | low | Re-entrant mint exceeding supply or wallet cap |

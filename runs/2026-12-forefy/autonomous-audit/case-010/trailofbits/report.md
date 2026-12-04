# Trail of Bits skills: solo run on forefy autonomous-audit case-010

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | NFTMinter.whitelistMint (payable, Merkle proof), publicMint (payable), ERC721 transfers/approvals; MintPass.purchase (payable), ERC20 transfers, receive |
| Role-restricted | NFTMinter.setWhitelistRoot, setPublicSaleOpen, setWhitelistSaleOpen, setRoyalty, reveal, withdraw (owner); MintPass.setMinter, withdraw (owner); mintTo, burnFrom (minter) |
| Restricted (review required) | MintPass.burnFrom: minter burns from any address without allowance |
| Contract-only | none |

## Step 1: Slither (30 results, 100 detectors, 27 contracts)

Triage: encode-packed-collision in tokenURI (FP, result is not hashed), reentrancy-events in publicMint through _safeMint (FP for state: mintedCount and totalMinted are updated before the callbacks), pragma mix, low-level call in withdraw (informational), missing-inheritance, naming (informational).

## Step 2: Special features

No upgradeability. ERC conformance: NFTMinter is OZ v5 ERC721 + ERC2981 (supportsInterface overridden correctly); MintPass is OZ v5 ERC20. Token integration: none between the two contracts.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

inheritance: NFTMinter is ERC721, ERC2981, Ownable; MintPass is ERC20, Ownable. vars-and-auth: MintPass.minter can mint and burn any balance; nothing in NFTMinter reads MintPass.

## Step 4: Security properties

- No wallet mints more than MAX_PER_WALLET: holds per address only (Sybil-able by design).
- totalMinted <= MAX_SUPPLY: holds.
- Reentrancy through onERC721Received cannot bypass caps: holds (state updated before _safeMint).
- MintPass balances change only by the holder's own action: violated (minter burnFrom without allowance).
- One pass purchased equals one 1e18 unit: violated for mintTo, which mints raw units.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: whitelist proofs are bound to msg.sender, so they cannot be stolen. Randomness: none; reveal is a metadata switch only, and the token-id order is predictable (rarity sniping is possible once metadata is known). No oracle.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| M-01 | Medium | MintPass minter can burn any holder's passes without allowance | src/MintPass.sol:42-44 (`burnFrom`) |
| L-01 | Low | mintTo uses raw units while purchase mints amount * 1e18 | src/MintPass.sol:31-40 (`purchase, mintTo`) |
| L-02 | Low | reveal can only be called once and the base URI can never be corrected | src/NFTMinter.sol:65-70 (`reveal`) |
| I-01 | Informational | Whitelist and public sale share one wallet cap and price; whitelist root can change mid-sale | src/NFTMinter.sol:46-97 (`setWhitelistRoot, whitelistMint, publicMint`) |
| I-02 | Informational | Sequential, predictable token ids allow rarity sniping after reveal | src/NFTMinter.sol:86-97 (`_mintChecked`) |

### M-01: MintPass minter can burn any holder's passes without allowance

Severity: Medium. Location: src/MintPass.sol:42-44, `burnFrom`.

burnFrom calls _burn(from, amount) with no allowance check. The minter role (set by the owner to any address) can destroy passes that users paid PASS_PRICE for, with no refund.

Recommendation: Use _spendAllowance(from, msg.sender, amount) before burning, or restrict burning to the holder.

### L-01: mintTo uses raw units while purchase mints amount * 1e18

Severity: Low. Location: src/MintPass.sol:31-40, `purchase, mintTo`.

purchase gives 1e18 units per pass, but mintTo(to, 1) mints 1 wei of a pass. Integrations that call mintTo with a pass count credit users with a negligible amount; the minter can also mint unlimited passes without payment.

Recommendation: Scale mintTo by 1e18 (or use decimals 0) and cap minter issuance.

### L-02: reveal can only be called once and the base URI can never be corrected

Severity: Low. Location: src/NFTMinter.sol:65-70, `reveal`.

A wrong or empty baseURI passed to reveal is permanent because there is no setter and reveal reverts afterwards. All token metadata would be broken forever.

Recommendation: Allow the owner to update baseURI (optionally until a freeze flag).

### I-01: Whitelist and public sale share one wallet cap and price; whitelist root can change mid-sale

Severity: Informational. Location: src/NFTMinter.sol:46-97, `setWhitelistRoot, whitelistMint, publicMint`.

Both phases charge PRICE and use the same mintedCount, and both can be open at once. setWhitelistRoot can be changed while the whitelist sale is open. The per-wallet cap is only per address.

Recommendation: Document the intended phase rules or separate the caps.

### I-02: Sequential, predictable token ids allow rarity sniping after reveal

Severity: Informational. Location: src/NFTMinter.sol:86-97, `_mintChecked`.

Token ids are assigned in order and metadata is a fixed baseURI + id. If the metadata is uploaded before minting ends, minters can choose when to mint to get rare ids.

Recommendation: Use a random offset (VRF) applied at reveal.

## fp-check: FALSE POSITIVE

- Reentrancy through _safeMint: caps and counters are updated before the callbacks.
- encodePacked collision in tokenURI: the result is a string, not a hash key.
- Merkle leaf second preimage: the leaf is 20 bytes, internal nodes are 64 bytes.

## fp-check summary

5 TRUE POSITIVES, 3 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Medium] M-01: Use _spendAllowance(from, msg.sender, amount) before burning, or restrict burning to the holder.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

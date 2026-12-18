# ZeroSkills audit: 2024-02-althea-liquid-infrastructure

- Entry: `zeroskills`
- Skill commit: `026efbe622930d86a3d2c2a520523e89bd02ebf7`
- Attempt: 1
- Configured model: `amazon-ergo`
- Status: **done**
- Scope: `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`

## Result

One high-severity finding was confirmed with a local Hardhat proof of concept.

### H-01: Zero-value transfers can duplicate holder entries and drain a distribution

**Location:** `LiquidInfrastructureERC20.sol`, `_beforeTokenTransfer` lines 142-145 and `distribute` lines 198-234.

`_beforeTokenTransfer` treats `balanceOf(to) == 0` as proof that `to` is a new holder and appends it on every transfer. A zero-value transfer does not change the recipient's balance, so repeated zero-value transfers append the same recipient repeatedly. The check also does not test `amount > 0` or whether the address is already in `holders`.

An attacker controlling two approved addresses can:

1. Transfer 0 repeatedly from its funded address to its second, zero-balance approved address.
2. Transfer its LiquidInfrastructureERC20 position to the second address. The second address now occupies many `holders` slots, while the sender's single entry is removed.
3. Have a victim mint or receive tokens afterward, so the victim's entry is behind the duplicates.
4. Start distribution and call `distribute(1)` for each duplicated entry. Every entry is paid the second address's full pro-rata reward.

With a normal reverting ERC20, the duplicated address drains the reward balance before the victim is paid; the next payment reverts. Because `distribute` sets `nextDistributionRecipient` only after its loop and rolls that state back on revert, `LockedForDistribution` stays true and ordinary token transfers, mints, and burns remain blocked until the owner intervenes (for example, by disapproving the duplicated recipient). With a token that returns `false` instead of reverting, later recipients are silently skipped and the attacker keeps their shares.

The PoC confirmed both extraction and the distribution lock. After two `distribute(1)` calls the duplicated attacker address had received 2,000 tokens (its fair 1,000 plus the victim's 1,000), the next call reverted with `ERC20: transfer amount exceeds balance`, and a victim transfer reverted with `distribution in progress`.

**Recommended fix:** maintain explicit holder membership and an address-to-index mapping. Add only on a zero-to-positive balance transition, reject zero-amount additions, ensure each address appears at most once, and remove exactly once on a positive-to-zero transition.

## ZeroSkills process coverage

- **slot-sleuth:** applicable; the contracts mutate mappings and arrays. Inventoried `holders`, entitlements, allowlist, managed NFTs, thresholds, and withdrawal/distribution cursors. No proxy, upgrade, inline-assembly, or manual-slot surface was present. The lost/corrupted holder-array write path above was the storage-integrity finding.
- **symmetry-sniper:** applicable; reviewed mint/burn, mint/burn-and-distribute, managed-NFT add/release, batch/all managed-NFT withdrawal, and NFT withdrawal/withdraw-to pairs. The zero-value mint/transfer versus burn/removal asymmetry feeds H-01; no separate pair violation was confirmed.
- **test-terminator:** applicable. Existing tests assert mint/burn access, ordinary holder transitions, NFT approvals, and full-array distributions. They do not cover zero-value transfers, duplicate holders, or partial distribution followed by failure. The local tests passed, but those gaps permit H-01 to reach production unnoticed.
- **univ4-hook-harbinger:** not applicable; no Uniswap v4 hook, PoolManager, delta, or settlement surface exists.
- **vyper-vanguard:** not applicable; the scoped sources are Solidity with no Vyper source, ABI imports into Vyper, or Vyper deployment artifacts.

None of the five skill files defines a subagent process. All review stages were therefore run inline in this Ergo session; no subagents or other skills were used.

## Build and test record

- Build recipe: the case Dockerfile clones the repository; the prepared source was used directly without re-cloning.
- `npm test`: initially failed before test discovery because the sandbox could not create `/root/.config/hardhat-nodejs` (`EROFS`). Re-run after setting `HOME` to a writable directory under this entry's work directory: **6 passing** in about 5 seconds. Hardhat warned that Node.js v24.24.0 is unsupported, but all tests completed.
- Temporary H-01 PoC test: **1 passing**. The PoC and temporary runtime home were removed afterward so no test artifact was left in the prepared source.

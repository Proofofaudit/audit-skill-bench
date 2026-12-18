# Security Review — Althea Liquid Infrastructure

**Scope:** 3 files, 3 contracts
**Method:** accounting-first review across 12 attack lenses
**Findings:** 2 High · 5 Medium · 1 Low · 0 Info

Holders provide capital for an allowlisted ERC20 whose supply represents claims on revenue produced by managed Liquid Infrastructure NFTs. Revenue ERC20s move from the NFTs into `LiquidInfrastructureERC20`, which snapshots an entitlement per token unit and pushes payments to the registered holder set; there is no lending, collateral, liquidation, or principal-redemption path. The two dominant accounting risks are the per-unit entitlement calculation and the holder registry, which infers membership from a zero balance rather than tracking membership explicitly. Token integration also matters: the code assumes every revenue token returns a boolean from `transfer` and never reverts for an individual recipient. All eight findings were exercised with local Hardhat tests; the project's six existing tests also pass.

**Systemic observations:** The same missing holder-membership invariant appears in both transfer hooks: insertion can duplicate or register address zero, while cleanup skips entries moved by swap-and-pop. Raw `IERC20.transfer` calls at both token-transfer sites also repeat the same boolean-return assumption.

## H-1. `_beginDistribution` truncates revenue per unit before multiplying, permanently stranding holder revenue

**Description:**

[LiquidInfrastructureERC20.sol:275](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L275) computes `balance / supply`, and [line 222-223](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L222-L223) later multiplies that quotient by each holder's balance. The first division truncates the fraction that should belong to holders. With supply `3e18` and revenue `10e18`, the stored rate is `3`, three holders receive `9e18` instead of `10e18`, and the remaining `1e18` produces rate `0` in the next epoch. With `1000e6` USDC against `3e18` raw share units, the first rate is already `0`, so the entire distribution is stuck. This occurs without an attacker whenever `balance % supply != 0`, and the residual has no rescue path.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`truncates revenue per unit before multiplying and strands residuals`).

**Recommended Mitigation:**

Snapshot each distributable token balance and total supply, then compute each recipient's claim with full-precision multiply-before-divide, e.g. `Math.mulDiv(snapshotBalance, holderBalance, snapshotSupply)`, rather than storing a truncated quotient.

**Fix review:**

## H-2. `_beforeTokenTransfer` registers the same zero-balance recipient repeatedly, letting duplicate holders overdraw distributions

**Description:**

[LiquidInfrastructureERC20.sol:144](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L144) appends `to` whenever its current balance is zero, without checking existing membership or requiring a nonzero transfer. Any EOA can call `transfer(0, B)` repeatedly for an approved zero-balance `B`; when `B` receives tokens it is appended again. Each entry receives the full balance-based entitlement in `distribute`. In the tested sequence, registry `[B, B, B, Carol]` has B holding `0.25e18`, Carol holding `0.75e18`, and revenue `1e18`; three one-recipient calls pay B `0.75e18`, leaving only `0.25e18` for Carol's `0.75e18` claim. A reverting token then strands the cursor, while a false-returning token completes with Carol unpaid. Later holders are the direct victims, and owner intervention cannot recover B's excess.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`pays duplicate holder entries...`, `lets duplicate entries drain a false-returning ERC20 distribution`).

**Recommended Mitigation:**

Maintain an explicit `isHolder` mapping. Append only a valid nonzero recipient whose membership flag is false, set it on insertion, and clear it on full exit; do not use the current token balance as a uniqueness test.

**Fix review:**

## M-1. Zero-value burns append `address(0)` to `holders`, enabling a permanent registry denial of service

**Description:**

Because `address(0)` always has zero balance, every burn reaches [line 144](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L144) and appends it; post-transfer cleanup only removes a zero-balance sender, never the zero recipient. While minting/burning is enabled, a zero-balance EOA can call `burn(0)` to append entries without holding or spending tokens. An approved helper with a nonzero balance can do so without the growing cleanup scan. At 10,001 entries the local test's `mint` estimate ran out of gas: minting and exact full-holder exits scan the whole registry, and the only zero-entry cleanup is itself a mint. Partial transfers can leave dust to avoid the scan, but core issuance and exact exits remain broken and every batched distribution must traverse the attacker-sized registry.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`lets any zero-balance caller append zero entries and grows mint gas`); registry length `101 -> mint gas 443661`, length `10001 -> out of gas`.

**Recommended Mitigation:**

Skip holder insertion when `to == address(0)`; a burn must only remove a fully exiting sender. Existing zero entries require a one-time migration or cleanup because ordinary mint cleanup cannot scale to a poisoned registry.

**Fix review:**

## M-2. `_afterTokenTransfer` skips swapped entries, leaving ghost holders and incomplete zero cleanup

**Description:**

At [LiquidInfrastructureERC20.sol:174-175](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L174-L175), removal replaces slot `i` with the last entry and pops it, but the loop then increments `i` without inspecting the replacement. If the replacement is also `from`, it survives. With three B entries, a full exit removes two and leaves one zero-balance ghost; when B re-enters, the insertion hook appends B again and restores the duplicate-payment condition. The same skip leaves roughly half the zero entries during a mint's `from == address(0)` cleanup, making the zero-entry DoS harder to reverse.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`leaves a ghost holder after full exit and recreates a duplicate on re-entry`).

**Recommended Mitigation:**

Iterate removals backwards, or revisit the swapped-in slot before incrementing. Combine this with the membership mapping from H-2 so full exit clears the address's membership exactly once.

**Fix review:**

## M-3. NFT `_withdrawBalancesTo` assumes a boolean ERC20 return, locking USDT withdrawals

**Description:**

[LiquidInfrastructureNFT.sol:179](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol#L179) assigns `IERC20.transfer` to a `bool`. Tether USDT on Ethereum performs the transfer but returns no boolean, so Solidity's return-data decoder reverts and rolls the transfer back. A managed NFT holding USDT cannot be swept by `withdrawFromManagedNFTs`, and the cursor cannot pass that NFT; releasing the NFT does not fix the same raw call in `withdrawBalances`. Other no-return ERC20s have the same failure. The impact is conditional on configuring such a token, but the USDT itself is not recoverable through the provided paths.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`reverts NFT withdrawal and distribution for a no-return ERC20`) with a no-return ERC20 mock.

**Recommended Mitigation:**

Use OpenZeppelin `SafeERC20.safeTransfer`, which supports non-standard tokens that return no data while still reverting on an explicit false result.

**Fix review:**

## M-4. `distribute` assumes a boolean ERC20 return, making USDT revenue undistributable

**Description:**

[LiquidInfrastructureERC20.sol:224](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L224) calls `toDistribute.transfer(recipient, entitlement)` through the boolean-returning `IERC20` interface. With USDT on Ethereum, the first recipient reverts during return-data decoding, leaving `LockedForDistribution` set after any earlier successful batch. The owner can abandon the epoch by changing the token configuration, but there is no provided alternative that transfers the contract's USDT to holders, so that revenue remains undistributable.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`reverts NFT withdrawal and distribution for a no-return ERC20`) with a no-return ERC20 mock.

**Recommended Mitigation:**

Use `SafeERC20.safeTransfer` for distributable-token payouts.

**Fix review:**

## M-5. One USDC-blacklisted recipient freezes `distribute` until owner intervention

**Description:**

[LiquidInfrastructureERC20.sol:224](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L224) performs each recipient transfer without isolating failures. If Circle blacklists a registered holder, USDC reverts that recipient's transfer and every retry stops at the same cursor; if earlier recipients were already processed, the distribution lock remains active and holder transfers, mints, and burns are frozen. In the local test, Alice is paid first, blacklisted Bob reverts the next batch, and owner disapproval of Bob is required before the cursor can advance. Bob loses that epoch's entitlement, while the owner has a recovery path, so this is a bounded integration DoS rather than permanent insolvency.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`freezes a USDC-like blacklist recipient until owner disapproval`) with a blacklistable ERC20 mock.

**Recommended Mitigation:**

Wrap recipient transfers in `try/catch`, record or escrow failed entitlements for a later safe claim, and advance the cursor instead of reverting the entire epoch.

**Fix review:**

## L-1. Permissionless epoch start can front-run NFT collection and delay revenue by one period

**Description:**

`withdrawFromManagedNFTs` and `distribute` are separate permissionless transactions, and [LiquidInfrastructureERC20.sol:275](../../../prepared/2024-02-althea-liquid-infrastructure/source/liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol#L275) snapshots only revenue already held by the ERC20 contract. Once `MinDistributionPeriod` has elapsed, an attacker can start and finish an epoch immediately before the manager's collection transaction; the collected revenue then misses the snapshot and waits for the next period. The local test confirms the holder is unpaid until another full period elapses. There is no theft, and proactive collection before the boundary avoids the issue, so impact is bounded delay rather than loss of principal.

**PoC/test:** PASS — `poc/0xsimao-poc.ts` (`lets a caller start an epoch before NFT collection and delay that revenue`).

**Recommended Mitigation:**

Provide an owner/keeper `collectAndDistribute` path that withdraws managed NFT revenue and starts the distribution atomically, or document and operationally enforce collection before the epoch boundary.

**Fix review:**

## Unverified leads

None. The epoch-ordering lead was promoted to L-1 after its full path was exercised locally.
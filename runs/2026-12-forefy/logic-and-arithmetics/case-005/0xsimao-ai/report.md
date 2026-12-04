# Security Review — YieldVault / VaultRegistry

**Scope:** 3 files, 2 contracts (YieldVault.sol, VaultRegistry.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 1 Low · 1 Info

`YieldVault` is an ERC4626-style share vault: depositors mint shares for `asset`, redeem shares for a pro-rata slice of the vault's asset balance minus a 0.1% fee accrued to the owner. `VaultRegistry` is an owner-curated list of vaults. Share price is `balanceOf(vault) / totalShares`. Tracked totals: `totalShares`, `accumulatedFees`. The party left short is a later depositor whose shares round down, or a redeemer whose backing is diluted by fee bookkeeping.

## Systemic observations

Share price is derived from live `balanceOf` with no virtual-share offset, and `accumulatedFees` sits inside that same balance.

## H-1. First-depositor / donation inflation attack

**Description:**

`deposit` mints `shares = supply == 0 ? assets : assets * supply / totalAssets` where `totalAssets = asset.balanceOf(address(this))` (YieldVault.sol:88-90), with no `MINIMUM_LIQUIDITY` burn and no virtual-share/asset offset. The first depositor mints 1 share for 1 wei, then donates a large amount of `asset` directly to the vault, inflating `balanceOf`. A subsequent depositor's `shares = assets * 1 / balanceOf` rounds down to 0 (reverting `ZeroShares`) unless they deposit more than the donated amount, and when they deposit just above it they are minted far fewer shares than their fair share, leaving their assets claimable by the attacker's single share.

Attack path: 1. Attacker deposits 1 wei → `totalShares = 1`. 2. Attacker transfers 10 ether of `asset` to the vault. 3. Victim deposits 10 ether → `shares = 10e18 * 1 / 10e18 = 1` (or 0 for less), so the attacker (holding 1 of 2 shares) redeems ~half the victim's deposit.

Impact: theft from later depositors. High.

**Recommended Mitigation:**

Seed the vault with a burned `MINIMUM_LIQUIDITY`, or use OpenZeppelin ERC4626's virtual-shares/offset so `balanceOf` cannot be inflated against a dust supply.

**Fix review:**

## M-1. `accumulatedFees` is part of the share-pricing balance and dilutes redeemers on collection

**Description:**

`redeem` computes `assets = shares * asset.balanceOf(address(this)) / totalShares` (YieldVault.sol:99) using the full balance, which still includes `accumulatedFees` that are earmarked for the owner. So redeemers price their shares against assets that are not really theirs, and when `collectFees` later removes `accumulatedFees` from the balance (YieldVault.sol:120), the remaining shareholders' per-share backing drops. Fees are effectively double-counted until collected.

**Recommended Mitigation:**

Exclude `accumulatedFees` from the pricing balance (price against `balanceOf - accumulatedFees`), or move fees out of the vault at accrual time.

**Fix review:**

## L-1. Division by zero when `totalShares > 0` and the balance is empty

**Description:**

`deposit` (`assets * supply / totalAssets`) and `convertToShares` divide by `balanceOf` (YieldVault.sol:90, 110). If the vault's asset balance reaches 0 while `totalShares > 0` (e.g. after fee collection or an external drain), these revert with a division error, bricking further deposits until assets return.

**Recommended Mitigation:**

Guard the zero-balance case explicitly.

**Fix review:**

## I-1. `VaultRegistry` is decorative and its active-list view is unbounded

**Description:**

`VaultRegistry` never interacts with vault funds and `getActiveVaults` loops over every entry ever registered (deactivation only flips a flag). View-only, no funds at risk.

**Recommended Mitigation:**

Prune or paginate if on-chain consumers rely on the list.

**Fix review:**

## Unverified leads

- `YieldVault.redeem` — rounding of `assets` and `fee` both truncate down; no looped extraction path was established, but worth a direct round-trip check once the inflation fix lands.

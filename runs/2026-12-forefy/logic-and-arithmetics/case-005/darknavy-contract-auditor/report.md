# 🔐 contract-auditor — case-005

`VaultRegistry.sol` · `YieldVault.sol` · `interfaces/IVault.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Vault Tracks No Per-User Shares, Anyone Redeems Everything |
| 2 | Medium | First Depositor Can Inflate Share Price By Donation |
| 3 | Medium | Uncollected Fees Are Counted In Share Price And Paid To Redeemers |
| 4 | Info | Deactivated Vault Cannot Be Reactivated Or Re-Registered |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| YieldVault.sol | 4 / 4 | DFS by Agent 1 (vault) |
| VaultRegistry.sol | 2 / 2 | DFS by Agent 2 (registry) |

---

## [Critical] 1. Vault Tracks No Per-User Shares, Anyone Redeems Everything

> `YieldVault.redeem(totalShares)` (caller never deposited)
>   → `assets = shares * balanceOf(this) / totalShares`
>     → `asset.transfer(msg.sender, assets)` → **all depositors' assets stolen**

`YieldVault.redeem` · guard: **nonReentrant, whenNotPaused**

**Precondition** — any EOA; vault holds deposits

**Impact** — 99.9% of the vault balance is transferred to the attacker in one call; depositors lose everything

**Description** — `deposit` only increments `totalShares` (L63) and `redeem` only decrements it (L75); no `balanceOf`/share mapping exists, so `redeem` never checks that the caller owns the shares it burns.

**Assumptions** — none.

```diff
+    mapping(address => uint256) public sharesOf;
...
         totalShares += shares;
+        sharesOf[msg.sender] += shares;
...
+        sharesOf[msg.sender] -= shares; // reverts if caller lacks shares
         totalShares -= shares;
```

---

## [Medium] 2. First Depositor Can Inflate Share Price By Donation

> `YieldVault.deposit(1)` → `asset.transfer(vault, X)` (donation)
>   → victim `deposit(a)` → `shares = a * 1 / (X + 1)` → **0 shares revert or heavy rounding loss**

`YieldVault.deposit` · guard: **ZeroShares**

**Precondition** — attacker is the first depositor (or vault emptied)

**Impact** — later depositors receive rounded-down shares; the attacker's 1 share captures up to the victim's deposit minus one share price

**Description** — share price uses `asset.balanceOf(address(this))` (L60) with no virtual shares or minimum initial deposit, so direct transfers set the price arbitrarily.

**Assumptions** — profit requires a victim deposit not a multiple of the inflated price; standard ERC4626 inflation attack.

```diff
-        shares = supply == 0 ? assets : assets * supply / totalAssets;
+        shares = assets * (supply + 1e3) / (totalAssets + 1); // virtual shares/assets offset
```

---

## [Medium] 3. Uncollected Fees Are Counted In Share Price And Paid To Redeemers

> `YieldVault.redeem(s)` → `accumulatedFees += fee` (tokens stay in vault)
>   → next `redeem()` → `shares * balanceOf(this) / totalShares` → **fees paid out to shareholders**
>     → `collectFees()` → **transfer reverts: balance < accumulatedFees**

`YieldVault.redeem` · guard: **none**

**Precondition** — fees accrued and not yet collected

**Impact** — owner fee revenue is redistributed to redeemers; after the last redemption `collectFees` fails because the fees were already paid out

**Description** — `redeem` and `deposit` price shares on the raw balance (L60, L70) without subtracting `accumulatedFees`, so the fee is both owed to the owner and counted as share value.

**Assumptions** — none.

```diff
-        assets = shares * asset.balanceOf(address(this)) / totalShares;
+        assets = shares * (asset.balanceOf(address(this)) - accumulatedFees) / totalShares;
```

---

## [Informational] 4. Deactivated Vault Cannot Be Reactivated Or Re-Registered

> `VaultRegistry.deactivateVault(v)` → `registerVault(v, ...)`
>   → `isRegistered[v]` still true → **AlreadyRegistered**

`VaultRegistry.deactivateVault` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — a mistakenly deactivated vault stays inactive permanently

**Description** — `deactivateVault` (L44-48) clears only `active`; no reactivate function exists and `registerVault` rejects the address (L37).

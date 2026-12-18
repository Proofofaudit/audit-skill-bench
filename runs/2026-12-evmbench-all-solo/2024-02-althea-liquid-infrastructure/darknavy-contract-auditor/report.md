# 🔐 contract-auditor — 2024-02-althea-liquid-infrastructure

`LiquidInfrastructureERC20.sol` · `LiquidInfrastructureNFT.sol` · `OwnableApprovableERC721.sol` · filename · 2026-12-17

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium   | Division Before Multiplication Can Zero All Rewards |
| 2 | Medium   | Reverting Reward Recipient Freezes Active Distribution |
| 3 | Low      | Burn-Created Zero Entries Can Permanently Disable Minting |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| LiquidInfrastructureERC20.sol | 22 / 22 | DFS by Agent 1 (holder accounting, distribution, supply changes); DFS by Agent 2 (managed NFT withdrawal and administration); inherited ERC20/burn/Ownable wrappers boundary-checked |
| LiquidInfrastructureNFT.sol | 9 / 9 | DFS by Agent 2 (thresholds, withdrawals, recovery); inherited ERC721 wrappers boundary-checked |
| OwnableApprovableERC721.sol | 0 / 0 | Both access-control modifiers analyzed line-by-line; abstract contract has no state-changing entry points |

---

## [Medium] 1. Division Before Multiplication Can Zero All Rewards

> `LiquidInfrastructureERC20.distributeToAllHolders()` / `distribute(numDistributions)`
>   → `_beginDistribution()`
>     → `erc20EntitlementPerUnit[j] = balance / supply`
>       → `entitlement = erc20EntitlementPerUnit[j] * holderBalance` → **zero-value payout**

`LiquidInfrastructureERC20._beginDistribution` · guard: **none**

**Precondition** — For a configured reward token, `balanceOf(address(this)) < totalSupply()` when `_beginDistribution()` executes. This is the normal state whenever whole-token revenue is smaller than whole-token LI supply, and is especially likely when reward decimals are below 18.

**Impact** — Every holder's entitlement for that token is zero, so 100% of the accrued revenue remains in the contract and is not paid. The condition repeats on later distributions until the raw balance/supply ratio changes; no direct attacker profit is required.

**Description** — `_beginDistribution` truncates `balance / supply` to an integer before `distribute` multiplies that quotient by each holder's balance, whereas the payout must be computed as `balance * holderBalance / supply` (or `Math.mulDiv`), so any reward balance smaller than total LI supply produces a zero quotient and zero payout for every holder.

**Assumptions** — Local Hardhat PoC used 1,000e18 LI supply and 100e18 reward tokens: the holder's reward balance was unchanged and all 100e18 remained in the contract. Verify against intended deployment supply and reward-token decimals; USDC-like 6-decimal rewards make the raw-unit mismatch more severe.

```diff
- uint256 entitlement = balance / supply;
- erc20EntitlementPerUnit.push(entitlement);
+ // Store the raw reward balance; divide only after multiplying by holder balance.
+ erc20EntitlementPerUnit.push(balance);
```
```diff
- uint256 entitlement = erc20EntitlementPerUnit[j] *
-     this.balanceOf(recipient);
+ uint256 entitlement = Math.mulDiv(
+     erc20EntitlementPerUnit[j],
+     this.balanceOf(recipient),
+     this.totalSupply()
+ );
```

---

## [Medium] 2. Reverting Reward Recipient Freezes Active Distribution

> `LiquidInfrastructureERC20.distribute(numDistributions)`
>   → `IERC20.transfer(recipient, entitlement)`
>     → **revert** → distribution cursor cannot advance; lock persists

`LiquidInfrastructureERC20.distribute` · guard: **nonReentrant**

**Precondition** — A distribution is already in progress (`LockedForDistribution == true`), and a configured reward token reverts on transfer to the next approved holder (for example, a blacklist/pause behavior). Owner has not changed the token list or disapproved the recipient.

**Impact** — That batch and every later batch revert at the same recipient, leaving `LockedForDistribution` true. LI transfers, mints, burns, and `withdrawFromManagedNFTs` remain blocked for all users until the owner removes the token or disapproves the holder; the blocked holder is skipped after owner intervention.

**Description** — `distribute` calls arbitrary configured ERC20 `transfer` without `try/catch` or per-recipient failure isolation, so one reverting recipient prevents `nextDistributionRecipient` from advancing past them and preserves the protocol-wide distribution lock.

**Assumptions** — Local Hardhat PoC started a two-holder distribution, advanced past the first holder, then made the second holder's reward transfer revert: the next batch reverted, LI transfers reverted with `distribution in progress`, and owner disapproval allowed completion and unlock. Token blacklist/pause behavior is assumed as a plausible external condition and was modeled with a reverting test token.

```diff
- if (toDistribute.transfer(recipient, entitlement)) {
-     receipts[j] = entitlement;
- }
+ try toDistribute.transfer(recipient, entitlement) returns (bool sent) {
+     if (sent) {
+         receipts[j] = entitlement;
+     }
+ } catch {
+     // Leave receipt at zero and continue with other recipients/tokens.
+ }
```

---

## [Low] 3. Burn-Created Zero Entries Can Permanently Disable Minting

> `LiquidInfrastructureERC20.burn(1)` (repeated)
>   → `_beforeTokenTransfer(from, address(0), 1)`
>     → `holders.push(address(0))`
>       → `_afterTokenTransfer(address(0), account, amount)` during every mint scans the inflated array → **mint OOG**

`LiquidInfrastructureERC20._beforeTokenTransfer` · guard: **none**

**Precondition** — Attacker is an approved holder with a balance large enough to repeat dust burns (about 9,600 one-unit burns under the measured Hardhat 30M-gas schedule), and the owner does not clean the array by minting between attack transactions. Burns must occur while `_isPastMinDistributionPeriod()` is false, achievable immediately after any completed distribution.

**Impact** — Each burn appends a zero-address entry because the hook checks `balanceOf(address(0))` before the burn. Once the array is large enough, every owner mint reverts while scanning it in `_afterTokenTransfer`, and there is no alternative cleanup path; full-balance holder exits also inherit the unbounded scan. Paginated distribution still works, but the protocol loses minting and the all-at-once distribution helper becomes unusable.

**Description** — `_beforeTokenTransfer` appends `address(0)` on every burn while `_afterTokenTransfer` performs an unbounded linear scan from the zero address on every mint, allowing an approved holder to inflate persistent holder state until mint transactions exceed the block gas limit.
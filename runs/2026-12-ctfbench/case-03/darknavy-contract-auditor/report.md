# 🔐 contract-auditor — Airdrop

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | All-Or-Nothing Push Loop Lets One Recipient Lock The Airdrop |
| 2 | Low | Rounding Dust And Late Deposits Are Permanently Stranded |
| 3 | Low | Bool-Return Requirement Breaks Tokens Without Return Values |
| 4 | Info | Constructor Auto-Registers Deployer And Requires Deployer Eligibility |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Airdrop (Contract.sol) | 2 / 2 | DFS by Agent 1 (register, distribute) |

---

## [Medium] 1. All-Or-Nothing Push Loop Lets One Recipient Lock The Airdrop

> `Airdrop.distribute()`
>   → `for i < participants.length`
>     → `require(token.transfer(participants[i], amt))` reverts → **whole distribution reverts forever**

`Airdrop.distribute` · guard: **none**

**Precondition** — one participant cannot receive the token (e.g. blacklisted by a USDC/USDT-style token after registering), or enough eligible addresses register that the loop exceeds the block gas limit

**Impact** — `distribute` can never succeed, and with no alternative withdrawal path the entire token balance is locked in the contract for all participants

**Description** — `distribute` requires every push transfer in a single unbounded loop to succeed, so one reverting recipient or an oversized `participants` array makes the only exit path revert permanently.

**Assumptions** — assumes the token can revert for specific recipients or that eligibility admits enough addresses to exhaust gas; depends on the deployed token and `IEligible` implementation, not verified.

```diff
-        for (uint256 i = 0; i < totalParticipants; i++) {
-            require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
-        }
+        amountPerParticipant = balance / totalParticipants; // store it, then let each participant claim() once
```

---

## [Low] 2. Rounding Dust And Late Deposits Are Permanently Stranded

> `Airdrop.distribute()`
>   → `balance / totalParticipants` remainder; `distributed = true`
>     → **remainder and any later transfers locked**

`Airdrop.distribute` · guard: **distributed flag**

**Precondition** — token balance not divisible by participant count, or tokens sent after distribution

**Impact** — leftover tokens can never be distributed or recovered

**Description** — integer division leaves up to `totalParticipants - 1` units behind and `distributed` blocks any second run, with no sweep function.

---

## [Low] 3. Bool-Return Requirement Breaks Tokens Without Return Values

> `Airdrop.distribute()`
>   → `require(token.transfer(...))` on USDT-style token
>     → **ABI decode revert, distribution impossible**

`Airdrop.distribute` · guard: **none**

**Precondition** — the configured token does not return `bool` from `transfer`

**Impact** — `distribute` always reverts, locking the airdrop

**Description** — calling `IERC20.transfer` directly expects a `bool` return; tokens that return nothing make the call revert, where `SafeERC20.safeTransfer` would succeed.

---

## [Informational] 4. Constructor Auto-Registers Deployer And Requires Deployer Eligibility

> `Airdrop.constructor`
>   → `register()` with `msg.sender = deployer` → **deployer counted as participant, deploy reverts if ineligible**

`Airdrop.constructor` · guard: **none**

**Precondition** — none (code concern)

**Impact** — deployer always takes one share; deployment fails if the deployer is not eligible

**Description** — the constructor calls `register()`, so the deployer is silently enrolled as a participant and must itself pass `isEligible`.

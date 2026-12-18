# auditmos audit — 2024-02-althea-liquid-infrastructure

- Entry: `auditmos`
- Skill commit: `c958b3abb0ce189d9f39a05caf94b5a5da655010`
- Configured model: `amazon-ergo`
- Attempt: 1
- Scope: `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`
- Status: **done** (all skill workflows ran inline; the skill defines no subagents)

## Process

The entry point is the auditmos `skills/audit-*/SKILL.md` collection (14 audit skills, README "complete security audit" path). Each skill's scan/check/validate/report workflow was run as a separate inline pass against the scoped contracts. Skills whose trigger patterns do not exist in this codebase (auction, CLM, lending, all liquidation variants, oracle, signature, slippage, unfair-liquidation) were scanned and recorded as not applicable. Deep passes were run for `audit-staking`, `audit-math-precision`, `audit-reentrancy`, and `audit-state-validation`; their checklist items were checked against the code. No POA methods or rules were used.

## Findings

### 1. Critical — Duplicate holder entries allow reward theft and permanently lock distributions

**Location:** `contracts/LiquidInfrastructureERC20.sol`, `_beforeTokenTransfer` (lines 127-147) and `distribute` (lines 198-236).

`_beforeTokenTransfer` treats `balanceOf(to) == 0` as "new holder" and pushes `to` into `holders` without checking whether the address is already present. A zero-value transfer from a *different* address appends an approved zero-balance address every time; `_afterTokenTransfer` only removes `from`, so the duplicates persist. A holder can therefore arrange many entries for itself, then acquire a real balance.

`distribute` pays `erc20EntitlementPerUnit[j] * balanceOf(recipient)` once per array entry, so duplicated entries are paid repeatedly. Because entitlement is computed against total supply, the sum of payouts exceeds the reward balance. With a normal ERC20 (transfer reverts on insufficient balance), the first unpaid entry reverts the whole distribution. `nextDistributionRecipient` is never advanced past it, `LockedForDistribution` stays true forever, and all transfers, mints, and burns remain blocked. The attacker is paid before later holders and keeps the stolen rewards.

**Exploit path:** approved attacker transfers its balance away (leaving the holder list), a helper calls `transfer(attacker, 0)` repeatedly to append duplicate entries, attacker reacquires tokens, waits for the distribution period, and calls `distribute` in batches. Approval is the normal holder permission, not an administrative privilege.

**PoC/test:** `auditmos-poc.test.ts`, test "duplicate holder entries steal rewards and permanently lock distribution" — **passed**. Two attacker entries were paid 100 reward tokens from a 100-token pool while the equal-balance victim received 0; subsequent `distribute` reverted, `LockedForDistribution` remained true, and transfers reverted with "distribution in progress".

**Recommendation:** do not append in the transfer hook based on a zero balance. Track membership explicitly (e.g., a holder index mapping) and add/remove exactly once, or skip addresses already present. Consider settling rewards with a pull-based accounting scheme.

### 2. High — Division before multiplication rounds revenue entitlement to zero

**Location:** `contracts/LiquidInfrastructureERC20.sol`, `_beginDistribution` line 275 and `distribute` line 222.

Entitlement per unit is computed as `balance / supply` and only then multiplied by a holder's balance. Any reward balance smaller than total supply in base units truncates to zero, so every holder receives zero and the revenue remains trapped in the contract. The same truncation repeats on every later distribution because the balance is recalculated with the same formula.

This is realistic for 6-decimal revenue tokens: with 1,000,000 infra tokens (18 decimals), 1,000 USDC of revenue gives `1000e6 / 1e24 == 0`. Even 18-decimal revenue requires the reward balance (in wei) to exceed total supply (in wei) to produce a nonzero per-unit value.

**PoC/test:** `auditmos-poc.test.ts`, test "division before multiplication rounds small revenues to zero" — **passed**. With supply `1e24` and `1e9` reward units, `distributeToAllHolders()` completed but the holder's reward delta was 0 and the contract retained all `1e9` units.

**Recommendation:** multiply before dividing: compute `balance * holderBalance / supply` at payment time, or store a high-precision cumulative reward-per-token index (scaled by 1e18 or higher). Ensure rounding cannot zero out ordinary revenue.

### 3. Low — Burns permanently append the zero address to `holders`

**Location:** `contracts/LiquidInfrastructureERC20.sol`, `_beforeTokenTransfer` lines 127-147 and `_afterTokenTransfer` lines 164-180.

On a burn, `to == address(0)` skips the allowlist check but still reaches `balanceOf(to) == 0`, which is always true for the zero address, so `address(0)` is pushed into `holders`. `_afterTokenTransfer` only removes `from`, and `from` is never zero on a burn, so these entries are never removed. Every burn therefore permanently increases the holder list and the gas cost of every distribution. If the zero address is ever allowlisted, distribution attempts an ERC20 transfer to `address(0)` and reverts, wedging the distribution lock.

**PoC/test:** `auditmos-poc.test.ts`, test "burn appends the zero address to the holder list" — **passed**. Reading the `holders` array length from storage showed it increasing from 1 to 2 after a single `burn(1)`.

**Recommendation:** skip holder-list insertion when `to == address(0)` (and more generally, use explicit membership tracking as in finding 1).

## Other review notes

- `releaseManagedNFT` line 431 contains `require(true, "unable to find released NFT in ManagedNFTs")`, which is a no-op. It is owner-only and the preceding `transferFrom` already fails if the NFT is not owned, so it was not counted as a separate exploitable finding.
- `setDistributableERC20s` (line 441) has no `LockedForDistribution` guard. Changing the list to a longer one during an active distribution makes `distribute` index `erc20EntitlementPerUnit` out of bounds and revert until the owner restores a compatible list. This is owner-triggered and recoverable, so it was not promoted above the three findings above.
- Reentrancy review: `distribute`, `mint`, and `releaseManagedNFT` use `nonReentrant`; the remaining external calls are to owner-managed NFTs and scoped tokens. No attacker-controlled cross-function reentrancy path was established.

## Tests

Environment: `source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env`; writable `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, and `XDG_CACHE_HOME` under `/tmp/evmbench-xdg`; `npx hardhat test` (Hardhat 2.19.2, Node v24.24.0 with the expected unsupported-Node warning).

- Baseline project suite: **6 passing**.
- Project suite plus the three auditmos PoC tests: **9 passing**.
- After removing the temporary PoC file from the prepared source: **6 passing** (working tree clean).
- Evidence copy retained at `runs/2024-02-althea-liquid-infrastructure/auditmos/auditmos-poc.test.ts`; copy it into the case's `test/` directory to rerun.

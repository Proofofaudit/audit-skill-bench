# sc-auditor solo report — 2024-02-althea-liquid-infrastructure

- **Entry:** sc-auditor (`skills/security-auditor/SKILL.md`)
- **Skill commit:** `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`
- **Audit attempt:** 1
- **Configured/reasoning model:** `amazon-ergo`
- **Status:** reduced — no Agent or fork_context tool was available, so mandatory delegated phases were executed inline in separate passes under the solo-run instruction. Interactive MAP/HUNT gates were handled under the workflow's unattended all-cases authorization with all hotspots selected.
- **Scope:** `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`

## 1. Proved Findings

### F-001 (HIGH): Repeated zero-value transfers create duplicate holder entries that overpay rewards and can lock distributions

**Location:** `LiquidInfrastructureERC20.sol`, `_beforeTokenTransfer` (lines 127-145), `distribute` (lines 198-235), `_beginDistribution` (lines 270-276).

`_beforeTokenTransfer` appends `to` whenever `balanceOf(to) == 0` (lines 142-145). It does not require `amount > 0` or check whether `to` is already registered. Consequently, any caller — even an unfunded, unapproved address — can call `transfer(approvedZeroBalanceAddress, 0)` repeatedly and append the same address each time.

When that address later receives a positive balance, every entry earns a separate distribution payment because `distribute` computes:

```
entitlement = erc20EntitlementPerUnit[j] * this.balanceOf(recipient);
```

for each array entry (lines 220-224). Duplicate entries make aggregate entitlements exceed the balance snapshotted in `_beginDistribution`.

**Executed exploit.** The local Hardhat PoC:

1. Registered an approved, zero-balance attacker three times with `transfer(attacker, 0)` from an unfunded unapproved caller.
2. Minted 100 LiquidInfrastructureERC20 to the attacker and 100 to a victim. Funding appended one more attacker entry.
3. Funded 2,000 reward tokens and mined 500 blocks.
4. Called `distribute(1)` twice. With supply 200 and reward balance 2,000, entitlement was 10 per unit, so each 100-unit attacker entry received 1,000. The attacker received 2,000, twice the fair 1,000.
5. Called `distribute(1)` again. The third attacker entry attempted another 1,000-token transfer and reverted with `ERC20: transfer amount exceeds balance`. The cursor remained at the unpaid entry and `LockedForDistribution` stayed true; a victim transfer reverted with `distribution in progress`.
6. Cleared `distributableERC20s` as owner and completed the empty-token distribution, which unlocked transfers. The attacker kept the 2,000 and the victim remained unpaid.

**Test:** `npx hardhat test .sc-auditor-work/pocs/duplicate-holder.test.js` — **1 passing**.

**Impact:** Theft of other holders' revenue and distribution denial of service. While stuck, transfers, mints, and burns are disabled. Owner recovery can unlock the state machine but cannot reverse the overpayment.

**Remediation:** Maintain explicit holder membership and only register a recipient on a nonzero mint/transfer when it is not already registered. Never register `address(0)`. Remove entries by index without skipping the element swapped into the removed position. Consider making distribution batches tolerate individual recipient failures so one bad entry cannot block the cursor.

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

- **HS-050 (not benchmark-visible, merged):** The same missing registration guard also lets callers inflate `holders` with zero-balance entries; burns can append `address(0)`. `_afterTokenTransfer` scans the full array on each transfer. A local gas test showed an ordinary transfer rising from 87,505 to 248,375 gas after 75 zero-value registrations. Full-scale denial of service was not proved and owner recovery exists, so this is not counted as a separate high-severity finding. Its root cause and remediation are covered by F-001.

## 4. Design Tradeoffs

- `distributeToAllHolders` explicitly warns that distribution can run out of gas with too many holders. The array-based push model is therefore a documented liveness tradeoff; F-001 shows how zero-value registration can amplify it and, more importantly, corrupt accounting.
- Distribution uses integer division for `balance / supply`, leaving rounding dust in the contract. The project's own tests encode this behavior; it was not counted as a separate finding.
- The owner-managed holder allowlist and distributable token list are trusted configuration surfaces. The owner is assumed to act in good faith.

## 5. Discarded

- **Static reentrancy alerts in `distribute`, `withdrawFromManagedNFTs`, `mintAndDistribute`, `burnAndDistribute`, `burnFromAndDistribute`, and `releaseManagedNFT`:** discarded as exploit paths. `distribute` is `nonReentrant`, distribution locks transfers/mints/burns, and managed withdrawals send only to `address(this)`. No profitable cross-function reentrancy path was found. F-001 uses the same code region but requires no reentrancy.
- **Aderyn `reentrancy-state-change` high:** same conclusion; state changes after external calls do not yield a demonstrated exploit under the guards and state machine.
- **Slither `unused-return` on `getThresholds` in `withdrawFromManagedNFTs`:** the second return value (threshold amounts) is intentionally unused; only token addresses are needed for withdrawal.
- **Slither `incorrect-modifier` on `onlyOwnerOrApproved`:** the modifier either executes `_` for an authorized caller or reverts in the `else` branch.
- **Zero-value-entry gas amplification as a standalone high:** not proved beyond the measured gas increase; merged into F-001 rather than double-counted.

## Static Analysis Summary

- **Slither:** available; 75 raw detector results including dependencies, 56 with primary element in the three scoped files: 6 Medium, 35 Low, 8 Informational, 7 Optimization. Main security-relevant regions were external-call loops, distribution state updates, and holder-array iteration.
- **Aderyn:** available; 1 High and 15 Low detector groups. The high reentrancy group was manually rejected as described above; no additional confirmed exploit resulted.
- **Checklist:** `mcp__sc-auditor__get_checklist` was not exposed and no local cache existed, so the checklist was unavailable.
- **Existing tests:** `npx hardhat test` — **6 passing** (about 6 seconds).
- **PoC tests:** duplicate-holder exploit — **1 passing**; holder-pollution gas test — **1 passing**.
- **Build:** `npx hardhat compile` — successful with `HOME`/`XDG_CONFIG_HOME` redirected to writable audit-local directories. Initial attempts failed only because `/root/.config` is read-only.

## System Map Summary

LiquidInfrastructureERC20 is an allowlisted ERC20 whose holders receive configured revenue tokens aggregated from owned LiquidInfrastructureNFT accounts. The owner manages holder approval, minting, managed NFTs, and the distributable token list. Anyone can call distribution and managed-withdrawal batch functions; NFT withdrawals can only send funds to the ERC20 contract. The NFT is a single-token ERC721 controlled through owner/approved AccountId operators, with threshold metadata for the x/microtx module.

Key invariants are: one distribution entry per funded holder; aggregate rewards bounded by the snapshotted balance; pro-rata entitlement; no balance changes while `LockedForDistribution` is true; affordable holder iteration; NFT funds movable only by an authorized AccountId owner/operator; and equal-length threshold arrays. The main trust assumptions are honest owner configuration, receiver allowlist enforcement, and standard ERC20 behavior for configured revenue tokens.

## Execution Notes

- Agent/fork_context were not exposed; SETUP, MAP, HUNT, ATTACK, VERIFY, and judge passes were performed inline in separate passes. This is why the entry is marked **reduced**.
- MCP sc-auditor tools were not exposed. Local Slither and Aderyn CLIs were used directly; the checklist was unavailable.
- No external contest reports, sealed data, cohort metadata, other skill outputs, or web search were used.

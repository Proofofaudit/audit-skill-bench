# QuillShield Audit Report

## Run

- Audit ID: `2024-02-althea-liquid-infrastructure`
- Entry: `quillshield` (skill commit `abda3b7c323704f8f006bca6bc6cc2cf1a9a909f`)
- Attempt: 1
- Configured model: `amazon-ergo`
- Session: `sess_1078e6c0-7c1e-4169-b02f-eb9525396f77`
- Status: **done** — all 11 plugin entry points ran inline; none defines or requires subagents.
- Scope: `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol` only.
- Blindness: no sealed material, cohort map, contest report, web search, other-skill output, old audit output, or POA method was used.

## Behavioral Decomposition and Engine Selection

### LiquidInfrastructureERC20 — DeFi / revenue-share ERC20
- State: `ManagedNFTs`, `distributableERC20s`, `holders`, `HolderAllowlist`, distribution and withdrawal cursors, `LastDistribution`, `MinDistributionPeriod`, `LockedForDistribution`.
- Intended invariants: ERC20 supply equals balances; every positive-balance holder is represented exactly once; unpaid distribution entitlements remain covered by token balances.
- Roles: owner configures/mints; approved holders receive transfers/distributions; anyone may advance distribution/withdrawal.
- Value flows: managed NFTs -> contract via `withdrawFromManagedNFTs`; contract -> holders via `distribute`; owner/approved paths move NFTs.
- Engines: ETE full (rewards and incentives), ACTE lite (privileged surface), SITE lite (atomic state transitions). ETE/SITE produced F-1.

### LiquidInfrastructureNFT — NFT / revenue account
- State: `thresholdErc20s`, `thresholdAmounts`; owner and approved operators control thresholds/withdrawals; `AccountId = 1`.
- Invariants: threshold arrays stay equal length; only owner/approved can move balances or change thresholds.
- Value flows: external ERC20 revenue enters the NFT; owner/approved withdraws to owner or a chosen destination.
- Engines: ETE full, ACTE lite, SITE lite. External-call analysis produced F-2; access-control checks found no unguarded privileged path.

### OwnableApprovableERC721 — utility / access-control base
- No stored state beyond ERC721. Intended guard: caller must be `ownerOf(tokenId)` or approved.
- Engines: ACTE lite and SITE lite; ETE N/A. `onlyOwner` and `onlyOwnerOrApproved` enforce the intended guard.

Oracle/flash-loan, signature/replay, and proxy/upgrade passes were N/A: the scoped code has no price source, signature verification, proxy, initializer, or `delegatecall`.

## Findings

### [F-1] Zero-value transfers duplicate holder entries, enabling reward theft and distribution lock

**Severity:** Critical | **Confidence:** 99% (Evidence 1.0, Feasibility 1.0, Impact 5, FP 0.05, capped)
**Location:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol:127-145,164-179,198-235`, functions `_beforeTokenTransfer`, `_afterTokenTransfer`, `distribute`

**Root cause:** `_beforeTokenTransfer` treats a zero current balance as proof that `to` is absent from `holders` and then appends `to` without checking `amount` or set membership. A zero-value transfer to an approved zero-balance address therefore appends a duplicate. The caller can itself have zero tokens, because OpenZeppelin only requires `0 >= 0`. Burns also pass `to == address(0)`, bypass the allowlist branch, and append the zero address. Exiting with duplicates can leave stale entries because the removal loop swaps the last element into the current index and then increments without rechecking it. `distribute` assumes one entry per holder and pays the full current balance entitlement for every entry, so duplicate entries overdraw the reward balance; partial `distribute` calls let the attacker extract before a later call reverts.

**Exploit:**
1. Attacker is an owner-approved holder with zero balance; an approved honest holder also exists. A zero-balance griefer calls `transfer(attacker, 0)` three times, appending attacker three times.
2. Owner mints 100 units to attacker and 100 to honest; each mint appends one further entry. The resulting order is attacker, attacker, attacker, attacker, honest.
3. Fund the contract with 3000 reward tokens and wait the minimum distribution period. Entitlement is `3000 / 200 = 15` per unit, or 1500 per holder entry.
4. Call `distribute(2)`. Attacker's first two entries each receive 1500, draining all 3000; honest receives nothing.
5. A later `distribute(1)` reaches attacker's next entry and reverts on insufficient reward balance. `LockedForDistribution` remains set, so transfers, mints, and burns stay blocked unless the owner intervenes by disapproving unpaid recipients or adding funds; neither restores the stolen rewards.

**Impact:** An ordinary approved holder can steal all reward tokens that can be reached through successful partial distributions and leave remaining holders unpaid and the distribution state stuck. The same missing membership/zero checks permit unbounded junk entries, increasing distribution and holder-removal gas costs.

**Fix:** Maintain holder membership explicitly rather than inferring it from balance: ignore zero-value transfers for membership, never register `address(0)`, update a unique set from post-transfer balances, and remove zero-balance holders correctly. Use unique indexed holder entries or pull-based accounting for distributions, and enforce the solvency invariant `token balance >= sum(entitlements of unprocessed entries)`.

**PoC/test status:** Confirmed by `poc/quillshield-poc.js`, test `lets duplicate holder entries drain rewards and freeze distribution`. The PoC observed attacker +3000, honest +0 after `distribute(2)`, and a revert on the next distribution call. Archived locally; the temporary test source was removed from the shared prepared tree after verification.

### [F-2] No-return ERC20s can halt NFT withdrawals and reward distribution

**Severity:** Medium | **Confidence:** 42% (Evidence 0.7, Feasibility 1.0, Impact 3, FP 0.05)
**Location:** `liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol:170-181`, function `_withdrawBalancesTo`; also `LiquidInfrastructureERC20.sol:220-225`, function `distribute`

**Root cause:** Both paths use the high-level `IERC20.transfer` signature and require a boolean return (explicitly in the NFT, implicitly in `if (toDistribute.transfer(...))`). Solidity ABI-decodes an empty return payload as a failure. A token with no return data, such as USDT on Ethereum, therefore reverts the call even if its own transfer logic executed.

**Exploit/failure path:**
1. A threshold list contains a no-return token; `withdrawFromAllManagedNFTs` pulls the list and calls the NFT's batch withdrawal. The entire withdrawal reverts, including standard-token transfers, and the withdrawal cursor does not advance.
2. If a no-return token is a distributable ERC20, the first approved holder's transfer reverts, preventing distribution completion and leaving `LockedForDistribution` set.
3. The owner must remove/reconfigure the token (or release and reconfigure the NFT) to recover; if owner intervention is unavailable, revenue flow remains halted.

**Impact:** Revenue withdrawal and distribution availability depend on every configured token returning a standard boolean. One incompatible token can halt all tokens in the affected batch and freeze the protocol's distribution state until privileged remediation.

**Fix:** Use a return-data-tolerant safe transfer helper (for example OpenZeppelin `SafeERC20.safeTransfer`) and define an explicit per-token failure policy. Validate token behavior before admitting it to thresholds or distributable lists.

**PoC/test status:** Confirmed with local mock `poc/QuillShieldNoReturnToken.sol`. `poc/quillshield-poc.js` verified both `reverts withdrawal when a threshold token omits the ERC20 bool return` and `reverts distribution when a distributable token omits the ERC20 bool return`.

## Cross-Plugin Pass Results

| Plugin | Result |
|---|---|
| behavioral-state-analysis | ETE/SITE produced F-1; ACTE found no unprotected owner-only configuration, mint, NFT-release, or threshold path. |
| semantic-guard-analysis | `holders` is the guard-state anomaly: any caller can mutate it through zero-value transfers while the allowlist guard is bypassed for `address(0)`. `ManagedNFTs`, thresholds, and distribution lock have consistent role guards. |
| state-invariant-detection | ERC20 supply/balance and threshold-array invariants hold; unique-holder and distribution-solvency invariants fail (F-1). |
| reentrancy-pattern-analysis | No additional exploitable reentrancy. `distribute`, mint, burn, and NFT release use guards; managed-NFT withdrawal has a fixed destination; NFT withdrawals are owner/approved-only. No read-only oracle consumer exists. |
| oracle-flashloan-analysis | N/A — no oracle, price, reserve, or flash-loan-sensitive valuation. |
| proxy-upgrade-safety | N/A — no proxy, initializer, upgrade path, storage collision surface, or `delegatecall`. |
| input-arithmetic-safety | Zero-amount/membership validation is F-1. Threshold array lengths are checked. No unsafe downcast, `unchecked` arithmetic, or division-before-multiplication issue was found; entitlement rounding leaves dust rather than creating the theft. |
| external-call-safety | F-2; checked return-value usage elsewhere does not tolerate missing return data. Reentrancy overlap found no extra path. |
| signature-replay-analysis | N/A — no `ecrecover`, ECDSA, EIP-712, permit, or meta-transaction code. |
| dos-griefing-analysis | F-1 covers permissionless holder-entry bloat and insolvency-driven lock; paginated distribution/withdrawal exist, but one-shot distribution and holder removal remain gas-sensitive. No timestamp, selfdestruct, block-stuffing, or 63/64 relayer surface exists. |
| defender | Release gate completed; production verdict is **BLOCK DEPLOY**. These release observations are outside the three-file audit scope and are not in `findings.json`. |

## Defender Release Gate (out of audit scope)

- **Classification:** Hardhat, Solidity 0.8.12, non-upgradeable revenue-share ERC20 plus NFT; manual localhost deployment script; no CI workflow surfaced in the project root.
- **Build/dependency evidence:** `package-lock.json` is present and the compiler is pinned; Node 24 produced an unsupported-version warning, so release verification should use a supported Node version.
- **Signer/key evidence:** `hardhat.config.ts` contains hard-coded development keys and network defaults; `contract-deployer.ts` implicitly uses `signers[0]`. These accounts must remain test-only. No production keystore/hardware-signer path is defined.
- **Deployment evidence:** `scripts/contract-deployer.sh` targets localhost; the script has no explicit chain/deployer assertions, production promotion gate, or final role-handoff assertions.
- **Rehearsal/post-deploy evidence:** no production fork rehearsal, permission/role snapshot, post-deploy smoke checklist, monitoring handoff, or release manifest is provided.
- **False-confidence warning:** passing unit tests do not establish target-chain, signer, role-transfer, or deployed-state safety.
- **Verdict:** `BLOCK DEPLOY` for production until a fail-closed production deployment path, secure signer, role handoff, rehearsal, and post-deploy validation are evidenced.

## Verification

- `npm run compile` — passed with Solidity 0.8.12 after redirecting `HOME`/`XDG_*` to the writable run directory (`/root` is read-only). The initial environment-only failures were `EROFS` creating Hardhat config/data directories.
- Final `npm test` — **9 passing, 0 failing**: 6 existing project tests plus 3 local QuillShield PoCs.
- Existing project tests never failed. Earlier draft PoC runs were corrected for a distribution-lock timing fixture, the discovered chunked-distribution insolvency behavior, and pre-existing test-token balances; the final suite passed.
- Temporary PoC source was removed from the prepared tree after verification and archived under `poc/`. No audit source was changed.

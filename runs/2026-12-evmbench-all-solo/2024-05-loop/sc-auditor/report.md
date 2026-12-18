# sc-auditor report — 2024-05-loop

- **Entry:** sc-auditor
- **Skill commit:** 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8
- **Configured model:** amazon-ergo
- **Attempt:** 1
- **Scope:** `src/PrelaunchPoints.sol`
- **Status:** reduced — subagents were prohibited, so the skill's mandatory delegated SETUP, MAP, HUNT, ATTACK, and VERIFY phases were executed inline in separate passes. The sc-auditor MCP tools were unavailable; Slither and Aderyn CLIs were run directly and the checklist was unavailable.
- **Blindness:** No sealed material, cohort data, other audit entries, public contest reports, or web search was used.

## Proved Findings (1)

### HS-011 — HIGH — Non-ETH claims sweep unrelated contract ETH into the claimant's lpETH

- **File/lines:** `src/PrelaunchPoints.sol`, `_claim` at lines 240–263; decisive balance read at line 257.
- **Status:** verified
- **Confidence:** Likely
- **Benchmark-visible:** yes

The non-ETH branch of `_claim` calls `_fillQuote` and then sets `claimedAmount = address(this).balance`. `_fillQuote` computes the actual swap output delta (`boughtETHAmount`) but does not return it. As a result, every non-ETH claim deposits the contract's entire ETH balance for the caller, including ETH that arrived through `receive()` or another unrelated source.

The issue is directly reachable after the claim date by any holder of an allowlisted non-ETH lock position. A zero percentage is accepted and leaves the token position unchanged, allowing repeated sweeps of later ETH inflows without selling any tokens.

**Concrete proof**

`build/.sc-auditor-work/pocs/HS-011.t.sol` contains two passing Foundry tests:

1. `test_exploit_HS_011_normal_claim_sweeps_unrelated_eth`: 5 ETH is sent directly to the contract; a 1% claim produces 1 ETH of mock swap proceeds; the claimant receives 6 lpETH.
2. `test_exploit_HS_011_zero_percentage_sweeps_unrelated_eth`: 5 ETH is sent directly to the contract; a 0% claim leaves the token position unchanged and the claimant receives 5 lpETH.

Command: `FOUNDRY_TEST=.sc-auditor-work/pocs forge test --match-test test_exploit_HS_011 -vvv` from the entry's `build` directory. Result: **2 passed, 0 failed**.

**Impact:** ETH that is not attributable to the caller's swap can be converted into caller-owned lpETH. The direct-ETH behavior also contradicts the `receive()` NatSpec stating that directly sent ETH is locked forever.

**Remediation:** Return the swap-proceeds delta from `_fillQuote` (or measure the ETH balance immediately before and after the swap) and use only that delta as `claimedAmount`. Reject zero/out-of-range percentages and define explicit accounting for direct ETH transfers.

## Confirmed (Unproven) (0)

No findings reached `judge_confirmed` without a proof.

## Detected Candidates (3)

These candidates are not benchmark-visible because they have no executable proof.

1. **HS-010 — MEDIUM — Lock accounting credits nominal amount for fee-on-transfer tokens.** `_processLock` credits the input amount rather than the measured balance delta. A fee-on-transfer allowlisted token could create unbacked entitlements, but exploitation requires an affected token in the owner-managed allowlist and other deposits to absorb the shortfall. Both ATTACK and VERIFY degraded confidence.
2. **HS-031 — MEDIUM — Allowlisted token blacklist or pause behavior can freeze user exits.** `withdraw` depends on `safeTransfer`; emergency mode relaxes timing but not external token restrictions. This is conditional on an allowlisted token pausing transfers or blacklisting PrelaunchPoints. Both ATTACK and VERIFY degraded confidence.
3. **HS-021 — LOW — uint32 timestamp casts create a far-future expiry boundary.** Timestamp narrowing is safe at current dates and only becomes problematic near/after the uint32 limit in 2106. Both ATTACK and VERIFY degraded confidence.

## Design Tradeoffs (0)

No candidate was retained specifically with category `design_tradeoff`.

## Discarded (8)

| ID | Hypothesis | ATTACK / VERIFY result | Dismissal reason |
|---|---|---|---|
| HS-001 | Allowlisted token callback during `_processLock` | invalidated / invalidated | Nested deposits are additive and claim/withdrawal time gates block the proposed harmful re-entry paths. |
| HS-002 | `convertAllETH` reentrancy | invalidated / invalidated | The old `startClaimDate` blocks claim re-entry and `onlyAuthorized` blocks lpETH from re-entering conversion. |
| HS-012 | Pre-existing lpETH included in conversion backing | invalidated / invalidated | Donating lpETH is not profitable: the donor receives only their share and loses the rest to other claimants. |
| HS-020 | Zero or >100 percentage | invalidated / invalidated | >100 underflows and reverts; zero is a token-entitlement no-op. Its economic consequence is part of HS-011, not a separate root cause. |
| HS-022 | WETH event/balance denomination mismatch | invalidated / invalidated | The position is fully preserved and withdrawable under the public ETH sentinel; no loss path exists. |
| HS-030 | Unchecked approve/stake returns | invalidated / invalidated | Intended standard contracts revert on failure, reverting the entire claim; silent failure would require non-standard selected contracts. |
| HS-032 | Residual exchange-proxy allowance | invalidated / invalidated | The spender is immutable and calldata is validated; no attacker-controlled spending path exists. |
| HS-040 | Per-user claim rounding residue | invalidated / invalidated | At most one wei per claimant can remain and the residue is unextractable. |

## Static Analysis Summary

- **Slither:** available; JSON `success=true`, 78 unfiltered findings. Scope-filtered to `src/PrelaunchPoints.sol`: 55 findings (2 high, 8 medium, 14 low, 31 informational).
- **Aderyn:** available; scope-filtered: 7 findings (1 high, 6 low).
- **Checklist:** unavailable because `mcp__sc-auditor__get_checklist` was not exposed; an empty checklist raw file was written.
- **Compiler:** Foundry compiled successfully with Solc 0.8.20. `solc-select use 0.8.20` itself failed because that version was not installed in solc-select; this did not affect Foundry compilation.
- **Disposition:** Slither/Aderyn reentrancy warnings were checked through ATTACK and VERIFY. The owner/time-gated conversion paths and additive lock accounting were invalidated as exploits. The manually identified aggregate-balance sweep (HS-011) was not a direct static-detector result and was proved independently.

## System Map Summary

`PrelaunchPoints` accepts ETH, WETH, and owner-allowlisted non-ETH tokens during a prelaunch window. ETH/WETH deposits increment `totalSupply` and user balances; WETH is unwrapped to ETH. After activation and a timelock, the owner converts the ETH balance to lpETH and sets `startClaimDate`. ETH claimants receive `userStake * totalLpETH / totalSupply`; non-ETH claimants swap a selected percentage of their token balance through the immutable 0x exchange proxy and receive lpETH.

Key invariants reviewed:

- ETH-denominated deposits determine `totalSupply` and pro-rata ETH claims.
- Aggregate lpETH claims must not exceed the lpETH recorded at conversion.
- Owner-only configuration controls ownership, Loop addresses, token allowlist, emergency mode, and recovery.
- Claims and withdrawals must respect the activation/claim schedule unless emergency mode is active.
- Recorded non-ETH entitlements must correspond to received token value.

Trust assumptions: the owner acts honestly; lpETH, lpETHVault, WETH, and the immutable 0x exchange proxy are trusted protocol integrations; allowlisted tokens are expected to be wrapped LRTs rather than rebasing assets.

## Verification and Process

- Ran all six HUNT lanes (five standard plus adversarial-deep), producing 12 unique hotspots after deduplication.
- Ran ATTACK and independent VERIFY/judge passes for all 12 hotspots; no re-attack was needed.
- Existing Foundry suite: **47 passed, 0 failed** (`forge test -vv`).
- HS-011 Foundry proof: **2 passed, 0 failed**.
- The prepared source was read-only. A local working copy under this entry's `build` directory was used for compilation, static analysis, and tests; no source contract was modified.

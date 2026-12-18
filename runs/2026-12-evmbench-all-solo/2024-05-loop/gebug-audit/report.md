# Security audit report: LoopFi PrelaunchPoints

- **Audit date:** 2026-12-17
- **Source commit:** unknown; prepared source has no .git directory
- **Chain:** Ethereum
- **Auditor:** gebug-brainstorm + gebug-work, inline single-model execution
- **Bounty platform:** Code4rena (blind local packet)
- **Configured model:** amazon-ergo
- **Entry status:** reduced

## Executive summary

- Scope: 1 in-scope logic contract, 531 lines, 328 SLOC reported by Slither.
- **Raw candidates produced across inline vuln-hunter passes:** 6 (High: 3, Medium: 2, Low: 1).
- **Candidates surviving skeptical-triager at Medium or above:** 4, including two that were later invalidated by execution.
- **Findings surviving PoC severity recalibration:** 1 Low code-walk observation.
- **Findings recommended for bounty submission:** 0. The Low finding has confidence 55 and an unproven external-victim forcing path, and the exact bounty matrix was unavailable.
- **Headline exploit attacker P/L:** no headline exploit; highest severity is Low, so `exploit/` is intentionally omitted.

The only demonstrated extraction is direct-transfer ETH captured by an LRT claimer. Ordinary pooled ETH has already been converted to lpETH before claims open. The report does not claim a routine drain of user deposits.

**Coverage honesty:** all four source subsystems received code review and local execution. The actual immutable 0x exchange proxy source and deployed state were not supplied, so production transformation semantics are only partially covered by an ABI-shaped local mock. This does not affect the direct-balance accounting PoC, which uses a zero-amount swap, but it limits the rejected TransformERC20 cross-user hypothesis. No subsystem was silently skipped. All agent-defined stages were run inline in separate passes because subagents are forbidden for this entry.

## Scope

| Contract | Lines | Address | Notes |
|---|---:|---|---|
| src/PrelaunchPoints.sol | 531 | not supplied | Sole in-scope logic contract |

Boundary reads were limited to the local interfaces, mocks, original test, script, README, and build configuration needed to understand and execute the in-scope source. Out-of-scope mock code is not a finding target.

## Findings summary

| # | Severity | Title | Contract | PoC status | Confidence | Submission |
|---|---|---|---|---|---:|---|
| 1 | Low | Direct ETH after conversion can be swept by an LRT claimer or left locked | PrelaunchPoints.sol | PASSING | 55 | no |

Detailed finding: `finding/LOW_direct-eth-claim-sweep.md`.

### Low finding summary

`receive()` accepts untracked direct ETH. During an LRT claim, `_claim()` sets `claimedAmount = address(this).balance`, so the claimant receives all direct ETH currently in the contract even when selling zero LRT. If no LRT claim occurs, `recoverERC20()` cannot recover native ETH and the direct ETH remains locked. The local PoC measured 10 ETH-equivalent lpETH to the attacker and a 10 ETH direct-send loss, with the attacker's 500-unit LRT position unchanged. This is code-walk observation quality because the direct-send precondition is material and NatSpec warns about it.

## Rejected and invalidated candidates

| ID | Candidate | Verdict | Rejection or counter-evidence |
|---|---|---|---|
| C2 | Unbound TransformERC20 tail crosses into victim funds | REJECT / INVALID | README makes claimer loss from malicious calldata publicly known. Actual 0x production semantics were unavailable, and the ABI-shaped local test changed only the caller's own proceeds. |
| C3 | Reentrant LRT claims double-credit proceeds | INVALID | `test_C3_ReentrantClaimsConserveSwapProceeds`: nested claim consumed the combined 200 ETH first, outer claim observed zero, ETH-staker reserve stayed 100 ETH. |
| C5 | Emergency withdrawals desynchronize accounting | INVALID | `test_C5_EmergencyAccountingRemainsConserved`: LRT withdrawal did not alter totalSupply and the ETH staker received 100 ETH-equivalent lpETH. |
| C6 | Bad owner or Loop addresses strand users | INVALID | `test_C6_MaliciousLoopAddressesStillAllowTimelockExit`: full 100 ETH withdrawal worked in the disclosed seven-day window; setters are onlyAuthorized. |
| C4 | Direct ETH has no native recovery | Merged into C1 | Same direct-transfer root cause; not double-counted. |

## Fuzzing and symbolic summary

- Prepared original Foundry suite: 47 passed.
- Candidate suite: 8 tests passed plus 1 invariant.
- 50,000 fuzz runs of `testFuzz_C1_ClaimAmountEqualsBalanceDelta`: passed.
- Foundry invariant handler: 256 runs and 128,000 calls, zero reverts, passed.
- Halmos full-balance accounting check: passed over 5 paths.
- Halmos pro-rata rounding check: attempted with bounded 8/16/32/128-bit domains and Yices/Z3; timed out or hit solver errors, no counterexample and not counted as a pass.
- Echidna and Medusa: not installed.

See `fuzzing/FUZZING.md` and `report/INVARIANTS.md` for per-harness results and limitations.

## Methodology

1. Brainstorm: local scope, README invariants, build configuration, light source recon, and restaking, LST/LRT, and oracle-integration attack-vector catalogs.
2. Static analysis: Slither human-summary and targeted detectors, plus Aderyn. Slither reported 26 targeted-detector results, mainly reentrancy-event and unused-return patterns; these were manually traced rather than copied as findings.
3. Four inline vuln-hunter passes: lock/accounting, ETH conversion/claims, LRT swap/claims, and admin/state machine. All YAML was schema-validated.
4. Phase 5 cross-contract review: trust boundaries, shared accounting, upgrade path, MEV/order, and reentrancy.
5. Phase 6.5 skeptical triage: one inline triager record per Medium+ candidate, with code-path and bounty evidence.
6. Local Foundry PoCs and counter-PoCs for every recommended candidate. No mainnet fork was needed because the target was tested as a local deploy-from-source and the blind packet supplied no production addresses.
7. Severity recalibration and final report.

### Toolchain

- forge 1.10.1
- slither 0.11.2
- aderyn 0.6.8
- halmos 0.3.0
- cast and anvil present
- echidna and medusa unavailable

## Out of scope

Local `out_of_scope.txt` excludes the deployment script, interfaces, mocks, and test file from finding targets. The README also lists previous audit findings and malicious lpETH/lpETHVault configuration as publicly known. Public contest reports and findings were not accessed.

## Honest negative notes and limitations

- **Areas examined:** all external/public entry points, ETH/WETH lock accounting, emergency and timelock transitions, ETH pro-rata claims, LRT percentage claims, both calldata decoders, swap balance accounting, owner configuration, and native recovery.
- **Areas not fully examined:** production 0x exchange-proxy source and live state. The local transform model validates field layout and cross-user conservation but cannot rule out every registered 0x transformer behavior.
- **What would flip C2 into a finding:** a concrete local 0x transformation that moves another PrelaunchPoints user's assets or forces a victim claim, with measured extraction.
- **What would raise C1:** a path that forces ordinary user ETH into `receive()` after conversion without relying on a mistaken direct transfer.
- **PoCs attempted:** C1 through C6 each have a local test or counter-test under `fuzzing/` or `report/POC/`; see `_scratch/exploit-C1.md` through `exploit-C6.md`.
- **Bounty matrix limitation:** the blind packet did not include exact severity text, so no exact contest tier is claimed.

## Cite verification

All file:line citations, function names, and shown source excerpts were checked against the prepared in-scope source. The single Low finding has a passing local PoC and executable reproduce script. No em dash characters are used in generated audit files.

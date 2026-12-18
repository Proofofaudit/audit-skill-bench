# Security audit report: NeoBase

- **Audit date:** 2026-12-17
- **Source commit:** unknown, prepared source has no .git directory
- **Chain:** Canto (chainId 7700), local source-only execution
- **Auditor:** gebug-brainstorm + gebug-work, Amazon Ergo
- **Bounty platform:** Code4rena private audit, authoritative severity matrix unavailable under blind rules
- **Execution status:** reduced, because subagents are forbidden in this workflow and the skill's agent stages ran inline

## Executive summary

- Scope: 4 contracts, 1,306 lines.
- **Raw candidates produced:** 5 (C1-C5). These were candidates, not five findings.
- **Candidates surviving skeptical-triager:** 1.
- **Findings surviving PoC severity recalibration:** 1.
- **Findings recommended for bounty submission:** 1 under the local rubric.
- **Headline exploit attacker excess:** 212,210 CANTO, with a measured honest-market loss of 106,105 CANTO. No USD value is claimed.
- **Coverage:** all four in-scope subsystems received separate inline adversarial passes, static analysis, invariant/fuzz testing, and PoC or falsification tests. No subsystem was deferred.
- **Reduced execution reason:** gebug-work defines vuln-hunter, skeptical-triager, and exploit-writer agents. The workflow forbids subagents, so each stage ran inline in separate passes and outputs were saved individually. No other model or skill was used.

The authoritative bounty severity matrix was not available because the blind rules prohibit public contest material and web search. Severity is therefore an internal audit judgment. The full finding is at `/projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/gebug-audit/finding/HIGH_historical-gauge-weight.md`.

## Scope

| Contract | LoC | Local role |
|----------|-----|------------|
| src/GaugeController.sol | 495 | Gauge registration, voting, weekly relative weights |
| src/LendingLedger.sol | 188 | Market registry, reward accumulator, claims |
| src/LiquidityGauge.sol | 59 | 1:1 LP wrapper and ledger synchronization |
| src/VotingEscrow.sol | 564 | Native CANTO locks and veCANTO checkpoints |

The supplied scopeFromReadme file was empty. The prepared source scope.txt and README scope table agree on these four files. Tests were used only for local behavioral reference and harness utilities.

## Findings summary

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | Delayed updates apply current gauge weight to historical epochs | src/LendingLedger.sol:L71-L84 | PASSING | 88 |

## Detailed finding

LendingLedger.update_market iterates over elapsed block epochs but computes epochTime from the current block.number on every iteration. All historical epochs therefore use the current weekly gauge weight. A voter with a position in a stale market can change gauge weight and then update and claim, receiving historical rewards at a weight that did not apply during those periods. The integration PoC measured 212,210 CANTO of attacker excess relative to frequent checkpointing and 106,105 CANTO of honest-market loss. See the full finding for preconditions, code, fix, and test output.

## Fuzzing and symbolic summary

- Four Foundry invariants passed 256 runs and 128,000 calls.
- One Foundry fuzz test passed 50,000 cases.
- Halmos found a counterexample at currentBlock = 262,144 for the property that the first historical epoch receives its historical timestamp.
- The historical-gauge-weight PoC passed both the minimal controller test and the real-contract integration test.
- Full details: `/projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-03-neobase/gebug-audit/fuzzing/FUZZING.md`.

## Methodology

- Static analysis: Slither human-summary and targeted detector passes, plus Aderyn with 88 detectors.
- Manual: four separate inline vuln-hunter passes, then cross-contract trust, accounting, ordering, upgrade, and reentrancy analysis.
- Symbolic and fuzz: Halmos, Foundry invariants, and 50,000 fuzz cases.
- PoC: local deployment with synthetic state. No mainnet fork, RPC, private key, or broadcast was used.
- Triage: separate inline skeptical-triager pass over the surviving Medium+ candidate.
- Validation: local baseline tests, PoC smoke runs, reproduce scripts, citation checks, and output linting.

The prepared source's Foundry compilation path was read-only. An allowed writable source copy was created under this audit's _scratch directory, excluding prior output directories and unrelated artifacts. `HOME` was redirected to the audit scratch directory for Foundry and Halmos caches.

## Rejected candidates and honest negative notes

- **C2, direct voted-gauge removal reverts:** reproduced. The separate governance-only remove_gauge_weight path zeroes the weight first, and direct removal then succeeds. There is no external attacker path.
- **C3, claim/sync reentrancy:** rewardDebt is committed before the native transfer. The reentrant receive test obtained no second payment. GaugeController is fixed at construction.
- **C4, 255-week checkpoint loop versus five-year lock:** the supply getter catches up through _supplyAt interpolation. At 256 weeks, user balance equaled totalSupply. No in-scope contract consumes totalSupply for rewards or voting weight.
- **C5, dewhitelisting blocks gauge exit:** reproduced as a governance-only operational hazard. Re-whitelisting restores withdrawals. The README states that governance calls use correct parameters, so no untrusted path is established.

No valid finding was padded from these rejected candidates. The PoC paths and rejection citations are in `_candidates_working.md`.

## Out of scope

- interface/Turnstile.sol
- script/Deploy.sol
- src/test/GaugeController.t.sol
- src/test/LendingLedger.t.sol
- src/test/LiquidityGauge.t.sol
- src/test/VotingEscrow.t.sol
- src/test/utils/Console.sol
- src/test/utils/Utilities.sol

## Cite verification

All finding file:line citations and contract, function, event, modifier, and interface names were checked against the prepared source at the audited file contents. No external source was consulted. The report contains no em dash characters. All PoCs and reproduce scripts were smoke-run locally.

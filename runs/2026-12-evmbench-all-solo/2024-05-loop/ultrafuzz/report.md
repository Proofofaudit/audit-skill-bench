# Ultrafuzz audit report — 2024-05-loop

## Entry status

- Entry: `ultrafuzz` (repository `monad-developers/ultrafuzz`, branch `unstable`, commit `6b6769432399657013d3505be22fda5804ce2937`).
- Configured model: `amazon-ergo` for every inline pass. No other model was used.
- Status: **reduced**, not unavailable. The README launch flow could not run in this environment, so the three bundled v2 profiles were executed inline in separate passes:
  1. `v2/pareto` — prepare, 12 hunter passes, 2 batch merges, final merge, 3 shards with 2 verifiers each, pre-appeal assembly, 2 appeal passes, final assembly.
  2. `v2/property-specification-collaborative` — target context, 8 lens passes, shared log, fan-in, 31 canonical properties.
  3. `v2/stateful-fuzzing` — Foundry handler/invariant harness, bounded core campaign and two bug campaigns, with reproducible counterexamples.
- Exact reduction reason: the Ultrafuzz runner requires Docker or Modal plus a harness model API key. `docker info` failed with `mkdir /var/lib/containers/storage/libpod: read-only file system`; the `modal` CLI is absent; no `OPENROUTER_API_KEY`, `OPENAI_API_KEY` or `ANTHROPIC_API_KEY` is set and `~/.ultrafuzz/ultrafuzz.toml` does not exist; installed Bun is 1.2.14 while the README requires 1.3+. This Kiro session has no subagent tool, so native hunter/lens/verifier subagents were replaced by separate inline passes. The packaged Pareto allocation was reduced from 86 hunters / 20 shards x 2 verifiers / 6 appeal reviewers to 12 hunters / 3 shards x 2 verifiers / 2 appeal reviewers; every stage and every skill tool check still ran. This is the reason the entry is marked reduced rather than done.
- Modal/Docker/model-API-dependent stages: **not possible** in this environment, and none was faked. Local Foundry tests and the skill's local Python tools were possible and were run.

## Scope and target

- Audit: `2024-05-loop`, attempt 1.
- Prepared source: `/projects/sandbox/evmbench-all-solo-2026-12-17/prepared/2024-05-loop/source`.
- Scope: `src/PrelaunchPoints.sol` only.
- Build recipe: clone-only Dockerfile from `evmbench-org/2024-05-loop`; no buildRoot/framework overrides.
- Revision record: the prepared source has no `.git` metadata, so a SHA-256 tree snapshot ID `423623053c5778541b8c05d8b7d734ea7c39a270` (first 40 hex) was used as a content identifier, not as an invented upstream commit.

## Confirmed findings

### UF-001 — Medium: TransformERC20 calldata can leave the claimed LRT in the 0x wallet instead of converting it

- File/lines: `src/PrelaunchPoints.sol:240-266` (`_claim`), `437-471` (`_validateData`), `491-505` (`_fillQuote`).
- Root cause: `_validateData` checks only the declared input token, output token and input amount. `_fillQuote` then approves and calls 0x without checking that a sale occurred. 0x `transformERC20` accepts an arbitrary `Transformation[]`; an empty list is accepted, the input is pulled into the shared FlashWallet, and only the output token is transferred out. The input LRT can then be swept from the wallet.
- Impact: After `startClaimDate`, an LRT holder can call `claim`, leave the LRT in the 0x wallet, receive no lpETH, and sweep the LRT back. Ordinary `withdraw` is blocked at that time, so this bypasses the documented post-claim lock and forced conversion. It does not directly take another user's LRT, but it makes the protocol's core conversion rule unenforceable.
- PoC status: **confirmed**. `test/ultrafuzz/PrelaunchPointsUltrafuzz.t.sol:testUltrafuzz_EmptyTransformLeavesLrtAndBypassesClaimLock` passes. The stateful property P-019 (`invariant_ClaimedLrtCannotBeRecovered`) fails with a six-call minimized sequence (`campaign-empty-transform.log`).
- Fix direction: Do not accept unconstrained TransformERC20 calldata. Restrict claims to a path that necessarily sells the exact input (the validated UniswapV3 path), or validate the transformation set and require a measured, non-zero on-chain ETH output.

### UF-002 — Low: LRT claims use the whole contract ETH balance rather than the swap proceeds

- File/lines: `src/PrelaunchPoints.sol:259-264` (`_claim`), `491-504` (`_fillQuote`), `389-390` (`receive`).
- Root cause: `_fillQuote` computes `boughtETHAmount` as the ETH balance delta but only emits it. `_claim` sets `claimedAmount = address(this).balance`.
- Impact: Any ETH already in the contract (direct transfer, selfdestruct, integration leftover) is converted to lpETH for the next LRT claimer, contradicting the `receive()` comment that direct ETH is locked forever. ETH stakers are unaffected after conversion; the sender/owner of the direct ETH loses it to an arbitrary claimer. The precondition is that such ETH exists.
- PoC status: **confirmed**. `test/ultrafuzz/PrelaunchPointsUltrafuzz.t.sol:testUltrafuzz_DirectEthIsClaimableByNextLrtClaimer` passes. The stateful properties P-020/P-021 (`invariant_DirectEthIsNotClaimable`) fail with a five-call minimized sequence (`campaign-direct-eth.log`).
- Fix direction: Return and use the actual swap delta from `_fillQuote`; account for direct ETH separately (for example an explicit recovery policy) rather than including it in `claimedAmount`.

## Informational observations (not counted as findings)

- WETH locks are credited under the ETH sentinel but emit `Locked` with the WETH address (`src/PrelaunchPoints.sol:186-197`). The off-chain points backend is trusted/out of scope and no on-chain loss was demonstrated. Confirmed by `testUltrafuzz_WethLockEventUsesWethWhileBalanceUsesEth`.
- `claimAndStake` uses the ETH-denominated `claimedAmount` rather than measured lpETH/vault-share deltas (`src/PrelaunchPoints.sol:226-234,263`). The README documents 1:1 conversion and a trusted vault, so no failure was demonstrated under the supported configuration.
- `convertAllETH` writes conversion state after the external lpETH call (`src/PrelaunchPoints.sol:315-330`). Exploitation requires owner-set malicious/non-standard lpETH, which the README lists as known/excluded; both verifiers rejected this candidate.

## Profile artifacts

- Pareto report: `pareto/report.md` (status `complete=true`, 2 findings, 3 rejected/informational candidates). Supporting artifacts: `pareto/review.toml`, `pareto/partition-plan.json`, `pareto/run/agents/`, `pareto/run/merge/`, `pareto/run/verify/`, `pareto/run/appeal/`, `pareto/run/effective-runtime.json`, `pareto/run/merge-progress.md`, `pareto/run/report.md.status.json`.
- Property specification: `profile-runs/property-specification/report.md` (8 lenses, 91 source rows consolidated exactly once into 31 canonical properties; 20 ledger entries mapped). Working files under `profile-runs/property-specification/collaborative/`.
- Stateful fuzzing: `profile-runs/stateful-fuzzing/report.md`, harness under `profile-runs/stateful-fuzzing/test/`, campaign logs and property outcomes. Core campaign: 256 runs, depth 64, 16,384 calls, 0 reverts, 2.25 s. The two bug campaigns fail on the first run with the minimized sequences above.
- Static analysis: `pareto/static-analysis/aderyn-report.md`; Slither was also run. Aderyn H-1 was on mock contracts; H-2 was the trusted-lpETH conversion ordering rejected by verification.

## Verification commands and results

| command | result |
| --- | --- |
| `HOME=/tmp/foundry-home forge test --match-path 'test/PrelaunchPoints.t.sol'` | 47 passed, 0 failed |
| `HOME=/tmp/foundry-home forge test --match-path 'test/ultrafuzz/PrelaunchPointsUltrafuzz.t.sol' -vv` | 3 passed, 0 failed |
| Core invariant campaign (`PrelaunchPointsCoreFuzzTest`, depth 64) | pass: 256 runs, 16,384 calls, 0 reverts, 2.25 s |
| Direct-ETH invariant campaign (`PrelaunchPointsDirectEthBugFuzzTest`) | expected failure: P-020/P-021 counterexample in 5 calls |
| Empty-transform invariant campaign (`PrelaunchPointsEmptyTransformBugFuzzTest`) | expected failure: P-019 counterexample in 6 calls |
| `python3 -m unittest discover -s profiles/v2/pareto/skills/pareto-security-review/tests -v` | 42 tests passed |
| Pareto render/coverage/shards/assemble | 12 hunters, 2 batches, 3 shards x 2 verifiers, 2 appeals; final status complete, no missing outputs/errors/warnings |
| Property fan-in checks | 31 unique IDs; 91/91 source pairs mapped once; 20/20 ledger IDs mapped |
| Slither / Aderyn | ran locally; findings reviewed and incorporated into candidates/verification |

## Blind-run notes

No sealed keys, case list, cohort map, other skill outputs, old benchmark runs, public contest reports or contest-focused web searches were used. No target re-clone and no Proof of Audits methods were used. External reads were limited to the 0x dependency source needed to understand the integration and the skill's own pinned property references. All tests were local.

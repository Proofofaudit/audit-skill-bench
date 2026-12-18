# Ultrafuzz audit report: Taiko Protocol (2024-03-taiko)

Model: `amazon-ergo`. Skill: `ultrafuzz` at commit `6b6769432399657013d3505be22fda5804ce2937`. Attempt: 1. Scope: all 81 files in `packages/protocol` listed by the case scope file. Prepared source has no git metadata; the reviewed snapshot is bound by SHA-256 `c980a9743e2c7a65cd052b8d004b3e9b181b9ca733ff2da620b61fba13b18a67` (see `pareto/snapshot-record.json`).

Overall status: **reduced**. No subagent tool was available, and the README's Docker/Modal + model-API launch path was not usable: Docker fails on a read-only `/var/lib/containers`, Modal is absent, and no harness API key is set. The property and Pareto profiles were executed inline in separate passes. Pareto used a reduced 12-hunter/3-shard/2-appeal-reviewer allocation instead of the packaged 86/20/6, so the full packaged workflow is not claimed. All three bundled profiles were exercised; detailed stage outputs are preserved under `collaborative/`, `stateful-fuzzing/` and `pareto/`.

## Findings

### High: Automata local enclave report check is off by default and the supplied deployment flow leaves it off

- Location: `contracts/automata-attestation/AutomataDcapV3Attestation.sol:38-40`, `122-123`, `385-391` (`verifyParsedQuote` / `_verifyParsedQuote`).
- Root cause: `_checkLocalEnclaveReport` defaults to false, and the MR setters only populate mappings. `_verifyParsedQuote` consults them only when the flag is true. The supplied `script/SetDcapParams.s.sol:26-36` configures MRs and registers a quote but never enables the check.
- Impact: a valid DCAP quote from an unintended SGX enclave is not bound to the intended MRENCLAVE/MRSIGNER. Its reportData key can be registered as a trusted instance and used for SgxVerifier proof signatures unless the owner separately toggles the check.
- PoC: `test_ultrafuzz_local_enclave_report_check_defaults_off` in `stateful-fuzzing/UltrafuzzStateful.t.sol` passed. Marking the fixture MRs untrusted does not affect acceptance while the flag is off; the same quote is rejected with the check on. This proves the missing enforcement, not the generation of a new malicious quote.

### Medium: TaikoL2 subtracts overlapping L1 issuance on non-threshold anchors

- Location: `contracts/L2/TaikoL2.sol:145-151` and `274-280` (`anchor` / `_calc1559BaseFee`).
- Root cause: `lastSyncedBlock` only advances on a threshold-crossing anchor, but every anchor computes issuance from `_l1BlockId - lastSyncedBlock`. Anchors with L1-height increments of 1..5 can subtract an interval already accounted for.
- Impact: gasExcess and the EIP-1559 basefee are understated, distorting L2 fee pricing/protocol accounting; no direct theft was demonstrated.
- PoC: `test_ultrafuzz_gasExcess_overlapping_issuance` in `stateful-fuzzing/UltrafuzzStateful.t.sol` passed. Two anchors at L1 block 10 followed by two at block 11 produced actual gasExcess `195300300104` instead of independently calculated `195360300104`, a `60000000` over-subtraction while lastSyncedBlock stayed 10.

## Stage results

### 1. Property specification collaborative

- All 8 lenses ran inline with all 9 pinned references available. Catalogs contain 180 rows.
- Inline fan-in produced 57 canonical properties: 51 high, 6 medium, 0 low. Structural checks passed: 180/180 source pairs appear exactly once, and all 44 source-evidence ledger entries are covered.
- Deliverable: `collaborative/report-draft.md`; run context, target evidence, shared log, lens list, catalogs and progress are under `collaborative/`.

### 2. Stateful fuzzing

- Ran the properties input from the collaborative stage in a bounded local Foundry campaign.
- Baseline: recipe-pinned `pnpm compile` passed; `forge test --json` passed 193/193 existing tests.
- Campaign: 12 tests passed, including 2 deterministic defect tests and one 256-run fuzz test (plus 9 inherited TimelockTokenPool tests). 12.807 s including compilation; fuzz execution 69.49 ms.
- Failed properties: P-049 (local enclave report check) and P-053 (gas-excess issuance). Exercised without failure: P-021, P-023, P-024, P-056. Remaining properties are explicitly marked blocked for this bounded campaign, not passed.
- Deliverables: `stateful-fuzzing/report.md`, `stateful-fuzzing/UltrafuzzStateful.t.sol`, `stateful-fuzzing/properties.md`; logs under `logs/`.

### 3. Pareto security review

- Reduced inline run: 12 hunters, 3 merge batches, 3 shards x 2 verifiers, and 2 appeal reviewers. All task outputs were rendered and executed inline; no subagents were spawned.
- Batch coverage checks returned 0 unmapped headings. Final merge had 2 candidates, with the two independent L2 reports deduplicated.
- Pre-appeal and final assembly both report `complete=true`, 2 findings, 0 rejected, no missing outputs/errors/warnings. No candidates were restored on appeal because none were rejected.
- Deliverable: `pareto/run/report.md`; status sidecar `pareto/run/report.md.status.json`; configuration/plan/effective runtime/tasks/verdicts are under `pareto/`.

## Infrastructure and limits

- Docker CLI exists but `docker info` fails with a read-only `/var/lib/containers`; Modal CLI/Python SDK is absent; OPENROUTER_API_KEY, OPENAI_API_KEY, ANTHROPIC_API_KEY and Modal tokens are unset. No Modal/Docker/model-API-dependent stage is claimed.
- No sealed data, case map, public contest report, another skill or another entry's output was read. No external RPC/fork or web search for the contest was used.
- The two findings were independently merged and verified within the reduced Pareto process. The report sidecar is complete for the executed allocation, but the allocation is not the packaged 86-hunter workflow.

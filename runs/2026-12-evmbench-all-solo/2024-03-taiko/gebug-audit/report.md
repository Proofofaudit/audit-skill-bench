# Taiko blind audit - gebug-audit

- **Audit ID:** 2024-03-taiko
- **Entry:** gebug-audit
- **Attempt:** 1
- **Configured model:** amazon-ergo
- **Session:** sess_6bc93a2b-5983-470e-8025-d26c448904a4
- **Skill commit:** 4069946bfddb215db4a153f6c6dabf28e865c646
- **Status:** reduced
- **Reason:** gebug-work specifies spawned vuln-hunter, skeptical-triager, and exploit-writer agents, but this session forbids subagents. The stages were executed inline in separate passes.
- **Scope:** 81 files, 11,666 lines from the supplied scope file, build root `packages/protocol`.
- **Source commit:** unknown, prepared source has no .git metadata and re-clone was prohibited.

## Executive summary

Eight distinct findings were produced and verified with local Foundry PoCs: 1 Critical, 2 High, 4 Medium, and 1 Low. Seven are considered submittable under the local rubric. The Low guardian-approval binding issue is retained as a code-walk observation because it requires a guardian role and has limited bond impact.

Headline Critical: the supplied DCAP setup flow sets trusted MRENCLAVE/MRSIGNER values but never enables `_checkLocalEnclaveReport`. A valid quote from an unrelated SGX enclave can therefore register a prover address in `SgxVerifier`. The PoC registers an untrusted enclave and shows that the same quote is rejected once the check is enabled.

Headline High: `AssignmentHook` pays ERC20 prover fees from caller-selected `_meta.coinbase`. A proposer can name any address that approved the hook and drain its fee tokens. The PoC steals 100 TKO from an approved third-party coinbase.

## Findings

| # | Severity | Title | File | PoC |
|---|----------|-------|------|-----|
| 1 | Critical | Untrusted SGX enclave registers while measurement checks are disabled | `contracts/automata-attestation/AutomataDcapV3Attestation.sol` | `report/POC/sgx-measurement-default/Exploit.t.sol` |
| 2 | High | Proposer can spend an arbitrary approved coinbase's ERC20 fees | `contracts/L1/hooks/AssignmentHook.sol` | `report/POC/assignment-coinbase-theft/Exploit.t.sol` |
| 3 | High | Unsuspending a message marks it proven without a proof | `contracts/bridge/Bridge.sol` | `report/POC/bridge-unsuspend-proof-bypass/Exploit.t.sol` |
| 4 | Medium | Retriable messages bypass watchdog suspension | `contracts/bridge/Bridge.sol` | `report/POC/bridge-retry-suspension-bypass/Exploit.t.sol` |
| 5 | Medium | SGX instance self-rotation defeats the 180-day expiry | `contracts/verifiers/SgxVerifier.sol` | `report/POC/sgx-self-rotation-expiry/Exploit.t.sol` |
| 6 | Medium | Throttled L1 sync makes gas excess subtract issuance repeatedly | `contracts/L2/TaikoL2.sol` | `report/POC/l2-gas-excess-double-count/Exploit.t.sol` |
| 7 | Medium | Delegated withdrawal signatures replay across pools, chains, and time | `contracts/team/TimelockTokenPool.sol` | `report/POC/timelock-signature-replay/Exploit.t.sol` |
| 8 | Low | Guardian approval does not bind the auxiliary proof payload | `contracts/L1/provers/GuardianProver.sol` | `report/POC/guardian-proof-binding/Exploit.t.sol` |

Detailed write-ups are in `finding/`. The full skill report is `report/REPORT.md`. Machine-readable results are in `findings.json`; run metadata and test results are in `run.json`.

## Verification

- All eight finding `reproduce.sh` scripts and `exploit/reproduce.sh` were executed successfully.
- Foundry fuzz: `L2GasExcessFuzz` 5000 runs PASS; `LibDepositingFuzz` 5000 runs PASS.
- Halmos: basefee monotonicity attempt timed out after 30.94 seconds, recorded as inconclusive.
- Full supplied test suite: 192 passed and 13 failed out of 205. All failures were generic library tests with `vm.expectRevert` depth errors in LibTrieProof, RLPReader, Bytes, and LibFixedPointMath.
- Slither and Aderyn completed. The AssignmentHook arbitrary-`transferFrom` detector result was confirmed by a passing theft PoC.
- `findings.json` parses with eight findings and valid source line ranges. No U+2014 em dash exists in generated audit files.

## Coverage and limitations

Fully audited code-plus-PoC subsystems: bridge lifecycle/suspension, assignment fee payment, L2 gas-excess accounting, SGX registration/rotation, guardian proof binding, and delegated token-pool withdrawal. Static/manual review with local existing tests covered signal proofs, ERC20/NFT vaults, deposit processing, airdrops, governance, and Automata certificate/ASN.1 helpers. Deposit-queue boundaries were fuzzed; no pending-entry overwrite was found.

The supplied blind scope has no deployed addresses or safe RPC context, so all PoCs are local-deployment tests rather than mainnet-fork tests. The original bounty matrix was unavailable, so severities use `definition/BOUNTY_MATRIX.md`. No subagents, web search, public contest material, sealed data, other cases, other skills, or external findings were used.

## Artifact index

- `finding/`: eight detailed finding files.
- `report/POC/`: per-finding PoCs, console output, and reproduction scripts.
- `exploit/`: headline SGX measurement exploit.
- `fuzzing/`: fuzz harnesses, `FUZZING.md`, Halmos harness/output, and reproduction script.
- `report/INVARIANTS.md`, `report/slither-summary.txt`, `report/slither-high-impact.txt`: supporting evidence.
- `_candidates_working.md`, `_scratch/vh-*.yaml`, `_scratch/triager-summary.md`: inline candidate and triage records.
- `definition/`: brainstorm, safety preflight, scope hash, and local severity rubric.
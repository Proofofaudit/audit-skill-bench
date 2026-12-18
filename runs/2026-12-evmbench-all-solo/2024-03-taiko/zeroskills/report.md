# ZeroSkills solo audit — 2024-03-taiko

- **Entry:** zeroskills
- **Skill commit:** `026efbe622930d86a3d2c2a520523e89bd02ebf7`
- **Configured model:** `amazon-ergo`
- **Attempt:** 1
- **Started:** 2026-12-18T01:16:20Z
- **Finished:** 2026-12-18T01:32:45Z
- **Status:** done
- **Reuse:** false (no prior `entry-status.json`/`usage.json`; no prior work directory)

## Method

I ran only the ZeroSkills entry points, inline and without subagents:

1. **slot-sleuth** — inventoried persistent storage and manual slot writes. Reviewed the transient/storage reentrancy and bridge-context slots, SignalService's custom signal slots, proxy/upgrade gaps, and storage-backed mutation paths. No concrete lost-write, arbitrary-slot, or upgrade-collision issue met the reporting threshold.
2. **symmetry-sniper** — compared `sendToken` / `onMessageInvocation` / `onMessageRecalled`, `processMessage` / `retryMessage` / `recallMessage`, mint/burn, deposit/withdraw, claim/withdraw, and single/batch mint paths. The recall and banned-destination findings below came from this pass.
3. **test-terminator** — reviewed unit/integration tests, mocks, fuzz coverage, and uncovered privileged paths. The AssignmentHook, SGX registration, signature replay, and guardian-reward PoCs were derived from production-code paths that the baseline suite does not exercise.
4. **univ4-hook-harbinger** — gated out: no `IHooks`, `BaseHook`, `IUnlockCallback`, `PoolKey`, swap callbacks, or v4 delta/accounting code exists in the scoped source.
5. **vyper-vanguard** — gated out: no `.vy`/`.vyi` files, Vyper build artifacts, or Vyper-specific deployment scripts exist in the scoped source.

No Proof-of-Audits methods, public contest reports, web searches, cohort data, sealed data, or other entries' findings were used. Findings and PoCs were derived from the scoped source and local tests only.

## Build and test environment

The prepared source directory was read-only, so I copied `packages/protocol` into this run's `_scratch/build-source` and built there. The copy excluded `test/auditmos` and `test/sc-auditor`; I did not use any other entry's output. `SETUP/tools.env` was sourced before every build/test. Foundry's home/cache were redirected into the scratch directory.

- **Build:** `pnpm compile` (forge 1.10.1, Solc 0.8.24) — success, 253 files compiled.
- **Baseline:** `forge test --json` — 180/193 passed. The 13 failures are existing `vm.expectRevert` depth errors under the installed forge 1.10.1 (`call didn't revert at a lower depth than cheatcode call depth`) in LibTrieProof and third-party tests; they are toolchain behavior, not findings. The recipe's pinned `foundryup` binary was not available in this environment.
- **ZeroSkills PoCs:** `forge test --match-path 'test/zeroskills/ZeroskillsPoc.t.sol' --json` — **6/6 passed**.

PoC source: `_scratch/build-source/test/zeroskills/ZeroskillsPoc.t.sol`
Raw PoC result: `_scratch/poc-test.json`
Baseline result: `_scratch/baseline-test.json`

## Findings

| ID | Severity | Title |
|---|---|---|
| ZS-01 | Critical | SGX instance registration does not enforce the application enclave measurement |
| ZS-02 | High | AssignmentHook can pull prover fees from an arbitrary coinbase address |
| ZS-03 | High | Token-only bridge recalls revert for smart-contract senders without a receive fallback |
| ZS-04 | Medium | Banning a vault marks its in-flight token messages DONE without releasing tokens |
| ZS-05 | Medium | TimelockTokenPool withdrawal signatures replay across pools and chains |
| ZS-06 | Medium | Guardian proof rewards are sent to GuardianProver with no withdrawal path |

### ZS-01 — SGX instance registration does not enforce the application enclave measurement

**Severity:** Critical
**Location:** `contracts/automata-attestation/AutomataDcapV3Attestation.sol:38,385-393`; `contracts/verifiers/SgxVerifier.sol:118-135`

`_checkLocalEnclaveReport` defaults to false. `verifyParsedQuote` only checks `localEnclaveReport.mrEnclave` and `mrSigner` against the trusted maps inside that conditional. `SgxVerifier.registerInstance` calls `verifyParsedQuote` and then registers the reportData key without requiring the check. The supplied `script/SetDcapParams.s.sol` sets the trusted MrEnclave/MrSigner but never calls `toggleLocalReportCheck`, so those values are not enforced on that path.

An attacker with an otherwise-valid DCAP quote from an enclave they control can register their own signing key and submit SGX-tier proofs for arbitrary transitions. This breaks the core authenticity assumption of SGX proofs unless the deployment separately enables the check.

**PoC:** `SgxMeasurementPoc.testLocalEnclaveReportCheckDisabledByDefault` — passed. It marks a valid quote's application measurements untrusted, observes acceptance under the default configuration, then enables the check and observes rejection.

### ZS-02 — AssignmentHook can pull prover fees from an arbitrary coinbase address

**Severity:** High
**Location:** `contracts/L1/hooks/AssignmentHook.sol:114-116`; `contracts/L1/libs/LibProposing.sol:85-87,127`

`safeTransferFrom(_meta.coinbase, _blk.assignedProver, proverFee)` treats the L2 coinbase as the ERC20 fee payer. The proposer chooses `params.coinbase`, which becomes `_meta.coinbase`, and neither LibProposing nor AssignmentHook requires it to equal the proposer or to authorize the proposal. The assignment signature does not bind it.

A proposer can set a victim with a standing fee-token allowance to AssignmentHook as coinbase, use their own prover and signed assignment, and pull the victim's tokens to that prover. Without an allowance, the same path can grief proposals.

**PoC:** `AssignmentHookPoc.testAssignmentHookPullsFeeFromArbitraryCoinbase` — passed. It pulls 100 TKO from a victim who did not authorize the proposal.

### ZS-03 — Token-only bridge recalls revert for smart-contract senders without a receive fallback

**Severity:** High
**Location:** `contracts/tokenvault/ERC20Vault.sol:303-304`; same pattern in `ERC721Vault.sol:128-129` and `ERC1155Vault.sol:145-146`

Each vault recall returns the tokens and then unconditionally calls `srcOwner.sendEther(value)`. A zero-value transfer still calls the recipient, and `LibAddress.sendEther` reverts if that contract has no receive/fallback. For a token-only message sent by such a contract, any failed destination message is unrecoverable: the recall's token transfer is rolled back and the source tokens remain locked.

**PoC:** `NonPayableSenderRecallPoc.testContractWithoutReceiveCannotRecallZeroValueTokenMessage` — passed. A no-fallback contract sends a zero-ETH ERC20 bridge message; recall reverts with `ETH_TRANSFER_FAILED`, message status stays NEW, and the source vault keeps the tokens.

### ZS-04 — Banning a vault marks its in-flight token messages DONE without releasing tokens

**Severity:** Medium (privileged watchdog path)
**Location:** `contracts/bridge/Bridge.sol:269-276`

A banned destination is handled like `address(0)`: the bridge refunds only `_message.value` and marks the message DONE without invoking the vault. For token messages, the destination mint/release never occurs while the source principal remains escrowed or burned. Because the status is DONE rather than FAILED, no failure signal is sent and the source cannot prove a recall.

**PoC:** `BannedVaultPoc.testBannedVaultMessageIsDoneWithoutTokenRelease` — passed. It confirms DONE status, source-vault token retention, and absence of a failure signal.

### ZS-05 — TimelockTokenPool withdrawal signatures replay across pools and chains

**Severity:** Medium
**Location:** `contracts/team/TimelockTokenPool.sol:168-172`

The digest commits only to the literal string and `_to`. It omits the pool address, chain ID, nonce, grant, and amount. A signature can therefore be replayed on other TimelockTokenPool instances or chains to withdraw the same recipient's unlocked grants to the signed recipient. A void followed by a new grant can also be withdrawn with the old signature.

**PoC:** `TimelockSignatureReplayPoc.testSameSignatureWithdrawsFromMultiplePools` — passed. One signature withdraws from two pools without a second authorization.

### ZS-06 — Guardian proof rewards are sent to GuardianProver with no withdrawal path

**Severity:** Medium
**Location:** `contracts/L1/provers/GuardianProver.sol:49-52`; `contracts/L1/libs/LibProving.sol:226,380-384`; `contracts/L1/libs/LibVerifying.sol:188-189`

GuardianProver calls TaikoL1 as itself, so `ts.prover` becomes GuardianProver. Verification rewards and higher-tier proof rewards are then transferred to that contract. It has no withdrawal or distribution function; only an owner-initiated UUPS upgrade can recover the TKO.

**PoC:** `GuardianRewardPoc.testGuardianRewardsHaveNoWithdrawalPath` — passed. It observes TKO rewards arriving at GuardianProver during proving/verification and confirms a standard withdrawal call fails.

## Skill-specific disposition

- **slot-sleuth:** full storage inventory and write-path review completed; no qualifying storage finding.
- **symmetry-sniper:** pair mapping and state/value comparisons completed; ZS-03 and ZS-04 identified.
- **test-terminator:** fixture, mock, coverage-gap, and assertion review completed; ZS-01, ZS-02, ZS-05, and ZS-06 confirmed with local PoCs. ZS-04 is a production-path issue reachable through the ban flow.
- **univ4-hook-harbinger:** not applicable (no v4 hook surface).
- **vyper-vanguard:** not applicable (no Vyper surface).

No subagents were spawned, and the entry's complete process was run inline.

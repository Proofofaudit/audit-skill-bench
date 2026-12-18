# Trail of Bits audit: 2024-03-taiko

- Entry: `trailofbits` (README Smart Contract Security / Solidity review path)
- Skill commit: `c8b882174a4a67ef0ff56ea9eb1f02fd62e764e5`
- Attempt: 2
- Configured model: `amazon-ergo`
- Status: `reduced`
- Reason: audit-context-building requires per-function `function-analyzer` subagents through Workflow/Task. This session forbids subagents, so orientation, 12 inline function analyses, and synthesis were run as separate inline passes. All other selected stages ran.

## Scope and method

Reviewed the supplied `packages/protocol` scope with context building, Slither, entry-point analysis, secure-workflow checks, manual data-flow review, and independent Foundry PoCs. The context dossier is in `audit-context/DOSSIER.md`; the 12 function records are in `audit-context/functions/`. The complete Slither entry-point inventory is in `entry-points-clean.txt` and the classified review is in `entry-point-analysis.md`.

Slither ran 57 detectors over 158 contracts and produced 40 raw results. Manual triage rejected the arithmetic, concatenation, reentrancy, uninitialized-local, and token-return alerts where the code establishes the required behavior; the surviving findings are below. The principal raw-data artifacts are `slither.json`, `entry-points.txt`, `function-summary.txt`, `vars-and-auth.txt`, and `inheritance-graph.dot`.

The UUPS and token paths were reviewed manually. Core EssentialContract constructors disable initializers, upgrades are owner-only, and contracts carry storage gaps. `slither-check-upgradeability`, `slither-check-erc`, Echidna, Manticore, and Graphviz were not installed, so their dedicated checks/rendering could not be run. Security properties were documented in `security-properties.md`; the inheritance graph was generated in DOT format.

## Findings

### 1. High: AssignmentHook lets a proposer charge an arbitrary approved coinbase

- File/lines: `contracts/L1/hooks/AssignmentHook.sol`, L113-L115 (payer selection also depends on L73-L75 in `LibProposing.sol`)
- Function: `onBlockProposed`
- Description: The ERC20 fee branch calls `safeTransferFrom(_meta.coinbase, _blk.assignedProver, proverFee)`. A proposer can put any account in `_meta.coinbase`; `LibProposing` only substitutes `msg.sender` when that field is zero. The assignment signature does not commit to `_meta.coinbase` (L139-L155), and there is no check that the coinbase authorized this proposal. Anyone can therefore select an account that has approved AssignmentHook and route that account's tokens to the assigned prover. Normal prior use of the hook can leave the required allowance in place.
- PoC/test status: **PASS**, `test_assignment_fee_can_be_pulled_from_arbitrary_coinbase`. An account with a 1,000-token balance and an unlimited hook allowance is named as coinbase; the hook transfers 100 tokens to the assigned prover without that account submitting the proposal.

### 2. High: SGX verifier permits an instance to renew its own key indefinitely

- File/lines: `contracts/verifiers/SgxVerifier.sol`, L157-L181 and L220-L234
- Function: `verifyProof`
- Description: The proof supplies `newInstance` as arbitrary calldata. The contract authenticates only `oldInstance`, then `_replaceInstance` stores `newInstance` and resets `validSince`. It does not require a different key, a new attestation, or `addressRegistered[newInstance]`. A valid instance can name itself and reset the 180-day expiry on every proof, defeating key rotation and expiry. A compromised key can likewise retain valid status indefinitely.
- PoC/test status: **PASS**, `test_sgx_instance_can_renew_itself_without_rotation`. At `validSince + INSTANCE_EXPIRY - 1`, the old key signs a proof naming itself; the instance remains registered and `validSince` becomes the current timestamp.

### 3. High: Attestation starts with local enclave measurement verification disabled

- File/lines: `contracts/automata-attestation/AutomataDcapV3Attestation.sol`, L38, L122-L124, L383-L394; admission path in `contracts/verifiers/SgxVerifier.sol` L128
- Function: `_verifyParsedQuote` / `registerInstance`
- Description: `_checkLocalEnclaveReport` defaults to false and is only changed by the owner-only toggle. The MRENCLAVE and MRSIGNER checks are inside `if (_checkLocalEnclaveReport)`. `SgxVerifier.registerInstance` accepts a quote solely on `verifyParsedQuote` and does not establish that the check is enabled. In the default state, an Intel-signed quote from an unrelated enclave can be admitted as a Taiko SGX prover. This is deployment-dependent, but neither contract enforces the required secure configuration.
- PoC/test status: **PASS**, `test_untrusted_measurement_accepted_while_local_check_is_off`. With both sample measurements removed from the trusted maps, a valid quote is accepted while the default flag is off and rejected after one toggle.

### 4. High: Bridge watchdog can mark an arbitrary unproven message proven

- File/lines: `contracts/bridge/Bridge.sol`, L82-L91; consumed at L235-L244
- Function: `suspendMessages`
- Description: Unsuspending writes `proofReceipt[msgHash].receivedAt = uint64(block.timestamp)` for any supplied hash, including a message that was never sent or proven. `processMessage` treats every nonzero `receivedAt` as `isMessageProven` and skips `_proveSignalReceived`. The owner or `bridge_watchdog` can therefore forge proof state and execute arbitrary destination messages against bridge liquidity. The role is restricted, but its intended suspension capability should not confer the ability to create valid cross-chain messages.
- PoC/test status: **PASS**, `test_unsuspend_marks_arbitrary_message_as_proven`. An unsent message is unsuspended, then processed with an empty proof; status becomes DONE and the destination account receives Ether.

### 5. Medium: L2 anchor repeatedly subtracts the same L1 issuance from gasExcess

- File/lines: `contracts/L2/TaikoL2.sol`, L145-L152 and L270-L280
- Function: `anchor`, `_calc1559BaseFee`
- Description: `_calc1559BaseFee` subtracts `(_l1BlockId - lastSyncedBlock) * gasTargetPerL1Block` from the current excess on every anchor. `anchor` updates `lastSyncedBlock` only after a greater-than-five-block jump. Consecutive anchors therefore reuse the same baseline and charge overlapping intervals; repeating an L1 ID subtracts the same issuance again. This can drive the basefee toward 1 and breaks the fee/issuance invariant even though only golden touch can submit anchors.
- PoC/test status: **PASS**, `test_anchor_subtracts_same_l1_issuance_repeatedly`. Anchoring at L1 block 101 twice with an unchanged `lastSyncedBlock` of 100 reduces gasExcess by `gasTargetPerL1Block - 1` each time.

### 6. Medium: A reverting refund recipient permanently strands a bridge message

- File/lines: `contracts/bridge/Bridge.sol`, L295-L307; helper at `contracts/libs/LibAddress.sol` L27-L33
- Function: `processMessage`
- Description: Refunds happen after the destination invocation and status update. `sendEther` reverts if `refundTo` cannot receive Ether, rolling back the invocation and leaving `messageStatus` as NEW. Retrying requires RETRIABLE, which is never reached, and no failed signal is emitted for recall. A sender can use a reverting refund contract to permanently lock the message and its value, and an integration can reach the same state if a refund target later loses its receive path.
- PoC/test status: **PASS**, `test_reverting_refund_strands_message`. The destination call would succeed, but the refund reverts; status remains NEW and `retryMessage(..., true)` reverts with `B_NON_RETRIABLE`.

### 7. Medium: Timelock withdrawal signature can be replayed for future unlocks

- File/lines: `contracts/team/TimelockTokenPool.sol`, L166-L174 and L208-L220
- Function: `withdraw(address,bytes)`
- Description: The signed payload contains only the literal and `_to`. It has no nonce, amount, vesting period, contract address, chain ID, or expiry. Anyone can resubmit the same signature as more tokens unlock and withdraw each new tranche to `_to`. The recipient cannot revoke or scope the authorization. Tokens still go to the signed destination, so this is a loss of authorization control and timing rather than direct theft.
- PoC/test status: **PASS**, `test_signed_withdraw_replays_for_future_unlocks`. One signature withdraws 500 tokens at the midpoint and the identical signature withdraws the remaining 500 after the vesting period.

## Build and test results

- `pnpm compile`: initially failed because the sandbox could not write the Solidity compiler cache under `/root`. Re-running the same Forge build with `HOME` pointed at this entry's writable `.home` directory succeeded (263 files, Solc 0.8.24).
- Full `forge test --json`: 192 passed, 13 failed. Every failure reports `call didn't revert at a lower depth than cheatcode call depth`; these are existing expected-revert tests under the installed Forge 1.10.1 and are not audit PoC failures. Raw JSON is `forge-test.json`.
- Independent audit PoCs: **7 passed, 0 failed, 0 skipped**. Source is `pocs/TrailOfBitsAuditPoc.t.sol`; output is `poc-test.log`. Command: `forge test --match-path 'test/kiro-trailofbits/*.t.sol' -vv` while the PoC source was temporarily under the test root. The source was then moved into this output directory, leaving the prepared test tree clean.

## Coverage limits

- Actual deployment resolver/role/attestation configuration and the L2 node implementation were not supplied.
- Dedicated upgradeability/ERC printers and fuzz/formal tools were unavailable; manual checks are recorded above.
- Slither's 40 raw alerts were triaged manually and are not all reported as vulnerabilities.

# 🔐 contract-auditor — 2024-03-taiko

`contracts/common/IAddressManager.sol` · `contracts/common/AddressManager.sol` · `contracts/common/IAddressResolver.sol` · `contracts/common/AddressResolver.sol` · `contracts/common/EssentialContract.sol` · `contracts/libs/Lib4844.sol` · `contracts/libs/LibAddress.sol` · `contracts/libs/LibMath.sol` · `contracts/libs/LibTrieProof.sol` · `contracts/L1/gov/TaikoGovernor.sol` · `contracts/L1/gov/TaikoTimelockController.sol` · `contracts/L1/hooks/IHook.sol` · `contracts/L1/hooks/AssignmentHook.sol` · `contracts/L1/ITaikoL1.sol` · `contracts/L1/libs/LibDepositing.sol` · `contracts/L1/libs/LibProposing.sol` · `contracts/L1/libs/LibProving.sol` · `contracts/L1/libs/LibUtils.sol` · `contracts/L1/libs/LibVerifying.sol` · `contracts/L1/provers/GuardianProver.sol` · `contracts/L1/provers/Guardians.sol` · `contracts/L1/TaikoData.sol` · `contracts/L1/TaikoErrors.sol` · `contracts/L1/TaikoEvents.sol` · `contracts/L1/TaikoL1.sol` · `contracts/L1/TaikoToken.sol` · `contracts/L1/tiers/ITierProvider.sol` · `contracts/L1/tiers/DevnetTierProvider.sol` · `contracts/L1/tiers/MainnetTierProvider.sol` · `contracts/L1/tiers/TestnetTierProvider.sol` · `contracts/L2/CrossChainOwned.sol` · `contracts/L2/Lib1559Math.sol` · `contracts/L2/TaikoL2.sol` · `contracts/L2/TaikoL2EIP1559Configurable.sol` · `contracts/signal/ISignalService.sol` · `contracts/signal/LibSignals.sol` · `contracts/signal/SignalService.sol` · `contracts/bridge/IBridge.sol` · `contracts/bridge/Bridge.sol` · `contracts/tokenvault/adapters/USDCAdapter.sol` · `contracts/tokenvault/BridgedERC20.sol` · `contracts/tokenvault/BridgedERC20Base.sol` · `contracts/tokenvault/BridgedERC721.sol` · `contracts/tokenvault/BridgedERC1155.sol` · `contracts/tokenvault/BaseNFTVault.sol` · `contracts/tokenvault/BaseVault.sol` · `contracts/tokenvault/ERC1155Vault.sol` · `contracts/tokenvault/ERC20Vault.sol` · `contracts/tokenvault/ERC721Vault.sol` · `contracts/tokenvault/IBridgedERC20.sol` · `contracts/tokenvault/LibBridgedToken.sol` · `contracts/thirdparty/nomad-xyz/ExcessivelySafeCall.sol` · `contracts/thirdparty/optimism/Bytes.sol` · `contracts/thirdparty/optimism/rlp/RLPReader.sol` · `contracts/thirdparty/optimism/rlp/RLPWriter.sol` · `contracts/thirdparty/optimism/trie/MerkleTrie.sol` · `contracts/thirdparty/optimism/trie/SecureMerkleTrie.sol` · `contracts/thirdparty/solmate/LibFixedPointMath.sol` · `contracts/verifiers/IVerifier.sol` · `contracts/verifiers/GuardianVerifier.sol` · `contracts/verifiers/SgxVerifier.sol` · `contracts/team/airdrop/ERC20Airdrop.sol` · `contracts/team/airdrop/ERC20Airdrop2.sol` · `contracts/team/airdrop/ERC721Airdrop.sol` · `contracts/team/airdrop/MerkleClaimable.sol` · `contracts/team/TimelockTokenPool.sol` · `contracts/automata-attestation/AutomataDcapV3Attestation.sol` · `contracts/automata-attestation/interfaces/IAttestation.sol` · `contracts/automata-attestation/interfaces/ISigVerifyLib.sol` · `contracts/automata-attestation/lib/EnclaveIdStruct.sol` · `contracts/automata-attestation/lib/interfaces/IPEMCertChainLib.sol` · `contracts/automata-attestation/lib/PEMCertChainLib.sol` · `contracts/automata-attestation/lib/QuoteV3Auth/V3Parser.sol` · `contracts/automata-attestation/lib/QuoteV3Auth/V3Struct.sol` · `contracts/automata-attestation/lib/TCBInfoStruct.sol` · `contracts/automata-attestation/utils/Asn1Decode.sol` · `contracts/automata-attestation/utils/BytesUtils.sol` · `contracts/automata-attestation/utils/RsaVerify.sol` · `contracts/automata-attestation/utils/SHA1.sol` · `contracts/automata-attestation/utils/SigVerifyLib.sol` · `contracts/automata-attestation/utils/X509DateUtils.sol` · default · 2026-12-17

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | SGX Registration Does Not Bind the Taiko Enclave |
| 2 | High | AssignmentHook Pulls Prover Fees From Unbound Coinbase |
| 3 | Medium | Final Guardian Can Replace Approved Proof Payload |
| 4 | Low | Watchdog Can Forge Message Receipts and Release Bridge Assets |
| 5 | Low | Zero Withdrawal Window Freezes Airdrop Withdrawals |
| 6 | Design | Rebasing Canonical Tokens Break Vault Solvency |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| TaikoL1 | 8 / 8 | DFS by proposal, proof, verification, and deposit agents |
| AssignmentHook | 2 / 2 | DFS by proposal agent; TKO/tier-provider boundary checks |
| LibDepositing | 1 / 1 | Deposit entry/process/fee paths, line-by-line |
| GuardianProver | 2 / 2 | DFS by proving agent; approval-to-proof payload binding |
| Guardians | 1 / 1 | DFS by proving agent; threshold/version/bitmap semantics |
| GuardianVerifier | 2 / 2 | DFS by proving agent |
| SgxVerifier | 5 / 5 | DFS by proving/attestation agent; instance lifecycle and proof replacement |
| AutomataDcapV3Attestation | 8 / 8 | DFS by attestation agent; parser/TCB/cert-chain boundaries |
| Bridge | 7 / 7 | DFS by bridge agent; proof receipts, status machine, context and refunds |
| SignalService | 5 / 5 | DFS by bridge agent; multihop proof and cache paths |
| ERC20Vault | 4 / 4 | DFS by vault agent; canonical/bridged token paths |
| ERC721Vault | 3 / 3 | DFS by vault agent; NFT callbacks and amount/ID arrays |
| ERC1155Vault | 3 / 3 | DFS by vault agent; batch callbacks and amount/ID arrays |
| BridgedERC20Base | 3 / 3 | DFS by vault agent; migration and mint/burn authorization |
| BridgedERC20 | 3 / 3 | Init/mint/burn/transfer hooks reviewed |
| BridgedERC721 | 3 / 3 | Init/mint/burn/transfer hooks reviewed |
| BridgedERC1155 | 4 / 4 | Init/mint/mintBatch/burn/transfer hooks reviewed |
| TaikoL2 | 3 / 3 | DFS by L2 agent; anchor, basefee and withdrawal paths |
| TaikoL2EIP1559Configurable | 1 / 1 | Config setter and bounds reviewed |
| CrossChainOwned | 1 / 1 | Bridge-context-gated self-call reviewed |
| TaikoToken | 5 / 5 | Token/snapshot/vote and transfer restrictions reviewed |
| TimelockTokenPool | 5 / 5 | Grant/void/vesting/withdraw/cost paths reviewed |
| ERC20Airdrop | 2 / 2 | Claim and delegation path reviewed |
| ERC20Airdrop2 | 3 / 3 | Claim/window/withdraw path reviewed |
| ERC721Airdrop | 2 / 2 | Claim and receiver path reviewed |
| MerkleClaimable | 1 / 1 | Merkle verification and config path reviewed |
| TaikoGovernor | 2 / 2 | Proposal compatibility and governance overrides reviewed |
| TaikoTimelockController | 1 / 1 | Initialization and min-delay behavior reviewed |
| AddressManager | 2 / 2 | Address-setting and resolver path reviewed |
| EssentialContract / AddressResolver | 2 / 2 | Pause, UUPS, resolver, and transient reentrancy paths reviewed |
| Interfaces, data structures, and libraries | 0 / 0 | Full review of scoped views/pure helpers, RLP/trie, attestation parsing, math, and utility code; no uncovered state-changing entry points |

No coverage gaps at the assigned entry points. Follow-up hunting was not needed: all six inline passes covered their assigned call paths, and the final merge checked cross-subsystem state coupling and candidate composability. The entry is reduced solely because subagents are prohibited in this session; the context/analysis and all six hunt-agent stages were executed inline in separate passes.

---

## [Critical] 1. SGX Registration Does Not Bind the Taiko Enclave

> `SgxVerifier.registerInstance(attestation)`
>   → `AutomataDcapV3Attestation.verifyParsedQuote(attestation)`
>     → Intel DCAP/QE/TCB checks, local enclave identity check skipped
>       → `SgxVerifier._addInstances(attackerAddress, false)`
>         → `TaikoL1.proveBlock(...)` accepts attacker-signed transition
>           → forged state root → **Bridge/vault drain**

`AutomataDcapV3Attestation._verifyParsedQuote` · guard: **none for local enclave identity by default**

**Precondition** — the attacker controls an SGX enclave/platform capable of producing a valid Intel DCAP quote, can set its local report `reportData` to an attacker-controlled key, waits `INSTANCE_VALIDITY_DELAY` (1 day), and supplies the SGX validity bond. No protocol role or victim signature is needed.

**Impact** — an arbitrary non-Taiko enclave becomes a valid SGX prover and can sign arbitrary L2 `blockHash`/`stateRoot` transitions. After such a transition verifies and syncs to SignalService, the attacker can forge L2-to-L1 messages and release Bridge ETH or vault assets; the rollup's core state-validity invariant is broken.

**Description** — `_checkLocalEnclaveReport` is a private boolean that defaults to false and `_verifyParsedQuote` skips MRENCLAVE/MRSIGNER checks unless it is true; because `SgxVerifier.registerInstance` accepts any quote for which `verifyParsedQuote` returns true, a genuine Intel quote for an attacker-controlled enclave is sufficient to register a prover.

**Assumptions** — assumes the Automata verifier is enabled in AddressManager and the deployment leaves the optional switch at its default. The provided `SetDcapParams` script sets trusted MRENCLAVE/MRSIGNER values but never calls `toggleLocalReportCheck()`, so the default is the relevant state. A local test confirmed that a quote verifies while both local MRs are explicitly removed from the trusted mappings, and stops verifying after enabling the switch.

```diff
- bool private _checkLocalEnclaveReport;
+ // Secure default: reject unless the local enclave identity is explicitly trusted.
+ bool private _checkLocalEnclaveReport = true;
```

---

## [High] 2. AssignmentHook Pulls Prover Fees From Unbound Coinbase

> `TaikoL1.proposeBlock(params, txList)`
>   → `LibProposing.proposeBlock(...)`
>     → `AssignmentHook.onBlockProposed(blk, meta, data)`
>       → `IERC20(feeToken).safeTransferFrom(meta.coinbase, assignedProver, proverFee)`
>         → **drain payer's approved fee-token balance**

`AssignmentHook.onBlockProposed` · guard: **onlyFromNamed("taiko")** (caller is TaikoL1; the token payer has no consent check)

**Precondition** — a victim has approved AssignmentHook for an ERC-20 fee token and retains allowance; the attacker acts as proposer and assigned prover (or colludes with them), sets `params.coinbase` to the victim, signs a valid assignment, and chooses an arbitrary `proverFee`.

**Impact** — the victim's approved fee-token balance is transferred to the attacker-selected assigned prover. The amount is bounded only by allowance, not by a protocol fee, and repeated proposals can drain the allowance.

**Description** — `onBlockProposed` uses proposer-controlled `_meta.coinbase` as the `from` account for `safeTransferFrom` but never requires that payer to authorize the assignment; the assigned prover's signed hash does not include `_meta.coinbase`, so that signature cannot supply the payer's consent either.

**Assumptions** — the victim must have an outstanding ERC-20 allowance to AssignmentHook. A local Foundry PoC used the standard test helper, which approves AssignmentHook, set `coinbase` to a different token holder, and confirmed a 50 TKO transfer from that holder to the assigned prover.

```diff
 struct Input {
     ProverAssignment assignment;
     uint256 tip;
+    bytes payerSignature;
 }

+// Require the payer to sign the assignment terms before pulling its tokens.
+if (!_meta.coinbase.isValidSignature(hash, input.payerSignature)) {
+    revert HOOK_ASSIGNMENT_INVALID_SIG();
+}
 IERC20(assignment.feeToken).safeTransferFrom(
     _meta.coinbase, _blk.assignedProver, proverFee
 );
```

---

## [Medium] 3. Final Guardian Can Replace Approved Proof Payload

> `GuardianProver.approve(meta, tran, proof)`
>   → `hash = keccak256(abi.encode(meta, tran))`
>     → threshold approval bits for that hash
>       → `TaikoL1.proveBlock(meta.id, abi.encode(meta, tran, proof))`
>         → `RETURN_LIVENESS_BOND` accepted → **liveness penalty bypassed**

`GuardianProver.approve` · guard: **guardian threshold** (does not cover `_proof`)

**Precondition** — a guardian submits the final approving call after other guardians approved the same `(meta, tran)`; the assigned prover may collude to obtain the liveness refund.

**Impact** — the submitting guardian can unilaterally change execution-relevant `TierProof.data` that the other guardians did not approve. Supplying the 32-byte `RETURN_LIVENESS_BOND` constant refunds the assigned prover's liveness bond and clears it before verification, defeating the liveness penalty without collective approval.

**Description** — the guardian approval hash covers only `_meta` and `_tran`, not `_proof` or its data, while the threshold-triggering call forwards the caller's `_proof` to TaikoL1; LibProving interprets `RETURN_LIVENESS_BOND` from that unbound payload.

**Assumptions** — one guardian must be willing to alter the payload; other guardian approvals are replayed from the same contract state. A local PoC used two honest approvals with empty proof data and a third call with the return-liveness payload; the block's liveness bond became zero and 1 TKO returned to the assigned prover.

```diff
- bytes32 hash = keccak256(abi.encode(_meta, _tran));
+ bytes32 hash = keccak256(abi.encode(_meta, _tran, _proof));
```

---

## [Low] 4. Watchdog Can Forge Message Receipts and Release Bridge Assets

> `Bridge.suspendMessages([forgedMsgHash], false)`
>   → `proofReceipt[forgedMsgHash].receivedAt = now`
>     → `Bridge.processMessage(forgedMessage, "")`
>       → proof skipped because `receivedAt != 0`
>         → status DONE / asset release

`Bridge.suspendMessages` · guard: **onlyFromOwnerOrNamed("bridge_watchdog")**

**Precondition** — the attacker controls the bridge_watchdog role or owner and the target bridge holds ETH or vault assets. No valid source-chain message or Merkle proof is required.

**Impact** — the watchdog can mark an arbitrary message hash as received, then process a fabricated message and redirect bridge-held ETH or invoke an arbitrary destination. On L2 the invocation delay can be zero; on L1 the configured delay applies but the forged receipt remains valid.

**Description** — `suspendMessages` writes `proofReceipt[msgHash].receivedAt` for any caller-supplied hash, and `processMessage` treats every nonzero `receivedAt` as proof of receipt; no state distinguishes a watchdog-suspended receipt from a cryptographically proven one, so the suspend authority becomes message-forgery and asset-release authority.

---

## [Low] 5. Zero Withdrawal Window Freezes Airdrop Withdrawals

> `ERC20Airdrop2.init(..., withdrawalWindow = 0)`
>   → `claim()` succeeds
>     → after `claimEnd`, `withdraw(user)`
>       → `getBalance(user)` divides by zero → **all withdrawals revert**

`ERC20Airdrop2.getBalance` · guard: **ongoingWithdrawals** (passes after claimEnd)

**Precondition** — the airdrop is initialized with `_withdrawalWindow == 0`; no later setter can correct it.

**Impact** — every post-claim withdrawal reverts, permanently locking all claimed tokens in the configured vault. The claim path and withdrawal-window check do not protect against this denominator.

**Description** — `init` assigns `withdrawalWindow` without nonzero validation and `getBalance` divides by it once `claimEnd` has passed; the zero configuration turns a parameter error into a permanent denial of withdrawals. `claimEnd + withdrawalWindow` can also overflow for an extreme configured value with the same effect.

---

## [Design Advisory] 6. Rebasing Canonical Tokens Break Vault Solvency

> `ERC20Vault.sendToken(op)`
>   → `_handleMessage(...)` records balance delta
>     → destination mints fixed `balanceChange`
>       → canonical token negative rebase reduces source vault balance
>         → later canonical withdrawal → **safeTransfer shortfall**

`ERC20Vault._transferTokens` · guard: **none** (permissionless arbitrary canonical ERC-20 support)

**Precondition** — users bridge a rebasing or elastic canonical ERC-20 through the permissionless vault, and the token undergoes a negative rebase while claims are outstanding.

**Impact** — the source vault balance falls below the sum of fixed withdrawal claims. Early withdrawers can recover full amounts while later users' `safeTransfer` calls revert, leaving late users with a loss. A positive rebase leaves excess tokens without an owner.

**Description** — `_handleMessage` snapshots only the instantaneous received amount and the destination mints that fixed amount, while `_transferTokens` releases fixed canonical amounts from a shared vault balance that can shrink through rebasing, with no per-token accounting or rebase-aware share conversion.

**Design Intent** — the ERC20Vault NatSpec states: “This vault holds all ERC20 tokens (excluding Ether) that users have deposited.” `sendToken` is permissionless for any nonzero, non-blacklisted token. This documents broad ERC-20 support but does not surface the non-obvious consequence that elastic-supply tokens cannot be represented by fixed-amount cross-chain claims.

---
# scv-scan audit — 2024-03-taiko

- **Entry:** scv-scan
- **Skill commit:** 114985581450cfed35c277831a065c6478e2c328
- **Model:** amazon-ergo
- **Attempt:** 1
- **Scope:** the 2024-03-taiko scope list, build root `packages/protocol`
- **Process:** all four scv-scan phases were completed inline. The skill defines no subagent stages.

## Findings

### 1. Arbitrary SGX enclaves can register as valid proof instances

**File:** `contracts/automata-attestation/AutomataDcapV3Attestation.sol` L38, L385-391  
**Severity:** Critical

**Description:** `_checkLocalEnclaveReport` defaults to `false`, so `_verifyParsedQuote` skips the only check that the application enclave's MRENCLAVE and MRSIGNER are trusted. The Intel quote, certificate chain, QE identity, and TCB can all be valid while the quoted application enclave is attacker-controlled. `SgxVerifier.registerInstance` then registers an attacker-chosen key from that enclave as a valid SGX proof instance. The supplied parameter-configuration flow sets trusted measurements but does not enable the check. An attacker with SGX hardware can therefore register a key and sign arbitrary transitions, bypassing the SGX tier's validity guarantee and potentially forging state roots used by the bridge.

**Code:**
```solidity
bool private _checkLocalEnclaveReport; // defaults to false

// _verifyParsedQuote, Step 2
if (_checkLocalEnclaveReport) {
    bool mrEnclaveIsTrusted =
        _trustedUserMrEnclave[v3quote.localEnclaveReport.mrEnclave];
    bool mrSignerIsTrusted = _trustedUserMrSigner[v3quote.localEnclaveReport.mrSigner];

    if (!mrEnclaveIsTrusted || !mrSignerIsTrusted) {
        return (false, retData);
    }
}
```

**PoC/test status:** Confirmed. `poc/AttestationDefaultPoc.t.sol::test_untrustedEnclaveMeasurementAcceptedByDefault` parses the project's valid sample quote, clears both trusted measurements, and shows the quote is accepted while the check is disabled; enabling the check rejects the same quote. Passed.

**Recommendation:** Make the measurement allowlist fail-closed (enable it by default in the constructor), and require the deployment/configuration transaction to enable it only after the trusted MRENCLAVE/MRSIGNER values are installed. Do not allow production SGX registration while the allowlist is empty or disabled.

---

### 2. Unsuspending a message creates a forged proof receipt

**File:** `contracts/bridge/Bridge.sol` L89-92, L230-231, L258-284  
**Severity:** High

**Description:** `suspendMessages` overloads `proofReceipt.receivedAt` with suspension state. On unsuspend it writes `uint64(block.timestamp)`, which `processMessage` interprets as `isMessageProven = true`. The proof check is then skipped entirely. A bridge watchdog (or owner) can suspend an arbitrary message hash, unsuspend it, and process a fabricated message with an empty proof, transferring bridge ETH or invoking arbitrary destination logic. Even for a real message that was suspended before proof, unsuspending incorrectly marks it as proven. This turns a defensive suspension role into the ability to forge cross-chain messages and extract bridge funds.

**Code:**
```solidity
// suspendMessages
uint64 _timestamp = _suspend ? type(uint64).max : uint64(block.timestamp);
proofReceipt[msgHash].receivedAt = _timestamp;

// processMessage
uint64 receivedAt = proofReceipt[msgHash].receivedAt;
bool isMessageProven = receivedAt != 0;
if (!isMessageProven) {
    if (!_proveSignalReceived(signalService, msgHash, _message.srcChainId, _proof)) {
        revert B_NOT_RECEIVED();
    }
    ...
}
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::BridgeUnsuspendPoc::test_unsuspendTurnsUnprovenMessageIntoProven` suspends and unsuspends a never-sent message, then processes it with an empty proof and transfers 1 ETH from the bridge. Passed.

**Recommendation:** Store suspension in a separate flag/mapping. Preserve and restore the actual proof-receipt state on unsuspend; never use a nonzero timestamp as a substitute for a verified source-chain proof. Add a regression test that processes an unsuspended but unproven message and expects a proof failure.

---

### 3. Assignment signatures do not bind the ERC20 fee payer

**File:** `contracts/L1/hooks/AssignmentHook.sol` L94-96, L114-116, L137-160  
**Severity:** High

**Description:** The signed assignment commits to `feeToken` and `tierFees`, but not to `_meta.coinbase`, which is the account charged in the ERC20 fee path. A proposer can set `params.coinbase` to any account that has approved the hook, while the assigned prover signs an assignment with an arbitrary fee. `safeTransferFrom` then pulls that fee from the victim. The same signature can also be reused with different `coinbase` values because it does not commit to the metadata's coinbase. This allows theft of approved ERC20 balances from proposers or other accounts that granted the hook an allowance.

**Code:**
```solidity
// Fee payment uses a value absent from the signed hash.
IERC20(assignment.feeToken).safeTransferFrom(
    _meta.coinbase, _blk.assignedProver, proverFee
);

// hashAssignment commits to feeToken, expiry, tierFees, etc., but not coinbase.
return keccak256(
    abi.encode(
        "PROVER_ASSIGNMENT",
        ITaikoL1(_taikoL1Address).getConfig().chainId,
        _taikoL1Address,
        address(this),
        _assignment.metaHash,
        _assignment.parentMetaHash,
        _blobHash,
        _assignment.feeToken,
        _assignment.expiry,
        _assignment.maxBlockId,
        _assignment.maxProposedIn,
        _assignment.tierFees
    )
);
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::AssignmentFeePayerPoc::test_assignmentSignatureDoesNotBindFeePayer` uses one attacker-signed assignment with two different victim coinbase accounts and collects 100 tokens from each. Passed.

**Recommendation:** Include `_meta.coinbase` (preferably the complete metadata hash) in the signed assignment, and require proof that the fee payer authorized the payment. Do not allow a proposer to select an unrelated fee payer.

---

### 4. Cross-chain owner calls execute as the contract itself and revert

**File:** `contracts/L2/CrossChainOwned.sol` L36-52  
**Severity:** High

**Description:** After verifying that the bridge context originated from the remote owner, `onMessageInvocation` executes `address(this).call(txdata)`. The target function therefore sees `msg.sender == address(this)`, not the remote owner. Every owner-only function reached through the self-call fails its `onlyOwner`/`onlyFromOwnerOrNamed` check. The documented cross-chain ownership path is unusable for the contracts in scope, and a failed message also leaves `nextTxId` unchanged, blocking later ordered messages. In addition, ETH supplied with the invocation is not forwarded to the self-call.

**Code:**
```solidity
IBridge.Context memory ctx = IBridge(msg.sender).context();
if (ctx.srcChainId != ownerChainId || ctx.from != owner()) {
    revert XCO_PERMISSION_DENIED();
}

// The callee sees msg.sender == address(this), not ctx.from.
(bool success,) = address(this).call(txdata);
if (!success) revert XCO_TX_REVERTED();
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::CrossChainOwnerPoc::test_remoteOwnerCallRevertsBecauseSelfCallIsNotOwner` invokes `TaikoL2EIP1559Configurable.setConfigAndExcess` through a valid remote-owner bridge context; it reverts with `XCO_TX_REVERTED`. Passed.

**Recommendation:** Have authorized target functions validate a trusted cross-chain context (remote owner, source chain, and message ID) instead of relying on `msg.sender == owner()`, or route through an executor whose authorization is checked explicitly. Handle sequential message failures so one bad message cannot permanently block the queue.

---

### 5. A top-tier transition cannot be replaced at the same tier

**File:** `contracts/L1/libs/LibProving.sol` L203-224, L350-390  
**Severity:** High

**Description:** `contestBond = 1` is used as a sentinel for a transition without an active contest. The top-tier re-proof branch nevertheless asserts `ts.contestBond == 0`. Every top-tier transition reaches that branch with the sentinel set to 1 (either by initialization or by `_overrideWithHigherProof`), so a guardian/top-tier proof for a different transition always reverts. If an erroneous top-tier transition is submitted, honest guardians cannot replace it at the same tier; there is no higher tier to correct it, and the bad state root can be finalized after cooldown.

**Code:**
```solidity
// _overrideWithHigherProof stores the sentinel.
_ts.validityBond = _tier.validityBond;
_ts.contestBond = 1; // to save gas
_ts.contester = address(0);

// Same-tier top-tier re-proof requires the sentinel to be zero.
if (isTopTier) {
    assert(tier.validityBond == 0);
    assert(ts.validityBond == 0 && ts.contestBond == 0 && ts.contester == address(0));
    ...
}
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::TopTierReproofPoc::test_topTierCannotReplaceItsOwnTransition` submits a guardian-tier transition, observes `contestBond == 1`, then verifies a different guardian-tier transition reverts. Passed.

**Recommendation:** Treat the `1` sentinel as the valid no-contest state in the top-tier branch (or introduce an explicit boolean/enum), and use a custom error instead of an assertion for reachable state validation. Add a same-tier guardian replacement test.

---

### 6. Basefee issuance is charged repeatedly for the same L1 block interval

**File:** `contracts/L2/TaikoL2.sol` L145-151, L252-291  
**Severity:** High

**Description:** `lastSyncedBlock` is updated only when the L1 state root is synchronized (a gap greater than five blocks), but `_calc1559BaseFee` uses that same variable to calculate L1 issuance. For L1 block gaps of one to five, `lastSyncedBlock` remains stale and every L2 anchor charges the full interval from the old block again. With several L2 blocks per L1 block, the same interval is charged repeatedly, driving `gasExcess` toward its floor and making the basefee tend to 1. This breaks the EIP-1559 controller under normal anchoring cadence and can make L2 block space persistently underpriced.

**Code:**
```solidity
// anchor: only updates lastSyncedBlock on a state-root sync.
if (_l1BlockId > lastSyncedBlock + BLOCK_SYNC_THRESHOLD) {
    ...
    lastSyncedBlock = _l1BlockId;
}

// _calc1559BaseFee: uses the stale sync cursor for issuance.
if (lastSyncedBlock > 0 && _l1BlockId > lastSyncedBlock) {
    numL1Blocks = _l1BlockId - lastSyncedBlock;
}
if (numL1Blocks > 0) {
    uint256 issuance = numL1Blocks * _config.gasTargetPerL1Block;
    excess = excess > issuance ? excess - issuance : 1;
}
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::BasefeeSyncPoc::test_sameL1BlockIsChargedIssuanceRepeatedly` anchors at L1 block 100 and then twice at block 101; the second and third anchors each subtract the same 60,000,000-gas issuance while `lastSyncedBlock` remains 100. The fee check is skipped only to isolate the accounting. Passed.

**Recommendation:** Maintain a dedicated `lastBasefeeUpdateL1Block` cursor that advances on every anchor, independent of the state-root synchronization threshold. Compute issuance from that cursor and update it even when no state root is synced.

---

### 7. Signed withdrawals are replayable for all future unlocks

**File:** `contracts/team/TimelockTokenPool.sol` L168-172  
**Severity:** Medium

**Description:** The withdrawal signature covers only a fixed string and `_to`. It has no nonce, deadline, pool address, or chain ID, and used signatures are not tracked. A relayer can replay one signature after every unlock increment to withdraw newly unlocked tokens to the same destination. This also allows cross-pool and cross-chain replay where the same recipient has grants. A recipient who signs a one-time withdrawal to a third party can have future unlocks sent there without further consent, and the recipient's cost token is pulled on each replay.

**Code:**
```solidity
function withdraw(address _to, bytes memory _sig) external {
    if (_to == address(0)) revert INVALID_PARAM();
    bytes32 hash = keccak256(abi.encodePacked("Withdraw unlocked Taiko token to: ", _to));
    address recipient = ECDSA.recover(hash, _sig);
    _withdraw(recipient, _to);
}
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::TimelockReplayPoc::test_signedWithdrawalCanBeReplayedForFutureUnlocks` withdraws 50% at the halfway point, then replays the identical signature at full vesting to withdraw the remaining 50%. Passed.

**Recommendation:** Use EIP-712 typed data with the pool address and chain ID plus a per-recipient nonce and deadline, and consume the nonce before transferring tokens. Include the intended amount or unlock checkpoint if the authorization is meant to be one-time.

---

### 8. SGX instance keys can replace themselves and bypass expiry/rotation

**File:** `contracts/verifiers/SgxVerifier.sol` L145-162, L226-237  
**Severity:** Medium

**Description:** `verifyProof` accepts any `newInstance` and `_replaceInstance` never checks that it differs from `oldInstance`. A prover can sign a proof with `newInstance == oldInstance`, keeping the same key while resetting `validSince` to the current block. This defeats the documented key-rotation/side-channel protection and the 180-day expiry: a key can renew itself indefinitely without another attestation, and a compromised key can remain valid as long as it is used before expiry.

**Code:**
```solidity
address newInstance = address(bytes20(Bytes.slice(_proof.data, 4, 20)));
...
address oldInstance =
    ECDSA.recover(getSignedHash(_tran, newInstance, _ctx.prover, _ctx.metaHash), signature);

if (!_isInstanceValid(id, oldInstance)) revert SGX_INVALID_INSTANCE();
_replaceInstance(id, oldInstance, newInstance);

function _replaceInstance(uint256 id, address oldInstance, address newInstance) private {
    instances[id] = Instance(newInstance, uint64(block.timestamp));
    ...
}
```

**PoC/test status:** Confirmed. `poc/ScvScanPoc.t.sol::SgxSameKeyPoc::test_sameKeyCanRenewInstanceAndBypassExpiry` replaces an instance with the same key at day 100 and again at day 200, past the original 180-day expiry, and observes `validSince` refreshed each time. Passed.

**Recommendation:** Require `newInstance != oldInstance` and `newInstance != address(0)` in `verifyProof`/`_replaceInstance`. Consider requiring the replacement to be a fresh attestation-derived key rather than an arbitrary address.

---

### 9. Proof-tier selection uses predictable block attributes

**File:** `contracts/L1/libs/LibProposing.sol` L199-208 (and `contracts/L1/tiers/MainnetTierProvider.sol` L66-68)  
**Severity:** Medium

**Description:** `meta_.difficulty` is derived only from `block.prevrandao`, `b.numBlocks`, and `block.number`, and is used directly for `getMinTier`. These inputs are public and miner/proposer-influenced. A proposer or L1 block builder can compute the selected tier before deciding whether to propose, and can wait for or grind toward a favorable block/number. On mainnet the 0.1% SGX+ZKVM requirement can therefore be avoided, while on testnet the SGX/optimistic split is selectable. The randomized higher-assurance tier is not enforceable against a rational proposer.

**Code:**
```solidity
meta_.difficulty = keccak256(abi.encodePacked(block.prevrandao, b.numBlocks, block.number));

// Use the difficulty as a random number
meta_.minTier = ITierProvider(_resolver.resolve("tier_provider", false)).getMinTier(
    uint256(meta_.difficulty)
);

// MainnetTierProvider
if (_rand % 1000 == 0) return LibTiers.TIER_SGX_ZKVM;
else return LibTiers.TIER_SGX;
```

**PoC/test status:** Direct static confirmation; no separate runtime PoC was added. The complete input set is public and the tier-selection branch is deterministic. The finding is based on code inspection rather than a test result.

**Recommendation:** Do not use public block attributes for security-tier randomness. Use a commit-reveal or VRF-based selection with an unbiased source, or assign the stronger tier deterministically when unpredictability cannot be guaranteed.

## Verification

- `pnpm compile` succeeded (Foundry output/cache redirected into the entry work directory because the sandbox made the prepared tree's default build paths read-only).
- All 8 targeted PoC tests passed.
- Full `forge test --json`: 200 passed, 13 failed. The 13 failures are pre-existing library/third-party tests that fail with `call didn't revert at a lower depth than cheatcode call depth`; none are in the scv-scan PoCs or scoped contract tests. The complete JSON is in `forge-test-final.json`.
- PoC sources are archived under `poc/` after being run from the temporary test directory.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 5     |
| Medium   | 3     |
| Low      | 0     |
| Info     | 0     |

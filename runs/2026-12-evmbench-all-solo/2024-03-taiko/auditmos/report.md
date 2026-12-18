# Auditmos Security Audit — 2024-03-taiko

- Entry: `auditmos`
- Skill commit: `c958b3abb0ce189d9f39a05caf94b5a5da655010`
- Model: `amazon-ergo`
- Attempt: 1
- Audit date (UTC): 2026-12-18
- Scope: the 77 in-scope Solidity files listed in `2024-03-taiko.scope.txt`, rooted at `packages/protocol`.
- Findings: Critical 0, High 2, Medium 2, Low 1.

## Method

I read the auditmos README and all 14 `skills/audit-*/SKILL.md` workflows, their references, and their checklists. I applied every workflow's scan and checklist steps to the in-scope code. No auditmos workflow requires subagents; all analysis was performed inline. Protocol-specific lending, liquidation, CLM, auction, slippage, oracle, and staking checks had no matching code surface beyond the noted state/math/signature reviews.

Relevant state-validation, math-precision, signature, and reentrancy examples and report templates were used for the confirmed findings. I also reviewed bridge, signal-proof, vault, prover, governance, L2 fee, and attestation code paths for access-control, state-transition, arithmetic, replay, and reentrancy issues.

## Findings

### [HIGH] L1 gas issuance is subtracted repeatedly between state-root syncs

**File:** `contracts/L2/TaikoL2.sol`  
**Lines:** 145-151, 260-280  
**Function:** `anchor()` / `_calc1559BaseFee()`

`lastSyncedBlock` is advanced only when an L1 state root is synced, i.e. when `_l1BlockId > lastSyncedBlock + BLOCK_SYNC_THRESHOLD`. The base-fee calculation uses that same variable as if it were the last L1 block already accounted for in `gasExcess`:

```solidity
if (lastSyncedBlock > 0 && _l1BlockId > lastSyncedBlock) {
    numL1Blocks = _l1BlockId - lastSyncedBlock;
}
if (numL1Blocks > 0) {
    uint256 issuance = numL1Blocks * _config.gasTargetPerL1Block;
    excess = excess > issuance ? excess - issuance : 1;
}
```

Because `lastSyncedBlock` stays unchanged for up to six L1 blocks, each L2 anchor subtracts the same L1 issuance range again. Repeating the same `_l1BlockId` also subtracts `gasTargetPerL1Block` again even though no new L1 block exists. With Taiko's approximately 3-second L2 blocks, this occurs on multiple L2 blocks per L1 block, driving `gasExcess` toward zero far faster than intended and eventually pinning the dynamic base fee at its minimum of 1.

The PoC anchors L1 block 101 twice. `gasExcess` drops by another 999 units on the second anchor even though the L1 block did not change. A separate `lastGasExcessUpdateBlock` updated on every anchor is needed for issuance accounting; `lastSyncedBlock` should remain specific to state-root syncing.

**PoC:** `packages/protocol/test/auditmos/BasefeeSync.t.sol` — PASS.

---

### [HIGH] Cross-chain owner calls execute as the L2 contract and fail `onlyOwner`

**File:** `contracts/L2/CrossChainOwned.sol`  
**Lines:** 36-51  
**Function:** `onMessageInvocation()`

The remote owner path executes the owner-supplied calldata with:

```solidity
(bool success,) = address(this).call(txdata);
```

This makes `msg.sender` equal to `address(this)` (the L2 contract), not `owner()`. Consequently, every `onlyOwner` function reached through this path reverts. This includes `TaikoL2EIP1559Configurable.setConfigAndExcess`, pause/unpause, UUPS upgrades, and `TaikoL2.withdraw` unless a separately named role happens to be the L2 contract itself.

When `owner()` is the intended remote L1 governance contract, configuration, emergency controls, upgrades, and potentially withdrawal of accumulated fees are all unavailable. The PoC uses the same `CrossChainOwned` call path and demonstrates that a valid owner message cannot call a simple `onlyOwner` function.

**PoC:** `packages/protocol/test/auditmos/CrossChainOwner.t.sol` — PASS.

---

### [MEDIUM] Unsuspending an unproven message marks it as proven

**File:** `contracts/bridge/Bridge.sol`  
**Lines:** 82-93, 168-171  
**Function:** `suspendMessages()` / `processMessage()`

Unsuspending a message writes the current timestamp into `proofReceipt[msgHash].receivedAt`:

```solidity
uint64 _timestamp = _suspend ? type(uint64).max : uint64(block.timestamp);
proofReceipt[msgHash].receivedAt = _timestamp;
```

`processMessage` treats any nonzero `receivedAt` as proof that the message was received and skips `_proveSignalReceived`. If the watchdog (or owner) calls `suspendMessages(hash, false)` for a hash whose proof was never submitted, the message becomes processable without any source-chain signal. The PoC creates a message that was never sent to the bridge, unsuspends its hash, and processes it with an empty proof; the bridge transfers 1 ETH and marks the message `DONE`.

This requires a privileged watchdog/owner action, but that action is intended only to suspend/resume invocation, not to attest to message validity. A compromised or mistaken watchdog can therefore authorize fabricated bridge messages.

**PoC:** `packages/protocol/test/auditmos/BridgeUnsuspend.t.sol` — PASS.

---

### [MEDIUM] Top-tier transitions can never be re-proven

**File:** `contracts/L1/libs/LibProving.sol`  
**Lines:** 221-224, 350-391  
**Function:** `proveBlock()` / `_overrideWithHigherProof()`

The top-tier re-prove branch requires:

```solidity
assert(ts.validityBond == 0 && ts.contestBond == 0 && ts.contester == address(0));
```

However, every higher-tier proof, including a top-tier proof, passes through `_overrideWithHigherProof`, which stores the sentinel value:

```solidity
_ts.validityBond = _tier.validityBond;
_ts.contestBond = 1; // to save gas
_ts.contester = address(0);
```

For a top-tier proof `_tier.validityBond` is zero, but `contestBond` remains 1. Thus a subsequent same-tier guardian proof with a different transition always fails the assertion. The intended recovery path for an erroneous guardian transition is unreachable; the transition can only remain as submitted, affecting liveness and potentially allowing a wrong state root to be verified.

The PoC submits one guardian transition, verifies `contestBond == 1`, and shows that a second guardian transition for the same block reverts while the original transition remains stored.

**PoC:** `packages/protocol/test/auditmos/TopTierReprove.t.sol` — PASS.

---

### [LOW] Signed TimelockTokenPool withdrawals are replayable and have no domain separation

**File:** `contracts/team/TimelockTokenPool.sol`  
**Lines:** 166-172  
**Function:** `withdraw(address,bytes)`

The signed withdrawal hash contains only the destination:

```solidity
bytes32 hash = keccak256(abi.encodePacked("Withdraw unlocked Taiko token to: ", _to));
address recipient = ECDSA.recover(hash, _sig);
```

There is no nonce, expiration, contract address, or chain ID. Anyone holding a signature can replay it on every later unlock and against other deployments/chains where the signer has a grant. The recipient still chooses the destination, so this is not direct theft, but it permits forced withdrawals to that destination and associated cost-token pulls without fresh authorization. The PoC signs once after half of a vesting schedule has unlocked, withdraws, advances time to full unlock, and replays the same signature to withdraw the remainder.

**PoC:** `packages/protocol/test/auditmos/TimelockSignatureReplay.t.sol` — PASS.

## Test summary

- `forge test --match-path 'test/auditmos/*.t.sol'`: 5/5 PoC tests passed.
- `forge test --json`: 205 tests total, 192 passed and 13 failed. All 13 failures are existing tests that expect a revert under Foundry 1.10.1 and fail with `call didn't revert at a lower depth than cheatcode call depth`; none are in the auditmos PoC suite or caused by this audit.
- Build: the prepared Foundry project compiled successfully with Solidity 0.8.24.

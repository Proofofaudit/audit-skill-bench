# 🔐 Security Review — 2024-03-taiko

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `contracts/common/IAddressManager.sol` · `contracts/common/AddressManager.sol` · `contracts/common/IAddressResolver.sol`<br>`contracts/common/AddressResolver.sol` · `contracts/common/EssentialContract.sol` · `contracts/libs/Lib4844.sol`<br>`contracts/libs/LibAddress.sol` · `contracts/libs/LibMath.sol` · `contracts/libs/LibTrieProof.sol`<br>`contracts/L1/gov/TaikoGovernor.sol` · `contracts/L1/gov/TaikoTimelockController.sol` · `contracts/L1/hooks/IHook.sol`<br>`contracts/L1/hooks/AssignmentHook.sol` · `contracts/L1/ITaikoL1.sol` · `contracts/L1/libs/LibDepositing.sol`<br>`contracts/L1/libs/LibProposing.sol` · `contracts/L1/libs/LibProving.sol` · `contracts/L1/libs/LibUtils.sol`<br>`contracts/L1/libs/LibVerifying.sol` · `contracts/L1/provers/GuardianProver.sol` · `contracts/L1/provers/Guardians.sol`<br>`contracts/L1/TaikoData.sol` · `contracts/L1/TaikoErrors.sol` · `contracts/L1/TaikoEvents.sol`<br>`contracts/L1/TaikoL1.sol` · `contracts/L1/TaikoToken.sol` · `contracts/L1/tiers/ITierProvider.sol`<br>`contracts/L1/tiers/DevnetTierProvider.sol` · `contracts/L1/tiers/MainnetTierProvider.sol` · `contracts/L1/tiers/TestnetTierProvider.sol`<br>`contracts/L2/CrossChainOwned.sol` · `contracts/L2/Lib1559Math.sol` · `contracts/L2/TaikoL2.sol`<br>`contracts/L2/TaikoL2EIP1559Configurable.sol` · `contracts/signal/ISignalService.sol` · `contracts/signal/LibSignals.sol`<br>`contracts/signal/SignalService.sol` · `contracts/bridge/IBridge.sol` · `contracts/bridge/Bridge.sol`<br>`contracts/tokenvault/adapters/USDCAdapter.sol` · `contracts/tokenvault/BridgedERC20.sol` · `contracts/tokenvault/BridgedERC20Base.sol`<br>`contracts/tokenvault/BridgedERC721.sol` · `contracts/tokenvault/BridgedERC1155.sol` · `contracts/tokenvault/BaseNFTVault.sol`<br>`contracts/tokenvault/BaseVault.sol` · `contracts/tokenvault/ERC1155Vault.sol` · `contracts/tokenvault/ERC20Vault.sol`<br>`contracts/tokenvault/ERC721Vault.sol` · `contracts/tokenvault/IBridgedERC20.sol` · `contracts/tokenvault/LibBridgedToken.sol`<br>`contracts/thirdparty/nomad-xyz/ExcessivelySafeCall.sol` · `contracts/thirdparty/optimism/Bytes.sol` · `contracts/thirdparty/optimism/rlp/RLPReader.sol`<br>`contracts/thirdparty/optimism/rlp/RLPWriter.sol` · `contracts/thirdparty/optimism/trie/MerkleTrie.sol` · `contracts/thirdparty/optimism/trie/SecureMerkleTrie.sol`<br>`contracts/thirdparty/solmate/LibFixedPointMath.sol` · `contracts/verifiers/IVerifier.sol` · `contracts/verifiers/GuardianVerifier.sol`<br>`contracts/verifiers/SgxVerifier.sol` · `contracts/team/airdrop/ERC20Airdrop.sol` · `contracts/team/airdrop/ERC20Airdrop2.sol`<br>`contracts/team/airdrop/ERC721Airdrop.sol` · `contracts/team/airdrop/MerkleClaimable.sol` · `contracts/team/TimelockTokenPool.sol`<br>`contracts/automata-attestation/AutomataDcapV3Attestation.sol` · `contracts/automata-attestation/interfaces/IAttestation.sol` · `contracts/automata-attestation/interfaces/ISigVerifyLib.sol`<br>`contracts/automata-attestation/lib/EnclaveIdStruct.sol` · `contracts/automata-attestation/lib/interfaces/IPEMCertChainLib.sol` · `contracts/automata-attestation/lib/PEMCertChainLib.sol`<br>`contracts/automata-attestation/lib/QuoteV3Auth/V3Parser.sol` · `contracts/automata-attestation/lib/QuoteV3Auth/V3Struct.sol` · `contracts/automata-attestation/lib/TCBInfoStruct.sol`<br>`contracts/automata-attestation/utils/Asn1Decode.sol` · `contracts/automata-attestation/utils/BytesUtils.sol` · `contracts/automata-attestation/utils/RsaVerify.sol`<br>`contracts/automata-attestation/utils/SHA1.sol` · `contracts/automata-attestation/utils/SigVerifyLib.sol` · `contracts/automata-attestation/utils/X509DateUtils.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. A proposer can spend an arbitrary coinbase's approved fee tokens**

`AssignmentHook.onBlockProposed` · Confidence: 90

**Description**
A proposer sets `coinbase` to a victim with an allowance, so AssignmentHook transfers the victim's fee tokens to the proposer's chosen prover.

**Fix**

```diff
- IERC20(assignment.feeToken).safeTransferFrom(
-     _meta.coinbase, _blk.assignedProver, proverFee
- );
+ // TaikoL1 must pass the proposer, and the proposer must fund the fee.
+ IERC20(assignment.feeToken).safeTransferFrom(
+     proposer, _blk.assignedProver, proverFee
+ );
```

---

[90] **2. Any SGX enclave can register because the measurement check is disabled**

`AutomataDcapV3Attestation._verifyParsedQuote` · Confidence: 90

**Description**
Any SGX enclave can register an instance and sign invalid state transitions because the local report check defaults to false and setup never enables it.

**Fix**

```diff
- bool private _checkLocalEnclaveReport;
+ bool private _checkLocalEnclaveReport = true;
```

Also call `toggleLocalReportCheck()` in `SetDcapParams.s.sol`, or remove the switch so the application enclave measurements are always checked.

---

[85] **3. Rotated SGX instance addresses can bypass deletion and re-register**

`SgxVerifier._replaceInstance` · Confidence: 85

**Description**
An enclave rotates to a fresh address that is not marked registered, so after deletion it can attest again and obtain a new instance ID.

**Fix**

```diff
 function _replaceInstance(uint256 id, address oldInstance, address newInstance) private {
+    if (newInstance == address(0)) revert SGX_INVALID_INSTANCE();
+    if (addressRegistered[newInstance]) revert SGX_ALREADY_ATTESTED();
+    addressRegistered[newInstance] = true;
     instances[id] = Instance(newInstance, uint64(block.timestamp));
     emit InstanceAdded(id, newInstance, oldInstance, block.timestamp);
 }
```

---

[80] **4. The top tier cannot replace its own transition**

`LibProving.proveBlock` · Confidence: 80

**Description**
A top-tier proof sets `contestBond` to the sentinel one, so the next top-tier re-proof fails the assertion and cannot replace a wrong transition.

**Fix**

```diff
- assert(ts.validityBond == 0 && ts.contestBond == 0 && ts.contester == address(0));
+ assert(ts.validityBond == 0 && ts.contester == address(0));
```

---

[80] **5. Relayed withdrawal signatures replay across pools and future unlocks**

`TimelockTokenPool.withdraw` · Confidence: 80

**Description**
The signed message omits the pool, chain, nonce, amount and deadline, so anyone can replay it on every pool and after every later unlock.

**Fix**

```diff
- bytes32 hash = keccak256(abi.encodePacked("Withdraw unlocked Taiko token to: ", _to));
+ bytes32 hash = keccak256(
+     abi.encode(block.chainid, address(this), _to, nonce, deadline)
+ );
+ require(block.timestamp <= deadline, "signature expired");
+ nonces[recipient]++;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | A proposer can spend an arbitrary coinbase's approved fee tokens |
| 2 | [90] | Any SGX enclave can register because the measurement check is disabled |
| 3 | [85] | Rotated SGX instance addresses can bypass deletion and re-register |
| 4 | [80] | The top tier cannot replace its own transition |
| 5 | [80] | Relayed withdrawal signatures replay across pools and future unlocks |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Cross-chain owner self-calls cannot pass onlyOwner checks** — `CrossChainOwned.onMessageInvocation` — `address(this).call(txdata)` makes `msg.sender` the L2 contract, so `onlyOwner` functions reject the cross-chain owner. Confirm which production L2 operations need this path.
- **Bridged-token migration deletes the new mapping instead of the old one** — `ERC20Vault.changeBridgedToken` — `delete bridgedToCanonical[_btokenNew]` targets an entry already checked as empty, leaving the old token's canonical mapping in place. The blacklist blocks direct use, but the stale mapping breaks migration bookkeeping.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)

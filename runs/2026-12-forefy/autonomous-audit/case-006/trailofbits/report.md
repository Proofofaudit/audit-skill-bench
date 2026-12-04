# Trail of Bits skills: solo run on forefy autonomous-audit case-006

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | MetaTransferGateway.executeTransfer, executeTokenTransfer (authorised by a signature of `from`) |
| Role-restricted | MetaTransferGateway.transferAdmin, setRelayerFee, setFeeRecipient (admin); TokenRegistry.transferAdmin, registerToken, deregisterToken, setDailyLimit (admin) |
| Restricted (review required) | executeTransfer / executeTokenTransfer: signature checks with no nonce |
| Contract-only | none |

## Step 1: Slither (34 results, 100 detectors, 8 contracts)

Triage: arbitrary-from in transferFrom (TP in combination with the missing nonce, H-01/H-02), unchecked-transfer (TP, M-02), timestamp comparison on deadline (informational), uninitialized-local counters (FP), reentrancy-events (FP), OZ library detectors in Math/Strings (out of scope, FP), missing-inheritance, naming, immutable-states, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: arbitrary registry-allowed ERC20s pulled with transferFrom from signers that approved the gateway; return values not checked. Signatures: OZ 4.9.6 ECDSA (rejects high-s and invalid v).

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: both execute functions are external with no caller restriction. vars-and-auth: no nonce or used-digest storage exists anywhere; dailyTransferLimit is written but never read.

## Step 4: Security properties

- Each signed transfer executes at most once: violated in both functions (no nonce).
- A signature is bound to one gateway, one chain and one token: violated (executeTransfer has no domain; executeTokenTransfer's struct omits the token).
- The signer pays only what it signed for, on the terms it saw: violated (admin can change relayerFee after signing).
- Transfers through the gateway respect the registry's daily limit: violated (never enforced).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Cryptography: replayable signatures and missing domain separation are the main risk. Front-running: a pending signed transfer can be submitted by anyone, which is acceptable because `to` is signed. No oracle or randomness.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | executeTransfer signatures have no nonce and can be replayed until the deadline | src/MetaTransferGateway.sol:75-91 (`executeTransfer`) |
| H-02 | High | executeTokenTransfer signatures are replayable and not bound to the token | src/MetaTransferGateway.sol:93-109 (`executeTokenTransfer`) |
| M-01 | Medium | executeTransfer digest has no domain separation (chain, contract) | src/MetaTransferGateway.sol:84-86 (`executeTransfer`) |
| M-02 | Medium | ERC20 transferFrom return values are ignored | src/MetaTransferGateway.sol:88-89, 107 (`executeTransfer, executeTokenTransfer`) |
| M-03 | Medium | Relayer fee is not part of the signed data; admin can change it after signing | src/MetaTransferGateway.sol:64-67, 88-89 (`setRelayerFee, executeTransfer`) |
| L-01 | Low | dailyTransferLimit is never enforced | src/TokenRegistry.sol:8, 35-54 (`registerToken, setDailyLimit`) |
| I-01 | Informational | executeTransfer does not check the token registry | src/MetaTransferGateway.sol:75-91 (`executeTransfer`) |
| I-02 | Informational | Deregistered tokens stay in _tokenList; re-registering duplicates them | src/TokenRegistry.sol:35-78 (`registerToken, deregisterToken, getTokenCount, getAllowedTokens`) |

### H-01: executeTransfer signatures have no nonce and can be replayed until the deadline

Severity: High. Location: src/MetaTransferGateway.sol:75-91, `executeTransfer`.

The digest is keccak256(from, to, amount, deadline) and nothing records that it was used. Anyone who sees one signed transfer can submit it again and again before the deadline, moving `amount` from the signer each time until the allowance or balance is exhausted.

Recommendation: Include a per-signer nonce in the signed data and increment it, or store used digests.

### H-02: executeTokenTransfer signatures are replayable and not bound to the token

Severity: High. Location: src/MetaTransferGateway.sol:93-109, `executeTokenTransfer`.

The EIP-712 struct Transfer(from,to,amount,deadline) has no nonce and does not include tokenAddr. One signature can be replayed any number of times and used with every registry-allowed token the signer has approved, for example a signature meant for 100 USDC can move 100 units of WETH.

Recommendation: Add token and nonce to TRANSFER_TYPEHASH and the struct hash, and consume the nonce.

### M-01: executeTransfer digest has no domain separation (chain, contract)

Severity: Medium. Location: src/MetaTransferGateway.sol:84-86, `executeTransfer`.

The digest uses abi.encodePacked(from, to, amount, deadline) with only the eth_sign prefix; DOMAIN_SEPARATOR is not used. The same signature is valid on every chain and every gateway deployment where the signer has approvals.

Recommendation: Use the EIP-712 digest with DOMAIN_SEPARATOR, as executeTokenTransfer does.

### M-02: ERC20 transferFrom return values are ignored

Severity: Medium. Location: src/MetaTransferGateway.sol:88-89, 107, `executeTransfer, executeTokenTransfer`.

With tokens that return false instead of reverting, a failed transfer is reported as executed (and the relayer fee may be taken while the main transfer fails). Tokens returning no data revert at the ABI decode.

Recommendation: Use SafeERC20.safeTransferFrom.

### M-03: Relayer fee is not part of the signed data; admin can change it after signing

Severity: Medium. Location: src/MetaTransferGateway.sol:64-67, 88-89, `setRelayerFee, executeTransfer`.

The fee is read from storage at execution and taken out of the signed amount, with no upper bound. The admin can raise relayerFee to `amount` before (or by front-running) execution, so the recipient receives 0 and the fee recipient takes everything. If amount < relayerFee the transfer reverts.

Recommendation: Sign a maximum fee, and cap relayerFee.

### L-01: dailyTransferLimit is never enforced

Severity: Low. Location: src/TokenRegistry.sol:8, 35-54, `registerToken, setDailyLimit`.

The registry stores a per-token daily limit, but neither the registry nor the gateway reads it, so transfers are unlimited.

Recommendation: Track daily volume per token in the gateway and check the limit.

### I-01: executeTransfer does not check the token registry

Severity: Informational. Location: src/MetaTransferGateway.sol:75-91, `executeTransfer`.

Deregistering the primary token in TokenRegistry has no effect on executeTransfer.

Recommendation: Check tokenRegistry.isAllowed(address(token)).

### I-02: Deregistered tokens stay in _tokenList; re-registering duplicates them

Severity: Informational. Location: src/TokenRegistry.sol:35-78, `registerToken, deregisterToken, getTokenCount, getAllowedTokens`.

deregisterToken leaves the address in the list. registerToken then pushes it again, so getTokenCount and getAllowedTokens count it twice.

Recommendation: Remove the entry on deregister or skip the push when present.

## fp-check: FALSE POSITIVE

- Signature malleability: OZ ECDSA.recover rejects high-s values.
- Slither Math.mulDiv xor/divide-before-multiply: OpenZeppelin library code, intended.

## fp-check summary

8 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Include a per-signer nonce in the signed data and increment it, or store used digests.
2. [High] H-02: Add token and nonce to TRANSFER_TYPEHASH and the struct hash, and consume the nonce.
3. [Medium] M-01: Use the EIP-712 digest with DOMAIN_SEPARATOR, as executeTokenTransfer does.
4. [Medium] M-02: Use SafeERC20.safeTransferFrom.
5. [Medium] M-03: Sign a maximum fee, and cap relayerFee.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

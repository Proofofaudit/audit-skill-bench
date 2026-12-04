# scv-scan report: autonomous-audit case-006

Scope: `src/MetaTransferGateway.sol`, `src/TokenRegistry.sol`, `src/interfaces/IMetaTransfer.sol` (pragma ^0.8.0, OpenZeppelin ECDSA).

### Missing Protection Against Signature Replay: executeTransfer

**File:** `MetaTransferGateway.sol` L75-L91
**Severity:** Critical

**Description:** The signed digest is `keccak256(abi.encodePacked(from, to, amount, deadline))`. It has no nonce, no `address(this)`, no `block.chainid`, and nothing records used signatures. Anyone who sees one signed transfer can resubmit it again and again until `deadline`, moving `amount` from `from` to `to` (plus the relayer fee) each time, until the signer's allowance or balance runs out. The same signature also works on any other gateway deployment and on other chains.

**Code:**
```solidity
bytes32 digest = keccak256(abi.encodePacked(from, to, amount, deadline));
address signer = digest.toEthSignedMessageHash().recover(signature);
require(signer == from, "invalid signature");
```

**Recommendation:** Use the EIP-712 domain separator and a per-signer nonce that is incremented before the transfer.

### Missing Protection Against Signature Replay: executeTokenTransfer has no nonce and does not bind the token

**File:** `MetaTransferGateway.sol` L93-L109
**Severity:** Critical

**Description:** The EIP-712 domain covers the chain and the contract, but the struct has no nonce and no token address (`Transfer(from,to,amount,deadline)`). The same signature can be replayed until `deadline` and used against every allowed token: a signature meant for 10 units of token A moves 10 units of every registered token the signer approved, repeatedly. A signature for `executeTokenTransfer` is also not tied to one function.

**Code:**
```solidity
bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, deadline));
...
IERC20(tokenAddr).transferFrom(from, to, amount);
```

**Recommendation:** Add `token` and `nonce` to the typehash and struct, and track nonces per signer.

### Relayer fee is not signed and can be changed by the admin

**File:** `MetaTransferGateway.sol` L64-L67, L88-L90
**Severity:** Medium

**Description:** `relayerFee` is read from storage at execution time and is not part of the signature. The admin can raise it (with no upper bound) before a pending signature executes, taking up to the whole `amount` from the recipient. If `amount < relayerFee`, `amount - relayerFee` underflows and the transfer reverts. The fee goes to `relayerFeeRecipient`, not to the relayer that paid gas.

**Code:**
```solidity
token.transferFrom(from, to, amount - relayerFee);
token.transferFrom(from, relayerFeeRecipient, relayerFee);
```

**Recommendation:** Include a max fee in the signed message and bound `setRelayerFee`.

### Unchecked ERC20 Return Values / Inadherence to Standards

**File:** `MetaTransferGateway.sol` L88-L89, L107
**Severity:** Medium

**Description:** The `transferFrom` results are ignored. Tokens that return `false` emit `TransferExecuted` even though no tokens moved, and tokens with no return value (USDT) revert because of the declared `bool` return.

**Recommendation:** Use `SafeERC20.safeTransferFrom`.

### Unused Variables: dailyTransferLimit is never enforced

**File:** `TokenRegistry.sol` L8, L35-L54; `MetaTransferGateway.sol` L93-L109
**Severity:** Low

**Description:** `TokenRegistry` stores `dailyTransferLimit` per token, but the gateway never checks it. Transfers of any size pass, which makes the replay findings above worse.

**Recommendation:** Track daily volume per token in the gateway and enforce the limit.

## Discarded candidates

- Signature malleability: OpenZeppelin `ECDSA.recover` rejects high-s values, and replay is not tracked by signature bytes.
- ecrecover null address: OpenZeppelin `recover` reverts on invalid signatures.
- Unbounded loops in `TokenRegistry`: view-only and admin-appendable.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 2     |
| High     | 0     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 0     |

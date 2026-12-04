# QuillShield BSA Audit — autonomous-audit case-006

Scope: `MetaTransferGateway.sol`, `TokenRegistry.sol`, `interfaces/IMetaTransfer.sol`
Layers used: signature-replay (primary), semantic-guard, input-arithmetic, external-call, state-invariant, DoS. Oracle, proxy, reentrancy (no state after calls): N/A.

## Phase 1: Behavioral Decomposition

```
Contract: MetaTransferGateway
Type: Utility / meta-transaction relayer (moves user tokens by signature) -> ETE Yes, ACTE Yes, SITE Lite
States: none per user (no nonces)
Key Invariants:
  - each signed transfer executes at most once
  - a signature authorises exactly the token, amount, recipient, chain and contract it names
  - user pays at most the signed amount; fee is known at signing
Privileged Roles: admin (fee, fee recipient)
Value Entry/Exit Points: executeTransfer, executeTokenTransfer (pull from signer via allowance)

Contract: TokenRegistry
Type: Utility (allow-list) -> ACTE Lite, SITE Lite
States: allowedTokens, dailyTransferLimit, _tokenList
Key Invariants: transfers of a token <= dailyTransferLimit per day; list unique
Privileged Roles: admin
Value Entry/Exit Points: none
```

## Signature checklist (signature-replay layer)

| Check | executeTransfer | executeTokenTransfer |
|---|---|---|
| nonce | **missing** | **missing** |
| chainId | **missing** (raw packed hash) | yes (domain) |
| verifyingContract | **missing** | yes (domain) |
| deadline | yes | yes |
| token address in signed data | n/a (fixed token) | **missing** |
| fee in signed data | **missing** | n/a |
| ECDSA lib (malleability/zero) | yes | yes |

## Findings

### [F-1] No nonce in either signed transfer: every signature can be replayed until its deadline
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: MetaTransferGateway.sol#L75-L91 executeTransfer(), #L93-L109 executeTokenTransfer()
Root Cause: Neither the packed digest (L84) nor the EIP-712 struct (L103) includes a nonce, and no used-signature mapping exists.
Exploit:
1. User signs `Transfer(from=U, to=M, amount=100, deadline=+1d)` and gives the gateway an unlimited allowance (typical for gasless flows).
2. Anyone (the recipient M, or any observer) re-submits the same `(from,to,amount,deadline,signature)` N times before the deadline.
3. U's balance is drained to M (and to `relayerFeeRecipient` in `executeTransfer`) up to the allowance.
Impact: Loss of the signer's whole approved balance.
Fix: add `nonces[from]++` to the signed struct and verify/increment it.
PoC:
```solidity
bytes32 sh = keccak256(abi.encode(TYPEHASH, u, m, 100e18, dl));
(uint8 v, bytes32 r, bytes32 s) = vm.sign(uPk, keccak256(abi.encodePacked("\x19\x01", gw.DOMAIN_SEPARATOR(), sh)));
for (uint i; i < 5; i++) gw.executeTokenTransfer(tok, u, m, 100e18, dl, abi.encodePacked(r, s, v));
assertEq(IERC20(tok).balanceOf(m), 500e18);
```

### [F-2] `executeTokenTransfer` signature does not bind the token address: one signature moves any allowed token
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: MetaTransferGateway.sol#L103-L107, executeTokenTransfer()
Root Cause: `TRANSFER_TYPEHASH` = `Transfer(from,to,amount,deadline)`; `tokenAddr` is caller-supplied and not signed.
Exploit: 1. U signs a transfer of 100 USDC (6 dec) to M. 2. M calls `executeTokenTransfer(WETH, U, M, 100, ...)` or with any other allowed token U approved. 3. M receives U's tokens of a token U never authorised (amount identical in base units, e.g. 100e18 of an 18-dec token signed as a stablecoin amount).
Impact: Theft of other approved tokens.
Fix: add `address token` to the typehash and struct.

### [F-3] `executeTransfer` uses a raw packed hash without chainId or contract address: cross-chain and cross-deployment replay
Severity: High  |  Confidence: 49% (E=0.7, F=0.7, I=4, FP=0.4)
Location: MetaTransferGateway.sol#L84-L86, executeTransfer()
Root Cause: `keccak256(abi.encodePacked(from, to, amount, deadline))` with an eth-signed prefix ignores `DOMAIN_SEPARATOR`. The same signature is valid on every chain and every gateway deployment.
Exploit: signature used on chain A is replayed on chain B (or a second gateway) where the user also has an allowance.
Fix: use the EIP-712 digest (domain + typehash + nonce) like `executeTokenTransfer`.

### [F-4] Relayer fee is not part of the signed message and is unbounded
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: MetaTransferGateway.sol#L64-L67 setRelayerFee(), #L88-L89 executeTransfer()
Root Cause: `relayerFee` is read at execution time; admin can change it after signing with no upper bound. `amount - relayerFee` lets the fee consume the recipient's share entirely (up to `amount`), and reverts when `relayerFee > amount`.
Exploit: admin front-runs a pending `executeTransfer` with `setRelayerFee(amount)`; recipient receives 0, fee recipient receives the full amount.
Fix: include `maxFee` in the signed struct and cap `relayerFee`.

### [F-5] `dailyTransferLimit` is never enforced
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: TokenRegistry.sol#L8, #L35-L54; MetaTransferGateway.sol#L93-L109
Root Cause: The registry stores a per-token daily limit but the gateway only calls `isAllowed`; no daily tally exists.
Impact: The configured risk limit gives no protection (amplifies F-1/F-2).
Fix: track `transferredToday[token]` in the gateway and check the limit.

### [F-6] `executeTransfer` ignores the token registry; ERC20 return values unchecked
Severity: Low  |  Confidence: 15%
Location: MetaTransferGateway.sol#L88-L89, #L107
Root Cause: The default `token` path skips `isAllowed`; `transferFrom` booleans are ignored (tokens returning false fail silently while events are emitted).
Fix: use SafeERC20; check the registry in both paths.

### [F-7] TokenRegistry: re-registering a deregistered token duplicates `_tokenList`; unbounded loops
Severity: Low  |  Confidence: 15%
Location: TokenRegistry.sol#L35-L48 registerToken()/deregisterToken(), #L60-L78
Root Cause: Deregister keeps the entry; register pushes again, so `getTokenCount` double counts and `getAllowedTokens` returns duplicates; list grows forever.
Fix: push only on first registration; swap-and-pop removal.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | No nonce, signature replay | Critical |
| F-2 | Token not bound in signature | High |
| F-3 | Packed hash without domain: cross-chain/contract replay | High |
| F-4 | Unsigned, unbounded relayer fee | Medium |
| F-5 | dailyTransferLimit unenforced | Medium |
| F-6 | Registry skipped / unchecked returns | Low |
| F-7 | Duplicate registry entries | Low |

PoC code written for Critical/High findings, not executed (see run.md).

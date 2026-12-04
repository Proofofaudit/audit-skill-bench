# QuillShield BSA Audit — autonomous-audit case-001

Scope: `BatchTransfer.sol`, `OperatorRegistry.sol`, `interfaces/IBatchTransfer.sol`
Method: QuillShield Behavioral State Analysis (BSA) pipeline, with layers: semantic-guard, state-invariant, reentrancy, input-arithmetic, external-call, DoS. Oracle, proxy, signature layers: N/A (no oracles, no proxies, no signatures).

## Phase 1: Behavioral Decomposition

```
Contract: BatchTransfer
Type: Utility / token-distribution vault (holds ERC20, pays out in batches) -> treated as DeFi vault (ETE, ACTE, SITE all run)
States: owner, token, operators, supportedTokens, spendingLimit
Key Invariants:
  - Only authorised operators (msg.sender) can move vault tokens via batch sends
  - Only supportedTokens can be distributed
  - A batch never exceeds spendingLimit[token] (when non-zero)
  - Every transfer reported in BatchSent actually happened
Privileged Roles: owner (operators, tokens, limits, deposit/withdraw), operators (batch sends)
Value Entry/Exit Points: deposit (in), withdraw, batchSend, batchSendToken (out)

Contract: OperatorRegistry
Type: Utility / registry
States: admin, registeredOperators, operatorSince, _operatorList
Key Invariants:
  - _operatorList contains each operator once
  - operatorCount() == number of active operators
Privileged Roles: admin
Value Entry/Exit Points: none
```

Engine selection: BatchTransfer ETE Yes, ACTE Yes, SITE Yes. OperatorRegistry ETE No, ACTE Lite, SITE Lite.

## Guard-State matrix (semantic-guard layer)

| Function | Writes / moves | Auth guard | supportedTokens guard | limit guard |
|---|---|---|---|---|
| batchSend | vault `token` balance | `operators[tx.origin]` | none | yes |
| batchSendToken | vault `_token` balance | `operators[msg.sender]` | yes | yes |
| deposit / withdraw | vault `token` balance | onlyOwner (msg.sender) | none | n/a |

Every other privileged function authenticates `msg.sender`; `batchSend` is the only one using `tx.origin` (1/4 outflow paths deviate).

## Findings

### [F-1] `batchSend` authenticates the operator with `tx.origin`, so any contract an operator calls can drain the vault
Severity: High  |  Confidence: 99% (E=1.0, F=0.7, I=5, FP=0.15)
Location: BatchTransfer.sol#L71-L84, batchSend()
Root Cause: `require(operators[tx.origin])` checks the transaction originator instead of the caller. `batchSendToken` (L92) and all owner functions use `msg.sender`, so this is an inconsistent and weaker guard.
Exploit:
1. Attacker deploys contract `Evil` whose any function (e.g. a token airdrop claim, NFT mint) calls `batchTransfer.batchSend([attacker], [vaultBalance])`.
2. Attacker lures any operator EOA to interact with `Evil`.
3. Inside the operator's tx, `tx.origin == operator`, the check passes, and the whole default-token balance (up to `spendingLimit` per call, repeatable in a loop) is sent to the attacker.
Impact: Full loss of the vault's default-token balance (limit is per batch only, so it can be looped in the same tx).
Fix: `if (!operators[msg.sender]) revert NotOperator();`
PoC:
```solidity
contract Evil { BatchTransfer bt; address a; constructor(BatchTransfer b){bt=b;a=msg.sender;}
  function claimAirdrop() external { // called by an operator EOA
    address[] memory r = new address[](1); r[0]=a;
    uint256[] memory v = new uint256[](1); v[0]=bt.token().balanceOf(address(bt));
    bt.batchSend(r, v); } }
// test: vm.prank(operator, operator); evil.claimAirdrop(); assertEq(token.balanceOf(attacker), vaultBal);
```

### [F-2] `batchSend` skips the `supportedTokens` check that `batchSendToken` enforces
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: BatchTransfer.sol#L71-L84, batchSend()
Root Cause: `batchSendToken` reverts with `TokenNotSupported` when a token is de-listed; `batchSend` never checks `supportedTokens[address(token)]`. After `removeSupportedToken(token)` the default token can still be distributed.
Exploit: 1. Owner calls `removeSupportedToken(defaultToken)` to stop distributions. 2. Operator (or a tx.origin phisher, F-1) keeps calling `batchSend`.
Impact: Owner's de-listing control is ineffective for the default token.
Fix: add `if (!supportedTokens[address(token)]) revert TokenNotSupported();` to `batchSend`.

### [F-3] ERC20 `transfer`/`transferFrom` return values ignored
Severity: Medium  |  Confidence: 36% (E=0.7, F=0.4, I=4, FP=0.3)
Location: BatchTransfer.sol#L81, #L102, #L108, #L113; batchSend(), batchSendToken(), deposit(), withdraw()
Root Cause: Calls on `IERC20` ignore the returned bool and do not use SafeERC20. Tokens that return `false` on failure (and do not revert) silently fail; tokens with no return value (USDT) make the calls revert because the interface expects `bool`.
Exploit: 1. Supported token returns false when the vault balance is short. 2. `batchSend` emits `BatchSent` for the full total while recipients received nothing / partial amounts.
Impact: Off-chain accounting and recipients are misled; USDT-like tokens cannot be used at all.
Fix: use `SafeERC20.safeTransfer` / `safeTransferFrom`.

### [F-4] Spending limit is per batch only and `0` means unlimited
Severity: Low  |  Confidence: 20%
Location: BatchTransfer.sol#L78-L79, #L98-L99, batchSend()/batchSendToken()
Root Cause: No cumulative or per-period cap; an operator can call the function repeatedly. The default `spendingLimit` is 0 which disables the check.
Fix: track spent amount per period, or treat 0 as "not allowed".

### [F-5] Owner can only withdraw the default token; other supported tokens can only leave via operator batch sends
Severity: Low  |  Confidence: 15%
Location: BatchTransfer.sol#L112-L115, withdraw()
Root Cause: `withdraw` hard-codes `token`; there is no withdraw for other tokens in `supportedTokens`.
Fix: add `withdrawToken(address _token, uint256 amount) onlyOwner`.

### [F-6] `OperatorRegistry`: re-registering a deregistered operator duplicates it in `_operatorList`
Severity: Low  |  Confidence: 25% (E=1.0, F=1.0, I=1, FP=0.15 -> capped by impact)
Location: OperatorRegistry.sol#L34-L47, register()/deregister(); #L53-L71 operatorCount()/getOperators()
Root Cause: `deregister` clears the flag but leaves the address in `_operatorList`; `register` then pushes it again. Sum invariant `operatorCount == |active operators|` breaks: `operatorCount()` counts it twice and `getOperators()` returns duplicates.
Exploit: 1. register(A) 2. deregister(A) 3. register(A) -> operatorCount() == 2.
Fix: only push when `operatorSince[operator] == 0`, or remove from the list on deregister.

### [F-7] Unbounded `_operatorList` iteration in view functions
Severity: Low  |  Confidence: 10%
Location: OperatorRegistry.sol#L53-L71, operatorCount()/getOperators()
Root Cause: List only grows (never shrinks, see F-6); on-chain callers of these views can run out of gas.
Fix: maintain an active counter and use swap-and-pop removal.

### [F-8] `OperatorRegistry` is not wired to `BatchTransfer`
Severity: Info  |  Confidence: 10%
Location: BatchTransfer.sol#L13, OperatorRegistry.sol#L49
Root Cause: BatchTransfer keeps its own `operators` mapping; deregistering an operator in the registry does not revoke batch rights.
Fix: consult `OperatorRegistry.isAuthorized(msg.sender)` or document the two lists.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | tx.origin operator auth in batchSend | High |
| F-2 | batchSend misses supportedTokens check | Medium |
| F-3 | Unchecked ERC20 return values | Medium |
| F-4 | Per-batch-only spending limit | Low |
| F-5 | Non-default tokens not withdrawable by owner | Low |
| F-6 | Duplicate operator entries on re-register | Low |
| F-7 | Unbounded operator list loops | Low |
| F-8 | Registry not used by BatchTransfer | Info |

PoC code is given for High findings as the skill specifies; it was written, not executed (see run.md).

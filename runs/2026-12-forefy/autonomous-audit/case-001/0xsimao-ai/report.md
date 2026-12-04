# Security Review — BatchTransfer / OperatorRegistry

**Scope:** 2 files, 2 contracts (BatchTransfer.sol, OperatorRegistry.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 1 Low · 2 Info

The protocol is a custodial token-distribution vault. The owner deposits an ERC20 into `BatchTransfer`, and whitelisted operators push batches of transfers out to recipients, optionally capped by a per-batch `spendingLimit`. `OperatorRegistry` is a separate admin-managed roster of operators. No shares or accrual: the only tracked value is the live ERC20 balance held by the vault, and the only authority model is the owner plus the operator set. The party that absorbs any shortfall is the owner/depositor whose tokens sit in the vault.

## Systemic observations

`BatchTransfer` maintains its own `operators` mapping and never consults `OperatorRegistry`, so the registry contract has no effect on who can move funds. Transfer return values are ignored on every outbound path.

## H-1. `BatchTransfer::batchSend()` authorizes on `tx.origin`, letting a phishing contract drain the vault

**Description:**

`BatchTransfer::batchSend()` gates access with `require(operators[tx.origin], "not operator")` (BatchTransfer.sol:71) rather than `msg.sender`. Any contract an operator is induced to call can, in the same transaction, call `batchSend` with attacker-chosen recipients and amounts; the check passes because `tx.origin` is still the operator. The sibling `batchSendToken()` correctly uses `msg.sender` (BatchTransfer.sol:91), which makes the `tx.origin` use in `batchSend` the odd one out.

Attack path: 1. Owner deposits 1,000 tokens. 2. An operator is tricked into calling a malicious contract (routine phishing). 3. That contract calls `batchSend([attacker], [1000])`; `operators[tx.origin]` is true. 4. The vault transfers everything to the attacker. If `spendingLimit[token]` is 0 (the default, limit disabled) the full balance leaves in one call; otherwise it leaves over repeated calls.

Impact: theft of the entire vault balance. The victim is the owner/depositor whose funds are custodied.

**Recommended Mitigation:**

Authorize on `msg.sender` instead of `tx.origin` in `batchSend`, matching `batchSendToken`.

**Fix review:**

## M-1. Outbound ERC20 `transfer` return values are ignored on every path

**Description:**

`batchSend` (BatchTransfer.sol:81), `batchSendToken` (BatchTransfer.sol:100) and `withdraw` (BatchTransfer.sol:116) call `token.transfer(...)` without checking the boolean return and without `SafeERC20`. For a no-revert-on-failure token (USDT-style tokens that return `false` instead of reverting, or that return no boolean at all), a failed transfer is treated as success: `BatchSent`/`Withdrawn` is emitted and the loop proceeds. Recipients in a batch after a silently-failed element still appear "paid" per the event, and accounting consumers that trust the event over-credit.

**Recommended Mitigation:**

Use `SafeERC20.safeTransfer`/`safeTransferFrom` so a non-standard or failing token reverts the batch.

**Fix review:**

## L-1. `OperatorRegistry` active-set loops grow unbounded and are never pruned

**Description:**

`register()` pushes into `_operatorList` (OperatorRegistry.sol:40) but `deregister()` only flips the boolean (OperatorRegistry.sol:45); the array is never shortened. `operatorCount()` and `getOperators()` loop over the full history of every address ever registered. With enough churn these views become too gas-heavy to call from on-chain consumers. Impact is limited because both are `view` functions with no funds at stake.

**Recommended Mitigation:**

Swap-and-pop the deregistered entry out of `_operatorList`, or track active count incrementally.

**Fix review:**

## I-1. `OperatorRegistry` is never used by `BatchTransfer`

**Description:**

`BatchTransfer` authorizes operators from its own local `operators` mapping and never calls `OperatorRegistry.isAuthorized`. The two operator sources can diverge, and the registry has no bearing on fund movement. If the registry was intended to be the authority, that wiring is missing.

**Recommended Mitigation:**

Either consult `OperatorRegistry.isAuthorized` in `BatchTransfer`, or remove the registry if the local mapping is authoritative.

**Fix review:**

## I-2. Per-batch `spendingLimit` does not bound cumulative outflow

**Description:**

`spendingLimit` caps a single batch only (BatchTransfer.sol:78, :99). An operator can call `batchSend` repeatedly to move any total, so the limit is not a real spend cap. This is within the operator trust model but should be documented as a per-call, not cumulative, limit.

**Recommended Mitigation:**

If a cumulative cap is intended, track spent-per-window in storage; otherwise document the limit as per-batch.

**Fix review:**

## Unverified leads

- `BatchTransfer::batchSend` — operators can send to arbitrary recipients up to the (optional) per-batch limit — whether operators are meant to be fully trusted with recipient selection is a protocol-intent question, not establishable from code.

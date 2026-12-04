# ZeroSkills report: autonomous-audit case-001

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/BatchTransfer.sol`, `src/OperatorRegistry.sol`, `src/interfaces/IBatchTransfer.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | State-mutating logic over mappings and an array (`_operatorList`, `operators`, `spendingLimit`). |
| symmetry-sniper | PASS | Pairs: `batchSend` / `batchSendToken` (two batch variants), `addOperator`/`removeOperator`, `register`/`deregister`, `deposit`/`withdraw`. |
| test-terminator | FAIL | No unit, integration, fuzz or invariant tests in the repository. |
| univ4-hook-harbinger | FAIL | No `IHooks`, `BaseHook`, `PoolKey` or v4 callbacks. |
| vyper-vanguard | FAIL | Solidity only; no Vyper sources or artifacts. |

## Findings

### [H-1] `batchSend` authorizes by `tx.origin` while `batchSendToken` uses `msg.sender` (symmetry-sniper, authorization parity)

- File: `BatchTransfer.sol`, lines 71-84, function `batchSend`
- Pair: `batchSend` (default token) vs `batchSendToken` (any supported token). Both move vault tokens to arbitrary recipients and should share the same guard.
- Asymmetry: `batchSendToken` checks `operators[msg.sender]` (line 92); `batchSend` checks `operators[tx.origin]` (line 72).
- Exploit: an attacker deploys a contract whose function (an airdrop claim, an NFT mint, any lure) calls `BatchTransfer.batchSend([attacker], [vaultBalance])`. When any operator sends a transaction to that contract, `tx.origin` is the operator and the check passes. The whole default-token balance of the vault goes to the attacker.
- Impact: theft of all `token` held by the vault.
- Fix: use `operators[msg.sender]` as in `batchSendToken`.

### [L-1] `deregister` leaves the operator in `_operatorList`; re-registering duplicates it (slot-sleuth, phase 5)

- File: `OperatorRegistry.sol`, lines 34-47, functions `register` / `deregister`
- `deregister` clears `registeredOperators[operator]` but keeps the address in `_operatorList` and leaves `operatorSince` set. `register` checks only `registeredOperators`, so a deregistered operator can be registered again and is pushed a second time.
- Effect: `operatorCount()` and `getOperators()` count and list that operator twice, so the auxiliary list desyncs from the authoritative mapping. The list also grows without bound, raising the gas cost of the view loops. No funds move through these views in scope, so impact is limited to wrong operator accounting for off-chain or integrating consumers.
- Fix: remove from `_operatorList` on deregister (swap-and-pop with an index mapping) or skip push when already listed.

## Not reported

- `deposit`/`withdraw` handle only the default `token`; other supported tokens leave through `batchSendToken`, which the owner can reach by adding itself as operator. No lock.
- `spendingLimit` is per batch, as its name `limitPerBatch` documents.

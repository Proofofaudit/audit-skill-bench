# 🔐 contract-auditor — case-001

`BatchTransfer.sol` · `OperatorRegistry.sol` · `interfaces/IBatchTransfer.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | tx.origin Operator Check Lets Any Contract Spend Vault Funds |
| 2 | Low | Unchecked ERC20 Transfer Return Values Silently Skip Payouts |
| 3 | Low | Per-Batch Spending Limit Bypassed By Repeated Batches |
| 4 | Low | Re-Registering Operator Duplicates Entry In Operator List |
| 5 | Info | Owner Withdraw Cannot Recover Non-Primary Supported Tokens |
| 6 | Info | BatchTransfer Ignores OperatorRegistry Deregistration |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| BatchTransfer.sol | 9 / 9 | DFS by Agent 1 (payout and treasury paths) |
| OperatorRegistry.sol | 3 / 3 | DFS by Agent 2 (operator registry) |

---

## [High] 1. tx.origin Operator Check Lets Any Contract Spend Vault Funds

> `Attacker.anyFunction()` (called by an operator EOA)
>   → `BatchTransfer.batchSend(recipients, amounts)`
>     → `require(operators[tx.origin])` → `token.transfer(attacker, amount)` → **drain vault token balance**

`BatchTransfer.batchSend` · guard: **operators[tx.origin]**

**Precondition** — an operator EOA sends any transaction that reaches an attacker-controlled contract (airdrop claim, token with hook, phishing dApp)

**Impact** — the full `token` balance of BatchTransfer is sent to attacker-chosen recipients; repeated calls inside the same transaction bypass the per-batch `spendingLimit`

**Description** — `batchSend` authorizes with `operators[tx.origin]` instead of `msg.sender` (unlike `batchSendToken` at L92), so any contract in an operator-originated call chain can call `batchSend` with its own recipients and amounts and loop it until the vault is empty.

**Assumptions** — requires one operator interaction with an attacker contract; operators are EOAs. A test where an operator calls a malicious contract that calls `batchSend` confirms it.

```diff
-        require(operators[tx.origin], "not operator");
+        if (!operators[msg.sender]) revert NotOperator();
```

---

## [Low] 2. Unchecked ERC20 Transfer Return Values Silently Skip Payouts

> `BatchTransfer.batchSend()` / `BatchTransfer.batchSendToken()` / `deposit()` / `withdraw()`
>   → `IERC20.transfer()` / `transferFrom()` → **false return ignored**

`BatchTransfer.batchSendToken` · guard: **none**

**Precondition** — a supported token returns `false` on failure instead of reverting (or returns no data, which reverts the decode)

**Impact** — recipients are skipped while `BatchSent` reports the full total; `deposit` can emit `Deposited` without receiving tokens

**Description** — the return values of `token.transfer` (L81, L113), `t.transfer` (L102) and `token.transferFrom` (L108) are discarded, so a failed transfer is treated as success and off-chain accounting based on events diverges from actual payouts; tokens like USDT that return nothing make every call revert.

---

## [Low] 3. Per-Batch Spending Limit Bypassed By Repeated Batches

> `BatchTransfer.batchSend()` × N / `batchSendToken()` × N
>   → `if (limit > 0 && total > limit) revert` → **limit applies per call only**

`BatchTransfer.batchSendToken` · guard: **spendingLimit**

**Precondition** — operator (or the tx.origin attacker of Finding 1) calls the batch functions repeatedly

**Impact** — `spendingLimit` caps only a single call; there is no cumulative or per-period cap, so it does not bound operator spending

**Description** — `spendingLimit` is checked against the current call's `total` only (L79, L99) and nothing is accumulated, so splitting a payout across several calls moves any amount.

---

## [Low] 4. Re-Registering Operator Duplicates Entry In Operator List

> `OperatorRegistry.register(A)` → `deregister(A)` → `register(A)`
>   → `_operatorList.push(A)` → **duplicate entry**

`OperatorRegistry.register` · guard: **onlyAdmin**

**Precondition** — admin deregisters and later re-registers the same operator

**Impact** — `operatorCount()` counts the operator twice and `getOperators()` returns it twice; `_operatorList` grows without bound, raising gas of the view loops

**Description** — `deregister` clears `registeredOperators` but leaves the address in `_operatorList`, and `register` only checks `registeredOperators`, so it pushes the same address again and both view loops count every copy whose flag is true.

---

## [Informational] 5. Owner Withdraw Cannot Recover Non-Primary Supported Tokens

> `BatchTransfer.withdraw(amount)`
>   → `token.transfer(owner, amount)` → **only primary token withdrawable**

`BatchTransfer.withdraw` · guard: **onlyOwner**

**Precondition** — tokens other than `token` are held for `batchSendToken`

**Impact** — owner has no direct recovery path for secondary tokens; recovery requires adding itself as operator and calling `batchSendToken`, which is subject to `spendingLimit`

**Description** — `withdraw` and `deposit` are hard-wired to `token` (L108, L113) although the contract supports multiple tokens through `supportedTokens`.

---

## [Informational] 6. BatchTransfer Ignores OperatorRegistry Deregistration

> `OperatorRegistry.deregister(op)`
>   → (no link) → `BatchTransfer.operators[op]` still true → **revoked operator keeps spending rights**

`BatchTransfer.batchSend` · guard: **operators mapping**

**Precondition** — operators are managed through OperatorRegistry by its admin

**Impact** — deregistering an operator in the registry does not revoke its access in BatchTransfer

**Description** — BatchTransfer keeps its own `operators` mapping (L13) and never calls `OperatorRegistry.isAuthorized`, so the two operator sets can diverge.

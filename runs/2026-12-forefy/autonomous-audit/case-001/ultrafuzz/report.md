# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - batchSend authorizes by tx.origin, so any contract an operator calls can drain the vault](#h-01---batchsend-authorizes-by-txorigin-so-any-contract-an-operator-calls-can-drain-the-vault) |
| M-01 | [[M-01] - ERC20 transfer and transferFrom return values are ignored](#m-01---erc20-transfer-and-transferfrom-return-values-are-ignored) |
| L-01 | [[L-01] - OperatorRegistry is not consulted, so deregistered operators keep BatchTransfer rights](#l-01---operatorregistry-is-not-consulted-so-deregistered-operators-keep-batchtransfer-rights) |
| L-02 | [[L-02] - batchSend ignores supportedTokens, so removing the default token does not stop transfers](#l-02---batchsend-ignores-supportedtokens-so-removing-the-default-token-does-not-stop-transfers) |

The report contains 4 issues, with severity distribution 1 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-001`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `1m 32s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - batchSend authorizes by tx.origin, so any contract an operator calls can drain the vault

batchSend checks `operators[tx.origin]` instead of `msg.sender`. Any contract that an operator interacts with (a malicious token, NFT mint, airdrop claim or callback) can call `batchSend` during that transaction and send the vault's whole balance of the default token to attacker-chosen recipients. batchSendToken correctly uses msg.sender, which shows the tx.origin check is a bug.

### Severity

- **Impact**: High: The vault's full default-token balance can be transferred to an attacker.
- **Likelihood**: Medium: Requires an operator to send any transaction that reaches an attacker contract; no privileged key is stolen.
- **Source nodes**: `dynamic:threat:auth:tx-origin-operator`
- **Location**: `BatchTransfer.sol` lines 71-84, `batchSend`

### Proof of Concept

1. Attacker deploys a contract whose fallback calls `batchSend([attacker],[vaultBalance])`.
2. Operator interacts with the attacker contract (for example claims a fake airdrop).
3. Inside that call, tx.origin is the operator, the check passes and the vault balance moves to Attacker.

### Remediation

Use `operators[msg.sender]` in batchSend, as batchSendToken already does.

## [M-01] - ERC20 transfer and transferFrom return values are ignored

All token calls ignore the boolean result. With tokens that return false instead of reverting, batchSend/batchSendToken emit BatchSent and treat the batch as paid while recipients receive nothing, and deposit emits Deposited without funds arriving. Tokens that return no data (USDT-style) make every call revert because the interface expects a bool, so such supported tokens cannot be used at all.

### Severity

- **Impact**: Medium: Recipients silently go unpaid and accounting events are wrong for false-returning tokens; non-returning tokens are unusable.
- **Likelihood**: Medium: The contract supports arbitrary owner-added tokens, so such tokens are plausible.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `BatchTransfer.sol` lines 81, 102, 108, 113, `batchSend, batchSendToken, deposit, withdraw`

### Proof of Concept

1. Owner adds a token whose transfer returns false on insufficient balance.
2. Operator calls batchSendToken with amounts above the vault balance.
3. Every transfer returns false, nothing reverts, BatchSent is emitted and recipients are unpaid.

### Remediation

Use OpenZeppelin SafeERC20 (safeTransfer / safeTransferFrom).

## [L-01] - OperatorRegistry is not consulted, so deregistered operators keep BatchTransfer rights

OperatorRegistry keeps the registered/deregistered operator set (isAuthorized), but BatchTransfer uses its own `operators` mapping and never calls the registry. Deregistering a compromised operator in the registry has no effect on its ability to send vault funds.

### Severity

- **Impact**: Medium: Revocation through the registry does not take effect; a revoked operator can still move funds up to the spending limit.
- **Likelihood**: Low: Requires the admin to rely on the registry for revocation and a revoked operator to act.
- **Source nodes**: `dynamic:threat:registry:operator-desync`
- **Location**: `BatchTransfer.sol` lines 13, 44-53, 71-72, 92, `batchSend, batchSendToken`

### Proof of Concept

1. Admin registers Operator in OperatorRegistry; owner adds Operator in BatchTransfer.
2. Admin deregisters Operator in the registry.
3. Operator still calls batchSendToken successfully.

### Remediation

Have BatchTransfer check `OperatorRegistry.isAuthorized(msg.sender)` or keep a single source of truth.

## [L-02] - batchSend ignores supportedTokens, so removing the default token does not stop transfers

removeSupportedToken sets supportedTokens[token] = false, but batchSend never checks supportedTokens for the default `token`. After the owner removes the default token, operators can still distribute it through batchSend.

### Severity

- **Impact**: Low: An admin control is ineffective; funds still go to operator-chosen recipients.
- **Likelihood**: Medium: Happens whenever the owner removes the default token.
- **Source nodes**: `dynamic:threat:token:removed-default-token`
- **Location**: `BatchTransfer.sol` lines 61-64, 71-84, `batchSend`

### Proof of Concept

1. Owner calls removeSupportedToken(token).
2. Operator calls batchSend; it succeeds.

### Remediation

Check `supportedTokens[address(token)]` in batchSend.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Per-batch spending limit can be bypassed by splitting into several batches | `spec-gated` | The limit is named limitPerBatch; whether a per-period cap was intended is a product decision. Operators are trusted roles. |

## Goal search coverage

- `dynamic:threat:auth:tx-origin-operator`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:limits:per-batch-bypass`: 1 candidate (demoted)
- `dynamic:threat:registry:operator-desync`: 1 finding (promoted)
- `dynamic:threat:token:removed-default-token`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

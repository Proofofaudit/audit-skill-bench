# Trail of Bits skills: solo run on forefy autonomous-audit case-001

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | none |
| Role-restricted | BatchTransfer: addOperator, removeOperator, addSupportedToken, removeSupportedToken, setSpendingLimit, deposit, withdraw (onlyOwner); batchSend (operators[tx.origin]); batchSendToken (operators[msg.sender]). OperatorRegistry: transferAdmin, register, deregister (onlyAdmin) |
| Restricted (review required) | batchSend: authorised by tx.origin, so any contract an operator calls can invoke it |
| Contract-only | none |

## Step 1: Slither (27 results, 100 detectors, 4 contracts)

Triage: unchecked-transfer on transfer/transferFrom (TP, M-01); tx-origin in batchSend (TP, F H-01); reentrancy-events and calls-loop in the batch loops (informational, no state after the calls); uninitialized-local for counters (FP, zero default intended); missing-inheritance of IBatchTransfer, naming, immutable-states, cache-array-length (informational); solc-version ^0.8.0 (informational).

## Step 2: Special features

No upgradeability (no proxy, no delegatecall). Not a token. Token integration: BatchTransfer moves arbitrary ERC20s through a local IERC20 interface that requires a bool return; tokens that return nothing (USDT) revert at the ABI decode, tokens that return false are ignored (M-01). Fee-on-transfer and rebasing tokens are not accounted for, but the contract keeps no internal balances, so only the event totals are wrong.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: batchSend is the only function whose access check reads tx.origin. vars-and-auth: operators/supportedTokens/spendingLimit written only by owner; OperatorRegistry state written only by admin. OperatorRegistry is not referenced by BatchTransfer at all, so registry deregistration does not remove BatchTransfer operators.

## Step 4: Security properties

- Only an operator (as the direct caller) can move vault tokens: violated by batchSend (tx.origin).
- The per-batch spending limit bounds the tokens an operator can move: holds per call only; the limit is per batch, not per period.
- Every transfer either succeeds or the batch reverts: violated for tokens that return false.
- operatorCount() equals the number of distinct active operators: violated after deregister then register again (L-01).
- The owner can recover every supported token held by the vault: violated; withdraw only handles the primary token.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: none relevant. Cryptography: none. DeFi: no oracle. Phishing via tx.origin is the main risk (H-01).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | batchSend authorises by tx.origin, so any contract an operator calls can drain the vault | src/BatchTransfer.sol:71-84 (`batchSend`) |
| M-01 | Medium | ERC20 transfer/transferFrom return values are ignored | src/BatchTransfer.sol:81, 102, 108, 113 (`batchSend, batchSendToken, deposit, withdraw`) |
| L-01 | Low | Re-registering a deregistered operator duplicates it in _operatorList | src/OperatorRegistry.sol:34-71 (`register, deregister, operatorCount, getOperators`) |
| L-02 | Low | withdraw can only recover the primary token; other supported tokens are stuck for the owner | src/BatchTransfer.sol:112-115 (`withdraw`) |
| L-03 | Low | Spending limit is per batch, not cumulative, and 0 means unlimited | src/BatchTransfer.sol:78-79, 98-99 (`batchSend, batchSendToken`) |
| I-01 | Informational | batchSend ignores supportedTokens and removing the primary token has no effect | src/BatchTransfer.sol:61-64, 71-84 (`removeSupportedToken, batchSend`) |

### H-01: batchSend authorises by tx.origin, so any contract an operator calls can drain the vault

Severity: High. Location: src/BatchTransfer.sol:71-84, `batchSend`.

batchSend checks operators[tx.origin] instead of msg.sender. If an operator EOA sends any transaction to a malicious or compromised contract (an airdrop claim, an NFT mint), that contract can call batchSend with recipients and amounts of its choosing and send the vault's primary token to itself, up to the per-batch limit, repeatedly (or without limit when spendingLimit is 0). batchSendToken correctly uses msg.sender, which shows the inconsistency.

Recommendation: Use operators[msg.sender] as in batchSendToken.

### M-01: ERC20 transfer/transferFrom return values are ignored

Severity: Medium. Location: src/BatchTransfer.sol:81, 102, 108, 113, `batchSend, batchSendToken, deposit, withdraw`.

The bool returned by transfer and transferFrom is discarded. With a token that returns false on failure, batch payouts silently skip recipients while BatchSent reports the full total, and deposit emits Deposited without receiving tokens. Tokens that return no data (USDT-style) make every call revert because the interface expects a bool.

Recommendation: Use OpenZeppelin SafeERC20 (safeTransfer/safeTransferFrom).

### L-01: Re-registering a deregistered operator duplicates it in _operatorList

Severity: Low. Location: src/OperatorRegistry.sol:34-71, `register, deregister, operatorCount, getOperators`.

deregister sets registeredOperators to false but leaves the address in _operatorList. A later register passes the AlreadyRegistered check and pushes the address again, so operatorCount counts it twice and getOperators returns it twice. The list also only grows, so the view loops grow without bound.

Recommendation: Remove the address from the list on deregister (swap-and-pop with an index mapping), or skip the push when it is already present.

### L-02: withdraw can only recover the primary token; other supported tokens are stuck for the owner

Severity: Low. Location: src/BatchTransfer.sol:112-115, `withdraw`.

addSupportedToken lets the vault hold and batch-send other tokens, but withdraw and deposit are hard-wired to the constructor token. The owner has no way to withdraw a secondary token except by making itself an operator and batch-sending to itself.

Recommendation: Add a token parameter to withdraw (and deposit).

### L-03: Spending limit is per batch, not cumulative, and 0 means unlimited

Severity: Low. Location: src/BatchTransfer.sol:78-79, 98-99, `batchSend, batchSendToken`.

The limit only caps a single call. An operator (or, through H-01, any contract an operator touches) can call repeatedly and move the whole balance. Tokens without a configured limit have no cap at all.

Recommendation: Track spending per period, or treat an unset limit as zero allowance.

### I-01: batchSend ignores supportedTokens and removing the primary token has no effect

Severity: Informational. Location: src/BatchTransfer.sol:61-64, 71-84, `removeSupportedToken, batchSend`.

batchSend never checks supportedTokens, so removeSupportedToken(token) does not stop payouts of the primary token, unlike batchSendToken.

Recommendation: Check supportedTokens[address(token)] in batchSend.

## fp-check: FALSE POSITIVE

- Slither uninitialized-local on total/count/idx: zero default is intended.
- Reentrancy in batchSend: no state is written after the external calls; only the event follows.

## fp-check summary

6 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Use operators[msg.sender] as in batchSendToken.
2. [Medium] M-01: Use OpenZeppelin SafeERC20 (safeTransfer/safeTransferFrom).

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

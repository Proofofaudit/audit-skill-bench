# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - withdrawTo pays out before zeroing the deposit and has no reentrancy guard, so the vault can be drained](#h-01---withdrawto-pays-out-before-zeroing-the-deposit-and-has-no-reentrancy-guard-so-the-vault-can-be-drained) |
| M-01 | [[M-01] - withdrawTo ignores the stored recipient, so the escrow recipient designation has no effect](#m-01---withdrawto-ignores-the-stored-recipient-so-the-escrow-recipient-designation-has-no-effect) |
| L-01 | [[L-01] - Fees are sent to FeeCollector through receive(), so collectFee accounting is never updated](#l-01---fees-are-sent-to-feecollector-through-receive-so-collectfee-accounting-is-never-updated) |
| L-02 | [[L-02] - EscrowVault does not compile: FeeCollector cast from a non-payable address](#l-02---escrowvault-does-not-compile-feecollector-cast-from-a-non-payable-address) |

The report contains 4 issues, with severity distribution 1 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-004`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 25s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - withdrawTo pays out before zeroing the deposit and has no reentrancy guard, so the vault can be drained

withdrawTo reads `deposits[msg.sender]`, sends `amount - fee` to the caller-chosen `to` with a raw call, and only then sets `deposits[msg.sender] = 0`. The function lacks the nonReentrant modifier used by deposit and cancel. A depositor contract that sets `to` to itself re-enters withdrawTo from its receive function while its deposit is still recorded and withdraws again on each re-entry until the vault holds less than one payout, stealing other depositors' ETH.

### Severity

- **Impact**: High: All ETH held for other depositors can be stolen.
- **Likelihood**: High: Any user can deposit a small amount from a contract and run the attack.
- **Source nodes**: `dynamic:threat:reentrancy:withdrawto-cei`
- **Location**: `EscrowVault.sol` lines 39-51, `withdrawTo`

### Proof of Concept

1. Victims deposit 10 ETH in total.
2. Attacker contract deposits 1 ETH and calls withdrawTo(address(this)).
3. In receive() it calls withdrawTo again; deposits[attacker] is still 1 ETH, so each re-entry pays about 1 ETH until the vault is empty, then the stack unwinds and zeroes the deposit once.

### Remediation

Zero `deposits[msg.sender]` before the external calls and add the nonReentrant modifier to withdrawTo.

## [M-01] - withdrawTo ignores the stored recipient, so the escrow recipient designation has no effect

deposit and updateRecipient record `recipients[depositor]`, but nothing reads it. withdrawTo pays any address the depositor passes, and only the depositor can call it, so the recipient never has a way to claim and the escrow gives the recipient no guarantee. deposit also silently overwrites the recipient of an existing balance.

### Severity

- **Impact**: Medium: The escrow property (funds earmarked for a recipient) does not hold; recipients cannot claim.
- **Likelihood**: Medium: Applies to every deposit.
- **Source nodes**: `dynamic:threat:escrow:recipient-ignored`
- **Location**: `EscrowVault.sol` lines 32-37, 39-51, 62-67, `withdrawTo, deposit, updateRecipient`

### Proof of Concept

1. Depositor deposits for Recipient.
2. Recipient has no function to withdraw.
3. Depositor calls withdrawTo(depositor) and takes the funds back.

### Remediation

Pay `recipients[msg.sender]` in withdrawTo (or let the recipient pull), and reject changing the recipient of a live deposit if that is not intended.

## [L-01] - Fees are sent to FeeCollector through receive(), so collectFee accounting is never updated

EscrowVault sends the fee with a plain value call that hits FeeCollector.receive(). collectFee, which records `collectedFees[vault]` and emits FeeCollected, is never called, so per-vault fee accounting and events stay at zero. collectFee is also callable by anyone with any amount and inflates `collectedFees` without paying.

### Severity

- **Impact**: Low: Accounting and events are wrong; withdrawFees still sweeps the real balance.
- **Likelihood**: High: Every fee payment.
- **Source nodes**: `dynamic:threat:fees:collector-accounting`
- **Location**: `EscrowVault.sol` lines 46-49; FeeCollector.sol 54-59, 74, `withdrawTo, FeeCollector.collectFee`

### Proof of Concept

1. Depositor withdraws with a non-zero fee.
2. FeeCollector balance rises but collectedFees[vault] stays 0 and no FeeCollected event is emitted.

### Remediation

Call `feeCollector.collectFee{value: fee}(msg.sender, amount)` and require msg.value == fee inside collectFee.

## [L-02] - EscrowVault does not compile: FeeCollector cast from a non-payable address

`FeeCollector(_feeCollector)` converts a plain `address` to a contract type that has a payable receive function, which solc rejects (error 7398, explicit conversion requires `payable(_feeCollector)`). The contract cannot be deployed as written.

### Severity

- **Impact**: Low: Build failure; no deployed asset is at risk.
- **Likelihood**: High: Deterministic compile error.
- **Source nodes**: `dynamic:threat:build:compile-error`
- **Location**: `EscrowVault.sol` lines 29, `constructor`

### Proof of Concept

1. Compile EscrowVault.sol with any 0.8.x solc.
2. Compilation fails at line 29.

### Remediation

Use `FeeCollector(payable(_feeCollector))`.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Fee rounds down to zero for small withdrawals | `defensive-hardening` | Dust-only loss (amount * bps < 10000 wei); Low at most and not a production bug. |

## Goal search coverage

- `dynamic:threat:reentrancy:withdrawto-cei`: 1 finding (promoted)
- `dynamic:threat:escrow:recipient-ignored`: 1 finding (promoted)
- `dynamic:threat:fees:collector-accounting`: 1 finding (promoted)
- `dynamic:threat:build:compile-error`: 1 finding (promoted)
- `dynamic:threat:fees:rounding-to-zero`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

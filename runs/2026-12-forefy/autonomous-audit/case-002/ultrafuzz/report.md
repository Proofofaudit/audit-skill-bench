# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Depositor can refund at any time, after the release block and during a dispute](#h-01---depositor-can-refund-at-any-time-after-the-release-block-and-during-a-dispute) |
| H-02 | [[H-02] - release ignores open disputes, so anyone can bypass the arbitrator after the release block](#h-02---release-ignores-open-disputes-so-anyone-can-bypass-the-arbitrator-after-the-release-block) |
| M-01 | [[M-01] - Payouts use transfer with a 2300 gas stipend, so contract recipients cannot be paid](#m-01---payouts-use-transfer-with-a-2300-gas-stipend-so-contract-recipients-cannot-be-paid) |

The report contains 3 issues, with severity distribution 2 high, 1 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-002`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 29s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Depositor can refund at any time, after the release block and during a dispute

refund only checks that the caller is the depositor and the escrow is not settled. It ignores releaseBlock and the disputed flag. Once the release block passes (the recipient has earned the funds) the depositor can still front-run release and take the money back, and while a dispute is open the depositor can refund before the arbitrator rules, defeating arbitration. EscrowFactory's ConditionalEscrowMinimal enforces `block.number < releaseBlock` for the same action, which shows the intended rule.

### Severity

- **Impact**: High: The recipient loses the full escrowed amount it is owed.
- **Likelihood**: High: The depositor only needs to call refund before anyone calls release or resolveDispute.
- **Source nodes**: `dynamic:threat:escrow:depositor-refund-anytime`
- **Location**: `ConditionalEscrow.sol` lines 63-70, `refund`

### Proof of Concept

1. Depositor creates an escrow for Recipient with releaseBlock N.
2. Recipient delivers; block N passes; Recipient raises a dispute or waits to call release.
3. Depositor calls refund and receives the full amount; release and resolveDispute then revert with AlreadySettled.

### Remediation

In refund require `block.number < e.releaseBlock` and `!e.disputed`.

## [H-02] - release ignores open disputes, so anyone can bypass the arbitrator after the release block

release is permissionless and checks only `settled` and `releaseBlock`. A dispute raised by the depositor sets `disputed = true` but does not block release, so once releaseBlock is reached anyone can pay the recipient before the arbitrator decides, making raiseDispute ineffective for the depositor.

### Severity

- **Impact**: High: A depositor with a valid dispute loses the escrowed amount without arbitration.
- **Likelihood**: Medium: Requires a dispute that is still open when releaseBlock passes.
- **Source nodes**: `dynamic:threat:escrow:dispute-bypass-release`
- **Location**: `ConditionalEscrow.sol` lines 54-61, `release`

### Proof of Concept

1. Depositor raises a dispute before releaseBlock.
2. Arbitrator has not ruled when releaseBlock passes.
3. Recipient calls release and receives the funds; resolveDispute reverts with AlreadySettled.

### Remediation

In release require `!e.disputed`, leaving disputed escrows to resolveDispute.

## [M-01] - Payouts use transfer with a 2300 gas stipend, so contract recipients cannot be paid

All ETH payouts use `address.transfer`, which forwards 2300 gas. Recipients or depositors that are smart contract wallets (multisigs, proxies) with non-trivial receive logic revert, so release or resolveDispute in their favour always fails and their escrow can only end through a refund to the depositor. ConditionalEscrowMinimal in EscrowFactory.sol (lines 69, 77) has the same pattern.

### Severity

- **Impact**: Medium: Escrows to contract wallets cannot be released; the recipient's funds are effectively blocked.
- **Likelihood**: Medium: Smart contract wallets as recipients are common.
- **Source nodes**: `dynamic:threat:payout:transfer-2300-gas`
- **Location**: `ConditionalEscrow.sol` lines 59, 68, 86, 88, `release, refund, resolveDispute`

### Proof of Concept

1. Depositor creates an escrow whose recipient is a Safe proxy.
2. After releaseBlock anyone calls release.
3. transfer runs out of gas in the proxy's receive and the call reverts every time.

### Remediation

Use `call{value: amount}("")` and check the result (settled is already set first).

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| No zero-address checks for arbitrator and recipient | `defensive-hardening` | Requires careless admin or user input; capped at Low and not a production bug. |

## Goal search coverage

- `dynamic:threat:escrow:depositor-refund-anytime`: 1 finding (promoted)
- `dynamic:threat:escrow:dispute-bypass-release`: 1 finding (promoted)
- `dynamic:threat:payout:transfer-2300-gas`: 1 finding (promoted)
- `dynamic:threat:config:zero-address`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

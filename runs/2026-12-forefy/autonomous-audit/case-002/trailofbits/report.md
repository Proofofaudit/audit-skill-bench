# Trail of Bits skills: solo run on forefy autonomous-audit case-002

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | ConditionalEscrow.create (payable), release; EscrowFactory.deployEscrow (payable); ConditionalEscrowMinimal.release |
| Role-restricted | ConditionalEscrow.setArbitrator, resolveDispute (onlyArbitrator); refund (depositor); raiseDispute (depositor or recipient); EscrowFactory.transferAdmin (admin); ConditionalEscrowMinimal.refundToDepositor (depositor) |
| Restricted (review required) | ConditionalEscrow.release: anyone, ignores the dispute flag |
| Contract-only | none |

## Step 1: Slither (14 results, 100 detectors, 4 contracts)

Triage: arbitrary-send-eth in the release paths (expected: funds go to the stored recipient; FP as a finding by itself), missing-zero-check on the arbitrator (TP, L-01), reentrancy-events after transfer (informational, transfer forwards 2300 gas and state is set first), missing-inheritance of IEscrow, naming, immutable-states, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token, no token integration (native ETH only). No ERC to check.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: release has no caller check; refund only checks the depositor and !settled. vars-and-auth: `disputed` is written by raiseDispute and read only by resolveDispute, never by release or refund.

## Step 4: Security properties

- A disputed escrow can only be settled by the arbitrator: violated (release and refund ignore disputed).
- After releaseBlock the recipient is guaranteed the funds unless a dispute is raised: violated (depositor can refund at any time).
- Each escrow pays out exactly once: holds (settled set before the transfer).
- ConditionalEscrow and ConditionalEscrowMinimal enforce the same refund window: violated (only the minimal version checks releaseBlock).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the depositor can watch the mempool and front-run release or resolveDispute with refund (H-01). No randomness, signatures or oracles.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Depositor can refund at any time, even after releaseBlock or while a dispute is pending | src/ConditionalEscrow.sol:63-70 (`refund`) |
| H-02 | High | release ignores the dispute flag, so anyone can bypass the arbitrator | src/ConditionalEscrow.sol:54-61 (`release`) |
| M-01 | Medium | ETH sent with transfer (2300 gas) can lock funds for contract recipients | src/ConditionalEscrow.sol:59, 68, 86, 88 (`release, refund, resolveDispute`) |
| L-01 | Low | Arbitrator can be set to the zero address, bricking dispute resolution | src/ConditionalEscrow.sol:37-44 (`constructor, setArbitrator`) |
| L-02 | Low | Escrows can be created with recipient address(0) and release burns the funds | src/ConditionalEscrow.sol:46-61 (`create, release`) |

### H-01: Depositor can refund at any time, even after releaseBlock or while a dispute is pending

Severity: High. Location: src/ConditionalEscrow.sol:63-70, `refund`.

refund only checks msg.sender == depositor and !settled. It has no `block.number < releaseBlock` check (the factory's ConditionalEscrowMinimal has one) and no dispute check. Once the work is delivered and releaseBlock passes, the depositor can take the funds back before anyone calls release, or front-run release/resolveDispute. The escrow gives the recipient no guarantee.

Recommendation: Require block.number < e.releaseBlock and !e.disputed in refund.

### H-02: release ignores the dispute flag, so anyone can bypass the arbitrator

Severity: High. Location: src/ConditionalEscrow.sol:54-61, `release`.

raiseDispute sets disputed, but release never checks it. After releaseBlock anyone can call release on a disputed escrow and pay the recipient, making the arbitrator's resolveDispute meaningless (it then reverts with AlreadySettled).

Recommendation: Revert in release when e.disputed is set.

### M-01: ETH sent with transfer (2300 gas) can lock funds for contract recipients

Severity: Medium. Location: src/ConditionalEscrow.sol:59, 68, 86, 88, `release, refund, resolveDispute`.

All payouts use address.transfer. A recipient or depositor that is a smart wallet or multisig whose receive needs more than 2300 gas makes every payout path to it revert, so the escrow can never pay that party. The same applies to ConditionalEscrowMinimal (EscrowFactory.sol:69, 77).

Recommendation: Use call{value: ...}("") with checks-effects-interactions (already in place) or a pull-payment pattern.

### L-01: Arbitrator can be set to the zero address, bricking dispute resolution

Severity: Low. Location: src/ConditionalEscrow.sol:37-44, `constructor, setArbitrator`.

Neither the constructor nor setArbitrator rejects address(0). Once set to zero, no dispute can ever be resolved and the arbitrator role cannot be recovered.

Recommendation: Reject address(0); consider two-step transfer.

### L-02: Escrows can be created with recipient address(0) and release burns the funds

Severity: Low. Location: src/ConditionalEscrow.sol:46-61, `create, release`.

create does not validate the recipient. release (callable by anyone) then sends the ETH to address(0). release on an id that was never created also passes (releaseBlock 0) and marks it settled, which is harmless but misleading.

Recommendation: Require recipient != address(0) and e.amount > 0 in release.

## fp-check: FALSE POSITIVE

- Slither reentrancy in refund/release: settled is set before the transfer and transfer forwards 2300 gas.
- Slither arbitrary-send-eth in ConditionalEscrowMinimal.release: the destination is the stored recipient, the intended payee.

## fp-check summary

5 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Require block.number < e.releaseBlock and !e.disputed in refund.
2. [High] H-02: Revert in release when e.disputed is set.
3. [Medium] M-01: Use call{value: ...}("") with checks-effects-interactions (already in place) or a pull-payment pattern.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-019

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | GovernorWithSnapshot.propose (threshold), castVote, queue, execute |
| Role-restricted | GovernorWithSnapshot.cancel (proposer) |
| Restricted (review required) | queue: anyone, repeatable; execute: does not check canceled |
| Contract-only | none |

## Step 1: Slither (5 results, 100 detectors, 3 contracts)

Triage: timestamp comparisons for the timelock (intended), missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: ERC20Votes-style getPastVotes/getVotes.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: canceled is written by cancel and read by queue and state only; queuedAt is overwritten by every queue call.

## Step 4: Security properties

- A canceled proposal never executes: violated (cancel after queue, then execute).
- Execution happens timelockDelay after the first queue: violated (anyone re-queues and resets the timer).
- Voting power is fixed before the proposal is visible: violated (snapshot = proposal block, no voting delay).
- Only proposals that met quorum execute: holds (quorum counts only votesFor, by design).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: votes can be acquired in the proposal block after the proposal transaction. Flash loans: propose checks current votes.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Canceled proposals can still be executed after being queued | src/GovernorWithSnapshot.sol:107-126 (`execute, cancel`) |
| M-01 | Medium | Anyone can re-queue a proposal and reset its timelock indefinitely | src/GovernorWithSnapshot.sol:97-105 (`queue`) |
| M-02 | Medium | Snapshot at the proposal block with no voting delay lets votes be acquired after the proposal | src/GovernorWithSnapshot.sol:66-95 (`propose, castVote`) |
| L-01 | Low | Proposal threshold uses current votes (flash-loanable) | src/GovernorWithSnapshot.sol:67 (`propose`) |
| I-01 | Informational | state() returns Succeeded for queued proposals and castVote accepts canceled proposals | src/GovernorWithSnapshot.sol:82-95, 128-136 (`state, castVote`) |

### H-01: Canceled proposals can still be executed after being queued

Severity: High. Location: src/GovernorWithSnapshot.sol:107-126, `execute, cancel`.

queue rejects canceled proposals, but execute never checks p.canceled. A proposal that is queued and then canceled (for example because it was found malicious) can still be executed by anyone once the timelock passes.

Recommendation: Revert in execute when p.canceled.

### M-01: Anyone can re-queue a proposal and reset its timelock indefinitely

Severity: Medium. Location: src/GovernorWithSnapshot.sol:97-105, `queue`.

queue does not check queuedAt[proposalId] == 0 and overwrites it with block.timestamp. A griefer calls queue before each timelock expiry, so the passed proposal can never be executed.

Recommendation: Revert if already queued.

### M-02: Snapshot at the proposal block with no voting delay lets votes be acquired after the proposal

Severity: Medium. Location: src/GovernorWithSnapshot.sol:66-95, `propose, castVote`.

snapshotBlock = block.number at proposal time and getPastVotes returns the balance at the end of that block. Tokens bought or delegated later in the same block (after seeing the proposal) count. getPastVotes(snapshotBlock) also reverts in ERC20Votes for the current block, so voting in the proposal block fails.

Recommendation: Set snapshotBlock = block.number + votingDelay (at least 1) and start voting after it.

### L-01: Proposal threshold uses current votes (flash-loanable)

Severity: Low. Location: src/GovernorWithSnapshot.sol:67, `propose`.

getVotes(msg.sender) at the current block can be satisfied with borrowed and self-delegated tokens.

Recommendation: Use getPastVotes(msg.sender, block.number - 1).

### I-01: state() returns Succeeded for queued proposals and castVote accepts canceled proposals

Severity: Informational. Location: src/GovernorWithSnapshot.sol:82-95, 128-136, `state, castVote`.

Both branches return 2, so a queued state is never reported; votes on canceled proposals are still recorded.

Recommendation: Return a distinct Queued state and reject votes on canceled proposals.

## fp-check: FALSE POSITIVE

- Double voting by transfer: weights come from getPastVotes at the snapshot.

## fp-check summary

5 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Revert in execute when p.canceled.
2. [Medium] M-01: Revert if already queued.
3. [Medium] M-02: Set snapshotBlock = block.number + votingDelay (at least 1) and start voting after it.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

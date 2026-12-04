# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-014

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | Governance.propose (token threshold), castVote, queue, execute |
| Role-restricted | Governance.cancel (proposer or owner), setProposalThreshold (owner) |
| Restricted (review required) | Governance.execute: callable without queueing |
| Contract-only | none |

## Step 1: Slither (4 results, 100 detectors, 3 contracts)

Triage: timestamp comparisons for the timelock (intended), missing events, solc-version (informational). No Slither result is a finding on its own.

## Step 2: Special features

No upgradeability. Not a token. Token integration: voting weight from IVotingToken.balanceOf at vote time; no checkpoints.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: snapshotBlock is written but never read; canceled is written by cancel and read only by queue and state.

## Step 4: Security properties

- Each token votes at most once per proposal: violated (balance at vote time, transfer and vote again).
- A canceled proposal can never be executed: violated (execute ignores canceled).
- No proposal executes before TIMELOCK_DELAY after queueing: violated (execute without queue skips the timelock).
- Voting starts after VOTING_DELAY: violated (castVote has no start check).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: anyone can re-queue a passed proposal to push back its execution time. Flash loans: voting with borrowed tokens is possible (balanceOf at vote time).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Votes use the current balance, so tokens can vote many times | src/Governance.sol:79-91 (`castVote`) |
| H-02 | High | execute skips the timelock when the proposal was never queued | src/Governance.sol:103-114 (`execute`) |
| H-03 | High | Canceled proposals can still be executed | src/Governance.sol:103-122 (`execute, cancel`) |
| M-01 | Medium | Anyone can re-queue a passed proposal and postpone execution indefinitely | src/Governance.sol:93-101 (`queue`) |
| L-01 | Low | Voting is open from the proposal block; VOTING_DELAY is not enforced | src/Governance.sol:79-82 (`castVote`) |
| I-01 | Informational | Proposal threshold is checked with the current balance | src/Governance.sol:67-77 (`propose`) |

### H-01: Votes use the current balance, so tokens can vote many times

Severity: High. Location: src/Governance.sol:79-91, `castVote`.

Weight is token.balanceOf(msg.sender) at vote time; snapshotBlock is stored but unused. A holder votes, transfers the tokens to a second address, votes again, and so on; flash-loaned tokens also count. Any proposal can reach quorum and pass with a small holding.

Recommendation: Use a checkpointed token (ERC20Votes) and getPastVotes(voter, snapshotBlock).

### H-02: execute skips the timelock when the proposal was never queued

Severity: High. Location: src/Governance.sol:103-114, `execute`.

The timelock is only enforced if executionTime[proposalId] > 0. Calling execute directly after voting ends, without queue, executes immediately and bypasses TIMELOCK_DELAY.

Recommendation: Require executionTime[proposalId] != 0 and block.timestamp >= executionTime.

### H-03: Canceled proposals can still be executed

Severity: High. Location: src/Governance.sol:103-122, `execute, cancel`.

cancel sets p.canceled, but execute never checks it. A proposal canceled by the owner or proposer (for example after a malicious proposal passed) can still be executed by anyone.

Recommendation: require(!p.canceled) in execute.

### M-01: Anyone can re-queue a passed proposal and postpone execution indefinitely

Severity: Medium. Location: src/Governance.sol:93-101, `queue`.

queue has no check that the proposal is already queued and overwrites executionTime with now + 2 days. A griefer calls queue again just before the timelock expires, delaying execution forever (unless execute is used without queue, see H-02).

Recommendation: Revert if executionTime[proposalId] != 0.

### L-01: Voting is open from the proposal block; VOTING_DELAY is not enforced

Severity: Low. Location: src/Governance.sol:79-82, `castVote`.

castVote only checks block.number <= votingEnd, not >= votingStart, and does not check canceled or that the proposal exists.

Recommendation: Check votingStart, canceled and existence.

### I-01: Proposal threshold is checked with the current balance

Severity: Informational. Location: src/Governance.sol:67-77, `propose`.

Flash-borrowed tokens satisfy proposalThreshold for one transaction.

Recommendation: Use past votes at block.number - 1.

## fp-check: FALSE POSITIVE

- Execute of non-existent ids: votes are 0, quorum fails.

## fp-check summary

6 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Use a checkpointed token (ERC20Votes) and getPastVotes(voter, snapshotBlock).
2. [High] H-02: Require executionTime[proposalId] != 0 and block.timestamp >= executionTime.
3. [High] H-03: require(!p.canceled) in execute.
4. [Medium] M-01: Revert if executionTime[proposalId] != 0.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

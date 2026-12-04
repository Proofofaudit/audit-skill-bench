# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-018

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | VestingFactory.claim (beneficiary only) |
| Role-restricted | VestingFactory.createSchedule, createScheduleForToken, terminate, transferAdmin (admin) |
| Restricted (review required) | createSchedule: schedules with token address(0) are never funded |
| Contract-only | none |

## Step 1: Slither (10 results, 100 detectors, 3 contracts)

Triage: timestamp comparisons (intended), missing zero-check in transferAdmin (TP, L-03), calls in loop (none), solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: several ERC20s pooled in one contract with per-schedule accounting; returns checked; fee-on-transfer not handled.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: schedules written by admin; claimed by the beneficiary. totalClaimable filters on `terminated`.

## Step 4: Security properties

- vested <= total and non-decreasing until termination: holds.
- Claimable amounts reported by totalClaimable equal the sum of claimable per schedule: violated (terminated schedules skipped).
- Every schedule is backed by tokens: violated for createSchedule (token 0).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the admin can terminate just before the cliff, returning everything. No oracle or signatures.

## Dimensional analysis

dimensional-analysis (inline): total D?{tok}, start/cliff/duration {s}; vested = total * elapsed / duration is {tok} (consistent). Rounding down favours the contract.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| L-01 | Low | createSchedule creates unfunded schedules whose claims transfer nothing | src/VestingFactory.sol:54-62, 119-130 (`createSchedule, claim`) |
| L-02 | Low | totalClaimable ignores terminated schedules that still have vested, unclaimed tokens | src/VestingFactory.sol:150-157 (`totalClaimable`) |
| L-03 | Low | transferAdmin accepts the zero address | src/VestingFactory.sol:159-162 (`transferAdmin`) |
| L-04 | Low | Fee-on-transfer tokens leave schedules underfunded | src/VestingFactory.sol:86-88 (`_createSchedule`) |
| I-01 | Informational | start can be in the past, so schedules can vest immediately | src/VestingFactory.sol:75-101 (`_createSchedule`) |

### L-01: createSchedule creates unfunded schedules whose claims transfer nothing

Severity: Low. Location: src/VestingFactory.sol:54-62, 119-130, `createSchedule, claim`.

createSchedule (the interface function) uses token address(0): no tokens are pulled, and claim only increases `claimed` without a transfer. Beneficiaries see a vesting schedule and Claimed events but receive nothing.

Recommendation: Require a token, or remove the token-less path.

### L-02: totalClaimable ignores terminated schedules that still have vested, unclaimed tokens

Severity: Low. Location: src/VestingFactory.sol:150-157, `totalClaimable`.

After termination, terminatedVested - claimed is still claimable, but totalClaimable skips terminated schedules, so beneficiaries and UIs under-report what they can claim.

Recommendation: Include terminated schedules.

### L-03: transferAdmin accepts the zero address

Severity: Low. Location: src/VestingFactory.sol:159-162, `transferAdmin`.

One-step transfer to address(0) bricks schedule creation and termination; terminated tokens would go to the new admin.

Recommendation: Reject address(0); use two-step transfer.

### L-04: Fee-on-transfer tokens leave schedules underfunded

Severity: Low. Location: src/VestingFactory.sol:86-88, `_createSchedule`.

total is recorded from the argument rather than the received balance; tokens are pooled, so one schedule's shortfall is paid from another schedule's tokens.

Recommendation: Record the balance delta.

### I-01: start can be in the past, so schedules can vest immediately

Severity: Informational. Location: src/VestingFactory.sol:75-101, `_createSchedule`.

start is not validated against block.timestamp; a mistaken past start makes most or all of total claimable at once.

Recommendation: Require start >= block.timestamp or document it.

## fp-check: FALSE POSITIVE

- Underflow of block.timestamp - start for future starts: guarded by the cliff check (cliff >= 0).
- claimable underflow after terminate: terminatedVested >= claimed.

## fp-check summary

5 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan


## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

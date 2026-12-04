# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-011

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | VestingVault.claim |
| Role-restricted | VestingVault.createGrant, revokeGrant, accelerate, transferAdmin (admin); GrantScheduler.scheduleGrant, markExecuted, transferAdmin (admin) |
| Restricted (review required) | VestingVault.accelerate: can drop duration below the cliff |
| Contract-only | none |

## Step 1: Slither (19 results, 100 detectors, 4 contracts)

Triage: missing zero-checks in transferAdmin (TP, L-02), timestamp comparisons (intended), uninitialized-local counters (FP), missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: one ERC20 with checked returns; createGrant records `total` without measuring the received amount.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: grants keyed by beneficiary, written once by createGrant; GrantScheduler state is not read by VestingVault.

## Step 4: Security properties

- vested() is non-decreasing and <= total: holds.
- claimed <= vested: holds (revokedVested >= claimed at revocation).
- Unvested tokens return to the admin on revoke and vested ones stay claimable: holds.
- Vault balance >= sum(total - claimed) over active grants: violated for fee-on-transfer tokens.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the admin can front-run a beneficiary's claim with revokeGrant, but vested tokens remain claimable. No oracle or signatures.

## Dimensional analysis

dimensional-analysis (inline): total D?{tok}, start/cliff/duration {s}; vested = total * elapsed / duration = {tok}*{s}/{s} = {tok} (consistent). Rounding is down (in the vault's favour).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| L-01 | Low | accelerate can set duration below the cliff, breaking the createGrant invariant | src/VestingVault.sol:99-106 (`accelerate`) |
| L-02 | Low | transferAdmin accepts the zero address in both contracts | src/VestingVault.sol:127-130 (`transferAdmin`) |
| L-03 | Low | One grant per beneficiary forever | src/VestingVault.sol:51-63 (`createGrant`) |
| L-04 | Low | Fee-on-transfer tokens leave the vault short | src/VestingVault.sol:60-61 (`createGrant`) |
| I-01 | Informational | GrantScheduler is disconnected from VestingVault | src/GrantScheduler.sol:33-49 (`scheduleGrant, markExecuted`) |

### L-01: accelerate can set duration below the cliff, breaking the createGrant invariant

Severity: Low. Location: src/VestingVault.sol:99-106, `accelerate`.

createGrant requires duration > cliff, but accelerate only requires newDuration < duration. With newDuration <= cliff, vested stays 0 until the cliff and then jumps to the full total, so the 'acceleration' delays nothing and releases everything at once; newDuration 0 also passes.

Recommendation: Require newDuration > g.cliff.

### L-02: transferAdmin accepts the zero address in both contracts

Severity: Low. Location: src/VestingVault.sol:127-130, `transferAdmin`.

VestingVault.transferAdmin and GrantScheduler.transferAdmin (GrantScheduler.sol:67-69) accept address(0) in one step; revoked tokens would then be sent to address(0) by nobody (revoke becomes impossible) and grants can no longer be created.

Recommendation: Reject address(0) and use a two-step transfer.

### L-03: One grant per beneficiary forever

Severity: Low. Location: src/VestingVault.sol:51-63, `createGrant`.

grants[beneficiary].total stays non-zero after a grant is revoked or fully claimed, so the same beneficiary can never receive another grant.

Recommendation: Allow multiple grants per beneficiary (grant ids).

### L-04: Fee-on-transfer tokens leave the vault short

Severity: Low. Location: src/VestingVault.sol:60-61, `createGrant`.

total is recorded from the argument, not the balance change, so with a fee-on-transfer token the last claimants cannot be paid.

Recommendation: Record balanceAfter - balanceBefore.

### I-01: GrantScheduler is disconnected from VestingVault

Severity: Informational. Location: src/GrantScheduler.sol:33-49, `scheduleGrant, markExecuted`.

Scheduled grants are not validated (zero beneficiary, cliff >= duration accepted) and markExecuted only flips a flag; nothing creates the grant in the vault.

Recommendation: Validate the parameters and call VestingVault.createGrant on execution.

## fp-check: FALSE POSITIVE

- claimable underflow after revoke: revokedVested >= claimed at revocation time.
- Revoke front-running a claim: vested tokens stay claimable through revokedVested.

## fp-check summary

5 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan


## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

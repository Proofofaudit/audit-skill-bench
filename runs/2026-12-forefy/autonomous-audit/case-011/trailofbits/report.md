# Trail of Bits skills: solo run on forefy autonomous-audit case-011

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | VestedAirdrop.claim (Merkle proof) |
| Role-restricted | VestedAirdrop.transferAdmin, addWindow, accelerateVesting, revokeWindow (admin) |
| Restricted (review required) | claim: leaf does not include windowId |
| Contract-only | none |

## Step 1: Slither (11 results, 100 detectors, 4 contracts)

Triage: unchecked-transfer (TP, M-02), incorrect-equality amount == 0 (FP), reentrancy-events in claim (FP, state updated first), timestamp comparisons (intended), missing-inheritance, immutable-states, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: one ERC20 paid out; return values unchecked; no check that the contract holds the sum of window allocations.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: windows written only by admin; windowClaimed/claimed by claim. MerkleLib.doubleLeafHash (with windowId) exists but is unused.

## Step 4: Security properties

- Sum of claims in a window <= its totalAllocation: violated (leaf amounts are not bounded by the window total, and leaves replay across windows).
- A Merkle leaf is valid only for the window it was issued for: violated (leaf = (account, amount)).
- revokeWindow returns only unvested-and-unclaimed tokens: it takes all unclaimed tokens, including vested ones.
- Proof leaves cannot be confused with internal nodes: violated in theory (64-byte leaf preimage = internal-node preimage).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the admin can front-run claims with revokeWindow. Cryptography: Merkle leaf design (no domain, no windowId, single hash). No oracle.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Merkle leaf omits the window id, so proofs replay across windows with the same tree entries | src/VestedAirdrop.sol:90-102 (`claim`) |
| M-01 | Medium | revokeWindow takes all unclaimed tokens, including amounts that already vested | src/VestedAirdrop.sol:119-128 (`revokeWindow`) |
| M-02 | Medium | ERC20 transfer return values are ignored | src/VestedAirdrop.sol:100, 125 (`claim, revokeWindow`) |
| L-01 | Low | Acceleration bonus is a fixed slice of the allocation, not a time acceleration | src/VestedAirdrop.sol:82-85 (`claimable`) |
| L-02 | Low | Merkle leaves are single-hashed 64-byte preimages (second-preimage risk) | src/MerkleLib.sol:33-35 (`leafHash`) |
| I-01 | Informational | Windows are not checked for funding; addWindow accepts startTime in the past | src/VestedAirdrop.sol:62-73 (`addWindow`) |

### H-01: Merkle leaf omits the window id, so proofs replay across windows with the same tree entries

Severity: High. Location: src/VestedAirdrop.sol:90-102, `claim`.

The leaf is keccak256(account, totalAllocation) and does not include windowId (MerkleLib.doubleLeafHash exists but is unused). If an account appears with the same amount in several windows, or the admin reuses a root, the same proof claims in every window. Also, per-window claimed amounts are not checked against w.totalAllocation, so total claims across all windows can exceed the tokens the contract holds and later claimers are not paid.

Recommendation: Use doubleLeafHash(account, windowId, amount) and require w.claimed + amount <= w.totalAllocation.

### M-01: revokeWindow takes all unclaimed tokens, including amounts that already vested

Severity: Medium. Location: src/VestedAirdrop.sol:119-128, `revokeWindow`.

Revocation transfers totalAllocation - claimed to the admin and makes claimable return 0, so users lose tokens that had already vested but were not yet claimed. The admin can front-run claims at the end of the vesting period to take everything.

Recommendation: Snapshot vested amounts at revocation and keep them claimable.

### M-02: ERC20 transfer return values are ignored

Severity: Medium. Location: src/VestedAirdrop.sol:100, 125, `claim, revokeWindow`.

With a token that returns false when the contract is underfunded, claim records the amount as claimed while paying nothing, so the user permanently loses that allocation.

Recommendation: Use SafeERC20.

### L-01: Acceleration bonus is a fixed slice of the allocation, not a time acceleration

Severity: Low. Location: src/VestedAirdrop.sol:82-85, `claimable`.

accelerated accounts receive +5% of totalAllocation immediately at start; for a revoked or underfunded window this shifts tokens to accelerated accounts first. Behaviour differs from the name and event.

Recommendation: Document or implement acceleration as a shorter duration.

### L-02: Merkle leaves are single-hashed 64-byte preimages (second-preimage risk)

Severity: Low. Location: src/MerkleLib.sol:33-35, `leafHash`.

leafHash = keccak256(abi.encodePacked(address, uint256)) is 52 bytes, and internal nodes hash 64 bytes, so a forged leaf is not directly possible, but the verify function accepts any intermediate node as a leaf if a 52-byte preimage existed; standard practice is to double-hash leaves. The unused doubleLeafHash (84 bytes) has the same design.

Recommendation: Hash leaves twice (OpenZeppelin StandardMerkleTree).

### I-01: Windows are not checked for funding; addWindow accepts startTime in the past

Severity: Informational. Location: src/VestedAirdrop.sol:62-73, `addWindow`.

No token deposit is required when adding a window and nothing checks that the balance covers all windows, so windows compete for the same balance.

Recommendation: Pull totalAllocation in addWindow.

## fp-check: FALSE POSITIVE

- Reentrancy in claim: windowClaimed and claimed are updated before the transfer.
- Timestamp manipulation in claimable: seconds of drift only.

## fp-check summary

6 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Use doubleLeafHash(account, windowId, amount) and require w.claimed + amount <= w.totalAllocation.
2. [Medium] M-01: Snapshot vested amounts at revocation and keep them claimable.
3. [Medium] M-02: Use SafeERC20.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

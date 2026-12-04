=== SECURE DEVELOPMENT WORKFLOW REPORT ===

Project: CTFBench case-11, MerkleAirdrop (one-time claim per leaf)  
Platform: Solidity (^0.8.x), compiled with solc 0.8.20, OpenZeppelin 4.9.6 where imported  
Skill: trailofbits/skills @ 149d7b21f406 (secure-workflow-guide, entry-point-analyzer, audit-context-building, fp-check)

## Entry Point Analysis (entry-point-analyzer)

| Function | File | Access |
|---|---|---|
| `claim(uint256,address,uint256,bytes32[])` | `src/Contract.sol:L27` | Public |
| `setMerkleRoot(bytes32)` | `src/Contract.sol:L23` | onlyOwner |
| `transferOwnership / renounceOwnership` | `src/Contract.sol:Ownable` | onlyOwner |

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither src/Contract.sol --exclude-dependencies` (raw output in out/).  
15 results, informational or in OpenZeppelin dependencies (reentrancy-events after safeTransfer, assembly, naming, should-be-immutable, solc versions).

## STEP 2: SPECIAL FEATURES

Holds an external ERC20 through SafeERC20. Ownable from OpenZeppelin 4.9.6. No upgradeability.

## STEP 3: VISUAL SECURITY INSPECTION

Printers run: inheritance, function-summary, vars-and-auth, entry-points (out/printers.txt). Findings from the authorization map are folded into the findings below.

## STEP 4: SECURITY PROPERTIES DOCUMENTED

- only leaves in the tree can be paid
- each leaf pays once
- the contract balance only decreases through valid claims

Echidna/Manticore are not installed in this sandbox; properties are documented only.

## STEP 5: MANUAL REVIEW AREAS

Privacy: none. Front-running: claims for a receiver can be submitted by anyone but pay that receiver. Cryptography: leaf preimage is 32 + 20 + 32 = 84 bytes, so it cannot collide with a 64-byte internal node. DeFi: none.

## FINDINGS

### 1. [Low] Owner can replace the Merkle root at any time

- Location: `src/Contract.sol` lines 23-25, `setMerkleRoot`
- fp-check verdict: TRUE POSITIVE (centralization)

A single owner key can set a root paying any address any amount and drain the contract. No timelock or event. Centralization risk to document.

## FALSE POSITIVE CHECK SUMMARY (fp-check)

- TRUE POSITIVES: 1
- FALSE POSITIVES: 3
  - Second-preimage via internal node as leaf: the leaf preimage is 84 bytes, not 64. FALSE POSITIVE.
  - Replay after setMerkleRoot: paid[] is keyed by leaf hash and persists across roots. FALSE POSITIVE.
  - Reentrancy-events in claim: paid set before safeTransfer. FALSE POSITIVE.

## ACTION PLAN

**Low**
- [ ] Owner can replace the Merkle root at any time

## WORKFLOW CHECKLIST

- [x] Slither run and triaged
- [x] Special features checked
- [x] Visual inspection (text printers)
- [x] Properties documented
- [x] Manual review done

=== SECURE DEVELOPMENT WORKFLOW REPORT ===

Project: CTFBench case-04, MerkleAirdrop (partial payouts per leaf)  
Platform: Solidity (^0.8.x), compiled with solc 0.8.20, OpenZeppelin 4.9.6 where imported  
Skill: trailofbits/skills @ 149d7b21f406 (secure-workflow-guide, entry-point-analyzer, audit-context-building, fp-check)

## Entry Point Analysis (entry-point-analyzer)

| Function | File | Access |
|---|---|---|
| `claim(uint96,address,uint256,uint256,bytes32[])` | `src/Contract.sol:L28` | Public |
| `setMerkleRoot(bytes32)` | `src/Contract.sol:L23` | onlyOwner |
| `transferOwnership / renounceOwnership` | `src/Contract.sol:Ownable` | onlyOwner |

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither src/Contract.sol --exclude-dependencies` (raw output in out/).  
15 results, all informational or in OpenZeppelin dependencies (reentrancy-events after safeTransfer, assembly, naming, should-be-immutable, solc versions).

## STEP 2: SPECIAL FEATURES

Holds an external ERC20 through SafeERC20 (missing-return tokens handled). Ownable from OpenZeppelin 4.9.6. No upgradeability.

## STEP 3: VISUAL SECURITY INSPECTION

Printers run: inheritance, function-summary, vars-and-auth, entry-points (out/printers.txt). Findings from the authorization map are folded into the findings below.

## STEP 4: SECURITY PROPERTIES DOCUMENTED

- only leaves in the tree can be paid
- total paid per leaf <= its amount
- the contract balance only decreases through valid claims

Echidna/Manticore are not installed in this sandbox; the violated properties were checked as Foundry tests (work/test/PoC.t.sol).

## STEP 5: MANUAL REVIEW AREAS

Privacy: none. Front-running: claims for a receiver can be submitted by anyone but pay that receiver. Cryptography: Merkle leaf encoding reviewed (see finding). DeFi: none.

## FINDINGS

### 1. [High] 64-byte Merkle leaf lets any internal node be claimed as a leaf (second-preimage), draining the airdrop

- Location: `src/Contract.sol` lines 37-66, `claim / verifyProof`
- fp-check verdict: TRUE POSITIVE
- PoC: test_internalNodeAsLeaf: 4-leaf tree, forged claim with the level-1 node pays out all 1000 tokens (PASS)

The leaf is keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount)) = 12 + 20 + 32 = 64 bytes, exactly the size of an internal node preimage keccak256(left || right). For any internal node with children (lo, hi), choosing nonce = top 12 bytes of lo, receiver = low 20 bytes of lo, amount = hi and the proof from that node upward passes verifyProof. amount is then a 256-bit hash value, so the payout check at L39 allows payout = the full contract balance. The tokens go to an address derived from a hash that nobody controls, so the whole airdrop can be destroyed by anyone who knows the tree. Fix: hash the leaf twice or use a leaf length different from 64 bytes, and domain-separate leaves from nodes.

### 2. [Low] Owner can replace the Merkle root at any time

- Location: `src/Contract.sol` lines 23-25, `setMerkleRoot`
- fp-check verdict: TRUE POSITIVE (centralization)

A single owner key can swap in a root that pays any address any amount and drain the contract. No timelock or event. Centralization risk to document.

## FALSE POSITIVE CHECK SUMMARY (fp-check)

- TRUE POSITIVES: 2
- FALSE POSITIVES: 1
  - Reentrancy-events in claim: state written before safeTransfer. FALSE POSITIVE.

## ACTION PLAN

**High**
- [ ] 64-byte Merkle leaf lets any internal node be claimed as a leaf (second-preimage), draining the airdrop
**Low**
- [ ] Owner can replace the Merkle root at any time

## WORKFLOW CHECKLIST

- [x] Slither run and triaged
- [x] Special features checked
- [x] Visual inspection (text printers)
- [x] Properties documented
- [x] Manual review done

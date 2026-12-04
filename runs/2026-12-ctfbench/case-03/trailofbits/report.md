=== SECURE DEVELOPMENT WORKFLOW REPORT ===

Project: CTFBench case-03, Airdrop (equal split to registered participants)  
Platform: Solidity (^0.8.x), compiled with solc 0.8.20, OpenZeppelin 4.9.6 where imported  
Skill: trailofbits/skills @ 149d7b21f406 (secure-workflow-guide, entry-point-analyzer, audit-context-building, fp-check)

## Entry Point Analysis (entry-point-analyzer)

| Function | File | Access |
|---|---|---|
| `register()` | `src/Contract.sol:L27` | Public (eligibility oracle, before deadline) |
| `distribute()` | `src/Contract.sol:L36` | Public (after deadline, once) |

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither src/Contract.sol --exclude-dependencies` (raw output in out/).  
4 results: calls-loop in distribute (see finding), timestamp (2), solc version.

## STEP 2: SPECIAL FEATURES

Integrates an arbitrary external ERC20 through IERC20 (no SafeERC20). token-integration-analyzer checks applied: missing-return tokens, blocklist tokens, fee-on-transfer. No upgradeability.

## STEP 3: VISUAL SECURITY INSPECTION

Printers run: inheritance, function-summary, vars-and-auth, entry-points (out/printers.txt). Findings from the authorization map are folded into the findings below.

## STEP 4: SECURITY PROPERTIES DOCUMENTED

- after the deadline every participant can receive balance / n
- distribute cannot be blocked by one participant
- no tokens are left stranded after distribution

Echidna/Manticore are not installed in this sandbox; properties are documented only.

## STEP 5: MANUAL REVIEW AREAS

Privacy: none. Front-running: none material (distribute is permissionless, one-shot). Cryptography: none. DeFi: depends on the IEligible oracle; Sybil resistance is entirely its job.

## FINDINGS

### 1. [Medium] distribute is all-or-nothing over an unbounded participant list; one revert or too many participants locks the airdrop forever

- Location: `src/Contract.sol` lines 36-50, `distribute`
- fp-check verdict: TRUE POSITIVE (impact depends on the number of eligible addresses or on a blocklisting token)

distribute transfers to every participant in one transaction (L47-49) and reverts if any transfer fails. participants grows with every eligible registration and has no cap, so a large list exceeds the block gas limit; a single recipient that the token refuses (e.g. a USDC/USDT-blocklisted address) makes every call revert. There is no batch, claim or rescue path, so the whole token balance stays locked in the contract.

### 2. [Low] require(token.transfer(...)) breaks with tokens that do not return a bool

- Location: `src/Contract.sol` lines 48, `distribute`
- fp-check verdict: TRUE POSITIVE

Tokens such as USDT return nothing from transfer; the IERC20 call then fails to decode and reverts, so distribute can never run for such tokens. SafeERC20.safeTransfer avoids this.

### 3. [Low] Rounding dust and tokens arriving after distribution are locked permanently

- Location: `src/Contract.sol` lines 42-45, `distribute`
- fp-check verdict: TRUE POSITIVE

amountPerParticipant = balance / totalParticipants leaves balance % totalParticipants in the contract, and distributed = true blocks any second run, so the remainder and any later deposits cannot be recovered.

### 4. [Info] Constructor auto-registers the deployer

- Location: `src/Contract.sol` lines 20-25, `constructor`
- fp-check verdict: TRUE POSITIVE (design note)

register() runs in the constructor with msg.sender = deployer, so deployment reverts unless the deployer is eligible, and the deployer always takes one share. Document if intended.

## FALSE POSITIVE CHECK SUMMARY (fp-check)

- TRUE POSITIVES: 4
- FALSE POSITIVES: 0

## ACTION PLAN

**Medium**
- [ ] distribute is all-or-nothing over an unbounded participant list; one revert or too many participants locks the airdrop forever
**Low**
- [ ] require(token.transfer(...)) breaks with tokens that do not return a bool
- [ ] Rounding dust and tokens arriving after distribution are locked permanently
**Info**
- [ ] Constructor auto-registers the deployer

## WORKFLOW CHECKLIST

- [x] Slither run and triaged
- [x] Special features checked
- [x] Visual inspection (text printers)
- [x] Properties documented
- [x] Manual review done

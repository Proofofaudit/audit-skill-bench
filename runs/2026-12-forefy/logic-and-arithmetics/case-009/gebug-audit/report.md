# Security audit report: AuctionHouse (logic-and-arithmetics case-009)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-009)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 165 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 3.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/AuctionHouse.sol | undeployed | 156 | n/a |
| src/interfaces/INFTAuction.sol | undeployed | 9 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 2, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | settle pushes ETH to creator and royalty recipient; if either reverts, settle can never succeed and the winning bid is locked forever | AuctionHouse.sol | PASSING | 75 |
| 2 | Medium | Auction ids are caller-chosen and first-come: an attacker front-runs createAuction with the same id and receives the bids | AuctionHouse.sol | PASSING | 65 |
| 3 | Low | Minimum bid increment rounds to zero for small bids and zero-value first bids are accepted | AuctionHouse.sol | PASSING | 75 |
| 4 | Low | Auctions escrow no NFT and settle transfers nothing to the winner | AuctionHouse.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_settle-revert-locks-bid](../finding/MEDIUM_settle-revert-locks-bid.md): settle uses push payments and reverts the whole call on failure. A royaltyRecipient or creator that rejects ETH (contract without receive, or a malicious creator) makes settle revert permanently. The winning bid is not in pendingReturns and there is no cancel or refund path, so the highest bidder's ETH is stuck.
- [MEDIUM_auction-id-squatting](../finding/MEDIUM_auction-id-squatting.md): createAuctionWithParams only checks that the id is unused. Seeing a seller's createAuction(id) (or an announced id), the attacker creates it first and becomes creator; bidders who target the id pay the attacker at settle. There is no asset escrow binding the auction to the seller's item.
- [LOW_min-increment-rounds-to-zero](../finding/LOW_min-increment-rounds-to-zero.md): With reservePrice 0 a first bid of 0 is accepted; highestBid * 500 / 10000 is 0 for highestBid < 20, so equal bids outbid the leader.
- [LOW_no-asset-escrow](../finding/LOW_no-asset-escrow.md): The winner pays but receives no asset on-chain; delivery depends on the creator.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Balance accounting for bids and refunds holds.

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [MEDIUM] settle pushes ETH to creator and royalty recipient; if either reverts, settle can never succeed and the winning bid is locked forever

## Bounty Platform Submission Info

- **Target:** src/AuctionHouse.sol
- **Target Description:** logic-and-arithmetics/case-009 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | requires the creator (or recipient) to reject ETH |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/settle-revert-locks-bid/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 1,000,000 ETH locked in PoC |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

settle uses push payments and reverts the whole call on failure. A royaltyRecipient or creator that rejects ETH (contract without receive, or a malicious creator) makes settle revert permanently. The winning bid is not in pendingReturns and there is no cancel or refund path, so the highest bidder's ETH is stuck.

## Detail

- **Contract:** AuctionHouse.sol
- **Function:** settle
- **Line:** 114-135
- **Category:** generic: push-payment DoS
- **Citations:** src/AuctionHouse.sol:L126-132

## Impact



## Step-by-Step Exploitation

1. creator sets a rejecting royaltyRecipient
2. bidder wins
3. settle reverts; bid locked

## Proof of Concept

PoC path: `report/POC/settle-revert-locks-bid/Exploit.t.sol`
Reproduce: `report/POC/settle-revert-locks-bid/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/settle-revert-locks-bid/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLossWithGriefMotive() (gas: 498150)
Logs:
  Victim bid locked (ETH): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 916.83µs (253.40µs CPU time)
Ran 1 test suite in 5.77ms (916.83µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Credit creator and royalty to pendingReturns (pull) in settle.

## Triager rejection reasons (anticipated)

- requires the creator (or recipient) to reject ETH

## References

- Slither: none


---

# [MEDIUM] Auction ids are caller-chosen and first-come: an attacker front-runs createAuction with the same id and receives the bids

## Bounty Platform Submission Info

- **Target:** src/AuctionHouse.sol
- **Target Description:** logic-and-arithmetics/case-009 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 65 |
| `single_strongest_reject` | bidders could check creator off-chain |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/auction-id-squatting/Exploit.t.sol |
| `measured_attacker_pl_usd` | +100 ETH |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

createAuctionWithParams only checks that the id is unused. Seeing a seller's createAuction(id) (or an announced id), the attacker creates it first and becomes creator; bidders who target the id pay the attacker at settle. There is no asset escrow binding the auction to the seller's item.

## Detail

- **Contract:** AuctionHouse.sol
- **Function:** createAuction, createAuctionWithParams
- **Line:** 62-86
- **Category:** generic: front-running / identifier squatting
- **Citations:** src/AuctionHouse.sol:L62-63, src/AuctionHouse.sol:L73-76

## Impact



## Step-by-Step Exploitation

1. attacker front-runs createAuction(42)
2. seller's tx reverts
3. bidders bid on 42
4. settle pays attacker

## Proof of Concept

PoC path: `report/POC/auction-id-squatting/Exploit.t.sol`
Reproduce: `report/POC/auction-id-squatting/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/auction-id-squatting/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 368773)
Logs:
  Attacker P/L (ETH): 100
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 873.71µs (213.51µs CPU time)
Ran 1 test suite in 4.82ms (873.71µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Derive ids from msg.sender and a counter, or escrow the NFT.

## Triager rejection reasons (anticipated)

- bidders could check creator off-chain

## References

- Slither: none


---

# [LOW] Minimum bid increment rounds to zero for small bids and zero-value first bids are accepted

## Bounty Platform Submission Info

- **Target:** src/AuctionHouse.sol
- **Target Description:** logic-and-arithmetics/case-009 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | dust amounts |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/min-increment-rounds-to-zero/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

With reservePrice 0 a first bid of 0 is accepted; highestBid * 500 / 10000 is 0 for highestBid < 20, so equal bids outbid the leader.

## Detail

- **Contract:** AuctionHouse.sol
- **Function:** bid
- **Line:** 88-103
- **Category:** generic
- **Citations:** src/AuctionHouse.sol:L91-95

## Impact



## Step-by-Step Exploitation

1. reserve 0

## Proof of Concept

PoC path: `report/POC/min-increment-rounds-to-zero/Exploit.t.sol`
Reproduce: `report/POC/min-increment-rounds-to-zero/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/min-increment-rounds-to-zero/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 585867)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.28ms (354.74µs CPU time)
Ran 1 test suite in 4.74ms (1.28ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Require msg.value > highestBid and a minimum absolute increment.

## Triager rejection reasons (anticipated)

- dust amounts

## References

- Slither: none


---

# [LOW] Auctions escrow no NFT and settle transfers nothing to the winner

## Bounty Platform Submission Info

- **Target:** src/AuctionHouse.sol
- **Target Description:** logic-and-arithmetics/case-009 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | may be off-chain by design |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The winner pays but receives no asset on-chain; delivery depends on the creator.

## Detail

- **Contract:** AuctionHouse.sol
- **Function:** createAuctionWithParams, settle
- **Line:** 66-135
- **Category:** generic
- **Citations:** src/AuctionHouse.sol:L75-84, src/AuctionHouse.sol:L114-135

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Escrow the token at creation and transfer it in settle.

## Triager rejection reasons (anticipated)

- may be off-chain by design

## References

- Slither: none

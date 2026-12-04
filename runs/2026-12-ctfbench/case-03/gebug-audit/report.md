# Security audit report: Airdrop (case-03)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (Airdrop, 51 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 51 LoC, an equal-split ERC20 airdrop with open registration.
- Findings: 3 (High: 1, Low: 2). The High is PoC-backed and PASSING.
- No exploit/ headline (impact is freezing, not extraction); per-finding PoC
  under report/POC/.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | One unpayable participant freezes the whole distribution | distribute | PASSING |
| 2 | Low | Division remainder dust permanently locked | distribute | reasoning |
| 3 | Low | Sybil registration dilutes honest participants | register | reasoning |

## Detailed findings

### 1. Push-payment loop DoS (High)

`distribute()` pays all participants in one loop (L47-49) and reverts the entire
transaction if any `token.transfer` returns false or reverts. A single
participant that cannot receive the token (blocklisted on a USDC-style token, or
a contract that reverts on receipt) makes every call to `distribute()` revert,
permanently freezing all funds. There is no per-recipient claim fallback and
`distributed` can never flip to true.

PoC: `report/POC/distribute-loop-dos/Exploit.t.sol`
(`testExploit_OneBadParticipantFreezesDistribution`) registers a blocklisted
participant and asserts `distribute()` reverts with "Transfer failed" while the
300e balance stays stuck in the contract.

Recommended fix: pull-based claims (each participant withdraws their share), or
skip/escrow failed transfers instead of reverting the batch.

### 2. Rounding dust locked (Low)

`amountPerParticipant = balance / totalParticipants` truncates; the remainder is
never distributed and no sweep exists, so dust is locked forever (L43-49).

### 3. Sybil registration (Low)

`register()` gates only on an external `eligible.isEligible` check and one flag
per address (L27-33). If eligibility is address-based/cheap, one actor registers
many addresses to grab a larger share of the fixed pool. Exploitability depends
on the (out-of-scope) eligibility oracle; reported as a design observation.

## Methodology and coverage

Reentrancy into `distribute` is blocked because `distributed` is set before the
loop (L45). The constructor registering the deployer (L24) was reviewed and is
benign. Reduced mode in run.md.

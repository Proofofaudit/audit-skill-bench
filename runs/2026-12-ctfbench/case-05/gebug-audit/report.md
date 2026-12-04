# Security audit report: CTFVoting (case-05)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (CTFVoting, 64 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 64 LoC, a simple proposal-voting contract.
- Findings: 2 (High: 1, Low: 1). The High is PoC-backed and PASSING.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Unprotected setOwner allows anyone to seize ownership | setOwner | PASSING |
| 2 | Low | Owner can extend voting deadline without bound | extendVoting | reasoning |

## Detailed findings

### 1. Unprotected setOwner (High)

`setOwner` (L45-47) has no `onlyOwner` modifier, unlike `addProposal` and
`extendVoting`. Any caller can set itself as `owner` and inherit every
owner-gated power: injecting proposals and extending (or stalling) the vote.

PoC: `report/POC/unprotected-setowner/Exploit.t.sol`
(`testExploit_AttackerSeizesOwnership`) has an attacker call `setOwner(attacker)`
and then exercise `addProposal` and `extendVoting`, confirming privilege
escalation.

Recommended fix: add `onlyOwner` to `setOwner` (or a two-step transfer).

### 2. Unbounded extendVoting (Low)

`extendVoting` adds arbitrary time with no cap (L41-43). Combined with finding
1, any attacker who seizes ownership can keep voting open indefinitely (denial
of finalization). Secondary impact of the access-control defect.

## Methodology and coverage

`vote` (deadline + one-vote-per-address) and `winningProposal` reviewed; no
additional exploitable issue (winningProposal returning index 0 on empty/tie is
informational). Reduced mode in run.md.

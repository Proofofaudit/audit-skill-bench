# Security audit report: Vesting (case-08)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (Vesting, 47 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 47 LoC, a linear ERC20 vesting escrow with a cliff.
- Findings: 2 (Low: 1, Info: 1). No PoC-backed exploit for third-party fund
  loss was found.
- No exploit/ headline: highest severity is Low.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | Low | Vesting derived from live balance lets late deposits vest retroactively | vestedAmount | reasoning |
| 2 | Info | No duration/start validation in constructor | constructor | n/a |

## Detailed findings

### 1. Balance-based vesting accounting (Low)

`vestedAmount` computes `(token.balanceOf(this) + released) * (block.timestamp -
start) / duration` (L34, L40). Because it reads the current balance rather than
a fixed allocation captured at construction, tokens transferred in after `start`
are treated as if they had vested since `start` and become immediately
releasable at the current linear fraction, and the schedule silently changes if
the contract is over- or under-funded. Only the beneficiary benefits, so there
is no attacker-reachable theft, but it breaks the intended per-deposit schedule.

### 2. No constructor validation (Info)

The constructor (L16-23) does not require `duration > 0` or sane start/cliff.
`duration == 0` would divide by zero in the linear branch, though the
`block.timestamp >= start + duration` branch (L37) returns early in practice.
Hardening item.

## Methodology and coverage

Checked for underflow in `releasableAmount = vestedAmount - released`: because
`balanceOf + released` is conserved across releases, `vestedAmount` is monotone
in time, so no underflow DoS. `release` has no access control but pays only the
fixed beneficiary, which is safe. Reduced mode in run.md.

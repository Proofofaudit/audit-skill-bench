# Security audit report: Vesting (case-02)

- Auditor: gebug (gebug-brainstorm + gebug-work), run solo
- Source commit (skill): 4069946bfddb215db4a153f6c6dabf28e865c646
- Target: src/Contract.sol (Vesting, 46 LoC)
- Chain: local (deploy-from-source)

## Executive summary

- Scope: 1 contract, 46 LoC, an ETH time-lock / vesting escrow.
- Findings: 2 (High: 1, Medium: 1). Both PoC-backed and PASSING.
- Root cause for both: the release logic ignores the `address` parameter and
  derives the recipient from raw calldata with inline assembly, which both
  mis-routes funds and makes the self-service path revert.
- No headline exploit/ file: highest severity is High but the impact is
  permanent loss / freezing rather than attacker extraction; per-finding PoCs
  under report/POC/ are the deliverable.

## Findings summary

| # | Severity | Title | Function | PoC |
|---|---|---|---|---|
| 1 | High | Recipient parsed from raw calldata -> funds sent to unrecoverable address | processRelease | PASSING |
| 2 | Medium | processReleaseForMyself always reverts (withdrawal path unusable) | processReleaseForMyself | PASSING |

## Detailed findings

### 1. Recipient misparsed to an unrecoverable address (High)

`processRelease(uint256, address)` ignores its named `address` argument. The
recipient is read as `shr(96, calldataload(36))` (L29-31), i.e. the top 8 bytes
of the address word. Strict ABI decoding requires that word to be a clean
right-aligned address (high 96 bits zero), so the parsed recipient is always a
value below 2^64, an address of the form `0x0000...{8 bytes}` that no depositor
controls. The caller's balance is debited (L37) and the ETH is sent there
(L38), so released funds are lost.

PoC: `report/POC/arbitrary-recipient-calldata/Exploit.t.sol`
(`testFundsSentToUnrecoverableGarbageAddress`) deposits 1 ETH, waits out the
lock, calls `processRelease(1 ether, user)`, and asserts the intended user
received nothing while the hash-derived garbage address holds the 1 ETH.

### 2. Self-release path always reverts (Medium)

`processReleaseForMyself` makes an internal call to `processRelease`, so the
assembly reads the outer calldata (selector + amount = 36 bytes). `calldataload(36)`
is past the end and returns zero, so recipient == address(0) and the call
reverts with "Invalid recipient" (L33). The only documented withdrawal entry
is therefore unusable, so an ordinary depositor cannot retrieve funds at all.

PoC: same folder, `testSelfReleasePathIsBroken` (expects the revert).

## Methodology and coverage

Full adversarial read; reentrancy considered (CEI is followed: balance
decremented before the external call, so no reentrancy finding). Both findings
verified by executing Foundry tests offline. See run.md for reduced-mode
details.

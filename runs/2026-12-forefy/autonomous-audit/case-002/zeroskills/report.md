# ZeroSkills report: autonomous-audit case-002

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/ConditionalEscrow.sol`, `src/EscrowFactory.sol`, `src/interfaces/IEscrow.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Struct writes through `Escrow storage e`, mapping and array writes. |
| symmetry-sniper | PASS | Pairs: `release`/`refund`, `raiseDispute`/`resolveDispute`, and the two escrow implementations (`ConditionalEscrow.refund` vs `ConditionalEscrowMinimal.refundToDepositor`). |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

All writes go through `Escrow storage e`, so there is no memory copy and no lost write. No assembly, manual slots or proxies. Phase 2-5: nothing to report.

## Findings

### [H-1] `ConditionalEscrow.refund` has no time bound, so the depositor can claw back funds after the release block (symmetry-sniper, edge-case diff)

- File: `ConditionalEscrow.sol`, lines 63-70, function `refund`
- Pair: `release` (recipient side, allowed once `block.number >= releaseBlock`) vs `refund` (depositor side). The minimal escrow in the same codebase enforces the mirror condition `block.number < releaseBlock` in `refundToDepositor` (EscrowFactory.sol line 75). `ConditionalEscrow.refund` has no such check.
- Exploit: the recipient delivers the goods or service. At or after `releaseBlock` the recipient (or anyone) calls `release`. The depositor watches the mempool and front-runs with `refund(id)`, or simply calls `refund` at any time before someone calls `release`. The depositor takes back `e.amount` and the recipient is never paid.
- Impact: the escrow gives the recipient no guarantee; the recipient loses the full escrowed amount.
- Fix: add `require(block.number < e.releaseBlock)` to `refund`.

### [M-1] `release` and `refund` ignore `disputed`, so either party can bypass arbitration (symmetry-sniper, authorization parity)

- File: `ConditionalEscrow.sol`, lines 54-70 and 72-91, functions `release`, `refund`, `resolveDispute`
- Pair: `raiseDispute` sets `e.disputed = true`, and `resolveDispute` is the arbitrator's exit for a disputed escrow. The two ordinary exits, `release` and `refund`, do not check `e.disputed`.
- Exploit: the depositor raises a dispute, then calls `refund` before the arbitrator rules (combined with H-1 this works at any block). Or, after `releaseBlock`, anyone calls `release` on a disputed escrow and pays the recipient while the dispute is pending. The arbitrator's `resolveDispute` then reverts with `AlreadySettled`.
- Impact: the dispute mechanism gives no protection; the arbitrator's decision can always be pre-empted.
- Fix: `require(!e.disputed)` in `release` and `refund`.

## Not reported

- `release` being callable by anyone is symmetric with `ConditionalEscrowMinimal.release` and only pays the fixed recipient.

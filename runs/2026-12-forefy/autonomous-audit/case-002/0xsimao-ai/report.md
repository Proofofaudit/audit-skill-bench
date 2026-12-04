# Security Review — ConditionalEscrow / EscrowFactory

**Scope:** 2 files, 3 contracts (ConditionalEscrow.sol, EscrowFactory.sol + ConditionalEscrowMinimal)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 0 Medium · 1 Low · 1 Info

The protocol escrows native ETH. In `ConditionalEscrow`, a depositor locks ETH for a recipient until `releaseBlock`; either party can raise a dispute, and an arbitrator resolves it to one side. `EscrowFactory` deploys a stripped `ConditionalEscrowMinimal` per escrow with the same deposit/release/refund idea but no dispute path. The value at stake is the deposited ETH, and the parties who can be shorted are the recipient (if the depositor claws funds back) and the disputing depositor (if a disputed release is forced through).

## Systemic observations

The two refund implementations disagree: `ConditionalEscrowMinimal::refundToDepositor()` guards with `block.number < releaseBlock`, but `ConditionalEscrow::refund()` has no such guard. Treating the minimal version as the reference exposes the defect in the main contract.

## H-1. `ConditionalEscrow::refund()` has no release-block guard, so the depositor can reclaim funds the recipient is already owed

**Description:**

`ConditionalEscrow::refund()` (ConditionalEscrow.sol:65) only checks `msg.sender == e.depositor` and `!e.settled`. It never checks `block.number < e.releaseBlock`. `release()` becomes callable at `releaseBlock`, but until someone actually calls it the escrow is unsettled, so the depositor can call `refund()` at or after `releaseBlock` and take the ETH back. The depositor can watch the mempool and front-run any `release()` with a `refund()`, so the recipient is never guaranteed payment — the escrow guarantee is void. The sibling `ConditionalEscrowMinimal::refundToDepositor()` (EscrowFactory.sol:76) enforces `block.number < releaseBlock` and is not vulnerable.

Attack path: 1. Depositor escrows 10 ETH for recipient with `releaseBlock = N`. 2. Block `N` arrives; recipient submits `release(id)`. 3. Depositor front-runs with `refund(id)`; `settled` flips, 10 ETH returns to depositor. 4. `release` now reverts with `AlreadySettled`.

Impact: the recipient loses the full escrowed amount they were entitled to. High.

**Recommended Mitigation:**

Add `require(block.number < e.releaseBlock, "release passed")` to `refund()`, matching the minimal variant.

**Fix review:**

## H-2. `ConditionalEscrow::release()` ignores an open dispute, defeating arbitration

**Description:**

`release()` (ConditionalEscrow.sol:54) checks only `!e.settled` and `block.number >= e.releaseBlock`; it never checks `e.disputed`. Once a party raises a dispute, the escrow is supposed to wait for `resolveDispute`, but any caller can still settle it to the recipient the moment `releaseBlock` passes, pre-empting the arbitrator. The dispute flag has no effect on the release path.

Attack path: 1. Depositor disputes near `releaseBlock`. 2. Recipient (or anyone) calls `release(id)` at `releaseBlock`. 3. Funds go to the recipient; the arbitrator's pending decision is moot.

Impact: a disputing depositor loses the protection the dispute mechanism promises; the arbitrator cannot award the funds back. High given it nullifies the contract's core safeguard, though it requires the dispute-then-release timing.

**Recommended Mitigation:**

Block `release()` and `refund()` while `e.disputed` is true; require `resolveDispute` to settle disputed escrows.

**Fix review:**

## L-1. `setArbitrator()` accepts the zero address, bricking dispute resolution

**Description:**

`setArbitrator()` (ConditionalEscrow.sol:40) has no non-zero check. Setting the arbitrator to `address(0)` permanently disables `resolveDispute` for every disputed escrow, stranding those funds unless a party uses the (flawed) release/refund paths. Constrained to the current arbitrator's own action.

**Recommended Mitigation:**

Require `_arbitrator != address(0)`.

**Fix review:**

## I-1. `release()` is permissionless

**Description:**

Any address can call `release(id)` after `releaseBlock`, not just the parties. On its own this is acceptable (automated settlement), but combined with H-2 it widens who can force a disputed release.

**Recommended Mitigation:**

Optionally restrict `release` to the recipient, or rely on the H-2 dispute guard.

**Fix review:**

## Unverified leads

- `ConditionalEscrowMinimal` — no dispute path exists, unlike the main contract — whether the minimal escrow is intended to omit arbitration is a product decision, not establishable from code.

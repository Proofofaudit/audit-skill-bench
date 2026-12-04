# Security Review — EscrowVault / FeeCollector

**Scope:** 2 files, 2 contracts (EscrowVault.sol, FeeCollector.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 2 Info

The protocol custodies native ETH. A depositor sends ETH into `EscrowVault` naming a recipient; they can later withdraw (minus a tier-based fee routed to `FeeCollector`) or cancel to reclaim. `FeeCollector` computes a basis-point fee from the depositor's tier and holds collected fees for the admin. The only tracked total is `deposits[msg.sender]`; the pooled ETH held by `EscrowVault` backs every depositor's balance, so the party left short by any leak is the other depositors.

## Systemic observations

`withdrawTo` is the one value-moving path that is not `nonReentrant` and that places its external call before the state write.

## H-1. `EscrowVault::withdrawTo()` sends ETH before zeroing the balance and is not `nonReentrant`, draining the vault

**Description:**

`withdrawTo` (EscrowVault.sol:41) reads `amount = deposits[msg.sender]`, then executes `to.call{value: amount - fee}("")` **before** setting `deposits[msg.sender] = 0`. The function also lacks the `nonReentrant` modifier that `deposit` and `cancel` carry. Because `to` is an arbitrary caller-supplied address, a malicious `to` re-enters `withdrawTo` while `deposits[msg.sender]` is still the original amount, withdrawing repeatedly until the pooled ETH of all depositors is drained.

Attack path: 1. Attacker deposits 1 ETH naming any recipient. 2. Attacker calls `withdrawTo(maliciousContract)`. 3. On receiving ETH, `maliciousContract` re-enters `withdrawTo`; `deposits` is still 1 ETH, so another `amount - fee` is sent. 4. Loop until the contract balance (holding every depositor's funds) is empty.

Impact: theft of the entire vault balance; the victims are all other depositors. High.

**Recommended Mitigation:**

Set `deposits[msg.sender] = 0` before any external call (checks-effects-interactions) and add the `nonReentrant` modifier to `withdrawTo`.

**Fix review:**

## M-1. `withdrawTo()` ignores the stored `recipient`, so the escrow never binds funds to a recipient

**Description:**

`deposit` records `recipients[msg.sender]` and `updateRecipient` maintains it, but `withdrawTo` sends to the caller-supplied `to` and never reads `recipients`. The depositor can withdraw their deposit to any address at will, so the recipient binding — the entire point of an escrow — is never enforced, and `updateRecipient` is dead code. If the design intended the recipient to be the only valid payout target, that control is missing.

**Recommended Mitigation:**

Pay out to `recipients[msg.sender]` (or validate `to` against it), or remove the recipient tracking if self-withdrawal is intended.

**Fix review:**

## I-1. `FeeCollector.collectedFees` is never updated

**Description:**

`EscrowVault` forwards fee ETH with a raw `call` to `FeeCollector`'s `receive()` and never invokes `collectFee`, so `collectedFees[vault]` stays 0 forever. `withdrawFees` sends the whole contract balance regardless, so funds are not stuck, but the per-vault fee accounting is purely decorative and cannot be relied on.

**Recommended Mitigation:**

Call `collectFee` from the vault (or drop the unused mapping) so collected-fee accounting reflects reality.

**Fix review:**

## I-2. Fee math and tier are read at withdrawal time from a mutable admin tier

**Description:**

`computeFee` uses the depositor's current `depositorTier`, which the admin can change between deposit and withdrawal. This is within the admin trust model but means the fee a depositor eventually pays is not fixed at deposit time.

**Recommended Mitigation:**

Snapshot the tier at deposit if a fixed fee is intended.

**Fix review:**

## Unverified leads

- `EscrowVault::withdrawTo` — fee is sent to `FeeCollector` after the principal call; once H-1 is fixed with CEI ordering, re-check that a reverting `FeeCollector.receive()` cannot brick withdrawals.

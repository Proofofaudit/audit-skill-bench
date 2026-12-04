# ZeroSkills report: logic-and-arithmetics case-016

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/SubscriptionManager.sol`, `src/interfaces/ISubscription.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Subscription` struct overwritten whole in `_subscribeWithTier`; `tierConfigs` mapping. |
| symmetry-sniper | PASS | Pairs: `subscribe`/`subscribeWithTier` (two variants), `subscribe`/`cancel` (payment in vs refund out). |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] Renewing with a different tier reprices all remaining time, so a cheap subscription can be refunded at the premium rate (slot-sleuth phase 5 overwrite / symmetry-sniper subscribe-cancel round-trip)

- File: `SubscriptionManager.sol`, lines 81-104, functions `_subscribeWithTier`, `cancel`
- `_subscribeWithTier` extends from the current expiry but overwrites `subscriptions[msg.sender]` with the new `tier`. `cancel` refunds all remaining time at the weekly rate of the stored tier.
- Exploit: pay for 52 weeks of Basic, then call `subscribeWithTier(1, Premium)` paying one Premium week. The stored tier is now Premium for all 53 weeks. `cancel()` refunds `53 weeks * premiumRate`. The profit is `52 * (premiumRate - basicRate)` per cycle, paid from other subscribers' prepayments. Repeating drains the contract.
- Reverse case: a Premium subscriber who renews with `subscribe` (Basic) has their prepaid Premium time refunded at the Basic rate and loses the difference.
- Fix: store remaining value (or tier per period), or reject a tier change while a subscription is active.

### [M-1] Refunds use the current `weeklyRate`, so a rate change after payment changes refunds (symmetry-sniper, pay/refund diff)

- File: `SubscriptionManager.sol`, lines 95-104 and 124-127, functions `cancel`, `setTierConfig`
- Users pay at the rate in force when they subscribe, but `cancel` uses the rate at cancellation. When the owner raises a rate, existing subscribers cancel and are refunded more than they paid (draining the contract); when it is lowered or set to 0, subscribers lose their prepaid amounts.
- Fix: store the amount paid per second (or the rate) in `Subscription`.

### [M-2] `withdraw`/`withdrawAll` let the owner take prepaid funds owed as refunds

- File: `SubscriptionManager.sol`, lines 129-138
- The owner can withdraw the whole balance, including the unearned part of active subscriptions. Subsequent `cancel` calls revert for lack of funds.
- Fix: track unearned revenue and allow withdrawing only the earned part.

### [L-1] Refund rounds down and `transferOwnership` accepts `address(0)`

- File: `SubscriptionManager.sol`, lines 100 and 145-148
- `remaining * weeklyRate / 1 weeks` truncates (small loss for users). Transferring ownership to the zero address locks the owner functions.

# ZeroSkills solo audit — 2024-05-loop

- **Entry:** zeroskills
- **Skill commit:** `026efbe622930d86a3d2c2a520523e89bd02ebf7`
- **Configured model:** `amazon-ergo`
- **Attempt:** 1
- **Scope:** `src/PrelaunchPoints.sol`
- **Status:** done — all five ZeroSkills entry-point processes ran inline; none requires subagents.
- **Session:** `sess_9ebf0dce-23bc-4100-82ab-29899afa9152`

## Finding

### [Medium] Non-ETH claims mint lpETH against unrelated ETH held by the contract

**Location:** `src/PrelaunchPoints.sol:240-264`, especially line 262 in `_claim`; reachable through both `claim` and `claimAndStake`.

For a non-ETH claim, `_claim` calls `_fillQuote` and then assigns:

```solidity
claimedAmount = address(this).balance;
lpETH.deposit{value: claimedAmount}(_receiver);
```

Although `_fillQuote` measures the ETH balance delta produced by the swap, that delta is only used in an event. The claim instead uses the contract's entire native balance. Any ETH already present is therefore converted into lpETH for the current non-ETH claimer, even though that ETH did not come from their swap.

This is reachable after `startClaimDate`. `receive()` accepts arbitrary direct ETH, and ETH can also be forced into the contract with `selfdestruct`. A user with any allowed non-ETH token balance can claim that ETH as lpETH. A normal 100% LRT claim demonstrates the accounting error; a zero-percent claim also preserves the attacker's LRT balance if the exchange call accepts a zero-input quote.

**Impact:** an unrelated token holder can take native ETH held by `PrelaunchPoints`. This contradicts the `receive()` comment that direct ETH is locked forever and breaks the intended ownership of that balance. After conversion, the only ETH expected to remain is unsolicited or forced ETH, so the impact depends on such a balance existing.

**PoC/test status:** confirmed. `poc/test/DirectEthClaim.t.sol` contains two passing cases:

- `test_nonEthClaim_sweepsDirectEthWithSuccessfulSwap`: after 50 ETH is sent directly to the contract, an LRT claimant receives 50 lpETH and the contract's ETH balance is drained.
- `test_zeroAmountNonEthClaim_sweepsUnrelatedDirectEth`: a zero-percent claim converts 100 directly donated ETH into lpETH while leaving the claimant's 1-unit LRT balance untouched.

The exchange mock isolates the accounting result from live routing: it accepts the exchange call, just as a successful 0x call returns to `_claim`. The bug is the subsequent use of the full contract balance, not a failure of the mock swap.

**Suggested correction:** have `_fillQuote` return the measured `boughtETHAmount` and deposit only that amount for non-ETH claims, excluding pre-existing and unsolicited ETH from `claimedAmount`.

## ZeroSkills process coverage

| Entry point | Result |
| --- | --- |
| `slot-sleuth` | Storage and write paths inventoried. No lost write, attacker-selected storage slot, proxy collision, or storage-integrity issue found. |
| `symmetry-sniper` | Compared `lock`/`lockFor`, `lockETH`/`lockETHFor`, `claim`/`claimAndStake`, and withdrawal/claim paths. No separate asymmetric authorization or accounting issue found. |
| `test-terminator` | Existing suite passed 47 tests but lacked non-ETH claim accounting coverage, especially pre-existing direct ETH. The new local PoC confirmed the production-path issue above. |
| `univ4-hook-harbinger` | Not applicable: the scoped contract has no Uniswap v4 hook, callback, delta, or PoolKey logic. |
| `vyper-vanguard` | Not applicable: scope is Solidity 0.8.20 with no Vyper source, ABI-in-Vyper, or Vyper deployment artifacts. |

## Tests run

1. Existing `test/PrelaunchPoints.t.sol` suite, using `tools.env` and writable Foundry output/cache paths:
   - **47 passed, 0 failed, 0 skipped.**
2. ZeroSkills direct-ETH accounting PoC:
   - Command: `forge test --root /projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-05-loop/zeroskills/poc -vv`
   - **2 passed, 0 failed, 0 skipped.**

No live 0x/network integration test was used; all verification was local.

# ZeroSkills report: autonomous-audit case-004

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/EscrowVault.sol`, `src/FeeCollector.sol`, `src/interfaces/IVault.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Mapping writes (`deposits`, `recipients`, `collectedFees`) on value-bearing paths. |
| symmetry-sniper | PASS | Pairs: `deposit` / `withdrawTo` / `cancel`; `collectFee` / `computeFee`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `withdrawTo` is reentrant and clears the deposit after the external call (slot-sleuth phase 2 lost write ordering / symmetry-sniper guard parity)

- File: `EscrowVault.sol`, lines 39-51, function `withdrawTo`
- `deposit` and `cancel` carry `nonReentrant` and `cancel` zeroes `deposits[msg.sender]` before sending. `withdrawTo` has no guard and sends `amount - fee` to `to` (line 43) before `deposits[msg.sender] = 0` (line 45).
- Exploit: an attacker deposits 1 ETH and calls `withdrawTo(attackerContract)`. Its `receive` calls `withdrawTo` again; `deposits[attacker]` is still 1 ETH, so each re-entry pays out again until the vault balance is below `amount - fee`. The outer frames then zero the slot and pay fees.
- Impact: theft of every other depositor's ETH.
- Fix: add `nonReentrant` and zero `deposits[msg.sender]` before any external call.

### [M-1] `cancel` exits without the fee that `withdrawTo` charges (symmetry-sniper, fee round-trip)

- File: `EscrowVault.sol`, lines 39-60, functions `withdrawTo`, `cancel`
- Both functions return the depositor's full balance to an address the depositor controls. `withdrawTo` charges `feeCollector.computeFee`, `cancel` charges nothing.
- Exploit: a depositor who wants to pay any address calls `cancel()` and forwards the ETH. The fee is never paid.
- Impact: protocol fee revenue is fully avoidable.
- Fix: apply the same fee in `cancel`, or restrict `withdrawTo`'s destination so that `cancel` is the only refund path and fees apply to releases.

### [M-2] `withdrawTo` ignores the stored `recipients` entry (symmetry-sniper, state diff)

- File: `EscrowVault.sol`, lines 32-51 and 62-67, functions `deposit`, `updateRecipient`, `withdrawTo`
- `deposit` and `updateRecipient` record `recipients[msg.sender]`, but `withdrawTo` pays an arbitrary `to` chosen by the depositor and never reads `recipients`.
- Impact: the escrow gives the designated recipient no assurance; the depositor can route funds anywhere, and `recipients` is dead state.
- Fix: pay `recipients[msg.sender]` in the release path.

### [L-1] `FeeCollector.collectFee` is callable by anyone and its ledger is never fed by the vault (slot-sleuth, phase 5)

- File: `FeeCollector.sol`, lines 54-59, function `collectFee`
- `collectFee` has no access control and does not require `msg.value == fee`. Any address can increase `collectedFees[msg.sender]` without paying. The vault sends fees through a plain call into `receive()`, so `collectedFees` never tracks real fees.
- Impact: `collectedFees` is an untrustworthy accounting signal for off-chain or integrating consumers.

### [L-2] `EscrowVault` constructor does not compile as written

- File: `EscrowVault.sol`, line 29, constructor
- `FeeCollector` has a payable `receive`, so the explicit conversion `FeeCollector(_feeCollector)` from a non-payable `address` is rejected by the compiler. The contract cannot be deployed until it is changed to `FeeCollector(payable(_feeCollector))`.

# ZeroSkills report: case-01 (SimpleToken, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `balanceOf` / `allowance` mapping writes in `_transfer`, `approve`, `transferFrom` |
| symmetry-sniper | Pass | transfer vs transferFrom (wrapper vs core `_transfer`) |
| test-terminator | Fail | No unit, integration, fuzz or invariant tests in the case |
| univ4-hook-harbinger | Fail | No IHooks / BaseHook / PoolKey |
| vyper-vanguard | Fail | Solidity only |

## Storage inventory (slot-sleuth step 1)

`totalSupply` (constructor only), `balanceOf` (`_transfer`), `allowance` (`approve`, `transferFrom`). No assembly, no manual slots, no proxy.

## Findings

### [H-01] Self-transfer mints tokens: cached destination balance overwrites the sender debit
- Detector / probe: slot-sleuth step 2 (lost write; stale value written back)
- Location: `_transfer`, lines 43-46
- `_transfer` reads `balance_from` and `balance_to` into locals before either write. When `_from == _to`, line 45 writes `balance - value`, then line 46 writes the stale `balance + value` to the same slot, so the debit is lost.
- Exploit: a holder with balance B calls `transfer(self, B)` (or `transferFrom(self, self, B)`). The balance becomes 2B. Repeating doubles the balance each call, with `totalSupply` unchanged. The attacker can then sell or transfer the minted tokens.
- Impact: unlimited token inflation; accounting invariant `sum(balanceOf) == totalSupply` broken.
- Fix: write `balanceOf[_from] -= _value; balanceOf[_to] += _value;` directly, or reject `_from == _to`.

## Symmetry-sniper notes

`transfer` and `transferFrom` both route through `_transfer`; `transferFrom` adds the allowance check and decrement. No parity gap beyond H-01.

## Summary

1 finding (1 High).

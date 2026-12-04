# ZeroSkills report: case-07 (OracleFlashToken, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | ERC20 balance/allowance mapping writes via `_mint` / `_burn` |
| symmetry-sniper | Pass | mint / burn pairs (`mint()` vs `burn`; `flashLoan` mint-to-target vs burn-from-self) |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Slot-sleuth

Storage writes go through OpenZeppelin `_mint`, `_burn`, `_approve`. No assembly, manual slots or proxy. No lost writes or slot collisions found.

## Symmetry-sniper: pair map

| Pair | Side A | Side B |
|---|---|---|
| flashLoan | `_mint(target, amount)` | requires `balanceOf(this)` to grow by `amount`, then `_burn(this, amount)` |
| mint / burn | `mint()`: ETH in, tokens out at oracle price | `burn` / `burnFrom` (ERC20Burnable): tokens burned, nothing out |

## Findings

### [M-01] flashLoan with target = the token itself repays itself and lets an attacker run any call as the token contract
- Detector / probe: symmetry-sniper probe 2 (the flash-loan mint/burn pair does not check who repaid; the repayment side can be satisfied by the mint side)
- Location: `flashLoan`, lines 25-33
- `target` and `data` are unrestricted. With `target = address(this)`, `_mint(target, amount)` raises `balanceOf(address(this))` by `amount` itself, so the repayment check on line 31 passes without anyone repaying. Meanwhile `target.call(data)` runs with `msg.sender == address(this)`. Passing `data = approve(attacker, type(uint256).max)` sets `allowance[token][attacker]` to max.
- Exploit: call `flashLoan(1, address(token), abi.encodeCall(IERC20.approve, (attacker, type(uint256).max)))`, then `transferFrom(address(token), attacker, balanceOf(address(token)))` at any later time.
- Impact: theft of every OFT token ever held by the token contract (tokens sent to it by users, or sent as repayment in a later flash loan before the burn). Any other call the token contract is authorised to make can also be issued.
- Fix: forbid `target == address(this)`, do not forward arbitrary calldata from the token, and pull repayment with `transferFrom` from the borrower instead of reading the contract's own balance.

### [L-01] ETH paid into mint() has no redemption or withdrawal path and is locked
- Detector / probe: symmetry-sniper probe 2 (mint takes ETH, its counterpart burn returns none)
- Location: `mint` lines 17-22; contract has no ETH-out function
- `mint()` accepts ETH and mints tokens; `burn`/`burnFrom` destroy tokens without paying ETH back, and the contract has no withdraw function.
- Impact: all ETH paid to `mint()` is permanently locked in the contract; token holders cannot redeem.
- Fix: add a redeem path that mirrors `mint`, or an access-controlled withdrawal.

## Summary

2 findings (1 Medium, 1 Low).

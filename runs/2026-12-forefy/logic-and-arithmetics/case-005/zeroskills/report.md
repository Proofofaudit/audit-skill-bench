# ZeroSkills report: logic-and-arithmetics case-005

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/YieldVault.sol`, `src/VaultRegistry.sol`, `src/interfaces/IVault.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `totalShares`, `accumulatedFees`, `VaultEntry[]` struct array. |
| symmetry-sniper | PASS | Pairs: `deposit`/`redeem`, `convertToShares`/`convertToAssets`, `registerVault`/`deactivateVault`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

`YieldVault` keeps only `totalShares`; there is no per-user share mapping. `deposit` increases the total but credits no account, and `redeem` decrements the total without debiting an account. This is the root of H-1.

## Findings

### [H-1] Shares are not tracked per user; anyone can redeem any amount of shares (slot-sleuth phase 2 missing write / symmetry-sniper deposit-redeem diff)

- File: `YieldVault.sol`, lines 58-78, functions `deposit`, `redeem`
- `deposit` computes shares and adds them to `totalShares` only. `redeem` accepts any `shares <= totalShares` from any caller and never checks ownership.
- Exploit: after users deposit, an attacker with no deposit calls `redeem(totalShares)` and receives the whole vault balance less the 0.1 % fee.
- Impact: theft of all deposits.
- Fix: maintain `balanceOf[user]` (or make the vault an ERC20) and burn from `msg.sender` in `redeem`.

### [H-2] Share price uses `balanceOf`, enabling first-depositor inflation (symmetry-sniper, rounding round-trip)

- File: `YieldVault.sol`, lines 58-66 and 84-93, functions `deposit`, `convertToShares`
- `totalAssets` is `asset.balanceOf(this)`, so direct transfers move the price. `shares = assets * supply / totalAssets` rounds down and reverts only when zero.
- Exploit: the first depositor deposits 1 wei (1 share), then donates `D` tokens. A victim depositing `< D + 1` gets 0 shares and reverts; a victim depositing `2D` gets 1 share and the attacker redeems half the victim's deposit. If all shares are redeemed while fees remain (`supply == 0`, balance > 0) or with `supply > 0` and balance 0, `deposit` either mints shares 1:1 against an existing balance or divides by zero.
- Fix: virtual shares/assets offset, internal asset accounting, minimum initial deposit.

### [M-1] Accumulated fees stay in `balanceOf` and are paid out again to redeemers (symmetry-sniper, fee round-trip)

- File: `YieldVault.sol`, lines 68-78 and 95-100, functions `redeem`, `collectFees`
- The fee is added to `accumulatedFees` but stays in the vault balance, which is the base for every share price. Later redeemers are paid part of the fees. When the owner calls `collectFees`, the balance drops by the full `accumulatedFees`, so either the last redeemers are short or `collectFees` reverts for lack of funds.
- Impact: accounting drift between fees and depositor assets; the last redeemers or the owner lose.
- Fix: exclude `accumulatedFees` from `totalAssets`.

### [L-1] `VaultRegistry` cannot re-activate or remove a vault and does not verify `asset`

- File: `VaultRegistry.sol`, lines 36-48
- `deactivateVault` is one-way and a deactivated vault stays `isRegistered`, so it cannot be registered again. `asset` is taken on trust and is not checked against `IVault(vault).asset()`.

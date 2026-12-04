# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Share price uses the raw token balance, so the first depositor can inflate it with a donation and steal later deposits](#h-01---share-price-uses-the-raw-token-balance-so-the-first-depositor-can-inflate-it-with-a-donation-and-steal-later-deposits) |
| M-01 | [[M-01] - Accumulated fees stay in the balance used for share pricing, so redeemers take the owner's fees and collectFees can fail](#m-01---accumulated-fees-stay-in-the-balance-used-for-share-pricing-so-redeemers-take-the-owners-fees-and-collectfees-can-fail) |
| L-01 | [[L-01] - convertToShares and deposit divide by a zero balance when shares exist but the vault is empty](#l-01---converttoshares-and-deposit-divide-by-a-zero-balance-when-shares-exist-but-the-vault-is-empty) |

The report contains 3 issues, with severity distribution 1 high, 1 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-005`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 52s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Share price uses the raw token balance, so the first depositor can inflate it with a donation and steal later deposits

deposit mints `assets * totalShares / asset.balanceOf(this)`, rounded down, and the balance can be raised by a direct token transfer. An attacker deposits 1 wei (1 share), donates a large amount D, and a victim depositing less than D receives 0 shares (reverts) or, for deposits slightly above D, 1 share, losing up to half of the deposit to the attacker, who redeems its share for most of the pool.

### Severity

- **Impact**: High: Victim deposits are captured by the attacker.
- **Likelihood**: Medium: Requires front-running the first real deposit of a new vault, which is a standard attack.
- **Source nodes**: `dynamic:threat:shares:first-depositor-inflation`
- **Location**: `YieldVault.sol` lines 58-66, `deposit`

### Proof of Concept

1. Attacker deposits 1 wei and gets 1 share.
2. Attacker transfers 1000e18 tokens to the vault.
3. Victim deposits 1999e18: shares = 1999e18 * 1 / (1000e18 + 1) = 1.
4. Attacker redeems 1 of 2 shares and receives about 1500e18 minus fee, taking about 500e18 of the victim's deposit.

### Remediation

Track assets internally instead of balanceOf, and use virtual shares/assets offset (OpenZeppelin ERC4626 style) or a dead-share minimum deposit.

## [M-01] - Accumulated fees stay in the balance used for share pricing, so redeemers take the owner's fees and collectFees can fail

redeem records the fee in accumulatedFees but leaves it in the vault, and every share price calculation uses `asset.balanceOf(this)`, which includes the unclaimed fees. Remaining shareholders are credited with the fees (later redeemers get a share of them), new depositors are charged a price that includes them, and after everyone redeems the balance is below accumulatedFees so collectFees reverts with insufficient balance and the owner cannot collect.

### Severity

- **Impact**: Medium: Protocol fees are paid to shareholders instead of the owner; collectFees can revert.
- **Likelihood**: High: Every redeem with a fee.
- **Source nodes**: `dynamic:threat:fees:fees-in-share-price`
- **Location**: `YieldVault.sol` lines 68-78, 80-100, `redeem, deposit, convertToAssets, collectFees`

### Proof of Concept

1. Alice and Bob each deposit 1000; Alice redeems, fee = 1 stays in the vault.
2. Bob redeems all shares: assets = shares * 1001 / shares = 1001 minus fee 1.001, so Bob receives about 999.999 including part of Alice's fee.
3. collectFees tries to transfer about 2 while the vault holds about 1 and reverts.

### Remediation

Subtract accumulatedFees from the balance in every share/asset conversion (or transfer fees out at redeem time).

## [L-01] - convertToShares and deposit divide by a zero balance when shares exist but the vault is empty

When totalShares > 0 but the token balance is 0 (for example after a loss or after rounding leaves only shares outstanding), deposit and convertToShares divide by zero and revert, so the vault cannot accept new deposits.

### Severity

- **Impact**: Low: Deposits are blocked in an edge state; no funds lost.
- **Likelihood**: Low: Requires an empty balance with outstanding shares.
- **Source nodes**: `dynamic:threat:shares:rounding-direction`
- **Location**: `YieldVault.sol` lines 58-62, 84-88, `deposit, convertToShares`

### Proof of Concept

1. The vault balance reaches 0 while some shares remain.
2. deposit(100) reverts with division by zero.

### Remediation

Handle the zero-assets case explicitly.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| VaultRegistry does not check that the registered asset matches the vault | `defensive-hardening` | Owner input mistake; Low at most. |
| Emergency pause blocks redeem | `spec-gated` | Freezing withdrawals in an emergency may be intended; owner-only. |

## Goal search coverage

- `dynamic:threat:shares:first-depositor-inflation`: 1 finding (promoted)
- `dynamic:threat:fees:fees-in-share-price`: 1 finding (promoted)
- `dynamic:threat:shares:rounding-direction`: 1 finding (promoted)
- `dynamic:threat:registry:unvalidated-entries`: 1 candidate (demoted)
- `dynamic:threat:lifecycle:pause-blocks-redeem`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`

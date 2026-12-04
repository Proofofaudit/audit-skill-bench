# Security Audit Report: forefy logic-and-arithmetics case-005 (YieldVault, VaultRegistry)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (YieldVault.sol, VaultRegistry.sol, interfaces/IVault.sol)`.

Summary: 3 proved, 1 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 2 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] YieldVault keeps no per-user share balances, so any address can redeem all shares and drain the vault  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/YieldVault.sol` lines 58-78, `deposit, redeem`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

deposit only increases totalShares; there is no balanceOf/shares mapping or ERC20 share token. redeem(shares) checks shares > 0 and subtracts from totalShares without checking that msg.sender owns them. Any account can redeem totalShares and receive the entire vault balance minus the fee.

**Impact:** Theft of all deposits.

**Exploit sketch:**

1. Alice deposits 1000
1. Eve redeem(1000) with no deposit

Numeric example: Eve receives 999 tokens (test_exploit_HS001).

**Remediation:** Track shares per user (ERC20 shares / ERC4626) and burn from msg.sender.

### [HIGH] First depositor can inflate the share price by donation, making later deposits round to zero or few shares  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/YieldVault.sol` lines 58-66, `deposit, convertToShares`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

Shares are minted 1:1 for the first deposit and afterwards as assets * supply / balanceOf(this), rounded down, with no virtual shares or minimum liquidity. An attacker deposits 1 wei, donates a large amount, and subsequent deposits below the donation revert (ZeroShares) or receive 1 share for value far above, the surplus accruing to the attacker's share.

**Impact:** Depositor loss of up to ~50% per deposit; griefing.

**Exploit sketch:**

1. Eve deposit(1 wei)
1. Eve donates 500e18
1. Alice deposit(400e18) reverts; deposit(600e18) mints 1 share

Numeric example: test_exploit_HS002.

**Remediation:** Virtual shares/assets offset or dead shares on first deposit; internal asset accounting.

### [MEDIUM] Redemption fees stay in the asset balance that prices shares, so fees are paid out again to remaining holders and collectFees can fail  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/YieldVault.sol` lines 68-100, `redeem, collectFees, convertToAssets`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

redeem increments accumulatedFees but leaves the tokens in the vault, and the share price uses asset.balanceOf(this) including those fees. Remaining shareholders redeem the owner's fees; after the last redemption accumulatedFees exceeds the balance and collectFees reverts. Deposit pricing is likewise distorted.

**Impact:** Fees misallocated; owner fee collection fails.

**Exploit sketch:**

1. Alice and Eve deposit 1000 each
1. Alice redeems (fee 1)
1. Eve redeems, receives part of the fee
1. collectFees reverts

Numeric example: test_exploit_HS003.

**Remediation:** Use balanceOf - accumulatedFees as totalAssets everywhere.

## 2. Confirmed (Unproven)

### [LOW] VaultRegistry does not validate the vault/asset pair and deactivated vaults can never be reactivated or re-registered  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/VaultRegistry.sol` lines 36-48, `registerVault, deactivateVault`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

registerVault accepts any vault and asset (including zero addresses) without checking IVault(vault).asset() or code existence; isRegistered stays true after deactivation, so a vault cannot be reactivated.

**Impact:** Misleading registry data.

**Remediation:** Validate inputs; add reactivate.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [HIGH] Fee + inflation chain  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** economic_differential | **Proof:** none
- **Location:** `src/YieldVault.sol` lines 58-100, `deposit, redeem`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Chaining HS-002 and HS-003.

**Dismissal reason:** No new root cause; covered by HS-002/HS-003 fixes.

DA chain reasoning: ATTACK: Duplicate. VERIFY: Duplicate.

### [LOW] Shares accounted before transferFrom  (HS-005)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/YieldVault.sol` lines 58-66, `deposit`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

totalShares updated before the external transferFrom.

**Dismissal reason:** nonReentrant and revert on failure make the ordering harmless.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `divide-before-multiply` in redeem (fee after division): negligible. Medium `incorrect-equality` x4 (supply == 0, shares == 0): the supply==0 branch is part of HS-002. Medium `uninitialized-local` x2 (VaultRegistry): false positives. Low `shadowing-local` totalAssets: informational. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `YieldVault` (src/YieldVault.sol): Share vault over one ERC20: deposit mints shares pro rata to balanceOf, redeem burns shares minus a 0.1% fee that accrues to the owner.
- `VaultRegistry` (src/VaultRegistry.sol): Owner registry of vaults with activation flags.

**Key invariants:**

- INV-001: Only holders of shares can redeem them; sum(user shares) == totalShares.
- INV-002: Share price cannot be manipulated to make later depositors lose value.
- INV-003: accumulatedFees are excluded from the assets backing shares.
- INV-004: Registry entries accurately reflect vault/asset pairs.

**Trust assumptions:**

- owner honest
- depositors untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | No per-user share ledger: redeem burns shares the caller never owned |
| HS-002 | economic_differential | high | First-depositor donation inflation via balanceOf-based totalAssets |
| HS-003 | accounting_entitlement | medium | accumulatedFees counted in share price |
| HS-004 | semantic_consistency | low | Registry does not validate vault.asset; no reactivation |
| HS-005 | callback_liveness | low | Shares minted before transferFrom (CEI order) |
| HS-006 | adversarial_deep | high | Fee + inflation chain |

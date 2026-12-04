# 🔐 contract-auditor — case-011

`GrantScheduler.sol` · `VestingVault.sol` · `interfaces/IVesting.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Low | accelerate Can Set Duration Below Cliff |
| 2 | Low | Beneficiary Can Never Receive A Second Grant |
| 3 | Low | Fee-On-Transfer Token Makes Vault Insolvent |
| 4 | Low | transferAdmin Accepts Zero Address |
| 5 | Info | GrantScheduler Is Disconnected From VestingVault |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| VestingVault.sol | 5 / 5 | DFS by Agent 1 (vesting vault) |
| GrantScheduler.sol | 3 / 3 | DFS by Agent 2 (scheduler) |

---

## [Low] 1. accelerate Can Set Duration Below Cliff

> `VestingVault.accelerate(beneficiary, newDuration <= cliff)`
>   → `g.duration = newDuration` → `vested()` → **0 until cliff, then the full total at once**

`VestingVault.accelerate` · guard: **onlyAdmin**

**Precondition** — admin passes a duration not greater than the cliff (or zero)

**Impact** — the linear schedule disappears: the whole grant unlocks at the cliff, contrary to the `duration > cliff` invariant enforced in `createGrant` (L58)

**Description** — `accelerate` only requires `newDuration < g.duration` (L103) and does not re-check `newDuration > g.cliff`.

---

## [Low] 2. Beneficiary Can Never Receive A Second Grant

> `VestingVault.revokeGrant(b)` or grant fully claimed → `createGrant(b, ...)`
>   → `grants[b].total != 0` → **GrantExists**

`VestingVault.createGrant` · guard: **GrantExists**

**Precondition** — the beneficiary had any earlier grant

**Impact** — revoked or completed beneficiaries need a new address for any future grant

**Description** — the existence check uses `total != 0` (L57) and grants are never deleted.

---

## [Low] 3. Fee-On-Transfer Token Makes Vault Insolvent

> `VestingVault.createGrant(b, total, ...)`
>   → `transferFrom(admin, vault, total)` receives `total - fee` → `grants[b].total = total` → **last claim reverts**

`VestingVault.createGrant` · guard: **onlyAdmin**

**Precondition** — vesting token charges a transfer fee

**Impact** — the last beneficiaries to claim cannot receive their full grants

**Description** — the recorded total (L61) is the requested amount, not the balance received (L60).

---

## [Low] 4. transferAdmin Accepts Zero Address

> `VestingVault.transferAdmin(address(0))` / `GrantScheduler.transferAdmin(address(0))`
>   → **admin functions permanently disabled**

`VestingVault.transferAdmin` · guard: **onlyAdmin**

**Precondition** — admin error

**Impact** — no new grants, revocations or accelerations are possible; unvested tokens of active grants can no longer be recovered by revocation

**Description** — neither `transferAdmin` (VestingVault L127-130, GrantScheduler L67-69) validates the new address.

---

## [Informational] 5. GrantScheduler Is Disconnected From VestingVault

> `GrantScheduler.scheduleGrant()` → `markExecuted()`
>   → (no call to VestingVault) → **schedule state independent of real grants**

`GrantScheduler.markExecuted` · guard: **onlyAdmin**

**Precondition** — none (code concern)

**Impact** — a grant can be marked executed without existing in the vault; scheduled grants with `duration <= cliff` or zero totals are accepted and would revert in `createGrant`

**Description** — `scheduleGrant` (L33-42) validates nothing and `markExecuted` (L44-49) only flips a flag.

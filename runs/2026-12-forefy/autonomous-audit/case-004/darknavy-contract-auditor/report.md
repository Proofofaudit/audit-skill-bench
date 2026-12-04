# 🔐 contract-auditor — case-004

`EscrowVault.sol` · `FeeCollector.sol` · `interfaces/IVault.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Reentrancy In withdrawTo Drains Entire Vault |
| 2 | Low | Stored Recipient Is Ignored By Withdrawals |
| 3 | Low | Repeat Deposit Overwrites Recipient For Whole Balance |
| 4 | Low | Fee Accounting In collectFee Is Never Used |
| 5 | Info | FeeCollector Conversion From Address Does Not Compile |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| EscrowVault.sol | 4 / 4 | DFS by Agent 1 (vault value paths); boundary-check of FeeCollector.computeFee |
| FeeCollector.sol | 6 / 6 | DFS by Agent 2 (fee configuration) |

---

## [Critical] 1. Reentrancy In withdrawTo Drains Entire Vault

> `EscrowVault.withdrawTo(attackerContract)`
>   → `to.call{value: amount - fee}("")`
>     → `Attacker.receive()` → `EscrowVault.withdrawTo()` (again) / `EscrowVault.cancel()` → **repeat payout before deposits[msg.sender] = 0**

`EscrowVault.withdrawTo` · guard: **none**

**Precondition** — any depositor with `deposits[attacker] > 0`, using a contract as `to` (or as `msg.sender`)

**Impact** — all ETH of all depositors in EscrowVault is stolen; vault insolvent

**Description** — `withdrawTo` lacks the `nonReentrant` modifier used by `deposit` and `cancel`, and sends ETH (L43) before clearing `deposits[msg.sender]` (L45), so the receiver re-enters `withdrawTo` (or `cancel`, whose lock is not held) and is paid the same balance repeatedly.

**Assumptions** — none beyond the vault holding other users' ETH; reproducible with a simple re-entering receiver.

```diff
-    function withdrawTo(address payable to) external {
+    function withdrawTo(address payable to) external nonReentrant {
         uint256 amount = deposits[msg.sender];
         require(amount > 0, "empty");
         uint256 fee = feeCollector.computeFee(msg.sender, amount);
+        deposits[msg.sender] = 0;
         (bool ok,) = to.call{value: amount - fee}("");
         require(ok, "failed");
-        deposits[msg.sender] = 0;
```

---

## [Low] 2. Stored Recipient Is Ignored By Withdrawals

> `EscrowVault.deposit(recipient)` → `recipients[msg.sender] = recipient`
>   → `withdrawTo(anyAddress)` / `cancel()` → **recipient never paid**

`EscrowVault.withdrawTo` · guard: **none**

**Precondition** — a depositor escrows funds for a recipient

**Impact** — the escrow provides the recipient no guarantee; the depositor can send the funds anywhere at any time

**Description** — `recipients` is written in `deposit` (L35) and `updateRecipient` (L65) but never read; `withdrawTo` pays caller-chosen `to` (L43) and `cancel` returns funds to the depositor (L57).

---

## [Low] 3. Repeat Deposit Overwrites Recipient For Whole Balance

> `EscrowVault.deposit(recipientA)` → `EscrowVault.deposit(recipientB)`
>   → `deposits[msg.sender] += msg.value; recipients[msg.sender] = recipientB` → **earlier deposit reassigned**

`EscrowVault.deposit` · guard: **nonReentrant**

**Precondition** — depositor deposits twice with different recipients

**Impact** — all previously escrowed ETH is now attributed to the latest recipient

**Description** — deposits are tracked as one balance per depositor (L34) with a single recipient slot (L35), so each deposit rewrites the recipient for the whole accumulated balance.

---

## [Low] 4. Fee Accounting In collectFee Is Never Used

> `EscrowVault.withdrawTo()` → `address(feeCollector).call{value: fee}("")`
>   → `FeeCollector.receive()` → **collectFee / collectedFees never updated**

`FeeCollector.collectFee` · guard: **none**

**Precondition** — none (code path)

**Impact** — `collectedFees` stays 0 for the vault and does not reflect fees paid; any caller can call `collectFee` to write arbitrary values to its own `collectedFees` entry and emit misleading `FeeCollected` events

**Description** — EscrowVault pays the fee with a plain value call to `receive` (L47) instead of `collectFee`, and `collectFee` (L54-59) is unrestricted and records a fee without checking `msg.value`.

---

## [Informational] 5. FeeCollector Conversion From Address Does Not Compile

> `EscrowVault.constructor(_feeCollector)`
>   → `FeeCollector(_feeCollector)` → **compiler error 7398**

`EscrowVault.constructor` · guard: **none**

**Precondition** — none (code concern)

**Impact** — EscrowVault cannot be compiled as written

**Description** — FeeCollector has a payable `receive`, so converting a non-payable `address` to `FeeCollector` (L29) is rejected by solc; it needs `FeeCollector(payable(_feeCollector))`.

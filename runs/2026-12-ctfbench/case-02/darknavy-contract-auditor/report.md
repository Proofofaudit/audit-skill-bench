# 🔐 contract-auditor — Vesting

`Contract.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Assembly Recipient Decode Sends Released ETH To Unowned Address |
| 2 | Medium | processReleaseForMyself Always Reverts On Out-Of-Bounds Calldata Read |
| 3 | Low | Lock Set Only On First Deposit Leaves Later Deposits Unlocked |

---

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Vesting (Contract.sol) | 3 / 3 | DFS by Agent 1 (deposit, release paths, calldata layout table for both callers) |

---

## [High] 1. Assembly Recipient Decode Sends Released ETH To Unowned Address

> `Vesting.processRelease(amount, recipient)`
>   → `_recipient := shr(96, calldataload(36))`
>     → `_recipient.call{value: _amount}("")` → **ETH sent to garbage address, lost**

`Vesting.processRelease` · guard: **none**

**Precondition** — any depositor calls `processRelease` with standard ABI encoding after the lock expires

**Impact** — the full released amount goes to an address made of 12 zero bytes plus the first 8 bytes of the intended recipient; no one holds its key, so the depositor's ETH is permanently lost

**Description** — the ABI word at calldata offset 36 is `0x00…00 ‖ recipient` (address in the low 20 bytes), so `shr(96, …)` discards the low 12 bytes of the address and keeps the zero padding, which yields a different, unowned recipient for every normally encoded call.

**Assumptions** — assumes the caller uses a standard ABI encoder (wallets, ethers, cast); a caller who hand-crafts the word with the address in its high 20 bytes would avoid the loss only if the ABI decoder does not reject the dirty unnamed `address` argument (not verified). A Foundry test comparing `_recipient` with the passed address would confirm.

```diff
-        address _recipient;
-        assembly {
-            _recipient := shr(96, calldataload(36))
-        }
+    function processRelease(uint256 _amount, address _recipient) public {  // use the decoded parameter
```

---

## [Medium] 2. processReleaseForMyself Always Reverts On Out-Of-Bounds Calldata Read

> `Vesting.processReleaseForMyself(amount)`
>   → `processRelease(_amount, msg.sender)`
>     → `calldataload(36)` past 36-byte calldata → `require(_recipient != address(0))` → **revert, self-release unusable**

`Vesting.processRelease` · guard: **none**

**Precondition** — any depositor uses the convenience wrapper

**Impact** — the documented self-release path never works; combined with finding 1, no standard-ABI call releases funds to the depositor, so deposits are locked unless the user appends hand-crafted trailing calldata

**Description** — the internal call passes `msg.sender` as a Solidity argument, but the assembly still reads the original external calldata, which is only 36 bytes long, so `calldataload(36)` returns zero and the zero-address check reverts.

**Assumptions** — workaround exists only for users able to append a 32-byte word (address in the high 20 bytes) after the amount; typical wallets cannot.

```diff
-        processRelease(_amount, msg.sender);
+        _release(_amount, msg.sender);  // internal helper taking the recipient as a parameter
```

---

## [Low] 3. Lock Set Only On First Deposit Leaves Later Deposits Unlocked

> `Vesting.deposit()` (second call after week 1)
>   → `if (releaseTime[msg.sender] == 0)` skipped
>     → `processRelease` → **new deposit withdrawable immediately**

`Vesting.deposit` · guard: **none**

**Precondition** — user deposits again after their first one-week lock has passed

**Impact** — later deposits skip the one-week lock that the contract applies to the first deposit

**Description** — `releaseTime` is written only when zero, so all deposits after the first share the first deposit's expiry instead of getting their own lock.

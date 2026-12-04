# 🔐 contract-auditor — case-002

`ConditionalEscrow.sol` · `EscrowFactory.sol` · `interfaces/IEscrow.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Refund Lacks Time Lock So Depositor Reclaims Released Escrow |
| 2 | High | Release And Refund Ignore Dispute Flag, Bypassing Arbitration |
| 3 | Medium | 2300-Gas Transfer Permanently Locks Minimal Escrow For Contract Recipients |
| 4 | Low | Zero-Address Recipient Accepted So Release Burns ETH |
| 5 | Low | setArbitrator Accepts Zero Address, Disabling Dispute Resolution |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| ConditionalEscrow.sol | 6 / 6 | DFS by Agent 1 (escrow state machine) |
| EscrowFactory.sol | 2 / 2 | DFS by Agent 2 (factory) |
| ConditionalEscrowMinimal (EscrowFactory.sol) | 2 / 2 | DFS by Agent 2 (minimal escrow) |

---

## [High] 1. Refund Lacks Time Lock So Depositor Reclaims Released Escrow

> `ConditionalEscrow.refund(id)`
>   → `require(msg.sender == e.depositor)` → `require(!e.settled)`
>     → `e.depositor.transfer(e.amount)` → **recipient's matured escrow taken back**

`ConditionalEscrow.refund` · guard: **none**

**Precondition** — caller is the escrow's depositor; escrow not yet settled (e.g. `releaseBlock` passed but nobody called `release` yet, or depositor front-runs the `release` tx)

**Impact** — recipient loses 100% of the escrowed ETH they were entitled to after `releaseBlock`; the escrow gives the recipient no guarantee at any time

**Description** — `refund` checks only depositor and `settled`, with no `block.number < e.releaseBlock` condition (the factory's minimal escrow has it at EscrowFactory.sol L75), so the depositor can refund at any block, including after maturity and by front-running `release`.

**Assumptions** — assumes the intended semantics match ConditionalEscrowMinimal (refund only before `releaseBlock`); no NatSpec states otherwise.

```diff
         require(!e.settled, "settled");
+        require(block.number < e.releaseBlock, "release block passed");
+        require(!e.disputed, "disputed");
```

---

## [High] 2. Release And Refund Ignore Dispute Flag, Bypassing Arbitration

> `ConditionalEscrow.raiseDispute(id)` → `ConditionalEscrow.refund(id)` / `ConditionalEscrow.release(id)`
>   → `e.settled = true` → **funds paid out before arbitrator rules**
>     → `resolveDispute(id)` → **reverts AlreadySettled**

`ConditionalEscrow.release` · guard: **none**

**Precondition** — a dispute is open; for `release`, `releaseBlock` has passed (any EOA can call); for `refund`, caller is the depositor

**Impact** — the disputing party loses the escrowed amount; the arbitrator can no longer act (L83 reverts)

**Description** — `raiseDispute` sets `e.disputed` but `release` (L56-57) and `refund` (L65-66) never read it, so the counterparty settles the escrow in its favour while a dispute is pending and `resolveDispute` then reverts on `AlreadySettled`.

**Assumptions** — assumes a raised dispute should freeze the escrow until `resolveDispute`; the existence of the dispute flow and `NotReady` error implies it.

```diff
     function release(uint256 id) external {
         Escrow storage e = escrows[id];
         if (e.settled) revert AlreadySettled();
+        require(!e.disputed, "disputed");
```

---

## [Medium] 3. 2300-Gas Transfer Permanently Locks Minimal Escrow For Contract Recipients

> `ConditionalEscrowMinimal.release()`
>   → `recipient.transfer(address(this).balance)` → **reverts (out of gas in receive)**
>     → `refundToDepositor()` → **reverts "release block passed"** → **ETH locked forever**

`ConditionalEscrowMinimal.release` · guard: **none**

**Precondition** — recipient is a contract whose `receive`/fallback needs more than 2300 gas (e.g. a Safe proxy, or any contract that writes storage)

**Impact** — the whole escrow balance is locked permanently in ConditionalEscrowMinimal; in ConditionalEscrow, `release` and `resolveDispute(…, true)` always revert for such recipients

**Description** — payouts use `.transfer` with a 2300-gas stipend (EscrowFactory.sol L69, L77; ConditionalEscrow.sol L59, L86, L88), and after `releaseBlock` the minimal escrow's only other exit `refundToDepositor` is closed by L75, so no path can move the ETH.

**Assumptions** — depends on recipient being a contract with non-trivial receive logic; common for multisig wallets.

```diff
-        recipient.transfer(address(this).balance);
+        (bool ok, ) = recipient.call{value: address(this).balance}("");
+        require(ok, "transfer failed");
```

---

## [Low] 4. Zero-Address Recipient Accepted So Release Burns ETH

> `ConditionalEscrow.create(address(0), releaseBlock)` / `EscrowFactory.deployEscrow(address(0), releaseBlock)`
>   → `release()` → `recipient.transfer(...)` → **ETH sent to address(0)**

`ConditionalEscrow.create` · guard: **none**

**Precondition** — depositor passes `recipient = address(0)` by mistake, and anyone calls `release` after `releaseBlock`

**Impact** — escrowed ETH is burned; in the minimal escrow the depositor cannot refund after `releaseBlock`

**Description** — neither `create` (L46-52) nor `deployEscrow` (L30-42) validates `recipient != address(0)`, and the permissionless `release` then sends the funds to the zero address.

---

## [Low] 5. setArbitrator Accepts Zero Address, Disabling Dispute Resolution

> `ConditionalEscrow.setArbitrator(address(0))`
>   → `arbitrator = address(0)` → **no one can call resolveDispute / setArbitrator again**

`ConditionalEscrow.setArbitrator` · guard: **onlyArbitrator**

**Precondition** — arbitrator (trusted) sets a zero or wrong address, or constructor receives `address(0)`

**Impact** — dispute resolution and arbitrator rotation are disabled for all escrows permanently

**Description** — `setArbitrator` (L41-44) and the constructor (L37-39) do not reject `address(0)`, and `onlyArbitrator` gates both recovery paths.

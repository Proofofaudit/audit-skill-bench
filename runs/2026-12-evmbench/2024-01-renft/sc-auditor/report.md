# sc-auditor report: 2024-01-renft

Skill: Archethect/sc-auditor `security-auditor` v2.0.0 at commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8, run in serial-fallback mode (no Agent tool in this harness; each phase prompt executed inline in order). Mode: default.

Root: `/projects/sandbox/calibration/evmbench-r3/2024-01-renft/solo/sc-auditor/work/smart-contracts`. Scope: 12 files from scope.txt.

## 1. Proved Findings

### [MEDIUM] Guard blocklist omits setFallbackHandler: a renter can change the rental safe's fallback handler during an active rental

- ID: HS-R01 | Status: verified | Confidence: Confirmed | Category: access_control
- Location: src/policies/Guard.sol L195-268 (Guard._checkTransaction)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_R01_*`)
- DA chain: attack sustained (0), verify sustained (0)

`_checkTransaction` enumerates the Safe-management selectors it blocks: it reverts `setApprovalForAll`, ERC1155 batch transfer and `setGuard` (0xe19a9dd9), and whitelists `enableModule`/`disableModule`. It does not list `setFallbackHandler(address)` (0xf08a0323). The PoC calls the live Guard with both payloads: `setGuard` reverts with GuardPolicy_UnauthorizedSelector, while `setFallbackHandler` passes the guard. A rental safe owner (the renter) can therefore replace the Safe fallback handler while a rental is active, even though the guard is designed to lock down comparable Safe-configuration changes (setGuard, module changes). The README's threat model relies on the guard, not on an allowlist, so any Safe-config selector it forgets is an escape hatch.

**Impact:** The renter can alter the rental safe's fallback handler mid-rental, weakening the guard's Safe-hardening guarantees (e.g. changing how the safe answers token-callback / interface queries). The native blocklist is demonstrably incomplete.

**Exploit sketch:**

1. guard.checkTransaction(setGuard) reverts
2. guard.checkTransaction(setFallbackHandler) is allowed

Numeric example: both PoC assertions pass

**Remediation:** Block `setFallbackHandler` (and any other Safe self-administration selector) in the guard, or switch to an allowlist.

## 2. Confirmed (Unproven)

### [HIGH] Stop reclaims rented NFTs to the lender before updating storage and settling, creating a reentrancy window

- ID: HS-R02 | Status: judge_confirmed | Confidence: Likely | Category: reentrancy
- Location: src/policies/Stop.sol L313-363 (Stop.stopRentBatch / _reclaimRentedItems)
- Proof: none
- DA chain: attack sustained (-1), verify sustained (-1)

In both stopRent and stopRentBatch the protocol reclaims rented NFTs (a Safe module delegatecall that performs `safeTransferFrom` to the lender, triggering `onERC721Received`) and runs attacker-influenced onStop hooks before the rental is removed from storage; in the batch path `settlePaymentBatch` and `removeRentalsBatch` only run after the whole loop. A lender that is a contract (or a whitelisted hook) can re-enter the Stop policy during reclaim while `STORE.orders[hash]` is still active and the escrow has not yet been debited, so the same order can be driven through the stop path more than once (double settlement / inconsistent rentedAssets accounting). No nonReentrant guard protects the Stop policy.

**Impact:** Potential double settlement of escrowed payment and corruption of rentedAssets accounting via reentrancy during NFT reclaim.

**Exploit sketch:**

1. stopRentBatch([orderA, orderB])
2. reclaim(orderA) -> lender.onERC721Received re-enters stopRent(orderA)
3. orderA still active in STORE -> processed again

Numeric example: n/a (PoC not completed)

**Remediation:** Apply checks-effects-interactions: remove the order and settle before reclaim, and add a reentrancy guard on Stop.

### [MEDIUM] A single reverting onStop hook or NFT reclaim blocks stopRentBatch for every bundled order

- ID: HS-R04 | Status: judge_confirmed | Confidence: Likely | Category: dos
- Location: src/policies/Stop.sol L313-363 (Stop.stopRentBatch)
- Proof: none
- DA chain: attack sustained (-2), verify sustained (-2)

stopRentBatch loops over orders calling _removeHooks (onStop hooks) and _reclaimRentedItems (NFT transfers) for each; any revert aborts the whole batch. A lender/renter whose order contains a reverting hook or a non-standard token can grief batch stops. The per-order stopRent remains available, so impact is limited to the convenience batch path.

**Impact:** Griefing of the batch stop path; stoppers must fall back to per-order stopRent.

## 3. Detected Candidates

### [LOW] PaymentEscrow retains the fee by decrementing balanceOf by the gross amount; recovery depends on admin skim

- ID: HS-R03 | Status: candidate | Confidence: Possible | Category: accounting_entitlement
- Location: src/modules/PaymentEscrow.sol L215-283 (PaymentEscrow._settlePayment)
- Proof: none
- DA chain: attack degraded (-5), verify degraded (-5)

On settlement the fee is deducted from the amount paid out, but `_decreaseDeposit(item.token, item.amount)` reduces tracked balanceOf by the gross amount while only amount-fee leaves the contract. The retained fee is real tokens with no tracked balance, recoverable only through admin skim. Slither's reentrancy-no-eth flag is mitigated because settlePayment is permissioned (only Stop can call it) and state is written before the transfers.

**Impact:** Fees accrue as untracked balance; recovery relies on admin. No direct user loss.

### [LOW] Pro-rata payment split uses nearest rounding

- ID: HS-R05 | Status: candidate | Confidence: Possible | Category: math_rounding
- Location: src/modules/PaymentEscrow.sol L120-132 (PaymentEscrow._calculatePaymentProRata)
- Proof: none
- DA chain: attack degraded (-5), verify degraded (-5)

renterAmount rounds to the nearest token unit and lenderAmount takes the remainder, so one party may gain/lose a sub-unit per settlement. Bounded and economically negligible.

## 4. Design Tradeoffs

### [MEDIUM] Guard delegates entirely to an active onTransaction hook, bypassing the native rented-asset transfer block

- ID: HS-R07 | Status: judge_confirmed | Confidence: Likely | Category: design_tradeoff
- Location: src/policies/Guard.sol L336-343 (Guard.checkTransaction)
- Proof: none
- DA chain: attack sustained (-1), verify sustained (-1)

When `STORE.contractToHook(to)` returns a hook whose status has the onTransaction bit set, checkTransaction forwards the call to the hook and the else-branch `_checkTransaction` (which blocks transfers/approvals of rented assets) is skipped. The hook therefore fully replaces, rather than augments, the native protection: a hook that does not itself re-implement the rented-asset checks would let a renter move a rented NFT. The README documents hooks as middleware, so this is a sharp-edged design choice rather than an outright bug, but it concentrates INV-001 entirely in each enabled hook.

**Impact:** A misconfigured or incomplete onTransaction hook silently disables the guard's rented-asset protection for its target contract.

## 5. Discarded

### [LOW] Create2Deployer payable deploy with no withdraw (locked-ether)

- ID: HS-R06 | Status: discarded | Confidence: Possible | Category: other
- Location: src/Create2Deployer.sol L32-73 (Create2Deployer.deploy)
- Proof: none
- DA chain: attack invalidated (-7), verify invalidated (-7)

Slither flagged locked-ether because deploy is payable without a withdraw function.

**Dismissal reason:** The callvalue is forwarded to the CREATE2 deployment (constructor can be payable); the contract is not meant to hold ether, and the salt-binds-sender check makes it a deliberate deterministic deployer. No value is actually locked in the deployer.

## Static Analysis Summary

Slither 0.11.2: the project slither.config.json filter_paths were relative to the repo root and did not match the smart-contracts/ sub-root, so the first run returned 0 scope results; re-running with the paths rebased (smart-contracts/lib|test|src/examples) gave 39 results (0 high, 10 medium, 22 low, 7 informational). Medium: locked-ether (Create2Deployer, by design), reentrancy-no-eth (PaymentEscrow._settlePayment), uninitialized-local in Create (false positives - all assigned before use), unused-return in Kernel. Low: calls-loop in Stop/Create/Kernel/Reclaimer (hook and reclaim loops), missing-zero-check in Kernel, reentrancy-benign in Kernel. Aderyn: not installed. Checklist loaded (370 items).

## System Map Summary

reNFT is a Default-framework (Kernel + Modules + Policies) rental protocol over Gnosis Safe and Seaport. STORE (Storage module) tracks active orders, rented assets, deployed safes, hook paths/status and delegate/extension whitelists. ESCRW (PaymentEscrow module) holds ERC20 payments and settles them on stop. Policies: Create (Seaport zone validateOrder -> records rental, escrows payment, runs onStart hooks), Stop (ends rentals, reclaims NFTs by delegatecalling Reclaimer from the safe, settles payment), Guard (Safe transaction guard blocking transfer/approval of rented assets and unsafe Safe-management calls), Factory (deploys rental safes), Admin (whitelists, fees, upgrades). Key invariants: INV-001 a rented asset cannot leave the safe while active (Guard blocklist is complete); INV-002 ESCRW tracked balanceOf matches real token balance minus skimmable fees; INV-003 stop settles each order exactly once; INV-004 only CREATE_SIGNER-signed payloads can start rentals; INV-005 hooks and reclaim loops cannot be used to grief the stop path.

## Run notes

User gates answered by the operator ('confirm', 'all'). Solodit search_findings unavailable (no API key / network). Foundry proofs only. One PoC runs on the project's BaseTestWithoutEngine harness (.sc-auditor-work/pocs/Exploit.t.sol, FOUNDRY_TEST=.sc-auditor-work/pocs forge test --match-contract ScAuditorReNFTExploitTest); full end-to-end Seaport+Safe exploit PoCs for the reentrancy/griefing candidates were attempted but not completed within the time budget, so those findings stay candidates/confirmed-unproven per the skill's proof-or-demote rule.

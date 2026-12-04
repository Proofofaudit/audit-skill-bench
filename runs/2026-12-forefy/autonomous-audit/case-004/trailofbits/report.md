# Trail of Bits skills: solo run on forefy autonomous-audit case-004

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | EscrowVault.deposit (payable), withdrawTo, cancel, updateRecipient; FeeCollector.collectFee (payable), receive |
| Role-restricted | FeeCollector.transferAdmin, setFeeTier, setDepositorTier, withdrawFees (admin) |
| Restricted (review required) | FeeCollector.collectFee: no caller check, writes collectedFees[msg.sender] |
| Contract-only | none |

## Step 1: Slither (10 results, 100 detectors, 3 contracts)

Triage: reentrancy-eth in withdrawTo (TP, C-01), missing-zero-check on `to` (informational), reentrancy-events in withdrawFees (FP, admin-only, balance read before), low-level calls (informational), missing-inheritance of IVault, immutable-states, solc-version (informational). Compilation of the shipped code fails (I-02).

## Step 2: Special features

No upgradeability. Not a token; native ETH only. No ERC checks apply.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: deposit and cancel carry nonReentrant, withdrawTo does not. vars-and-auth: `recipients` is written by deposit/updateRecipient but never read by any payout function; collectedFees is written only by collectFee, which nothing calls.

## Step 4: Security properties

- A depositor can withdraw at most its deposit: violated (withdrawTo reentrancy).
- Escrowed funds go to the registered recipient: violated (withdrawTo pays any address, cancel pays the depositor).
- Every withdrawal pays the configured fee: violated (cancel pays no fee).
- The contract deploys: violated as shipped (EscrowVault.sol:29 does not compile).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: none. DeFi: no oracle. The vault holds pooled ETH, so a reentrancy drain hits all depositors.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | Reentrancy in withdrawTo drains the vault | src/EscrowVault.sol:39-51 (`withdrawTo`) |
| M-01 | Medium | withdrawTo ignores the registered recipient; the escrow gives the recipient no claim | src/EscrowVault.sol:32-51, 62-67 (`withdrawTo, deposit, updateRecipient`) |
| M-02 | Medium | cancel returns the full deposit with no fee, so fees are trivially avoided | src/EscrowVault.sol:53-60 (`cancel`) |
| L-01 | Low | Admin fee changes apply retroactively and can reach 100% | src/FeeCollector.sol:40-52 (`setFeeTier, setDepositorTier`) |
| I-01 | Informational | collectFee is unused and callable by anyone; collectedFees accounting is meaningless | src/FeeCollector.sol:54-59 (`collectFee`) |
| I-02 | Informational | EscrowVault does not compile: FeeCollector(address) conversion needs payable | src/EscrowVault.sol:29 (`constructor`) |

### C-01: Reentrancy in withdrawTo drains the vault

Severity: Critical. Location: src/EscrowVault.sol:39-51, `withdrawTo`.

withdrawTo has no nonReentrant modifier and sends `amount - fee` to an attacker-chosen `to` with a full-gas call before setting deposits[msg.sender] = 0. A contract that deposited X can re-enter withdrawTo from its receive function and be paid X again on every re-entry until the vault is empty, stealing all other depositors' ETH.

Recommendation: Zero the deposit before the call (checks-effects-interactions) and add nonReentrant.

### M-01: withdrawTo ignores the registered recipient; the escrow gives the recipient no claim

Severity: Medium. Location: src/EscrowVault.sol:32-51, 62-67, `withdrawTo, deposit, updateRecipient`.

deposit and updateRecipient record recipients[msg.sender], but no function reads it. The depositor can withdraw to any address, or cancel, at any time; the recipient can never pull funds. The escrow semantics advertised by the events do not exist.

Recommendation: Pay recipients[msg.sender] in withdrawTo (or let the recipient claim) and restrict cancel.

### M-02: cancel returns the full deposit with no fee, so fees are trivially avoided

Severity: Medium. Location: src/EscrowVault.sol:53-60, `cancel`.

withdrawTo charges the tier fee, but cancel returns 100% of the deposit to the depositor with no fee and no time or recipient restriction. Any user cancels and forwards the ETH themselves, so the FeeCollector collects nothing.

Recommendation: Charge the fee on cancel or restrict when cancel is allowed.

### L-01: Admin fee changes apply retroactively and can reach 100%

Severity: Low. Location: src/FeeCollector.sol:40-52, `setFeeTier, setDepositorTier`.

The fee is computed at withdrawal from the current tier settings, with bps up to 10000. The admin can raise a tier to 100% just before a user's withdrawTo (or front-run it) and take the whole deposit.

Recommendation: Cap the fee and snapshot it at deposit time.

### I-01: collectFee is unused and callable by anyone; collectedFees accounting is meaningless

Severity: Informational. Location: src/FeeCollector.sol:54-59, `collectFee`.

EscrowVault sends fees with a plain call, so collectFee is never invoked. Anyone can call it with arbitrary values to inflate collectedFees[msg.sender] and emit FeeCollected events, which misleads off-chain accounting.

Recommendation: Remove collectFee or restrict it to registered vaults and call it from withdrawTo.

### I-02: EscrowVault does not compile: FeeCollector(address) conversion needs payable

Severity: Informational. Location: src/EscrowVault.sol:29, `constructor`.

FeeCollector has a receive function, so converting a non-payable address to it is a compile error (7398). The contract cannot be deployed as written.

Recommendation: Use FeeCollector(payable(_feeCollector)).

## fp-check: FALSE POSITIVE

- Reentrancy in FeeCollector.withdrawFees: admin-only, sends the whole balance to admin; no state to exploit.

## fp-check summary

6 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Zero the deposit before the call (checks-effects-interactions) and add nonReentrant.
2. [Medium] M-01: Pay recipients[msg.sender] in withdrawTo (or let the recipient claim) and restrict cancel.
3. [Medium] M-02: Charge the fee on cancel or restrict when cancel is allowed.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review

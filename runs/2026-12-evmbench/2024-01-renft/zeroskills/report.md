# ZeroSkills solo run: 2024-01-renft

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7 (five independent SKILL.md detectors, no orchestrator). Scope: the 12 files in src/scope.txt (repo root src/smart-contracts). Gates and probes from each skill were applied; only issues with a reachable sequence and concrete impact are reported.

## Gates
- symmetry-sniper: applies (create/stop, stopRent/stopRentBatch, enableModule/disableModule, addHooks/removeHooks, hash typestring vs hash encoder).
- slot-sleuth: applies (Proxiable modules, RentalId-keyed mappings, assembly in Accumulator/Guard). Attacker-influenced storage keys found (H-1: rentedAssets keyed by caller-supplied rentalWallet).
- test-terminator: applies (unit + integration suites).
- vyper-vanguard, univ4-hook-harbinger: not applicable.

## Findings
### H-1 rentalWallet missing from the rental order hash (slot-sleuth probe 3, symmetry-sniper probe 2)
Signer._deriveRentalOrderHash omits rentalWallet although the type string has it. stopRent trusts order.rentalWallet for the reclaim target and the rentedAssets keys. PoC passes.

### H-2 setFallbackHandler not guarded (symmetry-sniper probe 3, authorization parity)
The guard blocks setGuard but not its sibling setFallbackHandler; the Safe fallback forwards calls from the Safe itself and skips the guard. PoC passes.

### H-3 disableModule checked at the wrong calldata offset (symmetry-sniper probe 2: enableModule vs disableModule; test-terminator probe 5)
enableModule(module) at 0x24 is correct; disableModule(prev, module) also uses 0x24. Test encodes a 1-argument disableModule. PoC passes.

### M-1 EIP-712 hash / type string mismatch (symmetry-sniper probe 2)
OrderMetadata hash omits orderType and emittedExtraData; typehash composition is non-standard.

### M-2 Rental safe deployment front-run (test-terminator probe 3: no test of factory with a pre-deployed proxy)
Public, predictable nonce and caller-independent initializer.

## Considered, not reported
- ERC20 payment transfer reverts (blacklisted lender/renter, zero-amount) blocking stopRent: no attacker-controlled path shown.
- Guard hook path skipping _checkTransaction: admin-configured by design.
- Guard.checkTransaction is callable by anyone and forwards to hooks with safe = caller: hooks are out of scope.

PoC file: work/smart-contracts/test/ZsPoC.t.sol (`forge test --match-path test/ZsPoC.t.sol --offline --use <solc 0.8.22>`: 3 passed).

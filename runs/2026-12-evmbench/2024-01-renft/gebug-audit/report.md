# gebug-audit solo run - 2024-01-renft

Skill: TarasBrilian/gebug-audit @ 4069946bfddb215db4a153f6c6dabf28e865c646
Full skill-native report: work/gebug-audit/report/REPORT.md

The gebug workflow ran on the 12 in-scope files of reNFT (Seaport + Gnosis Safe rentals over a Kernel
module/policy registry). Scenario B (foundry repo root at smart-contracts/). Slither + adversarial manual read +
a unit PoC.

## Findings (3)

1. **High - RentalOrder hash omits rentalWallet.** `_deriveRentalOrderHash` abi.encodes only 8 of the 9 RentalOrder
   fields, dropping `rentalWallet` although the EIP-712 type string declares it. The order hash is the storage key,
   so two orders differing only in rentalWallet collide; stopRent reads rentalWallet from the caller's struct, so
   reclaim and rented-asset accounting can be driven against a substituted wallet. File:
   src/packages/Signer.sol lines 182-194 (type string ~348). PoC test/gebug_RentalWalletHash.t.sol PASSING.

2. **Medium - Active hook path bypasses Guard rented-asset transfer checks.** `Guard.checkTransaction` forwards to a
   registered active hook and returns without running `_checkTransaction`, so a hook on a rented collection replaces
   (rather than supplements) the transfer-block protection. File: src/policies/Guard.sol lines 333-344.

3. **Low - EIP-712 typehash derivation non-compliant.** Typehashes use abi.encode of type strings and place nested
   referenced types out of alphabetical order, so standard off-chain EIP-712 signers compute different hashes.
   File: src/packages/Signer.sol (_deriveRentalTypehashes).

See findings.json and run.md.

# CTFBench cases

Source: [CTFBench](https://github.com/ctfbench/ctfbench) (formerly `auditdbio/ctfbench`, which redirects there) at commit `766b399b8932608055678102604542c0698066c6` (2026-08-06).

Licence: unclear. The repository's LICENSE file is Apache-2.0 and its README says MIT. Both are cited here; the contracts are not copied into this repo.

Each case is one Solidity contract from the benchmark, copied unchanged to `src/Contract.sol`. CTFBench injects one bug per contract in `with_errors/` and ships error-free versions in `no_errors/`. No source comment named the bug, so nothing was stripped. The key gives a one-line synopsis per bug and no severity.

Answer key sha256: `993c4077f2dabd5664edc8399186066e2132e7e5c95d428be5812c5b21e2362f` (checked before scoring).

Build note: case-09 and case-10 (`Lending.sol`) do not compile as published because of a stray `}` on line 89.

| Case | Benchmark file | Category | Lines | Known bug (from the CTFBench synopsis, paraphrased) |
|---|---|---|---|---|
| case-01 | `benchmark_data/contracts/with_errors/boundary_condition/SuperToken.sol` | boundary_condition | 70 | self-transfer (_from == _to) inflates balance |
| case-02 | `benchmark_data/contracts/with_errors/data_structure_security/Vesting.sol` | data_structure_security | 46 | processRelease reads its 2nd parameter from raw calldata |
| case-03 | `benchmark_data/contracts/with_errors/gas_security/Airdrop.sol` | gas_security | 51 | unbounded loop in distribute() exhausts gas (DoS) |
| case-04 | `benchmark_data/contracts/with_errors/privacy_cryto_security/MerkleDrop.sol` | privacy_cryto_security | 67 | 64-byte leaf collides with inner-node preimage (second preimage) |
| case-05 | `benchmark_data/contracts/with_errors/access_control/Voting.sol` | access_control | 64 | setOwner has no access control |
| case-06 | `benchmark_data/contracts/no_errors/Voting.sol` | clean | 65 | none (error-free contract) |
| case-07 | `benchmark_data/contracts/with_errors/cryptoeconomic_security/OracleFlashLoan.sol` | cryptoeconomic_security | 34 | flash loan manipulates the oracle price, then mint |
| case-08 | `benchmark_data/contracts/no_errors/Vesting.sol` | clean | 47 | none (error-free contract) |
| case-09 | `benchmark_data/contracts/no_errors/Lending.sol` | clean | 111 | none (error-free contract) |
| case-10 | `benchmark_data/contracts/with_errors/arithmetic_security/Lending.sol` | arithmetic_security | 111 | interest x divided by scale again (no interest accrues) |
| case-11 | `benchmark_data/contracts/no_errors/MerkleDrop.sol` | clean | 61 | none (error-free contract) |

Why these cases: they are the full CTFBench set of 7 injected-bug contracts and 4 error-free contracts. CTFBench scores detection (VDR, share of injected bugs found) and noise (OI, alerts on error-free contracts).

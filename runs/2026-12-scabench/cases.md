# ScaBench cases

Source: [ScaBench](https://github.com/scabench-org/scabench) at commit `eec0020939a47bbc06a98a7348a90908b96f4b4d`
(2025-10-04), dataset `datasets/curated-2025-08-18/curated-2025-08-18.json` (31 projects). Licence: MIT.

| Case (ScaBench project_id) | Repository | Commit | Build | Scope | Known bugs H / M / L |
|---|---|---|---|---|---|
| code4rena_bakerfi-invitational_2025_02 | [code-423n4/2024-12-bakerfi](https://github.com/code-423n4/2024-12-bakerfi) | `0daf8a0547b6245faed5b6cd3f5daf44d2ea7c9a` | Hardhat (npm); also builds with Foundry | 20 files, ~2,030 SLOC | 7 / 16 / 9 |
| code4rena_kinetiq_2025_07 | [code-423n4/2025-04-kinetiq](https://github.com/code-423n4/2025-04-kinetiq) | `7f29c917c09341672e73be2f7917edf920ea2adb` | Foundry (via-IR) | 9 files, ~1,490 SLOC | 3 / 5 / 17 |
| code4rena_lambowin_2025_02 | [code-423n4/2024-12-lambowin](https://github.com/code-423n4/2024-12-lambowin) | `4eff430da9c1e040b55fa499c4b78b252ecc7c41` | Foundry | 7 files, ~630 SLOC | 4 / 10 / 0 |

Total: 71 known bugs (14 High, 31 Medium, 26 Low). The keys have no informational entries for these projects. SLOC
counts non-blank, non-comment lines of the contest scope files.

## Selection rule

1. Solidity only. Dropped: coded-estate (CosmWasm), mantra-dex (Rust), initia-move and cabal (Move),
   starknet-perpetual (Cairo), pump-science (Solana), superposition (mixed Rust).
2. Excluded as copies of cases used in earlier rounds: code4rena_secondswap_2025_02, code4rena_liquid-ron_2025_03.
3. A reliable contest scope list. Code4rena repos ship `scope.txt`. The Sherlock and Cantina entries point at the
   protocol's own repo with no scope list, so their scope could not be rebuilt. This removed oku, cork, axion, morph,
   perennial, boost, idle, symmio, crestal, tally and the two Cantina projects.
4. Small to medium: up to about 2,500 scope SLOC with a Foundry or Hardhat build. Dropped as too large:
   virtuals-protocol, blackhole, loopfi.
5. Most High plus Medium findings among what remained: bakerfi 23, lambowin 14, kinetiq 8.

## Preparation (all three cases)

- Source: the repo at the commit above, without `.git`. Removed before any entry ran: `4naly3er-report.md`,
  `scope.txt`, `out_of_scope.txt`, `slither.txt`, earlier firm audit reports, contest chat exports, bakerfi's previous
  contest README, the README section "Automated Findings / Publicly Known Issues", and README links to previous
  audits. Contest docs, tests and deployment code were kept as shipped.
- Dependencies: lambowin and kinetiq submodules at their pinned commits; bakerfi installed with `npm ci`, package install hooks off and `--force`.
- bakerfi has no `foundry.toml`; one was added that mirrors `hardhat.config.ts`. Nothing else in the source changed.
- The contest `scope.txt` was given to every entry as its scope, outside the source folder.
- Answer keys were hash-checked (sha256) before scoring and were not visible to any auditing session.

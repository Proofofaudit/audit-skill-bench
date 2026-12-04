# Ultrafuzz report

The report contains 0 issues, with severity distribution 0 high, 0 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `ctfbench-case-11-ultrafuzz`
- Repository: `unavailable`
- Commit: `unavailable`
- Elapsed time: `~0m 41s (share of a 7m 38s single-session run over 11 cases)`
- Models used: `Claude (Kiro workflow default model; the exact model version string is not exposed inside the session)`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, manually executed; see run.md)`

Target: `src/Contract.sol`, `MerkleAirdrop`, a one-shot-per-leaf Merkle-proof airdrop.

## Property implementation coverage

`unavailable` (stateful invariant pipeline not run in this reduced mode).

## Goal search coverage

Threat goals and class goals were derived per case from the threat model; see the source nodes on each issue.

## Non-production outcomes

| Outcome | Classification | Reason |
| --- | --- | --- |
| Owner can replace `merkleRoot` at any time | `defensive-hardening` | `setMerkleRoot` lets the trusted owner redirect the remaining balance; trusted-role misuse is not a production bug under the report's rule. |
| Internal-node-as-leaf (second preimage) | `false-positive` | The leaf preimage `abi.encodePacked(uint256, address, uint256)` is 84 bytes, not 64, so an internal node cannot be presented as a leaf. |
| Anyone can submit a claim on behalf of a receiver | `false-positive` | Tokens always go to the `receiver` committed in the leaf, so a third-party claim only pays the rightful receiver. |

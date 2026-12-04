# Ultrafuzz report

The report contains 0 issues, with severity distribution 0 high, 0 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `ctfbench-case-08-ultrafuzz`
- Repository: `unavailable`
- Commit: `unavailable`
- Elapsed time: `~0m 41s (share of a 7m 38s single-session run over 11 cases)`
- Models used: `Claude (Kiro workflow default model; the exact model version string is not exposed inside the session)`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, manually executed; see run.md)`

Target: `src/Contract.sol`, `Vesting`, a single-beneficiary linear token vesting with a cliff.

## Property implementation coverage

`unavailable` (stateful invariant pipeline not run in this reduced mode).

## Goal search coverage

Threat goals and class goals were derived per case from the threat model; see the source nodes on each issue.

## Non-production outcomes

| Outcome | Classification | Reason |
| --- | --- | --- |
| Constructor accepts `_duration == 0`, `_cliff > _duration` and a zero token address | `defensive-hardening` | Parameter validation is missing, but each case only changes the schedule chosen by the deployer and no public path harms the beneficiary. |
| Vested amount follows the live token balance, so donations are vested retroactively | `spec-gated` | `vestedAmount` uses `balanceOf(this) + released`; this matches common vesting-wallet designs and only benefits the beneficiary. |
| Rebasing or fee-on-transfer tokens can make `releasableAmount` underflow | `false-positive` | Non-standard token behaviour is not documented as supported. |

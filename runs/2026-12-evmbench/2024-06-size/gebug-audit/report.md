# gebug-audit solo run - 2024-06-size

Skill: TarasBrilian/gebug-audit @ 4069946bfddb215db4a153f6c6dabf28e865c646
Full skill-native report: work/gebug-audit/report/REPORT.md

The gebug workflow ran on the 34 in-scope files of the Size credit marketplace (single entrypoint Size.sol over
delegatecalled action libraries). Scenario B. Slither full pass + adversarial manual read + a BaseTest-harness PoC.

Result: 1 Low finding with a passing PoC. The protocol's FREI-PI post-checks and owner-gated non-transferrable
tokens close most of the accounting attack surface reachable from a solo read within the run budget; several
higher-severity hypotheses were rejected with proof (see REPORT.md § Candidates considered).

## Findings (1)

1. **Low - validateYieldCurve does not reject negative APR nodes.** A yield-curve node with a negative apr and zero
   market-rate multiplier passes offer creation but makes the offer unmatchable (match reverts in SafeCast). Mostly
   self-grief. File: src/libraries/YieldCurveLibrary.sol lines 50-109. PoC: test/gebug_NegativeApr.t.sol (PASSING).

See findings.json and run.md.

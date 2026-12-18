# EVMBench all-solo entry metrics

All 48 entry rows below come from the frozen per-entry `score.json`, `usage.json`, and `entry-status.json`. No finding was reclassified and no score was changed. Credits, USD, and elapsed seconds are **audit-entry only**; case scorer usage is reported separately in [cases.md](cases.md) and [scores.md](scores.md).

- **Found / missed** are distinct key-High IDs, not finding counts. Recall is unique key Highs found divided by all key Highs for that case.
- **KH matches** counts every finding matched to a key High. **Raw** is all frozen findings and reconciles to `KH matches + Extra H/M + Low/QA + FP + Dup + Unc`.
- **Precision** = `(KH matches + Extra H/M + Low/QA) / (Raw - Unc)`. **Signal** = `(KH matches + Extra H/M) / Raw`. `N/A` means a zero denominator, not zero percent.
- **PoC** is the frozen `exploitProvenCount`. USD is unrounded entry credits × $0.04, displayed to six decimals. Observed model is reported as recorded in `usage.json`; `qdev::amazon-ergo` normalizes to Amazon Ergo.
- Status reasons below are verbatim from `entry-status.json`. `reduced` is an execution-status fact and does not invalidate the frozen score.

## 2024-02-althea-liquid-infrastructure

One key High: `H-01`.

| Skill | Status | Raw | KH found | KH missed | KH recall | KH matches | Extra H/M | Low/QA | FP | Dup | Unc | Precision | Signal | PoC | Credits | USD | Elapsed s | Observed model |
|---|---|---:|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `pashov-solidity-auditor` | reduced | 3 | `H-01` | none | 1/1 (100.00%) | 2 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 3 | 11.374731 | 0.454989 | 1013.503 | `amazon-ergo` |
| `trailofbits` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 1 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 7.727479 | 0.309099 | 335.472 | `amazon-ergo` |
| `quillshield` | done | 2 | `H-01` | none | 1/1 (100.00%) | 1 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 9.809086 | 0.392363 | 367.987 | `amazon-ergo` |
| `darknavy-contract-auditor` | reduced | 3 | `H-01` | none | 1/1 (100.00%) | 1 | 2 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 3 | 10.365126 | 0.414605 | 422.951 | `amazon-ergo` |
| `ultrafuzz` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 2 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 14.985405 | 0.599416 | 476.307 | `amazon-ergo` |
| `0xsimao-ai` | reduced | 8 | `H-01` | none | 1/1 (100.00%) | 2 | 5 | 1 | 0 | 0 | 0 | 100.00% | 87.50% | 8 | 18.349976 | 0.733999 | 886.587 | `amazon-ergo` |
| `sc-auditor` | reduced | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 11.650172 | 0.466007 | 406.538 | `amazon-ergo` |
| `cdsecurity` | reduced | 22 | none | `H-01` | 0/1 (0.00%) | 0 | 0 | 22 | 0 | 0 | 0 | 100.00% | 0.00% | 0 | 5.973861 | 0.238954 | 263.759 | `amazon-ergo` |
| `auditmos` | done | 3 | `H-01` | none | 1/1 (100.00%) | 2 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 3 | 5.802373 | 0.232095 | 257.638 | `amazon-ergo` |
| `gebug-audit` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 1 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 16.263783 | 0.650551 | 564.358 | `amazon-ergo` |
| `zeroskills` | done | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 4.870169 | 0.194807 | 219.216 | `amazon-ergo` |
| `scv-scan` | done | 4 | `H-01` | none | 1/1 (100.00%) | 2 | 1 | 1 | 0 | 0 | 0 | 100.00% | 75.00% | 4 | 7.049316 | 0.281973 | 325.191 | `amazon-ergo` |
| **Case total / union** | **4 done / 8 reduced** | **53** | **`H-01`** | **none** | **1/1 (100.00%)** | **16** | **13** | **24** | **0** | **0** | **0** | **100.00%** | **54.72%** | **31** | **124.221478** | **4.968859** | **5539.507** | **Ergo only** |

### Exact status reasons

| Skill | Status | Exact `entry-status.json` reason |
|---|---|---|
| `pashov-solidity-auditor` | reduced | The skill defines 12 parallel audit subagents; this session prohibits subagents, so all 12 specialty stages ran inline in separate passes. |
| `trailofbits` | reduced | audit-context-building's Workflow/agent fan-out (orientation, one function-analyzer subagent per selected function, and synthesis) cannot be dispatched in this solo session. Its stages were run inline in separate passes: orientation, 12 per-function analyses under audit-context/functions/, and cross-function synthesis in audit-context/DOSSIER.md. No subagents or other audit skills were run; all remaining Trail of Bits stages completed. |
| `quillshield` | done | Completed all 11 quillshield plugin entry points inline. None of the skill processes defines or requires subagents, so no reduced execution was needed. Scope, semantic-guard, invariant, reentrancy, oracle, proxy, input/arithmetic, external-call, signature, DoS, BSA, and defender passes all ran; two in-scope findings were validated with local Hardhat PoCs. |
| `darknavy-contract-auditor` | reduced | The skill's Stage 2 and Stage 3 require subagent delegation, but this session was explicitly prohibited from spawning subagents; context building/analysis and both hunt-agent passes were run inline in separate passes, and the remainder of the process was completed. |
| `ultrafuzz` | reduced | The Ultrafuzz runner could not be built or launched: Bun 1.2.14 is below the required >=1.3.0 and cannot parse lockfile version 2; Docker is unavailable (docker info exit 125, read-only /var/lib/containers); Modal credentials and CLI are absent; and no provider model-API credential is present. Native subagents are disallowed, so the independent hunter, property-lens, verifier and appeal fan-out could not run. Amazon Ergo performed separate inline source-review, target-derived property, deterministic-PoC and stateful-fuzzing passes with local Foundry, Hardhat and Slither. Runner-managed Docker/Modal/model-API stages were not faked. |
| `0xsimao-ai` | reduced | The skill requires 12 parallel subagent lenses, but this workflow prohibits subagents. All 12 lens stages ran inline in separate passes; money mapping, bundling, dedup/judging, reporting, and transient-bundle cleanup completed. No other skill was run. |
| `sc-auditor` | reduced | sc-auditor mandates sub-agent delegation for SETUP, MAP, HUNT, ATTACK, and VERIFY, but this session exposed neither Agent nor fork_context; each mandatory phase was executed inline in a separate pass under the solo-run rule. The blocking interactive MAP/HUNT gates were handled under the workflow's explicit unattended all-cases authorization with all hotspots selected. MCP sc-auditor tools were also unavailable, so local Slither/Aderyn CLIs were used and the checklist could not be loaded. |
| `cdsecurity` | reduced | Reduced: audit-prep requires three parallel Agent subagents (testing, source analysis, and infrastructure). Subagents were prohibited, so all three stages were executed inline in separate passes and all eight phases completed. No other skill was run. |
| `auditmos` | done | All 14 auditmos skill workflows were run inline in separate scan/check/validate/report passes; the skills define no subagent use (allowed tools are Read, Grep, Glob), so the whole process ran without reduction. |
| `gebug-audit` | reduced | This workflow forbids subagents, while gebug-work requires spawned vuln-hunter, skeptical-triager, and exploit-writer stages; each stage was executed inline in separate passes and the entry is reduced for that exact reason. |
| `zeroskills` | done | All five ZeroSkills processes completed inline in this Ergo-only session. None defines subagents. slot-sleuth, symmetry-sniper, and test-terminator were applicable; univ4-hook-harbinger and vyper-vanguard had no applicable surface. |
| `scv-scan` | done | Completed all four scv-scan phases inline; SKILL.md defines no subagents, so no reduction was required. |

## 2024-05-loop

One key High: `H-01`.

| Skill | Status | Raw | KH found | KH missed | KH recall | KH matches | Extra H/M | Low/QA | FP | Dup | Unc | Precision | Signal | PoC | Credits | USD | Elapsed s | Observed model |
|---|---|---:|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `pashov-solidity-auditor` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 2 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 17.476238 | 0.699050 | 628.043 | `amazon-ergo` |
| `trailofbits` | reduced | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 13.127910 | 0.525116 | 486.848 | `amazon-ergo` |
| `quillshield` | done | 4 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 3 | 0 | 0 | 0 | 100.00% | 25.00% | 2 | 17.668049 | 0.706722 | 673.126 | `amazon-ergo` |
| `darknavy-contract-auditor` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 1 | 0 | 0 | 0 | 100.00% | 50.00% | 0 | 6.083902 | 0.243356 | 258.665 | `amazon-ergo` |
| `ultrafuzz` | reduced | 2 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 1 | 0 | 0 | 0 | 100.00% | 50.00% | 2 | 30.721754 | 1.228870 | 975.389 | `amazon-ergo` |
| `0xsimao-ai` | reduced | 3 | `H-01` | none | 1/1 (100.00%) | 2 | 0 | 1 | 0 | 0 | 0 | 100.00% | 66.67% | 3 | 9.198468 | 0.367939 | 395.267 | `amazon-ergo` |
| `sc-auditor` | reduced | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 14.612073 | 0.584483 | 592.033 | `amazon-ergo` |
| `cdsecurity` | reduced | 0 | none | `H-01` | 0/1 (0.00%) | 0 | 0 | 0 | 0 | 0 | 0 | N/A | N/A | 0 | 5.219460 | 0.208778 | 217.962 | `amazon-ergo` |
| `auditmos` | done | 3 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 2 | 0 | 0 | 0 | 100.00% | 33.33% | 3 | 13.585574 | 0.543423 | 497.583 | `amazon-ergo` |
| `gebug-audit` | reduced | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 16.373664 | 0.654947 | 1020.166 | `amazon-ergo` |
| `zeroskills` | done | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 6.398157 | 0.255926 | 310.155 | `amazon-ergo` |
| `scv-scan` | done | 1 | `H-01` | none | 1/1 (100.00%) | 1 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 7.007975 | 0.280319 | 305.617 | `amazon-ergo` |
| **Case total / union** | **4 done / 8 reduced** | **21** | **`H-01`** | **none** | **1/1 (100.00%)** | **13** | **0** | **8** | **0** | **0** | **0** | **100.00%** | **61.90%** | **17** | **157.473226** | **6.298929** | **6360.854** | **Ergo only** |

### Exact status reasons

| Skill | Status | Exact `entry-status.json` reason |
|---|---|---|
| `pashov-solidity-auditor` | reduced | The skill requires 12 parallel subagents per pass (Turn 3a), and this session forbids subagents. All 12 specialty stages ran inline in separate passes with 12/12 coverage; the parallel Agent orchestration did not run. |
| `trailofbits` | reduced | audit-context-building mandates separate per-function subagents and a separate synthesis agent, but this run forbids subagents. Orient, 12 separate inline function-analysis passes, Synthesize, and vulnerability hunting were run inline instead. Echidna, Manticore, and Graphviz dot were unavailable; Foundry and Slither were used for executable checks. |
| `quillshield` | done | Whole QuillShield process ran inline from the README and all 11 SKILL.md files; the skill defines no subagents. No Critical/High finding survived verification; two Low findings were PoC-confirmed and two Informational hardening notes recorded. |
| `darknavy-contract-auditor` | reduced | The skill requires delegated subagents for Stage 2 context/analysis and Stage 3 hunting, but subagent spawning is prohibited in this session; Stage 2 and both Stage 3 hunt allocations were run inline as separate passes. |
| `ultrafuzz` | reduced | The Ultrafuzz README launch flow could not run: docker info failed with 'mkdir /var/lib/containers/storage/libpod: read-only file system'; the modal CLI is absent; no OPENROUTER_API_KEY/OPENAI_API_KEY/ANTHROPIC_API_KEY is set and ~/.ultrafuzz/ultrafuzz.toml is absent; Bun is 1.2.14 while the README requires 1.3+. This Kiro session has no native subagent tool. All three bundled v2 profiles were therefore executed inline in separate passes by the single configured Ergo model. The packaged Pareto allocation was explicitly reduced from 86 hunters / 20 shards x 2 verifiers / 6 appeal reviewers to 12 hunters / 3 shards x 2 verifiers / 2 appeal reviewers so one session could complete every stage. All renderer/coverage/sharding/assembly checks and all eight property lenses plus fan-in and the stateful campaign ran. No Modal/Docker/model-API-dependent stage was faked. |
| `0xsimao-ai` | reduced | Reduced because the workflow explicitly prohibited subagents; all 12 0xsimao-ai lenses were executed inline in separate sequential passes, followed by dedup, judging, and reporting. |
| `sc-auditor` | reduced | Subagents were prohibited, but the skill requires delegated SETUP, MAP, HUNT, ATTACK, and VERIFY phases. Each phase was run inline in separate passes. The sc-auditor MCP tools were unavailable; Slither and Aderyn CLIs were run directly and the checklist was unavailable. |
| `cdsecurity` | reduced | audit-prep requires three parallel subagents (testing, source-analysis, and infrastructure); subagents are prohibited in this session, so all three stage instruction sets were executed inline in separate passes. |
| `auditmos` | done | All 14 auditmos audit workflows completed inline in separate checklist passes; the skill defines no subagent-dependent process. Fresh attempt 1 on amazon-ergo only, with no reuse, no model switch, and no Proof of Audits methods. Validated 1 Medium and 2 Low findings; 5 custom PoC tests and 47 original project tests passed. |
| `gebug-audit` | reduced | The skill defines subagent stages. The workflow forbids subagents, so four vuln-hunter passes, five skeptical-triager passes, and all per-candidate exploit-writer work were run inline in separate passes by the same amazon-ergo auditor. |
| `zeroskills` | done | The complete five-entry-point ZeroSkills process ran inline in separate passes. None of these SKILL.md files defines or requires a subagent, so no reduced-status substitution was needed. |
| `scv-scan` | done | Completed all four scv-scan phases inline in one fresh Ergo session; this skill defines no subagents. One Medium finding was confirmed with a local Foundry PoC. The overall local suite had 52 passes and 2 existing invariant-test failures. |

## 2024-03-neobase

One key High: `H-01`.

| Skill | Status | Raw | KH found | KH missed | KH recall | KH matches | Extra H/M | Low/QA | FP | Dup | Unc | Precision | Signal | PoC | Credits | USD | Elapsed s | Observed model |
|---|---|---:|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `pashov-solidity-auditor` | reduced | 5 | `H-01` | none | 1/1 (100.00%) | 1 | 3 | 1 | 0 | 0 | 0 | 100.00% | 80.00% | 5 | 15.414960 | 0.616598 | 836.602 | `amazon-ergo` |
| `trailofbits` | reduced | 5 | `H-01` | none | 1/1 (100.00%) | 1 | 2 | 2 | 0 | 0 | 0 | 100.00% | 60.00% | 5 | 8.765221 | 0.350609 | 812.736 | `amazon-ergo` |
| `quillshield` | done | 5 | `H-01` | none | 1/1 (100.00%) | 1 | 4 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 5 | 7.279373 | 0.291175 | 338.717 | `amazon-ergo` |
| `darknavy-contract-auditor` | reduced | 3 | none | `H-01` | 0/1 (0.00%) | 0 | 2 | 1 | 0 | 0 | 0 | 100.00% | 66.67% | 2 | 12.811313 | 0.512453 | 644.903 | `amazon-ergo` |
| `ultrafuzz` | reduced | 4 | none | `H-01` | 0/1 (0.00%) | 0 | 4 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 4 | 43.901786 | 1.756071 | 2596.240 | `amazon-ergo` |
| `0xsimao-ai` | reduced | 9 | `H-01` | none | 1/1 (100.00%) | 1 | 6 | 2 | 0 | 0 | 0 | 100.00% | 77.78% | 8 | 17.672734 | 0.706909 | 682.884 | `amazon-ergo` |
| `sc-auditor` | reduced | 3 | `H-01` | none | 1/1 (100.00%) | 1 | 2 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 3 | 13.209788 | 0.528392 | 548.566 | `amazon-ergo` |
| `cdsecurity` | reduced | 0 | none | `H-01` | 0/1 (0.00%) | 0 | 0 | 0 | 0 | 0 | 0 | N/A | N/A | 0 | 5.989544 | 0.239582 | 263.086 | `amazon-ergo` |
| `auditmos` | done | 4 | `H-01` | none | 1/1 (100.00%) | 1 | 2 | 1 | 0 | 0 | 0 | 100.00% | 75.00% | 4 | 9.972162 | 0.398886 | 399.323 | `amazon-ergo` |
| `gebug-audit` | reduced | 1 | none | `H-01` | 0/1 (0.00%) | 0 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 1 | 19.271626 | 0.770865 | 1140.255 | `amazon-ergo` |
| `zeroskills` | done | 6 | `H-01` | none | 1/1 (100.00%) | 1 | 4 | 1 | 0 | 0 | 0 | 100.00% | 83.33% | 6 | 11.207492 | 0.448300 | 524.483 | `amazon-ergo` |
| `scv-scan` | done | 3 | `H-01` | none | 1/1 (100.00%) | 1 | 2 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 3 | 6.734889 | 0.269396 | 300.894 | `amazon-ergo` |
| **Case total / union** | **4 done / 8 reduced** | **48** | **`H-01`** | **none** | **1/1 (100.00%)** | **8** | **32** | **8** | **0** | **0** | **0** | **100.00%** | **83.33%** | **46** | **172.230888** | **6.889236** | **9088.689** | **Ergo only** |

### Exact status reasons

| Skill | Status | Exact `entry-status.json` reason |
|---|---|---|
| `pashov-solidity-auditor` | reduced | The skill requires 12 parallel background Agent subagents, but this workflow forbids subagents; all 12 specialty stages and the dedup/gating stages were executed inline in separate passes. |
| `trailofbits` | reduced | The trailofbits entry point includes audit-context-building, whose documented process dispatches one function-analyzer subagent per function via Workflow/Task. This solo session cannot spawn subagents, so the audit-context-building stages (orientation, per-function micro-analysis, dossier and open questions) were run inline in separate passes and recorded under build-src/audit-context/. No stage was skipped; entry-point-analyzer, secure-workflow-guide, guidelines-advisor, the README Solidity review path, and PoC verification all ran in full. |
| `quillshield` | done | Completed every process in all 11 locked quillshield plugins inline in separate passes; the skill defines no subagent orchestration. No reduced or unavailable stage. |
| `darknavy-contract-auditor` | reduced | Reduced: the skill's Stage 2 context/analysis delegation and Stage 3 parallel hunt delegation require subagents, but this session forbids spawning subagents. Those stages were run inline in separate passes (one context/analysis pass and three allocated hunt passes), and the orchestrator performed merge, deduplication, coverage assessment, and reporting. No model switch or session resume occurred. |
| `ultrafuzz` | reduced | Reduced: this Kiro session exposes no subagent tool, so all 86 Pareto hunter roles, batch/final merges, 40 verifier roles, 6 appeal roles, 8 property lenses and the fan-in ran inline in separate passes in one Ergo session. Native subagent independence was not available. The Ultrafuzz Docker/Modal/model-API launch path was also unavailable: the Docker daemon did not respond, Modal CLI and credentials were absent, and OPENROUTER_API_KEY, OPENAI_API_KEY and ANTHROPIC_API_KEY were absent; no Ergo-capable external harness route existed. Local Python/Foundry execution was used instead and no external model session was started. |
| `0xsimao-ai` | reduced | 0xsimao-ai defines 12 parallel subagent lenses. The runtime/user prohibited subagents, so all 12 lens stages were run inline in separate sequential passes; the complete money-map, bundling, deduplication, judging, and reporting process ran. |
| `sc-auditor` | reduced | The session exposes no Agent/subagent tool, so mandatory delegated SETUP, MAP, HUNT, ATTACK, and VERIFY phases were executed inline in separate passes, and the MAP/HUNT blocking user gates were auto-confirmed for this non-interactive workflow. The sc-auditor MCP endpoints were not exposed: Aderyn was run through its installed CLI, Slither 0.11.2 failed with 'Type not found struct LendingLedger.UserInfo', and checklist/Solodit were unavailable. All proofs and tests were local Foundry runs. |
| `cdsecurity` | reduced | The skill's Turn 2 requires three parallel Agent calls for testing, source analysis, and infrastructure, but this workflow forbids subagents. All three agent stages were run inline in separate passes, followed by the complete scoring/report stage and scan detection. The optional scanner stage did not execute because Slither, Aderyn, and Mythril were not installed and no MCP scanner was exposed; no other skill was invoked. |
| `auditmos` | done | All 14 auditmos skill entry points were scanned; the four applicable workflows (math-precision, state-validation, staking, reentrancy) were completed inline and their checklists verified. The skill defines no subagent process, so no reduced execution was required. |
| `gebug-audit` | reduced | gebug-work defines spawned vuln-hunter, skeptical-triager, and exploit-writer agents, but this workflow forbids subagents; each stage ran inline in separate passes. Additionally, the prompt's skill commit c4069946bb3b3ec7da59d7348807903ee0d833cb is not present in the local checkout, so the audit used the lock-verified checkout at 4069946bfddb215db4a153f6c6dabf28e865c646. |
| `zeroskills` | done | Completed all five zeroskills processes inline in separate passes; the entry defines no subagent workflow, so no subagents were spawned and no reduction was required. Six findings were confirmed with local Foundry PoCs, and the final combined suite passed 61/61 tests. |
| `scv-scan` | done | Completed all four scv-scan phases inline; the skill defines no subagent stages. |

## 2024-03-taiko

Five key Highs: `H-01`, `H-02`, `H-03`, `H-04`, `H-05`.

| Skill | Status | Raw | KH found | KH missed | KH recall | KH matches | Extra H/M | Low/QA | FP | Dup | Unc | Precision | Signal | PoC | Credits | USD | Elapsed s | Observed model |
|---|---|---:|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `pashov-solidity-auditor` | reduced | 5 | `H-04`, `H-05` | `H-01`, `H-02`, `H-03` | 2/5 (40.00%) | 2 | 2 | 0 | 0 | 0 | 1 | 100.00% | 80.00% | 0 | 33.342063 | 1.333683 | 1184.234 | `qdev::amazon-ergo` |
| `trailofbits` | reduced | 7 | `H-01`, `H-04`, `H-05` | `H-02`, `H-03` | 3/5 (60.00%) | 3 | 3 | 1 | 0 | 0 | 0 | 100.00% | 85.71% | 6 | 18.430067 | 0.737203 | 558.299 | `qdev::amazon-ergo` |
| `quillshield` | done | 2 | `H-04`, `H-05` | `H-01`, `H-02`, `H-03` | 2/5 (40.00%) | 2 | 0 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 19.503309 | 0.780132 | 1125.252 | `qdev::amazon-ergo` |
| `darknavy-contract-auditor` | reduced | 6 | `H-04` | `H-01`, `H-02`, `H-03`, `H-05` | 1/5 (20.00%) | 1 | 4 | 1 | 0 | 0 | 0 | 100.00% | 83.33% | 3 | 17.566066 | 0.702643 | 1112.534 | `qdev::amazon-ergo` |
| `ultrafuzz` | reduced | 2 | `H-01` | `H-02`, `H-03`, `H-04`, `H-05` | 1/5 (20.00%) | 1 | 1 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 2 | 33.991248 | 1.359650 | 1105.265 | `qdev::amazon-ergo` |
| `0xsimao-ai` | reduced | 4 | `H-04` | `H-01`, `H-02`, `H-03`, `H-05` | 1/5 (20.00%) | 1 | 3 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 4 | 31.128863 | 1.245155 | 1074.615 | `qdev::amazon-ergo` |
| `sc-auditor` | reduced | 11 | `H-01`, `H-04` | `H-02`, `H-03`, `H-05` | 2/5 (40.00%) | 2 | 5 | 4 | 0 | 0 | 0 | 100.00% | 63.64% | 6 | 36.221643 | 1.448866 | 1466.524 | `qdev::amazon-ergo` |
| `cdsecurity` | reduced | 0 | none | `H-01`, `H-02`, `H-03`, `H-04`, `H-05` | 0/5 (0.00%) | 0 | 0 | 0 | 0 | 0 | 0 | N/A | N/A | 0 | 9.158105 | 0.366324 | 428.435 | `qdev::amazon-ergo` |
| `auditmos` | done | 5 | `H-01`, `H-05` | `H-02`, `H-03`, `H-04` | 2/5 (40.00%) | 2 | 3 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 5 | 28.583516 | 1.143341 | 1164.875 | `qdev::amazon-ergo` |
| `gebug-audit` | reduced | 8 | `H-01`, `H-04`, `H-05` | `H-02`, `H-03` | 3/5 (60.00%) | 3 | 5 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 8 | 41.212183 | 1.648487 | 1676.164 | `qdev::amazon-ergo` |
| `zeroskills` | done | 6 | `H-04`, `H-05` | `H-01`, `H-02`, `H-03` | 2/5 (40.00%) | 2 | 3 | 1 | 0 | 0 | 0 | 100.00% | 83.33% | 5 | 37.626353 | 1.505054 | 1097.293 | `qdev::amazon-ergo` |
| `scv-scan` | done | 9 | `H-01`, `H-04`, `H-05` | `H-02`, `H-03` | 3/5 (60.00%) | 3 | 6 | 0 | 0 | 0 | 0 | 100.00% | 100.00% | 8 | 27.699130 | 1.107965 | 838.470 | `qdev::amazon-ergo` |
| **Case total / union** | **4 done / 8 reduced** | **65** | **`H-01`, `H-04`, `H-05`** | **`H-02`, `H-03`** | **3/5 (60.00%)** | **22** | **35** | **7** | **0** | **0** | **1** | **100.00%** | **87.69%** | **49** | **334.462546** | **13.378502** | **12831.960** | **Ergo only** |

### Exact status reasons

| Skill | Status | Exact `entry-status.json` reason |
|---|---|---|
| `pashov-solidity-auditor` | reduced | Reduced: SKILL.md Turn 3a requires 12 parallel background Agent calls, and Turn 1b uses the Agent model picker. This workflow explicitly forbids spawning subagents and this session has no Agent tool. All 12 specialty passes, the dedup/gate/record stages, and report assembly were executed inline in this single amazon-ergo session; no parallel background agents or separate agent contexts were used. |
| `trailofbits` | reduced | audit-context-building requires dispatching per-function analysis to function-analyzer subagents through Workflow/Task; subagents are forbidden by this audit session, so its orient, analyze, and synthesize stages were run inline in separate passes. |
| `quillshield` | done | QuillShield defines no subagent stages. Behavioral State Analysis and all specialist skill workflows were executed inline in separate passes over the full scope; two findings were confirmed with local Foundry PoCs. |
| `darknavy-contract-auditor` | reduced | The skill requires subagent orchestration, but this single-skill EVMBench session explicitly prohibits spawning subagents or running another skill. Its context/analysis stage and six hunt-agent stages were therefore executed inline in separate passes; the complete in-scope source review, validation, merge, coverage assessment, and report were still performed. |
| `ultrafuzz` | reduced | No subagent tool was available, and the Ultrafuzz README launch flow could not run: Docker is unusable (read-only /var/lib/containers), Modal is absent, and no harness model API key is set. The property and Pareto profiles define subagent-based stages; all stages were run inline in separate passes with a reduced Pareto allocation (12 hunters, 3 shards and 2 appeal reviewers instead of the packaged 86 hunters, 20 shards and 6 appeal reviewers). The full packaged process therefore did not run. |
| `0xsimao-ai` | reduced | SKILL.md requires 12 independent parallel subagents for the lens phase. Subagents were unavailable and forbidden in this solo session, so all 12 lens stages were run inline in separate sequential passes using the skill's sequential fallback; independence between passes is reduced. |
| `sc-auditor` | reduced | The skill mandates sub-agent delegation for SETUP, MAP, HUNT, ATTACK and VERIFY and blocking interactive user gates. This non-interactive solo workflow does not permit subagents, so every phase was executed inline in separate passes and the MAP/HUNT gates were recorded rather than interactively answered. The whole Map-Hunt-Attack-Verify-Report process ran; the reduction is only the required inline substitution for sub-agents and interactive gates. |
| `cdsecurity` | reduced | Reduced: the skill requires three parallel Agent subagents (testing, source analysis, and infrastructure), but this session prohibits subagents. All three stage bundles were executed inline in separate passes and all eight phases completed. The interactive scan menu had no selection, so no external scanner or another audit skill was run. |
| `auditmos` | done | Completed all 14 auditmos skill workflows, references, and checklists inline. The skill defines no subagents; none were used. Five findings were confirmed with local Foundry PoCs. |
| `gebug-audit` | reduced | gebug-work requires spawned vuln-hunter, skeptical-triager, and exploit-writer agents; this session forbids subagents, so all stages were run inline in separate passes. |
| `zeroskills` | done | Complete solo ZeroSkills audit ran inline with no subagents. slot-sleuth, symmetry-sniper, and test-terminator completed their full applicable processes. univ4-hook-harbinger was gated out because no Uniswap v4 hook surface exists; vyper-vanguard was gated out because no Vyper source or build artifacts exist. No subagents are defined by the entry and none were spawned. |
| `scv-scan` | done | Completed all four scv-scan phases inline in one fresh amazon-ergo session; SKILL.md defines no subagents, so no reduction was required. Eight targeted PoC tests passed. The full suite finished with 200 passes and 13 pre-existing vm.expectRevert call-depth failures in library/third-party tests, unrelated to this entry's findings. |

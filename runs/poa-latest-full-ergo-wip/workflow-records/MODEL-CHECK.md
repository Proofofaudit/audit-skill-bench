# Model check: PoA althea run (2026-12-18)

Source: reasoningModelId / modelId fields in each session's messages.jsonl (metadata only; transcripts not committed).

- Sessions linked to the althea run: 170; all have model records.
- Model records: amazon-ergo 9,815; claude-opus-5.5 125.
- The Opus records come only from coordinator sessions, which ran no audit stage:
  - 64fc9e8d-2938-4fae-9481-b44d2b107c92: main chat ("PoA latest skill on 4 EVMBench cases"), 122 records
  - sess_feff71e3-703f-411c-b5b2-e6dedf2f5f14: "poa-case1-althea-ergo · create-workflow", 3 records
- Every audit stage (map, understanding, rules, threat model, hunts, fork diff, canaries, finders, spot check, provers, chain, re-ask) ran on amazon-ergo.
- Run stopped at re-ask Q0152 (R2 output written) when the account hit its overage limit.

Full per-session table: sessions-models.json. Workflow state: wf_e3f03d7517462d9c (althea), wf_7171a89840455457 (stopped 4-case workflow).

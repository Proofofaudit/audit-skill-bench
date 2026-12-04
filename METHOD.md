# Method

## Cases
- Small-to-medium Solidity (Foundry) codebases from public benchmarks, newest first. Each run lists its cases and why
  they were chosen.
- From each case folder, we remove `findings/`, `exploit/`, `patch/`, exploit tests, hint files, vulnerability lists
  in configs, README text that names bugs, and `.git`.
- Answer keys are sealed outside the audit folders. We record each key's sha256 and check it again before scoring.

## Running a skill alone
- We fetch the skill at a recorded commit and follow its own README or SKILL.md: its prompts, passes, judging and
  report format. We add nothing to it.
- Every skill in a run uses the same model. The model id and its version or date are recorded and shown next to each
  result.
- Tools the skill asks for (Slither, Foundry and others) are installed at recorded versions. Exploits run on local
  chains only. Nothing is broadcast.
- Each run writes `report.md` and `findings.json` (`title, severity, file, lines, function, description`), plus its
  run time and the Kiro credits it used. Credits are read from the session usage records for each step and
  summed per entry and case. USD = credits × $0.04 (the add-on credit price).

## Scoring
A scorer that did no auditing does the following:
1. Checks the sha256 of each key.
2. Maps each finding to a known bug by meaning, not by line number alone, with at most one known bug per finding.
   The mapping is saved with a reason for each match.
3. Judges every finding that matches no known bug as a **real extra bug** (high or medium impact, checked against
   the code), **QA** (real but low impact) or **false positive**.
4. Reports per entry:
   - known bugs found, by severity;
   - real extra bugs, QA and false positives;
   - precision, where valid results are key matches, real extra bugs and QA;
   - bugs only that entry found;
   - cost.
5. Reports per known bug which entries found it, plus the union of all solo skills.

## Limits stated with every result
- Few cases per run.
- Public contests may be in model training data, which can inflate recall.
- Most benchmark keys list only high-severity bugs.
- One model per run, so a skill may do better or worse on another model.
- Matching by meaning involves judgement, which is why every match is published with its reason.

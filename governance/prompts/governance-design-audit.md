# Governance design audit prompt

Transferred under #2803 AR1-D8/D10 from the complete Appendix C at
`cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4`, DESIGN SHA-256
`1d42143702bdb2acd45960e2972610a4e202aab15f5458b6df82ab7dd5b8755a`.
The provenance and complete prompt were transferred unchanged; #2860 later
narrows only the active context audit targets. This is the sole
repository-owned prompt; #2680 later adopts/versions it with compatibility if moved.
Numbered § references in the transferred material refer to DESIGN.
This transfer executes no audit and activates no tooling.

## Appendix C. Issue-history drift audit prompt

Carried from Memo v12 §21 without loss; the context-target qualification below follows #2860. It finds durable decisions recorded in closed issues and merged PRs that never reached the docs. Run it after the docs-vs-code audit settles, with Codex and Claude Code independently, and compare: findings both report are high confidence. Confirmed findings become documentation issues. Follow [DESIGN §11](../../docs/governance/DESIGN.md#11-decision-records) for their destination. Keep it as a repo-owned read-only audit prompt. It may inform the drift-check work described in §12.10 after the documentation inventory is complete.

**Prompt (copy as-is):**

```text
You are auditing the Base repository (basefoundry/base) for drift between GitHub issue/PR history and the project's documentation. Do not modify any files, issues, or PRs. Produce a report only.

GOAL

Find durable decisions recorded in GitHub issues and pull requests that are missing from, or contradicted by, the current documentation. Documentation means: docs/ (design and user docs), README.md, CHANGELOG.md, AGENTS.md and CONTRIBUTING.md. Within .ai-context/, audit only the live DECISIONS register and live navigation portions. Frozen snapshots and historical prose are evidence, not current-authority contradiction or refresh targets. Preserve their links unchanged. Operational prompt behavior has its own focused checks; this scope qualification does not change other documentation targets.

A "durable decision" is a choice about product scope, behavior, command semantics, flags, defaults, output formats, safety or trust rules, workflow conventions, naming, platform support, or architecture boundaries that should still guide future work. Bug fixes, refactors, typos, and one-off chores are NOT decisions unless their discussion established a rule (for example, "workspace commands must preflight all projects before executing").

SCOPE

1\. Use the GitHub CLI (gh) to list closed issues in basefoundry/base that were resolved by a merged PR (`Fixes #N`, `Part of #N`, or `Refs #N`). Include the linked PR descriptions and review discussions.

2\. Exclude issues closed as "not planned", duplicates, issues with no merged PR, and PRs that were closed without merging.

3\. Read the current documentation listed above on the main branch.

4\. Only consult source code to confirm whether a candidate decision actually shipped. Do not report general code-vs-docs gaps; that is a separate audit.

METHOD

1\. Group issues by area (for example: workspace commands, trust, setup/bootstrap, activation, manifest schema, release, GitHub workflow, CI, AI context, Linux, Windows). Use labels, issue types, paths touched by the merged PR, and titles to assign areas.

2\. Within each area, process issues in chronological order of merge. When a later issue or PR changes or reverses an earlier decision, the later one wins; record the earlier one as superseded, not as drift.

3\. For each candidate decision, find where the documentation covers it. Classify as:

- DOCUMENTED: docs state it accurately. Do not list these individually; give a count per area.
- MISSING: no doc states it.
- CONTRADICTED: a doc states something different from the latest decision.
- STALE: a doc still describes a superseded decision.
- UNCLEAR: you cannot tell whether it is a durable decision or whether it shipped.

4\. For MISSING, CONTRADICTED, and STALE items, confirm against code on main whether the decision is actually implemented. Record "shipped", "not shipped", or "partially shipped".

OUTPUT (Markdown)

1\. Summary: issues scanned, issues excluded (with reason counts), areas covered, and counts per classification per area.

2\. Findings table with columns: ID | Area | Classification | Decision (one sentence) | Source (issue #, PR #, date merged) | Doc location (file and section, or "none") | Shipped? | Confidence (high/medium/low) | Proposed fix (exact doc and the sentence to add or change).

3\. Superseded chains: for each area, list decisions that were later reversed, with the issue/PR that reversed them, so a human can confirm the docs reflect only the final state.

4\. Candidate decision-log entries: for every MISSING or CONTRADICTED finding with high or medium confidence, draft an entry with: date, decision, reason (quoted or paraphrased from the issue/PR), alternatives rejected (if discussed), linked issue and PR, affected docs.

5\. Open questions: anything you could not resolve, phrased as a yes/no question for the maintainer.

RULES

- Cite every finding with issue and PR numbers. Never report a finding without evidence.
- Quote the exact issue/PR text that establishes the decision, briefly.
- Prefer fewer, high-confidence findings over many speculative ones. When unsure, classify as UNCLEAR rather than MISSING.
- Do not propose code changes. Do not create issues. Do not edit files.
- If the issue volume is too large for one pass, process one area at a time, state which areas are complete, and stop with a clear list of remaining areas.
```

Transfer authority: [#2803 AR1-D8/D10](https://github.com/basefoundry/base/issues/2803#issuecomment-7807855611).

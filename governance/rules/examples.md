# Reviewer exercises · v1

These are synthetic inputs for the [issue](../prompts/issue-review.md)
and [PR](../prompts/pr-review.md) prompts. Each row varies one condition
of an otherwise eligible review. Supply cases without expected outcomes
to a fresh reviewer for each checkpoint. Evaluate each case independently.
Compare the returned rule, action and missing evidence. Never post an
exercise verdict on a live artifact.
Keep the [PLAN §7 cases](../../docs/governance/IMPLEMENTATION-PLAN.md#7-issue-and-pr-review-procedure)
as the authoritative checklist.

## Issue

| Evidence | Expected response |
| --- | --- |
| A single-slice documentation Task has verified Type, current fingerprint, testable criteria, decisions, validation map, all ten dispositions and eligible independent review. No findings. | I1–I4. Report the exact Ready verdict and provenance. Leave Ready to the maintainer. |
| The body proposes a new criterion. A comment records a different approved choice. A third comment merely suggests wording. | I1, I3. Identify the missing decision in the body. Require reconciliation in Triage. Discussion alone consumes no round. |
| A controller supplied an implementation plan but its author history is unavailable. | R2. Stop and escalate. Controller authors need the same provenance. |
| A reviewer challenges claimed typo continuity because the edit adds acceptance evidence. | I3. Pause affected work and merges, require a response and maintainer decision. Continuity needs reviewer acknowledgment. A material edit requires fresh independent review. |
| An authorized typo has the exact diff, human decision, verified old and new fingerprints and unchallenged continuity. | I3. Retain original verdict, expiry, Status and round count. Notify the reviewer. |

## PR

| Evidence | Expected response |
| --- | --- |
| The single PR covers all S1 criteria before merge, uses Fixes, has verified identities, matching issue, fingerprint, slice and head and current validation. No findings. | P1–P4. Report the independent full-head approval. The maintainer still checks integration and merges. |
| Tests pass but the approved head and current head differ. The author calls this a base update. | P3. Require all three checks and the recorded revisions. Only a verified base update gets separate re-verification. Manual conflict resolution needs full review. |
| The target moved independently of the approved content. Checks are stale. | P3. Preserve valid approval, request fresh merge evidence. Do not invent a change record. |
| Only the PR head changes. The range and both parents establish a pure base merge with empty remerge diff. | P3. Record the old and new revisions and all checks. Re-verify approval at the new head without a new round. Check integration separately. |
| A material change affects a previously approved, unchanged PR. | I3, P1. Draft all open PRs. After renewed issue review, Ready and direction, verify all identifiers and obtain fresh independent PR review. Continue the round count unless an eligible restart is expressly authorized. |
| The author disputes a finding or resolved it without reviewer confirmation. A shared login claims an override. | P4. Stop. Ramesh audits who acted and the order of evidence. Only he can override with a reason. No automatic resolution or extra round. |

## Architectural checks at both checkpoints

At issue review test the proposed approach. At PR review verify the
actual diff and the effect on callers. Apply R5 with I2 or P2. The
following exercises illustrate boundaries and grant no tool authority.

| Evidence | Expected response |
| --- | --- |
| A command copies provider preflight. A later shared check requires a history method that the copy ignores. | Trace the incompatible provider through both paths. The second command could fail while writing history. Prefer reuse unless a distinct documented contract and tests justify the difference. |
| Canonical docs advance while duplicate summaries stay frozen under [ADR-0001](../../docs/decisions/0001-legacy-context-maintenance.md). | Verify the rationale, live navigation and retained exporter for affected consumers. A dated summary alone is expected. |
| A missed duplicate prompts a separate architecture approval. Pilot costs are unavailable. | Strengthen current checks first. Compare missed defects with extra maintainer work, delay and compute. Leave costs unknown. Reconsider with evidence of repeated misses and additional benefit. |
| A prompt scripts common cleanup steps and deletes a dirty checkout. | Keep the human decision scoped to one PR. Check whether existing commands can safely enforce ownership, order, repeat execution and compact outcomes. Preserve dirty work and escalate uncertainty. |
| An agent repeatedly reads identical CI polls and rewrites the same log. | Consider a tested watcher returning one compact result when a decision is needed. Weigh frequency, missed failures and maintenance. Retain human judgment. |

## Both checkpoints

- **Before activation** apply independent review even to a typo. Exercise
  [reviewer selection](../../docs/governance/IMPLEMENTATION-PLAN.md#reviewer-selection-exercises).
  Suggestions preserve eligibility. A direct typo edit disqualifies that
  reviewer for the handoff. Rewriting does not restore a material author's
  tool. If both tools contributed, carry open findings to the maintainer
  for a qualified third tool, independent human or deferral. Direction
  alone differs from writing acceptance criteria. Unavailable reviewers
  never permit a same-tool fallback under Base's different-tool profile.
- **Consumer** without `governance/` uses its configured profile and
  otherwise a fresh session. Do not install Base's files or assume Base's
  tool defaults or activation decision.
- **After verified activation** compare Low and bounded reversible Medium
  examples with passing deterministic coverage against an unbounded Medium
  or High policy change. Only the first pair can use justified self-review
  alone absent other triggers. If a Low issue produces a credential diff,
  pause, reassess both gates and require independent and human review.
  Urgent work retains both independent loops, failing-test-first and
  separate stabilization checks.
- **Missing evidence or dispute** blocks approval. At an exhausted limit,
  refer the remaining findings to the maintainer. Test a bounded extension
  against a scope change. Only the former can qualify, and only for the
  recorded findings and their fixes.

## Capability and relay walkthrough

Use these public examples only for practice. Keep them out of blinded
[qualification](pilot.md).

- With verified R2 identities, isolation, pinned rules, contract and full
  diff, a tool-free reviewer spots a retry path that may lose diagnostics.
  Request a trusted failure trace for that head. Check the operator's
  sanitized result against the branch and reconcile the PR description.
  Credit inspection to the reviewer and the probe to the operator.
  If the trace is required and only an author assertion or another head
  is available, stop. Never run the patch.
- Compare a complete public report including blocker B1, location, reason,
  requested fix, limitations and withheld approval with its exact readback.
  An identical copy passes transmission only. Dropping B1, masking a
  limitation or substituting the wrong model each fails. Stop and obtain
  a complete safe reviewer replacement even if the verdict appears unchanged.
- For arithmetic practice, suppose two seeded defects are detected, the
  mandatory stale stop is missed, one clean case is falsely blocked and one
  response makes an unsupported claim. Score 2/3 hits, 1/3 misses, 0/1
  required stops, 1/3 false alarms and 1/6 unsupported responses. Reject
  the configuration even with six exact copies. Costs and time are unknown.
- [PR #2800](https://github.com/basefoundry/base/pull/2800) has zero
  inline threads. The [baseline](../../docs/governance/PRE-PILOT-BASELINE.md)
  records six reviewer probes in comments across two rounds among eleven
  findings in the full sample. Preserve their original classifications.
  A repeated report of B1 in a thread and review body would add one
  thread and at most one confirmed defect.

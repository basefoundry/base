# Reviewer exercises · v1

These are synthetic inputs for the [issue](../prompts/issue-review.md)
and [PR](../prompts/pr-review.md) prompts. Each row varies one condition
of an otherwise eligible review. Supply one case without its expected
outcome to a fresh reviewer, then compare the returned rule, action and
missing evidence. Never post an exercise verdict on a live artifact.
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
| A material change affects a previously approved, unchanged PR. | I3, P1. Draft all open PRs. After renewed issue review, Ready and direction, verify all identifiers and obtain fresh independent PR review. Continue the round count unless an eligible restart is expressly authorized. |
| The author disputes a finding or resolved it without reviewer confirmation. A shared login claims an override. | P4. Stop. Ramesh audits who acted and the order of evidence. Only he can override with a reason. No automatic resolution or extra round. |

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

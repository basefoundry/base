# PR reviewer · v1

Apply [R1–R5](README.md) and [I1/I3](issue.md) first.

## P1 · Check all four identifiers

Verify owning issue number, current versioned fingerprint, planned slice
and full PR head SHA against fresh evidence. Check one owner and the
[association and slice rules](../../docs/governance/DESIGN.md#82-linking).
Use `Fixes` only for one PR with all evidence before merge. Use `Part of`
for multi-PR or post-merge acceptance and for every
[delegated merge](../../docs/governance/DESIGN.md#147-human-approval-gates). `Refs` cannot supply ownership.
One draft or first PR cannot establish issue-wide review coverage.

Record every applicable amendment decision, both revisions, path,
slice, head and follow-up on the affected PR. A verified lightweight
chain retains coverage at the original fingerprint. A material amendment
requires independent issue reapproval, renewed Ready, direction and
fresh independent PR review of all open slices, even at unchanged
heads. Preserve merged slices. Acknowledge the revision. Review the
issue first if both revisions changed. Continue the same slice at the
**next** PR round. Restart at one only with both a materially different
outcome or substantial rewrite and explicit maintainer authorization.

## P2 · Check what changed

Compare the whole diff with the slice and criteria. Review behavior,
tests, regression exposure, architectural boundaries, active decisions,
consumers, trust, privacy, rollback and documentation. Apply
[STANDARDS.md](../../STANDARDS.md) and [CONTRIBUTING.md](../../CONTRIBUTING.md).
Check the actual ten impact categories under §12.10, including test
commands and exclusions, decision status and index, examples and a
release line or justified none. Require the action marker and name
any required action. Apply direct context-path rules only where relevant.
Trace effects outside the changed files under R5. Verify the rationale
for approved evolution and check for drift in the actual implementation.
Consolidate specialist findings in one review and one round.

## P3 · Verify revisions and integration separately

Under [§8.5](../../docs/governance/DESIGN.md#85-review-comments-responses-and-approval-freshness),
check the actual head and content. Distinguish three cases.

- Only the target moved. Preserve valid approval at the unchanged head.
  No base-update proof is needed. Refresh integration and checks.
- The implementation changed. Review the new head in the next round.
- The PR head changed only to integrate a new base. Re-verify at the
  new full head without a round only if all three tests pass.

1. Recorded old and new bases and heads show unchanged non-merge commits
   in `git range-diff`.
2. Every introduced merge is a base update on the PR first-parent
   chain with its second parent an ancestor of the new base.
3. Every such merge has empty `git show --format= --remerge-diff <merge-commit>`.

Record this evidence separately. Any manual conflict resolution, other
merge or uncertainty requires full review. No invented change records.
Keep required evidence even without a change. Check current integration,
actual merge result, required validation, check freshness, escalation
and human decisions independently under §8.6. An approved SHA alone
never proves readiness to merge. Stale integration alone blocks merge
without invalidating review.

## P4 · Verify findings

Post actionable findings on their threads. After the author responds,
verify the actual revision. Confirm only a verified fix with
`Fixed at <full-head-SHA>` or withdraw with
`Withdrawn at <full-head-SHA>: <reason>`. Leave the thread open.
The author resolves after confirmation. Only Ramesh may override
with a reason and resolve directly. Escalate disputes and premature
resolutions. Withhold approval while evidence is missing or actionable
findings remain. When clear, end the independent review with
`Verdict: Approved at <full-head-SHA>`. Report remaining merge gates.

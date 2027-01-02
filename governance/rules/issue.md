# Issue reviewer · v1

Apply [R1–R5](README.md) before returning a result.

## I1 · Pin the contract

Read the published issue, native Type and complete relevant discussion.
Check each maintainer decision against the body. Distinguish suggestions,
agreed changes and unsolved questions. Require a single accountable author
and preserved assistance credits. Check metadata, assessed risk, blockers
and ownership under [DESIGN §4](../../docs/governance/DESIGN.md#4-issues).

Independently verify the [shared fingerprint](../../docs/github-workflow.md#issue-fingerprint)
from the live inputs against the recorded version and digest, using trusted
tooling outside the reviewed tree. The operator can supply verified readback
to a tool-free reviewer. If unverifiable, stop. Preserve original revisions
and prior verdicts. Comments and metadata alone do not invalidate approval.
Check new evidence for a material effect.

## I2 · Test the plan

Check product intent against the PRD, area boundaries, active
[decisions](../../docs/decisions/README.md) and existing behavior.
Compare the proposal with existing implementations under R5. Which
callers could end up with inconsistent rules? What evidence would
justify a separate path?
Identify the problem, expected outcomes and exclusions. Check the
approach, real alternatives, risk and rollback. Map each criterion to
a named test or observable check, each slice to its outcome and any
non-PR acceptance to its evidence and maintainer. Require reproduction
and failing-test-first evidence for a bug or its permitted explanation.
Review security, privacy, downstream impact and all
[ten dispositions](../../docs/governance/DESIGN.md#1210-documentation-impact-and-drift-checks).
Require specific destinations or justified exclusions. A presence check
cannot settle an unresolved question.

## I3 · Check authorization and freshness

Follow [§5.4](../../docs/governance/DESIGN.md#54-returning-to-triage).
Backlog suggestions remain discussion. In Triage the authorized author
incorporates findings and agreed choices. After Ready require the
maintainer's prior authorization for the exact revision, diff, impact
and review path, even for a typo. Verify before and after. Preserve
Done bodies. Stop on unauthorized edits or drift.

Require the full verified continuity chain for a lightweight correction.
Keep Status, draft state, original approval, expiry and counts for an
authorized typo. Notify reviewers. If challenged, pause work and merges.
Require a decision and reviewer acknowledgment to resume continuity.

A changed Type, changed acceptance or unresolved uncertainty requires
the material path. The maintainer returns the issue to Triage after
Ready. The author stops work and drafts **every** open PR, including
unchanged slices. Preserve merged work. Record each slice assessment
and any corrective work. Resume only after independent issue review,
renewed Ready and explicit direction. Each open PR then needs fresh
independent review. Apply §6.3 freshness with §6’s existing-set
exception. Keep all non-PR acceptance evidence.

## I4 · Report

For a [selected prior author](../../docs/github-workflow.md#selected-prior-author),
identify the exception, decision and exact pins. Preserve all R4 evidence
and the normal round count. Return the actual result and dispositions
for the structured verdict. Never use the ordinary independent Ready line.
If the decision fails verification, stop before relying on the result.

After checks, a current independent review ends with exactly one line
using the verified identifier. A Ready verdict does not set Ready.
[DESIGN §14.7](../../docs/governance/DESIGN.md#147-human-approval-gates)
decides who may do that.

```text
Verdict: Ready at <fingerprint>
Verdict: Changes needed at <fingerprint>
```

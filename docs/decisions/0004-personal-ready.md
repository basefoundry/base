# ADR-0004 — Start directed work from personal Ready evidence

- Status: Accepted
- Acceptance: [Ramesh, 28 December 2026](https://github.com/basefoundry/base/pull/2997#issuecomment-8149467917)
- Date: 2026-12-28
- Area: Development Governance
- Originating issue: [#2982](https://github.com/basefoundry/base/issues/2982)
- Originating PR: [#2997](https://github.com/basefoundry/base/pull/2997)
- Affected design documents: [Ready approval](../governance/DESIGN.md#64-ready-approval), [Base start policy](../governance/BASE-PROFILE.md#attended-confirmation-for-issue-start)
- Supersedes: None
- Superseded by: None

## Context

The [#2896 amendment](https://github.com/basefoundry/base/issues/2896#issuecomment-8126874936)
required Ramesh to repeat his Ready decision at a terminal. In four starts on
28 December, this was the only outstanding check. It also prevented inspection
from reporting a successful mechanical result without a terminal.

## Decision

For Base, rely on a verified personal Ready transition as procedural sign-off
when the evidence is current and delegation and attribution concerns are absent.
Retain separate direction for each named issue. Keep both readiness modes
read-only. Require attended reconciliation at start for uncertain or delegated
cases under the [workflow](../github-workflow.md#confirming-the-evidence).

[ADR-0003](0003-human-approval-gates.md) and [§14.7](../governance/DESIGN.md#147-human-approval-gates)
govern who may set Ready. Under the [sequencing exception](https://github.com/basefoundry/base/issues/2982#issuecomment-8149091201)
this change can precede #2988 S2 and S4. It grants no delegation or activation.

## Rationale

The shared login identifies the channel only. Ramesh accepts the residual
risk that someone using that account could impersonate him. The operator
checks the discussion and direction before starting. A fresh comparison
immediately before the write detects intervening changes within the observed
snapshot. GitHub cannot make this entire sequence atomic.

## Alternatives considered

A bypass flag would also suppress confirmation when attribution needs human
judgment. A shared-account comment alone adds no independent proof of identity.
Keeping a prompt on every start duplicates the personal decision.

## Consequences

An accidental start can write without warning. Inspect with readiness instead.
On suspicious use, new delegation mechanisms or failed continuity, suspend the
personal path, reconcile open starts and revert policy and CLI together to
attended starts. Revisit before enabling gates or changing identities under #2978.

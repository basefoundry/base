# ADR-0006 — Verify issue self-review against main and a live maintainer decision

- Status: Proposed
- Date: 2026-12-28
- Area: Development Governance
- Originating issue: [#2974](https://github.com/basefoundry/base/issues/2974)
- Originating PR: [#3093](https://github.com/basefoundry/base/pull/3093)
- Affected design documents: [Base profile](../governance/BASE-PROFILE.md#issue-self-review-evidence), [review routing](../governance/DESIGN.md#65-base-review-routing)
- Supersedes: None
- Superseded by: None

## Context

Base must distinguish eligible issue self-review from independent review.
The shared GitHub login cannot establish who made a decision. Personal
Ready, direction to start and activation serve different purposes.

## Decision

Require a reviewed pin on main and the matching live, dated decision on
[#2924](https://github.com/basefoundry/base/issues/2924). Check the rules
tree, expiry and exact decision on each read. The
[profile](../governance/BASE-PROFILE.md#issue-self-review-evidence) defines
revocation. Until verified activation, keep the existing review requirements.

For a new, unchanged, single-author issue with one current self-review,
Ramesh checks eligibility, attribution, scope, reversal and passing evidence
before personally setting Ready. Apply [ADR-0004](0004-personal-ready.md).
Ramesh gives explicit implementation direction once in interactive chat,
naming the issue. The agent checks that direction is current and covers
the exact work, reads the discussion and runs the read-only preflight.
Only the agent needs to run `basectl gh issue start <number>`. The command
rechecks the evidence immediately before writing and verifies the result.
The agent records the reviewed public evidence without quoting private chat.
No terminal command, challenge or repeated approval is required of Ramesh.

Stop before writing on later discussion, holds, conflicting attribution,
scope changes or drift. Show the specific exception to Ramesh in chat and
ask only for the missing judgment. Never supply a human answer, treat chat
as a bypass or infer authority from the shared account. Recheck the current
evidence after reconciliation. Uncertain eligibility, additional discussion
outside the single-comment format or a mandatory trigger requires independent
review. Preserve the existing independent and transition procedures.

## Rationale

The reviewed pin limits activation. Live evidence permits immediate suspension.
The operator verifies chat direction because the CLI cannot authenticate it.
A repeated terminal challenge adds no reliable proof of identity.

## Alternatives considered

An opt-in flag would put activation under caller control. A shared-account
comment alone cannot prove authority. A static main-only record cannot detect
a suspension between inspection and start.

## Consequences

Activation remains off. Accepting this evidence contract does not activate
routing. A later tracker comment invalidates the pin. Never delegate Ready or
merge on self-review evidence. Review the PR separately. Changes to older
independent-review exception procedures require a separate decision.

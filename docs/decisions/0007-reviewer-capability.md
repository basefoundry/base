# ADR-0007 — Verify reviewer capability before counting pilot results

- Status: Proposed
- Date: 2027-01-01
- Area: Development Governance
- Originating issue: [#2977](https://github.com/basefoundry/base/issues/2977)
- Originating PR: [#3094](https://github.com/basefoundry/base/pull/3094)
- Affected design documents: [Attended handoff](../governance/DESIGN.md#attended-handoff), [Pilot evidence](../governance/IMPLEMENTATION-PLAN.md#73-pilot-evidence)
- Supersedes: None
- Superseded by: None

## Context

The [baseline](../governance/PRE-PILOT-BASELINE.md) includes six manual
probes from a PR without inline threads. A condensed summary cannot
establish whether every finding survived transmission.

## Decision

Require the [R3 and R4 record](../../governance/rules/README.md) of
verified configuration, isolation, independent first inspection, check
sources and complete verbatim relay, plus [blinded qualification](../../governance/rules/pilot.md)
accepted by Ramesh before pilot credit. Repeat qualification after material
changes in model, effort, tools, access, isolation, context, rules, prompts
or transport. Any reduction in capability requires an explicit maintainer
decision. Stop on missing proof or a critical miss.

## Rationale

Linked source evidence separates what the reviewer could establish from
what the operator supplied. Paired controls expose both misses and false
blocks without assuming a particular model is sufficient.

## Alternatives considered

Thread totals miss discussion. A fixed model requirement cannot verify
access or transmission. Running submissions inside review breaks isolation.

## Consequences

Retain [ADR-0002](0002-attended-review-handoffs.md) and manual fallback.
Track added time and compute separately. A small exercise can disqualify
a configuration but cannot prove general effectiveness. Separate execution,
pilot authorization and acceptance remain with Ramesh.

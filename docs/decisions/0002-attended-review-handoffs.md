# ADR-0002 — Separate attended handoffs from identity and hosting

- Status: Accepted
- Acceptance: [Ramesh, 28 December 2026](https://github.com/basefoundry/base/pull/2985#issuecomment-8136919507)
- Date: 2026-12-28
- Area: Development Governance
- Originating issue: [#2938](https://github.com/basefoundry/base/issues/2938)
- Originating PR: [#2985](https://github.com/basefoundry/base/pull/2985)
- Affected design documents: [Handoff](../governance/DESIGN.md#attended-handoff), [Stage gates](../governance/IMPLEMENTATION-PLAN.md#optional-capabilities), [Bindings](../governance/BASE-PROFILE.md#roles-and-identity)
- Supersedes: None
- Superseded by: None

## Context

During v1.11 Ramesh repeatedly copied findings between independent tools.
A separate publishing account could improve attribution but would still
leave the maintainer moving evidence between sessions.

## Decision

Follow the [27 December direction](https://github.com/basefoundry/base/issues/2938#issuecomment-8119267684).
Default to an attended local relay for selected eligible independent reviews
once authorized and verified. Keep a tested manual fallback and audit the
shared account. Decide separately whether to add a publishing App or run
reviews on hosted infrastructure. Neither is required for v1.14.

## Rationale

The same role contract can support both transports. A fresh eligible reviewer
can assess the work without credentials or a shared transcript. The maintainer
keeps control of selection, escalation and merge.

## Alternatives considered

Manual copying alone keeps the attention cost. Requiring an App and hosted
review before local exchange adds key custody and runner exposure without
first measuring the benefit. Dropping the safeguards would leave future
deployments without permission and isolation tests.

## Consequences

Measure attention, transfers, cost and quality against #2583. Revisit the
App for stronger attribution, narrower permissions or audit burden across
maintainers. Revisit hosting for unattended execution. Each requires separate
authorization, a reviewed threat model and permission tests. Keep v1.14 and
v1.15 separate pending a new decision. The offline #2929 rehearsal grants no
live adapter, policy activation or release authority.

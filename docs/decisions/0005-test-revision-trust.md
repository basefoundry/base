# ADR-0005 — Bind test approval to reviewed revisions

- Status: Proposed
- Date: 2026-12-29
- Area: Security & Trust
- Originating issue: [#2642](https://github.com/basefoundry/base/issues/2642)
- Originating PR: [#3011](https://github.com/basefoundry/base/pull/3011)
- Affected design documents: [Security and Trust](../design/security-and-trust.md), [Trust Identity](../manifest-command-trust.md#trust-identity)
- Supersedes: None
- Superseded by: None

## Context

Refreshing a review checkout can change a tracked test script without changing
the checkout path, manifest or test requirements. The original consent would
then authorize code the operator never reviewed.

## Decision

Require a clean Git revision, explicit inputs, controller provenance and a
reviewed digest to approve tests in linked, detached and stack checkouts.
The external Base controller checks approval and the exact resolved plan
again at each launch. The target cannot supply an authorization decision.

## Rationale

Commit and tree identify the reviewed source. The clean-state check catches
uncommitted changes. Separate records keep earlier consent from silently
authorizing the new execution mode.

## Alternatives considered

Parsing shell text misses indirect dependencies. Binding primary attached
checkouts to each commit would interrupt routine workspace synchronization.

## Consequences

Operators must review new revisions. Ignored files and ambient tools still
need human scrutiny. This decision grants no permission to execute submitted
code during review. S2 covers other commands and stale record cleanup.

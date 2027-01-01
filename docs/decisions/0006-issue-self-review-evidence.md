# ADR-0006 — Verify issue self-review against main and a live maintainer decision

- Status: Proposed
- Date: 2026-12-28
- Area: Development Governance
- Originating issue: [#2974](https://github.com/basefoundry/base/issues/2974)
- Originating PR: [S1 for #2974](https://github.com/basefoundry/base/pulls?q=is%3Apr+2974+in%3Abody)
- Affected design documents: [Base profile](../governance/BASE-PROFILE.md#issue-self-review-evidence), [review routing](../governance/DESIGN.md#65-base-review-routing)
- Supersedes: None
- Superseded by: None

## Context

Base must distinguish an eligible issue self-review from an independent verdict.
An issue author can supply evidence but cannot activate the route. The GitHub
login is shared and cannot prove who made a decision.

## Decision

Require a reviewed pin on main and the matching live, dated decision on
[#2924](https://github.com/basefoundry/base/issues/2924). Compare the current
rules tree, expiry and exact decision on each read. The
[profile](../governance/BASE-PROFILE.md#issue-self-review-evidence) defines the
records and revocation. Ramesh personally verifies eligibility and Ready at
the terminal. Repeat the full read after confirmation before any write.

## Rationale

Main controls which decision can enable the route. The live check allows an
immediate stop while a rollback PR is pending. A human verifies scope, identity
and the linked test results that a parser cannot establish.

## Alternatives considered

A flag or issue label gives the caller control over the gate. Trusting a
comment alone makes a shared account the only authority. A static main-only
record cannot detect a suspension during confirmation.

## Consequences

Activation remains off. Acceptance of this record does not activate routing.
On absent or ambiguous evidence require independent review. A new #2924
comment invalidates the pin until fresh acceptance. The first implementation
limits self-review to new, unchanged, single-author issues with one review
comment. Other cases keep the independent route. Review the PR separately.

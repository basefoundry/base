# ADR-0001 — Maintain canonical sources and freeze duplicate AI summaries

- Status: Accepted
- Date: 2026-12-22
- Area: Development Governance
- Originating issue: [#2860](https://github.com/basefoundry/base/issues/2860)
- Originating PR: [#2879](https://github.com/basefoundry/base/pull/2879)
- Affected design documents: [Governance §12.9](../governance/DESIGN.md#129-ai-context--decided), [Product requirements — AI Context](../product-requirements.md#ai-context)
- Supersedes: None
- Superseded by: None

## Context

Direct repository access lets assistants consult the same sources as
contributors. Keeping parallel summaries current made unrelated changes
more expensive and let accounts of the same behavior drift apart.

The [22 December register entry](../../.ai-context/DECISIONS.md#legacy-context-maintenance-transition--22-december-2026)
records an existing decision implemented in [#2879](https://github.com/basefoundry/base/pull/2879).
[#2666](https://github.com/basefoundry/base/issues/2666) covers migration of the record.

## Decision

Under [maintainer decisions M1–M6](https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108),
keep product, architecture, command, workflow and release facts in their
canonical sources. Freeze duplicate Base summaries as dated history.
Maintain live navigation in README, INDEX and WORKFLOWS, the decision
register and operational prompts. Keep the directory and exporter in place.

## Rationale

One maintained source for each fact gives contributors a reliable place to
verify changes. Keeping historical material intact preserves context for
existing consumers while avoiding routine synchronization.

## Alternatives considered

Continuing to refresh summaries and release versions would retain the cost
and drift risk. Converting historical links to permalinks would rewrite
frozen material. Removing the exporter immediately would skip compatibility
review and migration of assets that still have consumers.

## Consequences

Routine issues and PRs need no context refresh, separate assessment, checkbox
or no-impact explanation. General documentation and governance duties remain.
PRs directly changing `.ai-context/**` still include `AI Context Impact`.
Check current docs and live navigation. Leave historical links alone and
propose only a specific, evidenced exception if one blocks validation.

The original High-risk change belonged to `codeforester` and followed
[#2675](https://github.com/basefoundry/base/issues/2675) S1 before
[#2834](https://github.com/basefoundry/base/issues/2834) reorganization.
That sequencing changed no native dependencies.
Export retirement ([#2875](https://github.com/basefoundry/base/issues/2875)) and later
cleanup ([#2688](https://github.com/basefoundry/base/issues/2688)) require
separate review, verified retirement and migration of needed assets before
removal. No removal date was decided.

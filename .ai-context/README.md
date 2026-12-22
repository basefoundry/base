# AI Context Directory

> **Legacy AI-context transition — 22 December 2026.** This directory contains frozen summaries and live navigation, decisions and prompts; it is not a parallel current manual.
> Snapshot source: `12e556c0694a3598052aa71da719a0525771331c`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).

## Historical use

At source capture, the main use was loading Base context into Claude before
voice-based product and architecture conversations. The retained pack remains
inspectable, curated Markdown; current facts come from the canonical routes.

## Files and authority

- PROJECT.md, STATUS.md, ARCHITECTURE.md and COMMANDS.md are frozen snapshots.
- [INDEX](INDEX.md) is a live read-order and canonical-source map.
- [WORKFLOWS](WORKFLOWS.md) contains live canonical pointers and a marked frozen
  workflow summary.
- [DECISIONS](DECISIONS.md) stays maintained until its accepted migration in #2666.
- [Product self-review](prompts/product-self-review.md) is a live operational
  prompt rendered by `basectl prompt`.

Use [current documentation](../docs/README.md), [VERSION](../VERSION),
[agent instructions](../AGENTS.md), [contribution guidance](../CONTRIBUTING.md)
and live GitHub records for current behavior and work status. `basectl
export-context` still bundles these files; a successful export does not make
historical prose current.

## Maintenance and safety

Routine issues and PRs need no context update, separate context-impact
assessment, checkbox or no-impact explanation. Maintain canonical documentation
and the normal governance/validation evidence. Direct context changes retain
the existing AI Context Impact path rule.

Canonical sources win; frozen snapshots are not refreshed; correct live assets
only. Existing links in frozen prose stay unchanged. Identify a specific
historical-link validation blocker and propose the smallest scoped exception;
do not repair/convert old links or exclude the directory from checks.

Do not put secrets, API keys, tokens, private local paths, customer information
or personal notes here. Keep every asset suitable for the public repository.

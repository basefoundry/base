# Base Product Self-Review

> **Legacy AI-context transition — 23 December 2026.** This file is a **live operational prompt**; its evidence must come from current canonical sources.
> Snapshot source: `66d5fc532166f43250a233a1dcb59f6ce817877b`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../../VERSION), [documentation index](../../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).

Generated: {{ generated_date }}
Project: {{ project_name }}
Version: {{ version }}

You are reviewing Base as it exists today. Do not rely on old conclusions
unless current repo evidence still supports them.

## Evidence To Read

- VERSION
- README.md
- CHANGELOG.md
- FAQ.md
- docs/product-assessment.md
- docs/why-base.md
- docs/tool-boundaries.md
- docs/architecture.md
- docs/product-requirements.md
- docs/README.md

## Review Questions

1. How original is Base?
2. How useful is Base, and for whom?
3. What is the realistic adoption potential?
4. What engineering/product skill level is evidenced by the current product?
5. What risks, stale claims, or weak spots are visible?
6. What are the highest-leverage next directions?

## Post-rollout relevance review

After distribution is verified, follow the Maintenance Policy in
docs/product-assessment.md. Draft one short release tracker comment.
Review changed capabilities, the largest source of human effort and one
rotating older capability. Does the original need persist? What would we
build today? What guarantees and maintenance costs remain?
Check dated official sources for alternatives and access, platform and
permission limits. Separate documented features from tested equivalence.
For the strongest candidate compare the same safe task with and without
Base, including a failure case. Mark missing data and untested claims.
Use the policy's entry format and leave the decision to the maintainer.

## Output Format

Return:

- bottom-line verdict
- ratings table
- evidence-backed assessment
- adoption risks
- recommended next directions
- issue-shaped follow-up items
- documentation that appears stale

## Rules

- Separate evidence from opinion.
- Be candid, not promotional.
- Compare Base against adjacent tools without treating them as competitors by default.
- Verify material adjacent-tool claims against current official documentation.
- Distinguish shipped Base integrations from proposed adapters or imports.
- Call out stale documentation.
- Propose issue-shaped follow-ups.
- Update ratings only when current shipped behavior justifies it.
- Do not update files unless explicitly asked.

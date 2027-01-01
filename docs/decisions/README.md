# Architecture decision records

Start here before changing an area. Read its active decisions and current
design together. For older decisions also consult the
[live register](../../.ai-context/DECISIONS.md) and the
[candidate inventory](../documentation-inventory.md#durable-decision-candidates-and-downstream-use).

| Number | Title | Date | Area | Status |
| --- | --- | --- | --- | --- |
| ADR-0001 | [Maintain canonical sources and freeze duplicate AI summaries](0001-legacy-context-maintenance.md) | 2026-12-22 | Development Governance | Accepted |
| ADR-0002 | [Separate attended handoffs from identity and hosting](0002-attended-review-handoffs.md) | 2026-12-28 | Development Governance | Accepted |
| ADR-0003 | [Let a repository setting decide when agents may set Ready and merge](0003-human-approval-gates.md) | 2026-12-28 | Development Governance | Accepted |
| ADR-0004 | [Start directed work from personal Ready evidence](0004-personal-ready.md) | 2026-12-28 | Development Governance | Accepted |
| ADR-0006 | [Verify issue self-review against main and a live maintainer decision](0006-issue-self-review-evidence.md) | 2026-12-28 | Development Governance | Proposed |

## Adding a decision

For Development Governance, follow the [§11 pause](../governance/DESIGN.md#11-decision-records).
These steps apply to other areas.

1. In the issue plan, identify the durable product, architecture or governance
   choice. Use a decision-only PR first if implementation needs prior approval.
   Otherwise include the record with the change.
2. Copy [TEMPLATE.md](TEMPLATE.md) to `NNNN-short-title.md`. Take the next
   repository-wide sequential number. Check for collisions before merge.
   Never renumber or reuse a published number.
3. Add a linked row in date order. Keep historical rows and update statuses
   with their records. Check links in both directions for supersession.
   Maintain this index manually until a verified generator and comparison
   exist, then change the inputs and regenerate.
4. Request explicit maintainer acceptance and follow
   [DESIGN §11](../governance/DESIGN.md#11-decision-records).
   The status here tracks the record in this revision. A migration leaves
   the original decision in force while the new record is under review.

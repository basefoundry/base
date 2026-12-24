# Onboarding & Handoff Design

Status: implemented architecture

## Purpose

Help a person or agent understand a repository set, establish readiness and hand off the available local evidence without an undocumented maintainer briefing.

Requirements: [PRD — Handoff](../product-requirements.md#handoff) ([S2 input lines 129–144](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L129-L144)).

## Boundaries

Base supplies onboarding views, workspace readiness briefs and context exports. It does not own live agent execution, provider-specific uploads or a shipped issue-oriented handoff bundle. Project guidance and application behavior remain repository-owned.

## Concepts

Onboarding reports describe initial state. `workspace agent-brief` combines expected and extra repositories with explicit unavailable evidence and ordered next actions. Context exports carry maintained navigation and dated summaries; canonical documents remain current authority.

## How it works

[`workspace_agent_brief.py`](../../cli/python/base_projects/workspace_agent_brief.py) derives repository handoff signals from workspace status and filesystem evidence. [`base_export_context/engine.py`](../../cli/python/base_export_context/engine.py) assembles repository-owned context for inspection. [Onboarding](../basectl-onboard.md) documents the guided entry point; [Workspace Manifest](../workspace-manifest.md) documents the readiness brief.

## Contracts

[Onboarding](../basectl-onboard.md), [Workspace Manifest](../workspace-manifest.md) and [AI Context](../product-requirements.md#ai-context) define the shipped interfaces and authority boundaries. [Observability](../observability.md) supplies historical evidence; missing signals remain explicit rather than implied success.

## Decisions

Current handoff composes existing local surfaces. The retained [product principles](../architecture.md#core-principles) and [diagnostic design](diagnostics-and-observability.md) explain the evidence boundary; no agent runtime is introduced.

## Known limits and open questions

The broader issue-oriented handoff bundle in [#1562](https://github.com/basefoundry/base/issues/1562) remains proposed. The readiness brief is read-only local evidence and does not establish hosted CI success, reviewer approval or permission to merge.

## Testing

[`test_workspace_agent_brief_schema.py`](../../tests/contracts/test_workspace_agent_brief_schema.py), [`base_projects/tests`](../../cli/python/base_projects/tests/) and [`base_export_context/tests/test_engine.py`](../../cli/python/base_export_context/tests/test_engine.py) cover stable brief fields, unavailable evidence and exports. [Testing](../testing.md) defines integration checks.

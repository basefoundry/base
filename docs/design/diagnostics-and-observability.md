# Diagnostics & Observability Design

Status: implemented architecture

## Purpose

Explain current readiness and recent local outcomes through non-mutating diagnostics, stable findings, logs and privacy-conscious history.

Requirements: [PRD — Handoff](../product-requirements.md#handoff) ([S2 input lines 129–144](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L129-L144)).

## Boundaries

Diagnostics inspect and explain; they do not silently repair state or send telemetry. Logs and history are local evidence, not proof that a project is currently ready. [Onboarding & Handoff](onboarding-and-handoff.md) composes evidence without making unavailable signals authoritative.

## Concepts

Stable finding IDs identify machine-consumable conditions. Runtime logs retain diagnostic detail; the history index records command outcomes and reports summarize them. Current readiness and historical observations have different time boundaries.

## How it works

[`base_history/engine.py`](../../cli/python/base_history/engine.py) reads and summarizes history; [`base_logs/engine.py`](../../cli/python/base_logs/engine.py) exposes logs and failure evidence. [Observability](../observability.md) owns retention, report and privacy details.

### Doctor And Observability

`basectl doctor` is a core trust-building feature. It should explain what is
wrong, why it matters, whether Base can fix it, and the safest next command.
Doctor output must stay non-mutating unless a future explicit fix command is
designed with dry-run behavior.

Doctor findings use stable identifiers documented in
[Doctor Finding IDs](../doctor-findings.md). Automation and runbooks should match
on those IDs instead of human-readable messages.

Base should also remain locally observable. `basectl logs` exposes recent Base
CLI runtime logs from the Base cache root, `basectl history` lists the
structured local command-history index, and `basectl history --report`
summarizes recent local activity without sending telemetry anywhere.
Useful command metadata includes the command, target project or workspace,
start and end time, exit code, manifest version where relevant, external tools
invoked, and log file paths.

The goal is explainability, not surveillance. Base should help users understand
what happened on their own machine.

These surfaces also provide today's handoff evidence: onboarding reports explain
initial repo state, `workspace agent-brief` summarizes repository handoff
signals and ordered next actions, check/doctor provide current readiness,
history reports show recent local command outcomes, and `.ai-context` exports
carry dated historical summaries and live canonical navigation. Current authority
remains in the canonical sources, not the frozen prose.

---

## Contracts

[Observability](../observability.md) and [Doctor Finding IDs](../doctor-findings.md) define the current evidence and diagnostic contracts. [Command Reference](../command-reference.md) defines invocation. [PRD Handoff](../product-requirements.md#handoff) distinguishes shipped evidence from future packaging.

## Decisions

The retained [Core Principles](../architecture.md#core-principles) establish observability and diagnosis. Current evidence stays local and canonical guidance remains authoritative; historical context does not replace live inspection.

## Known limits and open questions

The following issue-oriented handoff bundle is explicitly **proposed**, not a shipped command or stable schema:

The issue-oriented
handoff bundle planned in
[#1562](https://github.com/basefoundry/base/issues/1562) remains separate; it
may compose issue, branch, history, diagnostics, and context evidence, but is
not a shipped command or stable schema.

## Testing

[`base_history/tests/test_engine.py`](../../cli/python/base_history/tests/test_engine.py) and [`base_logs/tests/test_engine.py`](../../cli/python/base_logs/tests/test_engine.py) cover history, reports and logs. [Testing](../testing.md) identifies doctor and stable-contract coverage.

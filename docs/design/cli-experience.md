# CLI Experience Design

Status: implemented architecture

## Purpose

Expose the operating contract through a coherent `basectl` command surface, understandable output and delegation to the appropriate command domain.

Requirements: [PRD — Core Outcome](../product-requirements.md#core-outcome) ([S2 input lines 114–127](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L114-L127)).

## Boundaries

Command naming and dispatch do not make every workflow core product behavior. Domain implementations own their behavior; reusable Python CLI framework functionality belongs to the standalone `base-cli` repository.

## Concepts

A public launcher delegates into command implementations. Commands distinguish human output, diagnostics and structured output. Trust, GitHub workflows and repository baselines are separate domains behind the same interface.

## How it works

[`bin/basectl`](../../bin/basectl) is the public entry point; [`lib/base`](../../lib/base/) contains shared Base integration. Bash command implementations live under [`cli/bash/commands`](../../cli/bash/commands/) and structured command packages under [`cli/python`](../../cli/python/). [Command Reference](../command-reference.md) owns invocation and option details.

### Command-Domain Responsibilities

These command domains support the core readiness-and-handoff loop while
keeping local project consent, GitHub workflow automation, and repository
baseline management as distinct responsibilities:

| Domain | Responsibility | Detailed contract |
|---|---|---|
| `trust` | Inspect and manage local approval for manifest-declared project commands. Approval gates execution; it does not sandbox project code. | [Manifest Command Trust](../manifest-command-trust.md) |
| `gh` | Coordinate Base-owned GitHub authentication, issue, pull-request, Project, branch, worktree, and review workflows. | [GitHub Workflow](../github-workflow.md) |
| `repo` | Clone existing GitHub repositories into the workspace and create, inspect, or repair the shared Base-managed repository baseline while leaving project-specific source and build behavior with the owning project. | [Repository Baseline](../repo-baseline.md) |

These names describe command responsibilities, not separate packages or
installation layers. The focused references define the behavior within each
domain.

---



### Utility Scripts and Extras

Base ships with a small collection of utility scripts useful for day-to-day Mac
development:

- Shell helper functions for common operations
- Python library utilities for unified CLI development (shared across Base-managed
  projects)
- Git convenience helpers (branch management, PR workflows)

These extras emerge organically from real needs — they are not designed upfront.

---

## Contracts

[Command Reference](../command-reference.md) defines the public surface; [lib/base integration](../../lib/base/README.md) describes shared integration. The reusable framework remains in [`base-cli`](https://github.com/basefoundry/base-cli); this design does not create a new Base-owned framework.

## Decisions

The retained [control-plane rationale](../architecture.md#command-surface--basectl-as-control-plane) explains the single public command and its boundary. Domain references above remain authoritative for behavior.

## Known limits and open questions

The following retained source bullet is explicitly **proposed**. It does not describe a new shipped Base-owned CLI framework; the existing reusable framework is the standalone `base-cli` dependency:

- Potentially: a base-provided Python CLI framework so that projects built within the
  Base ecosystem share a consistent CLI style

## Testing

[`cli/bash/commands/basectl/tests`](../../cli/bash/commands/basectl/tests/) and the Python command-package tests cover dispatch and output. [Testing](../testing.md) defines the full command and integration checks.

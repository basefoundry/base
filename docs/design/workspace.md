# Workspace Design

Status: implemented architecture

## Purpose

Make the local repository set inspectable before preparation or mutation. Workspace operations compose independent project contracts into inventory, readiness and update views.

Requirements: [PRD — Core Outcome](../product-requirements.md#core-outcome) ([S2 input lines 114–127](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L114-L127)).

## Boundaries

Workspace owns repository-set discovery and orchestration. Each repository owns its application behavior; [Project Contract](project-contract.md) owns its manifest semantics. A workspace manifest adds expected repositories without replacing discovery or project manifests.

## Concepts

A workspace root contains peer repositories. Discovered projects are locally present participants; manifest-expected repositories add missing and extra repository evidence. The active Base checkout supplies the control plane even when the selected workspace is elsewhere.

## How it works

[`workspace_manifest.py`](../../cli/python/base_projects/workspace_manifest.py) reads the repository-set declaration; [`base_projects`](../../cli/python/base_projects/) composes discovered and expected state for workspace commands. The command contracts, precedence and output fields remain in [Workspace Manifest](../workspace-manifest.md).

### Repository Structure

Base is a public GitHub repository. The primary dogfood workspace is a set of
GitHub repositories checked out as peers under a shared parent directory:

```
~/work/              ← shared workspace root
  base/              ← the Base repository itself
  myproject-a/       ← peer project with base_manifest.yaml
  myproject-b/       ← peer project with base_manifest.yaml
  banyanlabs/        ← peer project with base_manifest.yaml
```

Base discovers peer repositories by scanning the workspace root for Git
repositories that contain `base_manifest.yaml`. The local project loop does not
require the remote to be hosted on GitHub. Repository creation, configuration,
issue, pull-request, Project, and release automation do require GitHub today.



### Workspace Operations

Workspace operations supply the inventory and onboarding evidence for the core
outcome. The command surface should make local state visible before it mutates
many projects.

Current workspace-oriented commands include:

```bash
basectl projects list
basectl workspace status
basectl workspace check
basectl workspace doctor
basectl workspace onboarding
basectl workspace agent-brief
basectl workspace clone
basectl workspace pull
basectl workspace update
basectl workspace init
basectl workspace configure
basectl workspace setup
```

Workspace commands are read-first and mutate only through explicit init, clone,
pull, update, configure, or setup commands. `workspace configure` additionally
requires `--apply`; `--yes` only supplies confirmation after apply is authorized.
`basectl workspace status` reports project manifest
state, virtual environment state, and Git state across discovered projects,
including invalid manifests without stopping the whole scan. With
`workspace.manifest` or `--manifest <path>`, workspace commands also report
missing required repositories, missing optional repositories, and discovered
Base-managed projects outside the expected repository set. `basectl workspace check`
and `basectl workspace doctor` run project checks and diagnostics across
discovered projects. `basectl workspace onboarding` is a shipped read-only text
or JSON summary of ready, needs-setup, invalid-manifest, missing-required, and
missing-optional first-day repository state; it does not clone repositories or
run setup. `basectl workspace agent-brief` is a separate read-only text or JSON
projection over manifest and local filesystem state. It includes expected and
extra Base-managed repositories, reports baseline, agent-guidance, AI-context,
environment, and validation signals, and recommends explicit next commands
without executing them or making network calls. Environment evidence only
checks for the expected executable interpreter file and reports it as
unverified; the brief does not run repository-local code. `basectl workspace clone`
materializes missing expected repositories only when invoked
directly. `basectl workspace pull` updates only the local workspace manifest
after validating an explicit or configured source. `basectl workspace init`
bootstraps a workspace from a workspace configuration repository and can
materialize member repositories. `basectl workspace configure` previews the
existing `repo configure` repair path by default and applies it only with
`--apply` across discovered Base-managed workspace repositories.
`basectl workspace update` walks the manifest in order and runs
`git pull --ff-only` for selected present repositories, continuing after
individual failures. Its optional `--repos` filter is validated before any Git
operation and preserves manifest order. The active `BASE_HOME` control-plane
checkout is eligible for update when it is the manifest's `base` target,
subject to the same clean/default-branch/upstream preflight checks as other
selected roots; a separate workspace checkout is eligible too. Its optional
`--format json` report uses the
published schema-versioned result contract. `basectl workspace setup` walks the manifest in order and
delegates eligible local repositories to `basectl setup`, forwarding `--yes`
when requested. It continues after individual failures and returns a failure
when any setup target fails; dry-run reports required missing or invalid targets
as failures without modifying repositories. JSON output is part of the
status/check/doctor/onboarding/agent-brief/workspace-update contract so automation and future CI
smoke checks can use the same data.

Future workspace commands should follow the same principles:

- start with read-only status, check, doctor, onboarding, and handoff behavior
- require explicit commands and dry-run paths before mutating many repositories
  or local workspace metadata
- treat partial failure as normal in multi-repo workspaces
- keep sibling repositories under a shared workspace root as the default
  discovery model
- report machine-readable summaries early

---

## Contracts

[Workspace Manifest](../workspace-manifest.md) is the canonical repository-set, selection, trust and operation reference. [Command Reference](../command-reference.md) documents public invocation. Project preparation delegates to [Provisioning](provisioning.md); workspace evidence feeds [Onboarding & Handoff](onboarding-and-handoff.md).

## Decisions

The flat peer model and narrow discovery cache remain documented at the retained [project-model rationale](../architecture.md#parent-child-manifest-inheritance), [shared-manifest rationale](../architecture.md#project-groups-sharing-a-manifest), [sub-repository rationale](../architecture.md#multiple-projects-within-a-single-repository) and [cache rationale](../architecture.md#caching-project-definitions). These are retained source decisions, not new ADRs.

## Known limits and open questions

Workspace orchestration is not a transactional multi-repository operation. Missing repositories and unavailable evidence remain explicit; a workspace selection does not grant command-execution trust. See the operation boundaries in [Workspace Manifest](../workspace-manifest.md).

## Testing

Discovery, manifest and update behavior are covered by [`base_projects/tests`](../../cli/python/base_projects/tests/). [`test_workspace_update_docs.py`](../../tests/test_workspace_update_docs.py) guards the active control-plane documentation; [Testing](../testing.md) defines the broader validation commands.

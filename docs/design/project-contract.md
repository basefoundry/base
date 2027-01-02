# Project Contract Design

Status: implemented architecture

## Purpose

Keep each repository's participation in Base explicit and inspectable through its own manifest, with stable parsing and runtime boundaries.

Requirements: [PRD — Project Contract](../product-requirements.md#project-contract) ([S2 input lines 146–156](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L146-L156)).

## Boundaries

The project owns application code, dependency declarations, tests and named commands. Base reads and validates those declarations, then delegates to project-owned tools. The workspace manifest describes the repository set rather than inheriting or replacing project manifests.

## Concepts

`base_manifest.yaml` is the project contract; schema version, language taxonomy and Python-runtime requirements have distinct meanings. Base bootstrap defaults do not create a parent-child project hierarchy. A project Python environment and the Base control-plane environment have different ownership.

## How it works

[`base_setup/manifest.py`](../../cli/python/base_setup/manifest.py) handles manifest data and [`base_projects`](../../cli/python/base_projects/) resolves participating projects and commands. The source material below records the implemented model; detailed field definitions stay in the linked references.

### Project Manifest

Each Base-managed project declares its dependencies in a YAML manifest file at the
project root. Base reads this manifest to know what to install and configure.

File: `base_manifest.yaml`

Current structure:

```yaml
schema_version: 1

project:
  name: myproject
  languages:
    - python
    - javascript

brewfile: Brewfile

mise: .mise.toml

artifacts:
  - type: python-package
    name: requests
    version: latest

health:
  required_env:
    - DATABASE_URL
    - REDIS_URL
  required_ports:
    - name: postgres
      host: 127.0.0.1
      port: 5432
      state: listening
    - name: app
      port: 8000
      state: free

activate:
  source:
    - .base/activate.sh

test:
  command: pytest tests/

commands:
  dev: uvicorn app:app --reload
  lint: ruff check .
```

`schema_version` is a manifest compatibility marker. Missing values are treated
as schema version `1`, which keeps existing project manifests valid. Base rejects
manifests with a schema version newer than the installed Base understands so
future team-facing manifest expansion can fail with a clear upgrade message
instead of ambiguous parser behavior.

Schema version 2 adds optional [human approval settings](../command-reference.md#human-approval-settings).
The shared loader checks the version before reporting unknown sections. For
a manifest with governance settings it checks the YAML keys as well as the
resulting values so a repeated key cannot silently replace a decision.
Existing projects can keep version 1. Base's root uses v2 with
`governance.self_review_enabled: false` so a later rollout can be reviewed
as a single switch change. Omitting `human_approval_required` keeps human
Ready and merge approval for both risk tiers. Settings alone grant
no authority. The [approval policy](../governance/DESIGN.md#147-human-approval-gates)
controls which actions are eligible for delegation.

For schema v2 the optional Boolean `governance.self_review_enabled`
defaults to false. Base reads it from trusted main. True only permits
[eligible self-review](../governance/BASE-PROFILE.md#issue-self-review-evidence)
with current evidence. It does not change the human approval gates.

`project.languages` is additive project taxonomy. It is an explicit,
allowlisted list that may describe a polyglot repository; it does not infer
toolchain ownership or make unsupported language setup automatic. The
`python.manager: uv` field remains the separate Python environment contract.

The Python layer interprets this declarative manifest and translates it into
orchestration actions. The design rule is delegation-first:

- Use Homebrew's own `Brewfile`/`brew bundle` flow for ordinary macOS packages.
- Use `mise` for tool versions, language runtimes, environment variables, and
  future tasks when a project opts into it. Base runs `mise install` during
  setup and does not reimplement mise's version management.
- For Go and Java projects, put runtime pins such as `go = "1.22"` and
  `java = "temurin-21"` in `.mise.toml`. Keep system tools in `Brewfile`, Go
  dependencies in `go.mod`/`go.sum`, and Java dependencies in Maven or Gradle
  project files. Base should orchestrate those contracts rather than add
  generic language package artifact types.
- Use a project-owned `test` contract for `basectl test <project>` delegation.
  Projects can declare either `test.command` for a shell command or `test.mise`
  for a `mise run <task>` delegation. Extra arguments after `basectl test
  <project> --` are passed through to the delegated command.
- Use a project-owned `commands` map for additional named commands that
  `basectl run <project> <command>` can execute from the project root. These
  commands use the same Base project environment and virtual environment
  contract as `basectl test`; the command name `test` is reserved for the
  top-level `test` contract.
- Use `health.required_env` for local environment contracts that `basectl check`
  and `basectl doctor` should validate without exposing secret values.
- Use `health.required_ports` for local TCP port contracts that should be
  explicitly `listening` or `free`. Base checks connection state only; it does
  not mutate local services, inspect process ownership, or replace future
  Docker Compose health checks.
- Use `activate.source` for explicit project activation scripts that need to
  affect the interactive runtime shell, such as local environment loading,
  aliases, or functions. Source paths must be relative to the project root and
  must resolve inside that root.
- Let Base own Base-aware package reconciliation and any project virtual
  environment explicitly requested by `python:`, `python-package` artifacts,
  or `test.requirements`. Shell-only manifests use the Base runtime for
  control-plane work.
- Do not run arbitrary project setup hooks until Base has a clear safety
  contract for dry-run behavior, interactivity, setup diagnostics, and broader
  side effects. See [setup-hooks.md](../setup-hooks.md) for the setup no-hooks
  decision and future reconsideration criteria.

Base owns the curated tool artifact registry only for things it must manage
directly. Its data lives in `lib/base/artifact-registry.yaml`; the loader and
validation live in `cli/python/base_setup/registry.py`.

The optional top-level `brewfile` field delegates ordinary Homebrew dependencies
to Homebrew's native `brew bundle` flow. The path is relative to the project root
and must stay inside the project. Base runs `brew bundle --file=<path>` during
setup before reconciling Base-managed artifacts.

`python-package` artifacts are pass-through PyPI package names and install into
the project virtual environment at `<project-root>/.venv` for non-Base projects
by default. Base's own project venv remains `~/.base.d/base/.venv`, and a
non-Base project can explicitly keep the historical external location with
`python.venv_location: external`. The wrapper `bin/base-wrapper` runs Python
packages through that project-scoped venv.

A structured `python:` manifest section owns Python project runtime policy.
`python.manager: uv` delegates environment setup to uv. `python.requires_python`
lets a project select a supported Python 3.10 through 3.13 minor for
Base-managed virtualenv creation, while check/doctor distinguish unsupported
requests from supported-but-unavailable interpreters. See
[python-manifest.md](../python-manifest.md) for the current contract and migration
boundary.

A manifest requires project Python when it contains a top-level `python:`
mapping, including an explicit empty `python: {}`, declares at least one
`python-package` artifact, or declares `test.requirements`.
`project.languages: [python]` remains taxonomy and
does not independently create an environment. When none of these project-Python
contract is present, setup, check, and doctor run Base-owned parsing and
reconciliation from `~/.base.d/base/.venv`, skip Base's default project Python
bootstrap artifacts, and do not require `<project-root>/.venv`. Workspace
status reports that venv as `not_applicable` rather than missing.

The [Python runtime decision table](../python-manifest.md#when-a-project-python-runtime-is-required)
is the complete trigger reference. Requirements-file installation and static
versus executing verification are described in [Testing](../testing.md).

This is the shell-only vertical slice of the broader runtime-boundary work in
[#1611](https://github.com/basefoundry/base/issues/1611). Activation and
project-owned run, test, build, and demo command environment semantics retain
their existing routing in this slice; the remaining migration should continue
to separate Base control-plane execution from project-owned runtime execution
without adding another special-purpose runtime.

Homebrew-managed `tool` artifacts currently support `version: latest`. If a
project requests a pinned Homebrew version, setup fails clearly instead of
silently installing a different version. For `version: latest`, check and doctor
report installed-but-outdated Homebrew packages, and setup upgrades them. New
ordinary Homebrew tools should prefer Brewfile delegation over registry growth.

Default artifacts can be marked with `bootstrap: true` when they are required to
run Base's Python CLI layer inside a project virtual environment before the rest
of that project's artifacts are reconciled. In the current default manifest,
`click` and `PyYAML` carry this marker.

Artifact install commands keep stdout attached to the terminal so long-running
tools such as `brew` and `pip` remain live and readable while setup runs. Base's
persistent log records the command intent and captures stderr on failures.

---



### Project Model Scope

Base's project model is deliberately flat and simple: **one repository equals one
project, and all projects are peer siblings under a shared parent directory.**

This constraint is a feature, not a limitation. It keeps the manifest readable,
the discovery logic fast, and the activation model unambiguous. The four most
common requests to extend this model — and why each is out of scope:

The rejected-extension rationale remains linked under [Decisions](#decisions). The workspace manifest below is the implemented repository-set contract, not a rejected extension.



#### Workspace manifest

A workspace manifest is a team-shared repository set contract. It is distinct from
each project's `base_manifest.yaml`: the workspace manifest says which
repositories should belong together, while project manifests say how each
repository participates in Base.

Workspace commands operate on discovered local projects by default. Configuring
`workspace.manifest` or supplying `--manifest <path>` adds expected-repository
awareness without changing the default discovered-project behavior. The
command-line manifest takes precedence over user config. See
[Workspace Manifest](../workspace-manifest.md).

## Contracts

[Python Manifest Section](../python-manifest.md) defines Python policy and runtime triggers. [Workspace Manifest](../workspace-manifest.md) defines the separate repository-set contract. [Manifest Command Trust](../manifest-command-trust.md) gates execution; [Execution Model](../execution-model.md) defines runtime routing. The example above is illustrative, not a second schema reference.

## Decisions

The retained [inheritance](../architecture.md#parent-child-manifest-inheritance), [group](../architecture.md#project-groups-sharing-a-manifest) and [sub-repository](../architecture.md#multiple-projects-within-a-single-repository) rationale explains the flat project boundary. The [setup no-hooks decision](../setup-hooks.md) remains authoritative for arbitrary setup hooks.

## Known limits and open questions

Current schema, tool delegation and project-Python boundaries are described with the implemented manifest above. The following two source statements are explicitly **proposed**, not shipped capabilities:

Richer version conflict handling across projects is a later iteration, not part
of the initial build.


If
Base later needs full install transcripts, it should add tee-style streaming so
users still see progress while stdout is also preserved in the log.

## Testing

[`test_manifest.py`](../../cli/python/base_setup/tests/test_manifest.py), [`test_manifest_checks.py`](../../cli/python/base_setup/tests/test_manifest_checks.py) and [`base_projects/tests`](../../cli/python/base_projects/tests/) exercise parsing, validation, discovery and command contracts. Run the relevant checks through [Testing](../testing.md).

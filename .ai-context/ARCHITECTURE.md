# Base Architecture Context

> **Legacy AI-context transition — 22 December 2026.** This file is a **frozen historical snapshot**, not current product or workflow authority.
> Snapshot source: `12e556c0694a3598052aa71da719a0525771331c`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).
> File-specific canonical routes: [architecture.md](../docs/architecture.md), [execution-model.md](../docs/execution-model.md), [runtime-environment.md](../docs/runtime-environment.md), [tool-boundaries.md](../docs/tool-boundaries.md).

<!-- frozen-summary:start -->
## Product Boundaries

Base is strongest when it stays focused on a local operating contract for:

- Applying Base participation and expected-set semantics to repository
  inventory.
- Preparing and verifying declared local readiness.
- Keeping project-owned execution behind an explicit trust boundary.
- Making onboarding and handoff evidence inspectable.

The small project manifest, `basectl`, `base-wrapper`, activation model, and
declared project commands are the enabling execution contract. Repository,
GitHub, and release conventions are supporting workflow packs.
Environment-manager, IDE, container, Nix/devenv, and AI behavior stays in
adapter or export lanes.

The `trust`, `gh`, and `repo` command domains separate local approval for
manifest-declared project commands, GitHub workflow automation, and shared
repository-baseline management. See the [architecture reference](../docs/architecture.md)
and its focused trust, GitHub, and repository-baseline contracts.

Deterministic means explicit ordering, stable findings or machine-readable
structures, and clear next actions from declared inputs and inspectable local
state. It does not mean hermetic builds or transactional multi-repository
updates.

Base should not become a general tool version manager, automatic directory-based
environment loader, full dotfile manager, generic task runner, or reproducible
package/environment solver. It should also not become a generic repo sync/
fan-out manager or a hosted agent runtime.

## Layer Model

Base keeps clear layer ownership:

- Public launchers live in `bin/` and stay thin.
- Bash owns runtime bootstrap, shell startup, setup/check/doctor orchestration,
  and command dispatch.
- Python owns manifest parsing, structured project discovery, artifact
  decisions, JSON output, and Base's CLI integration. Base supplies its
  consumer policy through `cli/python/base_cli_profile.py`; the reusable
  `base_cli` lifecycle framework is maintained in the standalone
  `basefoundry/base-cli` repository. Base resolves it from an explicit source
  root, a sibling checkout, or the installed `base-cli` distribution.
- Project repositories own application code, tests, service definitions,
  project-specific setup, and product onboarding.
- Persistent local state lives under `~/.base.d`.
- Ephemeral logs, temp files, and caches live under Base's cache root.

The `setup_common.sh` ownership-reduction path is documented in
`docs/setup-common-ownership.md`: reduce Bash ownership by moving project
routing and JSON formatting to Python before considering any new shell
boundary. Do not split `setup_common.sh` into sourced fragments by topic.

## Runtime Entrypoints

`bin/basectl` is the public control-plane command. It derives `BASE_HOME` from
its own path, sources `base_init.sh`, and dispatches to either a Base command,
an explicit Bash script, or an interactive Base runtime shell.

`bin/base-wrapper` selects the interpreter through `--project`. With
`--project base` and a `base_*` package it uses the Base interpreter and the
isolated `python -I` module entrypoint, limiting Base imports to `cli/python`
and the selected `base_cli` provider. Other selections use the selected project
environment and module execution. The provider is resolved by
`lib/base/base_cli_runtime.sh`, not copied into this repository. See
`docs/manifest-command-trust.md` for the isolation boundary and
`docs/python-package-ownership.md` for package responsibilities.

Run-bundle propagation is an internal capability, not user configuration.
`basectl` reuses inherited bundle state only when the physical path is a real
direct child of the active Base cache owner root and the owner, run ID, parent
ID, primary log, and running metadata all agree. Invalid state is scrubbed and
replaced with a fresh bundle, and finalization repeats the validation before
writing metadata or removing temporary data.

Project Python ownership is explicit. A top-level `python:` mapping (including
`python: {}`), a `python-package` artifact, or `test.requirements` requires a
project runtime.
Shell-only manifests use Base's own venv for setup/check/doctor control-plane
work, do not inherit Base bootstrap packages into a project venv, and report
workspace venv state as `not_applicable`. `project.languages` remains taxonomy.
The broader runtime separation remains tracked in #1611.

Manifest-declared test requirements are an explicit project-runtime contract.
`test.requirements` is repository-relative and currently supports direct
package names with optional exact `==` versions. Setup installs the file into
the routed project environment. Static check/doctor inspection validates the
declaration but reports package readiness as unverified without executing the
project runtime. `--verify-project-runtime` explicitly enables that runtime
verification; missing/mismatched installed requirements then produce failures.
Test preflight verifies requirements before running the declared test command.
uv-managed projects keep dependency ownership in `pyproject.toml` and their
lockfile instead of using this requirements-file path.

When Bash needs metadata from `base_projects` or the `base_setup` route action,
it requests the internal versioned `command-protocol` format. Records have
explicit schemas, field names, string/boolean/null types, and hex-framed UTF-8
strings, so tabs, spaces, Unicode, newlines, and control bytes cannot change
field boundaries. Bash validates the full record before use and never falls
back to positional TSV parsing. Human-facing default text output remains
unchanged. The runtime decoder is pure Bash and needs neither `jq` nor a second
Python process; standalone Bash and Zsh completion have narrow readers for the
same `project-list-entry` records, with the Bash reader remaining Bash-3-safe.

## Environment Layers

Base separates shell startup from runtime activation:

1. Dotfile integration makes `basectl` available in Bash/Zsh startup without
   sourcing the full runtime.
2. Base runtime activation establishes Base-owned path variables, OS/host
   metadata, Bash libraries, and command dispatch support.
3. Project activation resolves a project, sets project runtime variables,
   activates the project virtual environment, sources manifest-declared
   activation files, and updates the prompt inside a subshell.

## Activation Model

Project activation uses a Bash runtime shell. `basectl activate <project>`
validates the project, sets project runtime variables, starts Bash with Base's
runtime rcfile, and applies the project environment inside that shell. Exiting
the shell returns to the previous environment, so Base does not need fragile
deactivate logic. `BASE_ACTIVATE_SHELL` may point to another Bash executable,
but not Zsh or another non-Bash shell.

## Tool Boundary Model

Base orchestrates mature tools instead of replacing them:

- Homebrew owns ordinary macOS packages and Brewfiles.
- `mise` owns its configuration model, including tool/runtime management and
  the broader `mise bootstrap` machine/project convergence model. When a Base
  manifest points to a mise config, Base checks mise's config trust and missing
  tools, runs `mise install`, and delegates `mise run`. On Debian-family Linux,
  Base can install a missing mise CLI after `--dry-run` review and `--yes`
  consent under the remote-installer policy. Base does not invoke or interpret
  `mise bootstrap`.
- `mani`, `gita`, `vcs2l`, Android Repo, and `west` own their repository-set
  manifests or registries, materialization or synchronization, status, and
  command fan-out. Base ships no adapter or import for them; any future
  read-only or one-way integration remains proposed and must preserve the
  external tool as the source of truth.
- uv owns Python dependency resolution, lockfiles, and project-local `.venv`
  environments when a manifest declares `python.manager: uv`; individual
  commands can opt into `uv run` with `runner: uv`, and `test.uv_extras`
  carries optional test groups through setup, readiness checks, and execution.
- Base owns the supported Python runtime window for `python.requires_python`
  and uses that declaration when creating Base-managed project virtualenvs.
- IDEs own editor behavior; Base can install apps/extensions/settings
  additively.
- Docker, `just`, Taskfile, Devbox, Nix, and similar tools can be project-level
  substrates when a project chooses them.
- AI agent harnesses own live agent sessions, provider interaction, credentials,
  sandboxing, approvals, collaboration UI, and multi-agent scheduling. Base
  should support them only through provider-neutral context packs, repo-local
  guidance, maintained prompts, current local evidence, the read-only workspace
  agent brief, planned issue-oriented reporting, and explicit opt-in health
  checks. Issue-specific handoff packaging remains open work in #1562.

Adapters should detect relevance, check health, invoke the underlying tool
without hiding it, report failures in Base-native diagnostics, and avoid taking
over the tool's full configuration model. An adapter is not shipped until its
contract is implemented, tested, and documented.
<!-- frozen-summary:end -->

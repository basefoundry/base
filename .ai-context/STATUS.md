# Base Status Context

> **Legacy AI-context transition — 22 December 2026.** This file is a **frozen historical snapshot**, not current product or workflow authority.
> Snapshot source: `12e556c0694a3598052aa71da719a0525771331c`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).
> File-specific canonical routes: [CHANGELOG.md](../CHANGELOG.md), [IMPLEMENTATION-PLAN.md](../docs/governance/IMPLEMENTATION-PLAN.md), [releases](https://github.com/basefoundry/base/releases).

<!-- frozen-summary:start -->
## Historical Release

The source recorded Base `1.10.5` as its current release. The repo-root `VERSION` file is updated
only during release-prep PRs, not on every ordinary PR. `DEVELOPMENT_VERSION`
records the numeric next development line; an untagged source checkout reports
that line with a Git revision and `.dirty` when applicable, while tagged and
packaged installs report the clean published version.

## Current Implemented Areas

The current command surface covers:

- setup and first-mile bootstrap
- targeted first-mile Bash 4.2+ repair through `bootstrap.sh --ensure-bash`
  without cloning Base or running full setup
- checks and doctor diagnostics
- project discovery
- project activation
- declared project test, build, run, and demo commands, including explicit
  `runner: uv` delegation
- advisory check/doctor lint warnings for missing manifest command executables
  and project script paths
- manifest-declared mise trust/missing-tool checks, `mise install`, and
  `mise run` delegation; no `mise bootstrap` integration
- bundled declarative artifact registry for Base-managed built-in artifacts
- explicit uv-managed Python project setup through `python.manager: uv`
- manifest-declared uv test extras carried through setup and `basectl test`
- explicit `repo init --language` profiles with normalized
  `project.languages` metadata and Python uv opt-in
- project Python runtime requirements through `python.requires_python`
- shell-only setup/check/doctor routing through the Base-owned runtime without
  a control-plane-only project venv; `python:`, `python-package` artifacts,
  and `test.requirements` each request project Python ownership
- cleanup, logs, local command history, and privacy-conscious history reports
- local config inspection
- guided project onboarding and read-only workspace onboarding summaries
- read-only workspace agent briefs with stable JSON readiness signals
- repository baseline creation and checks
- GitHub issue, PR, branch, and worktree helpers
- workspace status/check/doctor/onboarding/agent-brief/init/clone/pull/configure flows
- release readiness inspection and guarded GitHub release publishing
- stable v1 JSON envelopes for repo, release, issue-readiness, and stale-branch
  inspection surfaces
- local AI context export bundles
- repo-owned prompt rendering through `basectl prompt`
- documentation entrypoint opening through `basectl docs`
- explicit `ai` prerequisite profile for Codex CLI and Claude Code
- explicit `linux-lab` prerequisite profile for host-side Multipass checks and
  setup
- Ubuntu/Debian runtime checks, diagnostics, and source-checkout validation
- local macOS install-matrix scenario validation with a guarded four-account
  runas contract; real Homebrew/account mutations remain maintainer-run

Recent trust and workspace updates are part of the current implementation:

- repository secret scanning and provider push protection are enforced, with a
  checksum-pinned Gitleaks history scan covering generic patterns
- project-originated IDE mutations require explicit
  `--allow-project-ide-mutations` consent; `--yes` alone does not authorize
  those changes
- `basectl gh branch prune` and `basectl gh worktree prune` verify current-tip
  coverage and PR head identity/merged content before conditional ref deletion;
  `--closed-unmerged` includes only tips covered by a closed PR's recorded head,
  retaining later work and failing conservatively when verification is unavailable;
  grouped reports count a late worktree/ref refusal once as partial and observe
  tracking presence after a rejected remote lease
- `basectl workspace status --format json` includes a top-level aggregate
  status using the existing `error`, `warn`, and `ok` precedence

## Active Development Direction

The active development line is v1.11.0 (`DEVELOPMENT_VERSION`); v1.10.5 remains
the current published release. Release preparation and publication follow
[`docs/release-process.md`](../docs/release-process.md). The v1.10.4 release
completed the prior recovery train; the immutable assetless v1.10.3 recovery
artifact is documented in issue #2530, and the earlier v1.10.1 assetless
publication remains documented in issue #2520. GitHub Issues track future
work on GitHub CLI install/auth polish for Ubuntu, Docker/service artifacts,
broader prompt ergonomics, broader Linux distribution support, and broader
setup policy.

The accepted product position is now a local operating contract for
deterministic readiness and handoff within a project, from a single repository
to a multi-repository workspace. `workspace agent-brief` summarizes local
repository readiness, while onboarding, diagnostics, history reports, and
context exports provide deeper handoff evidence. The issue-oriented artifact in
#1562 remains planned.
No adapter or manifest import is shipped for `mani`, `gita`, `vcs2l`, Android
Repo, or `west`; those integration ideas remain proposals.

The Homebrew bottle and consumer upgrade contract has passed the #526 rehearsal.
Supported macOS installs should continue to use bottled Homebrew packages, with
source builds treated as fallback validation rather than the normal user path.

The cross-repository platform, license, provider, and release-artifact policy is
canonical in `docs/ecosystem-policy.md`. Base's coordinated release matrix is
Ubuntu 24.04 and macOS 14; standalone component support does not expand the
Base support claim, and published tags and assets are immutable.

Recent released work includes:

- Ubuntu/Debian runtime support through `BASE_PLATFORM=linux-debian`,
  platform-aware setup/check/doctor dispatch, source-checkout CI coverage,
  apt-backed setup behind explicit `--dry-run` / `--yes` confirmation, and
  policy-governed uv/mise CLI bootstrap with explicit consent and optional
  managed checksum verification
- targeted `bootstrap.sh --ensure-bash` support for Mac and Ubuntu/Debian Bash
  4.2+ repair before the normal `basectl setup` path can run
- `basectl docs` for opening the GitHub README documentation entrypoint
- standardized `basectl` help, option, logging, and usage-error behavior
- Python-backed CI setup JSON rendering and Project issue-default handling
- release-publish recovery guidance and release title validation
- optional pinned Homebrew installer support for verified bootstrap sources
- shell and completion performance improvements for project-name and Git prompt
  rendering
- redaction hardening for config display and setup command logs
- normalized Bash source guards and explicit `base-test` error handling
- local command-history index with privacy-conscious text, Markdown, and JSON
  report surfaces
- project Python version requirements for Base-managed virtualenv creation
- workspace manifest status/check/doctor reporting, read-only onboarding summaries,
  and explicit init, clone, pull, and configure support
- guarded `basectl release publish`
- release check, plan, and notes commands
- local `.ai-context/` export bundles through `basectl export-context`
- newcomer orientation presentation docs
- ecosystem platform, license, provider, and release-policy contract
- optional project Git remote reachability diagnostics
- explicit `ai` prerequisite profile
- explicit host-scoped `linux-lab` prerequisite profile for Multipass checks
  and setup
- portable project Git workflow guidance from `basectl repo init`
- Homebrew upgrade path preservation for explicit `BASE_HOME` and shell startup
  snippets
- stale readonly `BASE_HOME` recovery guidance after Homebrew upgrades
- Homebrew Command Line Tools staleness warnings in `basectl check`
- Homebrew `basectl update` handoff and package-aware `basectl test base`
- Base `1.0.1` AGPL license cleanup and release artifacts
- explicit uv-managed Python setup and command runner support
- bundled `lib/base/artifact-registry.yaml` support for built-in artifacts
- workspace-aware repo clone, manifest-driven workspace clone, Project intake
  workflow generation, and resilient `basectl gh` command execution
- external `base-bash-libs` consumption for reusable Bash libraries, with Base
  retaining only Bash runtime and version helpers
- documented `base-bash-libs` Homebrew/core readiness as the future standalone
  dependency for a non-conflicting `basefoundry` core formula
- documented that `basectl setup` should stay serial for mutating installers
  until a deterministic setup-plan/preflight layer exists
- issue-backed downstream version-bump automation for published Base ecosystem
  releases, with immutable pin updates and no automatic downstream merging

## Recent Merged Changes

Recent commits on `main` include:

- default AI-context exports saved to checkout-specific Base cache paths
- linked GitHub Project issues moved to `In Progress` by
  `basectl gh issue start`, with a no-linked-item handoff warning
- attached worktree metadata validation before branch/worktree pruning
- public evaluator documentation through `docs/why-base.md`
- AGPL license cleanup and generated-license correction for `basectl repo init`
- Homebrew and source checkout install-path clarification
- uv ecosystem boundary documentation and explicit uv-managed project support
- repo Project metadata handoff and command-specific `basectl repo` help
- shell stdlib dry-run safety fixes from BankBuddy dogfooding
- Homebrew bottle and upgrade-path release process hardening
- external reusable Bash library resolution from `base-bash-libs`
- documented `base-bash-libs` consumption and post-migration contract
- formula-name Homebrew audit guidance for Base and `base-bash-libs`
- setup parallelism evaluation with a conservative setup-plan-first decision
- repository secret scanning, project IDE-mutation consent, closed-unmerged
  branch/worktree cleanup, and aggregate workspace status JSON
- the downstream version-bump workflow and fail-closed `base-demo` pin updater

## Useful Orientation Links

- Product front door: `README.md`
- Documentation map: `docs/README.md`
- Architecture: `docs/architecture.md`
- Execution model: `docs/execution-model.md`
- GitHub workflow: `docs/github-workflow.md`
- Testing: `docs/testing.md`
- Release process: `docs/release-process.md`
- Changelog: `CHANGELOG.md`
<!-- frozen-summary:end -->

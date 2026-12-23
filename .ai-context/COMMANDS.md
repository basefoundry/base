# Base Command Context

> **Legacy AI-context transition — 23 December 2026.** This file is a **frozen historical snapshot**, not current product or workflow authority.
> Snapshot source: `66d5fc532166f43250a233a1dcb59f6ce817877b`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).
> File-specific canonical routes: `basectl --help`, [command-reference.md](../docs/command-reference.md), [execution-model.md](../docs/execution-model.md), [STANDARDS.md](../STANDARDS.md).

<!-- frozen-summary:start -->
`basectl` is the public Base control-plane command. Run `basectl --help` for
the journey-oriented command map. Run `basectl help <nested path>` or append
`--help` to that path for the same leaf-specific usage.

Long options with values use space-separated syntax, such as `--format json`.
Base rejects `--option=value` before command delegation. Arguments after `--`
belong to the delegated project command and may use that command's native
syntax.

`basectl` exposes `-v` as the command-level debug switch. Direct `base_cli`
package standard options such as `--debug`, `--quiet`, `--log-file`,
`--config`, `--environment`, and `--keep-temp` are not public `basectl`
options, except for command-specific Project `--config` options described below.
Pre-runtime diagnostics use `--debug-wrapper`, and
`--utc-wrapper` switches wrapper/runtime log presentation to UTC.
`--verbose-wrapper` remains a deprecated alias for `--debug-wrapper` through
the v1.x compatibility window; new automation should use `--debug-wrapper`.

## Current Public Commands

- `bootstrap.sh` - first-mile installer/repair script used before `basectl`
  may be available. `bootstrap.sh --ensure-bash --dry-run` previews the
  supported Bash 4.2+ repair path, and `bootstrap.sh --ensure-bash --yes`
  applies only that Bash prerequisite: Homebrew `bash` on macOS, or
  `sudo apt-get update` plus `sudo apt-get install -y bash` on Ubuntu/Debian.
  It does not clone Base, install Python, create virtualenvs, install developer
  tools, or run project setup.
- `basectl activate <project>` - start an interactive Base Bash runtime shell
  for a project.
- `basectl setup [project]` - install and bootstrap the local Base CLI
  environment and optional project artifacts. Project `--dry-run` previews run
  through Base's interpreter and work before the project virtualenv exists,
  without creating or recreating that environment.
- `basectl update [project]` - update Base by default, or the named consumer
  project. Current Homebrew updates always reconcile setup; ordinary Git
  updates do so only when the revision changes. Stable Base source checkouts
  can use `--release <tag>`. Release updates refuse ignored/untracked local-path
  collisions before checkout or setup, including ancestor obstacles and local
  descendants under a directory the release replaces. Consult
  `docs/upgrading.md` for version availability,
  older-version fallback, explicit setup, trust, and recovery.
- `basectl uninstall <project>|--all` - preview or remove selected
  Base-managed state; see `docs/uninstall.md` for the removal and retention
  contract.
- `basectl check [project]` - check Base readiness only by default; pass a
  project name or `--manifest` to also check manifest-declared project
  requirements. It does not install or repair prerequisites, modify project
  files, or run project tests. Warning-only results exit successfully, while
  `--format json` provides stable finding IDs for automation.
- `basectl doctor [project]` - diagnose Base or project readiness and explain
  fixes.
- `basectl test [project]` - run a project's declared test command. A
  manifest may declare `test.requirements` as a repository-relative direct
  requirements file (package extras are unsupported); setup installs it.
  Static check/doctor inspection reports package readiness as unverified;
  `--verify-project-runtime` explicitly enables installed-package probes.
  Test preflight checks requirements after manifest-command approval and before
  executing the declared test command.
- `basectl build [project] [target...]` - run declared build targets for the positional, explicit, or nearest project.
- `basectl demo [project]` - run a declared interactive demo script.
- `basectl run [project] <command>` - run a declared command for the positional, explicit, or nearest project.
- `basectl export-context [project]` - export `.ai-context/` as a Markdown or
  Zip bundle for manual upload or copy/paste into AI tools. Defaults to
  `$BASE_CACHE_DIR/base/exports/<checkout-id>/<project>-ai-context.md` (or `.zip`),
  using a stable hash of the canonical project root to isolate same-named checkouts;
  `--output` explicitly selects another destination, including project directories.
  `--print` and `--list-files` do not write a bundle.
- `basectl trust status [project]` - read-only inspection of local trust. With
  no project, show a compact, blocked-first summary of discovered
  command-bearing projects; with a project, show detailed identity and review
  guidance. Workspace selection uses `--workspace`, then `workspace.root`, then
  the parent of `BASE_HOME`.
- Generated onboarding trust commands include the canonical workspace and
  manifest digest; they retain their target when copied to another directory.
- `basectl trust <allow|revoke> <project>` - `allow` records local approval for
  the current manifest command contract on this machine; `revoke` removes local
  approval for that canonical checkout and manifest, covering every approved
  contract revision while preserving other checkouts. `--workspace` resolves
  the project using the same default.
- `basectl prompt <list|name>` - list and render repo-owned Markdown prompts
  for AI-assisted Base workflows. `product-self-review` prints the periodic
  product assessment prompt with current Base metadata, and `--output <path>`
  writes the rendered Markdown; Base does not send the prompt to an AI provider.
- `basectl docs` - open the Base documentation home page on GitHub.
- `bin/base-matrix <validate|run>` - validate and run versioned local macOS
  install-matrix scenarios through the fixed four-account, non-interactive
  runas contract; both commands enforce the published scenario JSON Schema.
  This is maintainer validation tooling, not hosted CI.
- `tools/macos_matrix_admin.sh [--dry-run|--remove]` - preview, apply, or
  remove the one-time macOS account/sudoers preparation required by the local
  matrix; it is intentionally outside ordinary `basectl setup`.
- `basectl projects list` - list Base-managed projects discovered in the
  workspace.
- `basectl workspace <status|check|doctor|onboarding|agent-brief|clone|pull|update|init|configure|setup|test>` -
  inspect workspace status, checks, diagnostics, read-only first-day
  onboarding, and local agent-handoff readiness; explicitly clone expected
  repositories from a manifest; initialize a workspace from a workspace
  configuration repo; explicitly sync a local manifest from a configured
  canonical source; apply repo configuration across a workspace; or run local
  project setup and declared tests across eligible repositories.
  - `workspace status`, `workspace check`, `workspace doctor`,
    `workspace onboarding`, and `workspace agent-brief` support `--format json`;
    `workspace update` also supports stable `--format json` output documented in
    `docs/schemas/workspace-update.json`; `workspace clone`, `workspace pull`,
    `workspace init`, `workspace configure`, and `workspace setup` use text output.
  - Read-only workspace reports enforce the mutation commands' root boundary.
    In-root aliases keep their logical names without duplicate physical-target
    extras. Outside-resolving expected paths are invalid (`BASE-W014` in
    check/doctor), never inspected, and produce repair guidance instead of
    setup/clone/trust commands in onboarding and agent-brief.
  - `workspace check` presents check-oriented readiness messages; `workspace doctor`
    presents actionable findings with stable IDs and fix guidance. Workspace
    check-record persistence is optional: failures are reported per project in
    text and through JSON/YAML `record_warnings` without changing health status
    or exit semantics.
  - `workspace onboarding` summarizes ready, needs-setup, invalid-manifest,
    missing-required, and missing-optional repository state without cloning
    repositories or running setup.
  - `workspace agent-brief` reports baseline, agent-guidance, AI-context,
    environment, and validation evidence for expected and extra Base-managed
    repositories. It is local and read-only; manifest-declared test execution
    stays behind a recommended `basectl test` command. Its schema-versioned JSON
    output follows `docs/schemas/workspace-agent-brief.json`.
  - `workspace clone` mutates repository checkouts only when invoked directly;
    `workspace pull` mutates only the local workspace manifest after validating
    the source; `workspace init` can clone the workspace configuration repo,
    update `~/.base.d/config.yaml`, and materialize manifest repositories;
    init and pull share one local `file://` parser that percent-decodes once,
    accepts empty or `localhost` authority, and rejects remote authorities;
    `workspace update` runs `git pull --ff-only` across selected present
    repositories in manifest order, including the active Base checkout when it
    is the manifest's `base` target. `--repos name[,name...]` selects a
    validated subset, and `--format json` reports the versioned result schema;
    `workspace setup` delegates local project setup serially in manifest order.
  - `workspace configure` previews delegated `repo configure` calls by default;
    `--apply` authorizes changes and prompts unless `--yes` is supplied. `--yes`
    alone is rejected. Applied runs skip missing or non-Base-managed repos,
    continue after per-repo failures, and report configured/skipped/failed counts.
  - `workspace setup --dry-run` previews delegated `basectl setup` calls;
    without `--dry-run`, it skips ineligible repositories, continues after
    per-repo failures, and reports setup/skipped/failed counts. `--yes` forwards
    confirmation to each delegated setup command.
  - `workspace test` runs declared project test commands serially in manifest
    order, dispatching from each exact selected checkout. `--projects name[,name...]`
    prefers repository names, then unambiguous project names; duplicate manifest
    aliases are rejected before execution. Unselected malformed siblings do not
    block a valid selection. `--fail-fast` stops
    after the first failure, and `--format json` emits per-project results and
    passed/failed/skipped counts. Projects without a declared test command are
    skipped.
  - `workspace update --dry-run` previews the ordered Git pull plan; without
    `--dry-run`, it continues after per-repo failures and reports
    updated/unchanged/skipped/blocked/failed counts. Required roots that fail
    read-only preflight are shown as blocked and keep a nonzero exit status;
    actual Git pull errors are counted as failed. Git-registered linked
    worktrees nested under a primary root are excluded from that root's
    untracked-file check, while arbitrary untracked files and real primary-root
    edits still block updates. JSON dry runs perform the same read-only Git
    preflight as apply runs and report planned or blocked results without
    pulling or mutating a checkout.
- `basectl repo <init|clone|check|configure|agent-guidance|installer-template>` -
  create repository baselines, clone GitHub repositories into the configured
  workspace, configure GitHub repository settings, default branch protection,
  the `Base branch naming` ruleset (see
  [Branch Names](../docs/github-workflow.md#branch-names) for its enforcement
  limits), and the trusted issue/category branch policy status, repair missing
  Project intake support files, configure standard GitHub Project metadata,
  replace nonstandard Project layouts from `base-project-template`, seed agent
  guidance, and write
  installer templates. `repo init` defaults new
  repositories to the configured workspace root; use `--path .` for the current
  checkout. Plain `repo init` writes local baseline files without committing or
  pushing them; `repo init --agent-ready` also seeds `AGENTS.md` and `skills.md`;
  `repo check` follows the manifest-declared `./bin/base-test` validation path
  for Base itself while generated repositories retain `tests/validate.sh`;
  `repo check --agent-ready` verifies that baseline-integrated agent guidance
  contract; `repo init --pr --issue <number>` commits baseline changes on a
  canonical issue-backed branch, pushes to `origin`, and opens a PR. Offline
  `--pr --dry-run` previews also require `--category <name>`.
  `repo init --language <csv>` may be repeated for explicit, normalized
  language metadata; selecting `python` adds the explicit
  `python.manager: uv` profile while other initial language values are metadata
  only.
- `basectl <setup|check|doctor> --ci [project]` - run Base setup/check/doctor
  with CI-safe defaults. It does not run project tests or create CI runners/VMs.
  `setup --ci --format json` uses `output` for the compact final status and
  adds `output_lines` on failures for intermediate context. The former
  `basectl ci setup|check|doctor` remains a deprecated compatibility alias for
  the canonical lifecycle command with `--ci`.
- `basectl release <check|plan|notes|publish>` - inspect release readiness,
  print plans/notes, and publish guarded GitHub-side release artifacts. Pass
  `--bom <path>` to `check` or `publish` for the cross-repository compatibility
  gate; `bin/base-release-bom` validates and fingerprints the record.
- `basectl gh <area> <command>` - manage GitHub issues, PRs, branches, repo
  hygiene, and Project metadata using Base conventions.
  - `basectl gh issue create` defaults to category `enhancement` when
    `--category` is omitted and prints that default in command output. Pass
    `--assignee <login>` to assign an issue, or set
    `project.issue_defaults.assignee` in `.github/base-project.yml` for a
    repo-local default. Pass `--no-assignee` to ignore that default for one
    issue. Priority and effort option names follow `project.field_source`:
    unset repositories use Project `P0`–`P3` and Size `T`–`L`; `issue_fields`
    repositories use issue-field Priority (`Urgent`, `High`, `Medium`, `Low`)
    and Effort (`Tiny`, `Small`, `Medium`, `Large`). Project updates must target
    a Project linked to the issue repository unless `--allow-cross-repo` is
    supplied for an intentional cross-repository maintenance operation.
  - `basectl gh issue readiness <number>` checks required implementation issue
    body sections and reports labels and assignees. Pass `--project-owner` and
    `--project-number` with `--repo` to validate fields from the configured
    source for that target repository; without Project coordinates it reports
    a partial result. Both configured modes require Risk tier and distinguish
    a missing organization field from a missing issue value.
  - `basectl gh issue start <number>` resolves issue metadata from an explicit
    `--repo`/`-R` selector, then `GH_REPO`, then the origin remote.
  - `basectl gh auth status` inspects stored GitHub authentication state
    without displaying token values; `basectl gh auth refresh` refreshes the
    stored credential and can request repeatable OAuth scopes.
  - `basectl gh pr create` auto-injects `Fixes #<issue>` from Base branch
    names and fails before PR creation when the prefix disagrees with the
    issue's single category label; pass `--no-fixes` to suppress only that body injection. When
    `base_manifest.yaml` declares `github.pr`, it renders the PR body from
    that project policy.
  - `basectl gh branch prune` previews safe merged-branch cleanup by default;
    deletion requires verified current-tip coverage and same-repository PR
    authority for PR-based cleanup, with corroborated merged content. Remote
    cleanup uses live OIDs and expected-OID leases. `--closed-unmerged` includes
    only tips covered by a closed PR's recorded head; later work remains.
  - `basectl gh worktree prune` previews safe merged-worktree cleanup by
    default; coverage is decided before directory removal and local refs are
    deleted conditionally at their verified OIDs. `--closed-unmerged` includes
    only clean worktrees covered by a closed PR head. Unavailable verification
    retains affected candidates and exits nonzero for both commands. Grouped
    reports count a late worktree/ref refusal once as partial; refused remote
    leases never imply tracking-ref removal.
  - `basectl gh review fetch <number>` creates a detached review worktree in
    the peer `../<repo>-review-worktrees` root by default. An explicit
    `--root` must resolve outside the repository; nested and symlinked nested
    roots are rejected before GitHub or Git mutation. `--refresh` verifies
    metadata ownership, detached clean state and matching HEAD/ref OIDs before
    fetch and repeats those checks immediately before removal, requiring the
    original OIDs; ownership and inspection failures retain existing artifacts.
    After preserving local commits on a branch, return to the recorded head with
    `git -C <worktree> switch --detach <head_sha>` before retrying, or use a new
    `--name`.
    Agents use this command exclusively for review acquisition/refresh: no
    ad-hoc PR refs or scratch-directory worktrees. If the peer root is not
    writable, stop and ask for access or a durable root.
  - `basectl gh review prune [--pr <number>] [--root <path>]` previews owned
    review cleanup. D2 permits attended `--yes` only after a same-session
    preview with identical root/PR scope, for metadata-owned, merged,
    OID-verified checkouts; report removals and exceptions. This excludes
    `--closed-unmerged`, raw Git deletion and unattended cleanup. See the
    [review lifecycle](../docs/github-workflow.md#review-worktrees) for the
    disposal trigger, durable roots and the #2747 cleanup gate.
  - `basectl gh project doctor --project <title> [--config <path>]` - inspect
    Project metadata fields against the resolved Base Project schema, with the
    same config and Legacy guard on the REST fallback. GraphQL also reports an
    enabled Pull request linked to issue workflow as a WORKFLOW finding and
    exits 1. REST prints an INFO skip for that check and preserves its schema
    result. Every Base Project keeps that workflow and Sync with issue status
    off; verify sync in the Project's UI. It also reports standard-view drift
    without changing the schema/workflow exit code; the REST fallback reports
    when the view check is skipped.
  - `basectl gh project views --project <title> [--owner <login>] [--config <path>] [--write] [--recreate --journal <path>]` -
    preview Base's standard Project view changes by default. `--write` creates
    missing views and configured issue fields and updates layout, filter and
    columns in place, applying the full display order with GraphQL after REST
    creation. Grouping or sorting on Created, Updated or Closed is manual UI
    work and never triggers recreation; By Status's Closed descending sort must
    be set in the UI. Doctor compares the live manual value and reports whether
    it matches the spec or needs a UI change. Other grouping, board-column and
    sort drift stays deferred
    unless recreation is requested with a journal; recreation changes the view
    URL and can resume from recorded IDs. Resumed views keep their journaled
    targets throughout that run. Recovery with current-spec differences lists
    recorded/current values and exits 1; follow up with `--write` for
    layout/filter/columns or `--write --recreate --journal <path>` for
    grouping/sort. Later runs use the current spec and can reuse a completed
    journal. Reports skipped columns and manual Roadmap settings.
  - `basectl gh project configure --project <title>` - create or repair the
    standard Project metadata schema; pass `--replace-project` with `--repo`
    to archive and recreate a repo Project whose views are nonstandard; Projects
    that already have standard Base views are left intact.
    Doctor and configure use explicit `--config` first, otherwise discover the
    checkout root's `.github/base-project.yml` only when the effective owner,
    Project title and configure's optional `--repo` all identify the checkout's
    `origin` repository. They print the config or the no-config reason, naming
    mismatched coordinates; no remote config is fetched. Discovery selects
    schema settings only; item defaults still require explicit `--config`.
    Invalid config stops before any Project API call. When the schema includes
    Priority or Size, each command names and preserves its Legacy field when
    the standard field is absent, preventing missing-field reports and duplicate
    creation. Displayed organization issue fields are excluded from Project
    field resolution. A genuine standard field wins before its Legacy field;
    an issue-only standard-name clash is reported by doctor and rejected by
    configure before copy, rename or other writes. Without a clash, neither
    Project name means missing. Readiness and Intake share this Legacy fallback
    in unset mode as well as `project_fields` mode.
    `issue_fields` omits Priority and Size. Configure's preview lists the resolved
    schema and exactly the item defaults its explicit config would apply.
  - `basectl gh project issue set-fields <number>` - add an issue to the
    Project if needed and update its metadata fields. `--no-defaults` writes
    only explicitly passed fields instead of filling omitted field options
    from configured `issue_defaults`. The command rejects
    repository/Project mismatches by default; pass `--allow-cross-repo` only
    when that mismatch is deliberate. `--effort` accepts `Tiny`, `Small`,
    `Medium`, or `Large`; `--size` is the legacy `T`/`S`/`M`/`L` alias.
  - `basectl gh project issue copy-fields` - dry-run or apply the forward or
    reverse Priority/Effort copy between legacy Project fields and issue
    fields. A write requires `--export <path>`, creates the before-state file
    without replacing an existing file, changes only differences, and reads
    values back against the original write expectations. Missing target items,
    target values that are unset or not returned, known mismatches,
    population/source drift and remaining changes cause exit 1. Counts
    distinguish the original and refreshed populations,
    unverifiable field writes, known mismatches and distinct drift items.
    Verification makes no compensating writes; investigate before cutover and
    resume with a new export path after resolving the cause.

Stable read-only inspection JSON uses one schema-versioned envelope across
`repo check`, `release check`, `gh issue readiness`, and `gh branch stale`.
Pass `--format json`; text remains the default. Completed inspections keep
findings in `data` with `error: null`, while controlled usage or upstream
failures use an `error` object. The canonical field contract and exit semantics
are documented in `docs/inspection-json.md`.
- `basectl clean` - preview old completed Base run bundles and component caches;
  it requires `--yes` for deletion, reports and retains active runs, rejects
  symlinked paths below the resolved Base cache root, and never follows them
  during deletion.
- `basectl logs` - list, print, open, or tail recent Base CLI runtime logs.
- `basectl history` - list recent structured Base command runs from the local
  history index, with comma-separated OR filters such as
  `--command check,doctor`, `--format json` for scripts, and `--report` for a
  privacy-conscious Markdown or JSON activity report. Rejected usage
  invocations (status `2`), including an explicitly named nonexistent project,
  leave no persistent run bundle, log, or history row. Failures after command
  usage is accepted remain observable.
- `basectl config <path|show|doctor>` - inspect Base's machine-local user
  config.
- `basectl onboard` - guide a user through the first Base setup checklist.
- `basectl update-profile` - create or update Base-managed Bash/Zsh startup
  snippets.
- `basectl version` - show the installed Base version without provider bootstrap.
  `--all` reports selected Base/base-cli/base-bash-libs identity, paths, Git revision
  and dirty state; `--all --json` emits a v1 inspection envelope. Detailed
  inspection needs Python 3 but tolerates missing providers and the Base venv.
- `basectl help` - show command help.

## Command Implementation Pattern

The umbrella command implementation lives at:

```text
cli/bash/commands/basectl/basectl.sh
```

Umbrella subcommand modules live under:

```text
cli/bash/commands/basectl/subcommands/
```

Bash command modules handle user-facing dispatch and shell/runtime behavior.
When structured project data is needed, Bash delegates through `base-wrapper`
to Python packages under `cli/python/`.

## Python CLI Pattern

Base Python commands use the Base-owned `base_cli_app()` adapter. It passes
`base_cli_profile()` to newer `base_cli.App` releases and preserves the
historical constructor path for older installed releases. The generic framework
adds standard options, logging, temp/cache directories, cleanup hooks, and a
command context; the adapter supplies Base configuration, manifest discovery,
runtime placement, and history policies.

Important Python packages include:

- `base_setup` - setup, checks, doctor, manifest parsing, artifacts, delegates,
  demo resolution, and project health.
- `base_projects` - project discovery, workspace reports, project command
  resolution, test command resolution, and build target resolution.
- `base_config` - local config path/show/doctor behavior.
- `base_logs` - runtime log inspection.
- `base_clean` - runtime cache/log/temp cleanup.
- `base_release` - release check/plan/notes/publish support.
- `base_dev` - prerequisite profile setup/check/doctor/onboard support,
  including dev, sre, ai, and linux-lab.
- `base_export_context` - deterministic local Markdown and Zip exports from a
  project's `.ai-context/` directory. Provider uploads are intentionally out of
  scope.
- `base_prompt` - repo-owned prompt listing and rendering. AI execution and
  provider integration are intentionally out of scope.
- `base_github_projects` - GitHub Project V2 schema inspection, configuration,
  and issue field updates for Base roadmap metadata.

### Project runtime inspection

Project and workspace `check`/`doctor` use static inspection by default. Present
project interpreters and installed-package/tool checks remain unverified until
`--verify-project-runtime` explicitly authorizes executable probes for that
invocation. Workspace status/onboarding remain static. Neither `--yes` nor saved
manifest approval grants runtime verification consent. `test` requires manifest
approval before its requirements preflight. Base-owned Python engines use an
isolated entry point and the Base interpreter, including from an active project
checkout. See `docs/manifest-command-trust.md#runtime-verification-consent`.
<!-- frozen-summary:end -->

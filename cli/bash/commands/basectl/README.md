# `basectl`

Umbrella CLI for Base.

## Purpose

`basectl` is the primary user-facing command for workspace-level Base behavior.

It is invoked through:

```bash
basectl <subcommand> [args...]
```

Long options with values use the space-separated form, for example
`--format json`. The umbrella command rejects `--option=value` before command
delegation. Arguments after a `--` separator belong to the delegated project
command and may use that command's native syntax.

`basectl` exposes `-v` as the public command-level debug switch. Direct
`base_cli` package standard options such as `--debug`, `--quiet`, `--log-file`,
`--config`, `--environment`, and `--keep-temp` are not public `basectl`
options.

The public entrypoint lives at `bin/basectl`. It establishes the Base runtime
for command implementations, then sources this command implementation and calls
`main`.

`basectl` also dispatches direct Base-owned command names by convention when
such command directories exist. Optional utility CLIs such as `caff` and
`sort-in-place` live in `basefoundry/base-platform-tools` instead of Base core.

## Current subcommands

- `activate`
- `setup`
- `check`
- `clean`
- `config`
- `doctor`
- `docs`
- `devcontainer`
- `devenv-report`
- `demo`
- `export-context`
- `gh`
- `history`
- `logs`
- `onboard`
- `prompt`
- `release check/plan/notes/publish`
- `repo init/clone/check/configure/agent-guidance/installer-template`
- `trust status/allow/revoke`
- `test`
- `build`
- `run`
- `update-profile`
- `update`
- `projects list`
- `workspace status/check/doctor/onboarding/agent-brief/clone/pull/update/init/configure/setup`
- `version`
- `help`

## Planned subcommands

- Additional `test` backends beyond manifest commands and `mise run`.

## Notes

- `basectl setup` is the default local bootstrap path.
- `basectl activate <project>` starts a project-specific Bash runtime shell
  with the project virtual environment active and `$PROJECT_ROOT/bin` on `PATH`
  when that directory exists.
- `basectl setup [project]` runs the Bash bootstrap layer first, then invokes the
  Python project setup layer for `base_manifest.yaml` artifacts. The optional
  project argument validates `project.name`.
- `basectl check [project]` verifies the same local requirements without making
  changes and can include project manifest artifacts.
- `basectl setup/check/doctor --ci [project]` runs Base setup, readiness
  checks, and diagnostics with CI-safe defaults and text or JSON output.
  Neither command runs project tests or launches CI runners/VMs.
- `basectl setup/check/doctor --profile <list>` manage opt-in prerequisite
  profiles. `sre` is the first additional built-in profile, and profiles compose
  as comma-separated lists such as `--profile dev,sre`.
- `basectl clean --older-than <age>` previews old completed runtime artifacts from the Base cache root.
- `basectl clean --keep-last <count>` keeps the newest completed run bundles per owner namespace.
- `basectl clean ... --yes` applies the reviewed cleanup plan; active runs are always retained and reported.
- `basectl logs` lists recent Base CLI runtime logs and can print, open, or tail
  the newest matching log file.
- `basectl logs last-failed` prints the latest failed command metadata and a bounded
  redacted log tail, with optional JSON output for local automation.
- `basectl history` lists recent structured Base command runs from the local
  history index and supports table, JSON, privacy-conscious reports, chronological
  ordering, and bounded time-window filters.
- `basectl config path/show/doctor` inspects Base's machine-local user config at `~/.base.d/config.yaml`.
- `basectl trust status [project]` shows detailed trust guidance for one
  project or a compact, blocked-first table for discovered command-bearing
  projects. `basectl trust allow/revoke <project>` manages local approval under
  `~/.base.d/trust/manifest-commands/`.
- `basectl doctor [project]` diagnoses the local Base environment and, when
  provided, project manifest artifacts with suggested fixes.
- `basectl check --format json` and `basectl doctor --format json` preserve
  valid structured output even when no usable Python diagnostics renderer is
  available; the result still carries the blocking finding and recovery hint.
- If a project check cannot save its optional latest-check record, text output
  continues with a concise warning and JSON adds a `record.status: "warn"`
  persistence warning without changing the diagnostic result or exit status.
- `basectl doctor explain <finding-id>` prints local, deterministic guidance
  for selected stable finding IDs, with optional JSON output.
- Base's extracted adapters require a `base-cli` provider that exports
  `base_cli.command_protocol.register_record_schema`. If setup reports an
  incompatible provider, upgrade `base-cli` or set `BASE_CLI_SOURCE_DIR` to a
  compatible source checkout before retrying the command.
- `basectl gh` manages GitHub authentication, issues, pull requests, branch naming, repository
  hygiene, and GitHub Project metadata using Base's opinionated workflow. It
  uses standard GitHub-style issue categories such as `bug`, `enhancement`,
  `documentation`, `ci`, and `security`, and derives branch names from those
  categories. `issue start` and `pr create` require the branch prefix to match
  the issue's single standard category label. `issue start` selects that issue
  repository from `--repo`/`-R`, then `GH_REPO`, then `origin`, moves the linked
  Project item to `In Progress` when available, and verifies that transition
  before printing the worktree handoff. A missing or unlinked Project is
  reported as a warning; `--no-project` intentionally skips the transition.
  Issue creation
  is unassigned by default unless `--assignee` is passed or
  `.github/base-project.yml` sets `project.issue_defaults.assignee`.
  `basectl gh auth status` reports the active credential state without printing
  token values. `basectl gh auth refresh --scope project` explicitly refreshes
  stored credentials and requests the Project scope when needed. Refresh does
  not modify `GH_TOKEN`, `GITHUB_TOKEN`, or their Enterprise variants; when one
  is set, it takes precedence and must be unset or rotated at its source.
  Prefer this command for Base repository GitHub workflows when it supports the
  task.
  `basectl gh watch --repo OWNER/REPO --run ID --sha FULL_SHA` observes CI for
  45 minutes (90 with `--release`). Use `--timeout` to shorten the window.
  Inspect the single JSON handoff on nonzero exit and [verify retry ownership](../../../../docs/github-workflow.md#retry-ownership-and-recovery)
  before considering a retry.
  `basectl gh review fetch <number> --name <slug>` creates a detached,
  namespaced review checkout without a local `pr-*` branch, and
  `basectl gh review prune` previews or removes only verified safe review
  checkouts. Legacy local `pr-*` branches remain a separate one-time cleanup.
- `basectl onboard` guides first-run setup around existing setup, check,
  doctor, profile, and project-discovery primitives. See
  `docs/basectl-onboard.md`.
- `basectl repo init <name>` ensures the standard local repository baseline.
  It is safe to run on an existing checkout: existing files are left alone and
  missing Base-managed files are added. When `--repo <owner/name>` is provided,
  it creates the GitHub repository only if it is missing, then applies the same
  GitHub-side configuration handled by `repo configure`. If it creates the
  remote, it also attaches `origin`, creates an initial commit, and pushes the
  current branch; existing remotes are never implicitly pushed. Without `--path`, it
  creates the repository under `workspace.root` from `~/.base.d/config.yaml`,
  then falls back to the parent directory of `BASE_HOME`. For the current
  checkout, pass the repository name plus `--path .`; use `--pr --issue <number>` on an existing clean
  Git worktree to commit baseline changes on a canonical issue-backed branch,
  push that branch to `origin`, and open a pull request. Offline `--pr --dry-run`
  previews also require `--category <name>`. Use `--agent-ready` when the
  baseline should also include
  `AGENTS.md` and `skills.md`.
  `basectl repo clone <name-or-owner/name>` clones one existing GitHub
  repository into the configured workspace, supports `--owner <owner>` for
  short names, and treats matching existing checkouts as already satisfied.
  `basectl repo check [path]` verifies the local baseline, and
  `basectl repo configure [path]` applies or repairs the GitHub settings,
  labels, default branch protection, the `Base branch naming` ruleset, trusted
  Issue Branch Policy workflow, and standard repo Project setup after the
  baseline exists. Once a default-branch workflow dispatch has produced a recent trusted
  success, its GitHub-Actions-bound PR-head status is required for merges into
  the default branch. By default, the Project title matches the repository name;
  missing Projects are copied from `base-project-template`, linked to the
  repository, and backfilled with
  repository issues. When `.github/base-project.yml` exists, repo-specific
  `Area` and `Initiative` options are added from that file and `issue_defaults`
  are applied to missing Project item field values. `repo init` also seeds a
  Project intake workflow that can add externally-created issues to the
  repo-named Project when `BASE_PROJECT_TOKEN` has Project write access.
  `repo configure` reports when that secret is missing so the workflow does not
  silently fall back to the default Actions token. Use `--no-project` to skip
  Project setup, `--project <title>` to override the
  Project title, or
  `--initiative-option <name>` to seed repository-specific Initiative values.
  Release standardization is opt-in: add `--release` to `repo init` or
  `repo configure` to add a missing generic `release:` contract to
  `base_manifest.yaml` and a missing `docs/release-process.md` guide. Existing
  release declarations and guides are preserved. Use `repo check --release` to
  verify the local contract; pass `--dry-run` to preview the local changes.
  Use `--copy-project-fields-from <title>` during migration to copy missing
  issue item field values from an existing Project before config defaults fill
  remaining blanks in the repo Project. Use `--replace-project` when an
  existing repo Project has nonstandard views; Base archives the old Project,
  recreates it from `base-project-template`, backfills repository issues, and
  preserves missing item field values where possible. Already-standard Projects
  are left intact.
  `basectl repo agent-guidance [path]` seeds optional repo-local agent guidance
  files for existing repos, `basectl repo check [path] --agent-guidance`
  verifies that optional layer for repos that opt in, and
  `basectl repo check [path] --agent-ready` verifies the baseline-integrated
  agent readiness contract. Use `--pr --issue <number>` when generated guidance
  should land through a draft pull request instead of direct file generation;
  add `--category <name>` to offline `--pr --dry-run` previews.
  `basectl repo installer-template [path]` prints or writes the maintained
  project installer starter script. Use `--pr --issue <number>` with a path to
  open the generated installer template as a draft pull request; add
  `--category <name>` to offline `--pr --dry-run` previews.
- `basectl test [project]` runs the project's manifest `test.command` or
  `test.mise` from the project root with Base project environment variables
  exported. A project may declare a repository-local Python requirements file
  as `test.requirements`; Base setup installs it, check/doctor verify it, and
  test refuses to run until the project environment satisfies it. Use
  `basectl test <project> -- <args...>` to pass extra arguments to the
  delegated test command.
- `basectl build [project] [target...]` runs manifest `build.targets` from
  each target's `working_dir`. With no targets, it runs `build.default`
  sequentially. Use `basectl build [project] --list` to inspect targets and
  `--dry-run` to preview commands without running them.
- `basectl run [project] <command>` runs a named command from the project's
  manifest `commands` map with the same project root, environment variables,
  virtual environment, dry-run, and extra-argument contract as `basectl test`.
  `basectl run <project> test` delegates to the top-level manifest `test`
  contract. Use `basectl run [project] --list` to inspect available commands.
  `run`, `build`, `test`, and `demo` prefer `--project`, preserve a registered
  first positional project, then use the nearest manifest. Run/build list JSON
  is available with `--format json`; list and completion paths are read-only.
- `basectl export-context [project]` exports a project's `.ai-context`
  directory for manual AI tool upload or copy/paste. Markdown exports include
  stable file headings and use `INDEX.md` ordering when available. Zip exports
  contain only files from `.ai-context`.
- `basectl devcontainer [project]` previews a generated
  `.devcontainer/devcontainer.json` from the resolved Base manifest. It is
  dry-run by default, supports `--format json`, and writes only with `--write`,
  refusing to replace an existing project-owned Dev Containers file.
- `basectl devenv-report [project]` classifies present manifest fields as
  supported, unsupported, lossy, or project-owned for Nix/devenv planning. It
  does not generate files, install Nix, or invoke Nix.
- `basectl docs` opens the Base documentation home page on GitHub. Use
  `--show-url` to print the URL without opening a browser.
- `basectl prompt list` lists repo-owned Markdown prompts that Base can render
  for AI-assisted workflows. `basectl prompt product-self-review` prints the
  periodic Base product self-review prompt with current Base metadata, or writes
  the rendered Markdown with `--output <path>`. Base renders the prompt only;
  an AI tool performs the review.
- `basectl update-profile` creates, refreshes, or removes managed sections in
  Bash and Zsh dotfiles, backing up existing dotfiles before changes.
- `basectl update [project]` updates Base by default or the named project's Git
  checkout. Git updates run `basectl setup <project>` only when the checkout
  revision changes. For Homebrew-managed Base installs, it upgrades the Base
  formula and reconciles setup against the newly linked executable; if Homebrew
  is run directly, use `brew upgrade --no-ask basefoundry/base/base` and then
  run `basectl setup`. Stable tagged Base source checkouts support
  `basectl update --release <tag>`. See [Upgrade Contract](../../../../docs/upgrading.md)
  for version availability, fallback, and recovery details.
- `basectl projects list` scans `workspace.root` from `~/.base.d/config.yaml`
  when configured, otherwise `$BASE_HOME`'s parent, and prints discovered
  project names and paths. Source checkouts can run this read-only command
  before `basectl setup` when ambient `python3` has Base's bootstrap Python
  dependencies available; otherwise the command prints a targeted setup
  diagnostic.
- `basectl workspace status` reports a read-only workspace summary across
  discovered projects, or across expected repositories when
  `workspace.manifest` is configured or `--manifest <path>` is supplied. When
  `basectl check <project>` or `basectl workspace check` has run, status reports
  the latest recorded project check date from
  `~/.base.d/<project>/checks/last.json`.
- `basectl workspace check` renders check-oriented readiness state across
  discovered projects and records each result for later status reporting.
  `basectl workspace doctor` renders actionable findings with stable finding
  IDs and fix guidance and remains read-only. With a configured
  workspace manifest or `--manifest <path>`, they also report missing expected
  repositories and discovered Base-managed projects outside the manifest.
- `basectl workspace onboarding` reports expected-repository first-day state
  and next actions without cloning or setup.
- `basectl workspace agent-brief` reports expected and extra Base-managed
  repository baseline, agent-guidance, AI-context, environment, and validation
  evidence as read-only text or stable JSON. Environment evidence reports the
  expected executable interpreter file as present but unverified. It does not
  run the recommended setup, repo-check, or validation commands and performs no
  network calls. Its JSON output follows the stable schema in
  `docs/schemas/workspace-agent-brief.json`.
- `basectl workspace clone` materializes missing required repositories from a
  configured or explicit workspace manifest by delegating to `basectl repo clone`.
  Optional repositories are reported but skipped unless `--include-optional` is
  supplied, `--dry-run` previews the delegated clone work, and explicit
  `--manifest <path>` takes precedence over `workspace.manifest`. Interactive
  output uses a repository/action/result table with present, cloned, skipped,
  planned, and failed results plus aggregate counts; successful delegated output
  is suppressed and failure details remain visible. Timestamped delegated Base
  log records are kept out of the normal detail block and remain available in
  debug diagnostics.
- `basectl workspace init <workspace-source>` bootstraps a workspace from a
  workspace configuration repository. The source may be a local path, GitHub URL,
  `owner/repo`, or a short repository name resolved by `--owner <owner>` or
  `github.default_owner`. `--path <path>` controls the configuration repo
  checkout, while `--workspace <path>` controls member repository destinations.
- `basectl workspace pull` explicitly fetches and validates a canonical
  workspace manifest source from `workspace.manifest_source` in
  `~/.base.d/config.yaml`, or from an explicit `--source <url-or-path>`, and
  writes the result to `workspace.manifest` or `--manifest <path>` before the
  next workspace status, check, doctor, or clone operation.
- `basectl workspace update` preflights manifest roots, then runs
  `git pull --ff-only` serially across safe present repositories in manifest
  order. It supports `--dry-run` with the same read-only preflight,
  continues after individual failures, blocks required roots that fail
  preflight, skips missing or unsafe optional repositories with recovery
  guidance, and includes the active `BASE_HOME` checkout when it is the
  manifest's `base` target. Registered linked worktrees nested under a primary
  root are ignored only for that root's untracked-file check. It never stashes,
  resets, switches, or updates linked PR worktrees implicitly.
- `basectl workspace configure` previews the existing `basectl repo configure`
  repair path by default across discovered Base-managed projects, or across
  present Base-managed repositories from a configured or explicit workspace
  manifest. Use `--apply` to authorize changes; it prompts for confirmation
  unless `--yes` is also supplied. `--yes` alone never authorizes changes.
  The command skips missing or non-Base-managed repositories and continues
  after per-repo failures.
- `basectl version` prints the installed Base version from the repo-root `VERSION` file.
- basectl-specific bootstrap subcommands live under `cli/bash/commands/basectl/subcommands/`.
- basectl tests live under `cli/bash/commands/basectl/tests/`.

### Component versions

`basectl version` and `basectl --version` keep the concise, dependency-independent
Base identity. Use `basectl version --all` to inspect Base, base-cli and
base-bash-libs, or `basectl version --all --json` for automation.

The detailed report includes selected provider source, resolved location, version,
Git commit and dirty state (including untracked files), plus the Base Python path
selected by `base-wrapper`, respecting `BASE_SETUP_VENV_DIR`. It uses the same
explicit/sibling/installed provider precedence as runtime startup. Source versions
come from the selected checkout, never a shadowed wheel's metadata. Git identity
is only read at the component root, so an enclosing workspace repository cannot
be mistaken for the component. Packaged Bash releases can use embedded metadata.

These are observed component identities, not release-pinned expectations or a
compatibility verdict. The [release BOM](../../../../docs/release-bom.md) records
the tested release combination; a source override may intentionally differ.
Inspection locates provider files without importing or executing provider code.
Use `basectl check base` for readiness and compatibility checks.

Detailed inspection uses a stdlib-only Python 3 bootstrap diagnostic and remains
available when the Base venv or providers are missing or incompatible. Missing
providers appear as `unavailable`, unreadable identity as `unknown`, and unknown
JSON values as `null`. Partial reports exit 0 with envelope status `warn`; a report
is not a health gate. If no Python 3 interpreter is available, detailed inspection
fails with an actionable error; simple version output still works. No installation
or network access is performed. Paths in the report may contain local usernames.

JSON uses the inspection v1 envelope (`schema_version`, `command: "version"`,
`status`, `data`, `error`). `data.components` contains records with `name`, `source`,
`path`, `version`, `revision`, `dirty`, `status`, and `detail`. `data.python` contains
`path` and `exists` (executable availability, not a health verdict). Consumers must
allow additive fields. Invalid CLI arguments exit 2 and write usage errors to stderr.
The Bash identity reader is also used in the existing check/doctor provider message.

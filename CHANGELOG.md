# Changelog

All notable changes to Base will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
Published Base versions are tracked in the repo-root `VERSION` file. The
numeric next development line is tracked in `DEVELOPMENT_VERSION`.

## [Unreleased]

### Changed

- Check delegation evidence separately for Ready and merge. Live delegation
  stops without verified permissions and revocation. No switch changes.
  Breaking / action required: no.

- Base's root manifest now uses schema v2 with issue self-review disabled.
  All four human approval requirements remain in effect. Other projects
  can keep v1.
  Breaking / action required: yes. Use a reader that supports
  `governance.self_review_enabled` and recheck local manifest command trust.

- Run `basectl gh pr preflight` to check the current branch and owning issue
  before opening a PR. Creation and CI use the same validation rules.
  Breaking / action required: no.

- Manifest schema version 2 supports four optional human approval settings.
  All default to human approval. Existing manifests need no edits.
  Breaking / action required: yes. Before adopting the section, upgrade
  older readers including Base 1.11.0. Review and renew local manifest
  trust after changing a switch. Base has not enabled delegation here.

- Base can check a maintainer-selected prior AI author's review of one
  revised issue after handoff. This requires a scoped selection and a
  separate verdict. PRs and current authors remain excluded from this route.
  Breaking / action required: no.

### Fixed

- Issue start checks use the reviewed self-review setting on main and
  the enabling PR decision. Unrelated release discussion no longer changes
  the review route. Independent review remains the default.
  Breaking / action required: no.

- Issue readiness checks now reject reviewers from the same tool family
  across recorded revisions and report missing legacy selection evidence.
  Breaking / action required: no.

- Directed issue starts no longer ask for terminal confirmation solely
  because a personal Ready event followed v1.12.0 publication but preceded
  the original delegation deadline.
  Breaking / action required: no.

- The source installer fetches the pinned shared Bash libraries before
  setup and can repair a missing checkout without updating Base.
  Breaking / action required: no.
- `basectl setup` stops when it cannot create its virtual environment and
  reports how to repair an existing one with missing or broken pip.
  Breaking / action required: no.

- `basectl doctor --format json` now reports an error when a project or profile
  check cannot run. CI jobs that previously passed because the failure was
  hidden will now fail.
  Breaking / action required: no.

## [1.12.0] - 2026-12-28

### Release process

- The v1.12.0 upgrade changes `base_manifest.yaml`, so an earlier approval to run
  Base's tests from source can stop applying.
  Breaking / action required: yes, for Base contributors. After upgrading, run
  `basectl trust status base`. Review any changes it reports and approve them if
  required before running `basectl test base`. Upgrading does not approve them. See
  [readiness and trust](docs/upgrading.md#readiness-trust-and-recovery).
  Corrected after publication: the v1.12.0 GitHub Release omits this entry.

- Base 1.12.0 selects base-bash-libs 2.3.0, an immutable release. base-cli
  0.5.1, base-demo 0.2.1, base-cli-demo 0.2.0 and base-bash-libs-demo 0.1.2 are
  unchanged under a [1.12.0-only exception](docs/release-train.md#base-1120-legacy-carry-28-december-2026).
  Breaking / action required: no.

- Release preparation now advances `DEVELOPMENT_VERSION` together with `VERSION`.
  See the [version policy](docs/release-process.md#version-policy).
  Breaking / action required: no.

- Base 1.12.0 delivers the foundations of governance Stage 1. Both attended
  pilots remain required before v1.13.0 ships. See the
  [implementation plan](docs/governance/IMPLEMENTATION-PLAN.md).
  Breaking / action required: no.

- Base suspends its minimum bake times through the publication of v1.16.0. Validation
  and review requirements stay the same. See the
  [timing exception](docs/release-stabilization-policy.md#base-timing-exception).
  Breaking / action required: no.

### Added

- Accept repeatable canonical release assets on release check, plan and publish;
  stage before tagging, upload and byte-verify the exact draft asset set before
  immutable publication, and support bounded unchanged-main no-BOM recovery.
  Breaking / action required: no for existing callers; asset input is opt-in.

- `basectl gh branch prune` and `basectl gh worktree prune` accept `--pr` to limit
  cleanup to one verified pull request. Breaking / action required: no.

- Base publishes [versioned reviewer rules and prompts](governance/rules/README.md)
  for attended issue and pull request reviews. Breaking / action required: no.

- Base records durable decisions in [docs/decisions](docs/decisions/README.md).
  Breaking / action required: yes, for Base contributors. Use the template for
  each new durable decision and add it to the index.

- Contributors can [compare generated workflows](docs/testing.md#comparing-generated-workflows)
  with their templates without running submitted code.
  Breaking / action required: no.

- The documentation index maps contributor and agent tasks to their
  [current sources](docs/README.md#contributor-and-agent-map).
  Breaking / action required: no.

- `basectl gh pr protected-paths` checks whether a Base pull request changes a path
  that always needs the maintainer. See the
  [protected paths check](docs/github-workflow.md#protected-paths-check).
  Breaking / action required: no.

- Base's governance rules now define when an agent may set Ready or merge for
  issues that the maintainer names. See the
  [human approval gates](docs/governance/DESIGN.md#147-human-approval-gates).
  Both actions stay with the maintainer until a repository setting changes that,
  except for the issues named in a temporary v1.12.0 decision that ends by
  29 December 2026.
  Breaking / action required: no.

- The release checklist and `basectl prompt product-self-review` now include a
  [post-rollout relevance review](docs/product-assessment.md#post-rollout-relevance-review).
  Breaking / action required: no.

- Check Base issue contracts before review and enforce the
  [start preflight](docs/github-workflow.md#base-issue-preflight) before
  changing Project status. Other repositories keep their previous behavior.
  Breaking / action required: yes. Resolve reported evidence gaps before
  starting Base work. Project bypass flags no longer apply to Base.

- Stability compatibility: added `basectl gh watch`. Existing `gh pr checks` calls need no migration.
- `basectl gh watch` bounds GitHub Actions waits and reports stops without
  cancelling jobs. Retries require separate authorization. Breaking / action required: no.

- `basectl gh review fetch` warns when a pull request changes agent
  configuration or Base cannot verify the comparison. See
  [review precautions](docs/github-workflow.md#agent-configuration-in-review-checkouts).
  Breaking / action required: no.
- Compare supported issue contracts with the shared Python
  [v1 fingerprint](docs/github-workflow.md#issue-fingerprint). Preserve old
  review records and verify continuity before switching versions.
  Breaking / action required: no.

### Changed

- Base [issue starts](docs/github-workflow.md#confirming-the-evidence) no
  longer prompt for eligible personal Ready decisions. Delegated or uncertain
  cases still need attended checks. Both readiness modes work without input.
  Breaking / action required: yes. Inspect with `basectl gh issue readiness`
  and run `basectl gh issue start` only for directed work.

- Base uses one [Planned work form](.github/ISSUE_TEMPLATE/planned_work.yml) and a
  [manual Ready checklist](docs/github-workflow.md#manual-ready-checklist) for
  every planned issue. Breaking / action required: yes, for Base contributors.
  Reporters use the new form. Planners apply the checklist to every planned
  issue, whichever way it was created.

- Base [review rules](docs/github-workflow.md#review-policy) now cover reviewer
  independence after a handoff and issue edits after Ready. Unresolved review
  threads block a merge. Breaking / action required: yes, for Base contributors.
  - Check the full authorship history before assigning a reviewer. A reviewer who
    edits the work directly must hand off the review.
  - Get human approval before editing an issue body from Ready onward.
  - Record the reviewed issue revision and slice on each pull request.
  - Wait for the reviewer to confirm a fix before resolving a thread.

- Base merges are followed by
  [cleanup limited to that pull request](docs/github-workflow.md#cleaning-up-one-pr).
  Breaking / action required: yes, for Base maintainers and agents. Check that
  you have authority for the cleanup, then preview, verify and report it.

- `basectl gh pr create` and GitHub now draft Base pull requests from the same
  template, and its required sections changed.
  Breaking / action required: yes, for Base contributors. Update existing drafts
  and custom automation to the current
  [template](.github/pull_request_template.md), including the
  [conditional sections](base_manifest.yaml) for labels and changed paths.
  Corrected after publication: the v1.12.0 GitHub Release says no action is
  required.

- New Project Status fields start with Backlog and separate planning, approved
  work and review. Existing Projects keep their options.
  Breaking / action required: no.

- `basectl workspace update` traces Git commands and explains why it skipped a
  dirty repository when DEBUG logging is on. Breaking / action required: no.

- Documentation-only pull requests in Base skip unrelated platform and product
  jobs after verification. Breaking / action required: no.

- [First-run troubleshooting](docs/first-run-troubleshooting.md) separates
  commands for an installed Base from commands for a source checkout.
  Breaking / action required: no.

### Fixed

- Fenced Markdown examples in a pull request template no longer count as required
  sections or issue links. Breaking / action required: no.

## [1.11.0] - 2026-12-25

### Release process

- Publish Governance Foundation with the existing released component pins,
  verified artifact inventories and final-candidate platform/BOM evidence.
  Ramesh explicitly waived further independent issue/PR review and the elapsed
  bake for this version only; ordinary rules resume for subsequent releases.
  New companion releases and their uptake remain separately tracked follow-ups.
  Breaking / action required: no.

### Changed

- Reorganize Base documentation into Area designs and canonical guides, shorten
  the FAQ into linked answers, and group the documentation index by reader goal;
  existing paths and anchors remain available. Breaking / action required: no.

- Define Area qualification and vocabulary-change principles for future proposals
  outside #2832. Breaking / action required: no.

- Stop requiring routine updates or no-impact explanations for Base's legacy
  AI-context summaries; keep canonical documentation, live decisions/prompts
  and existing exports. Breaking / action required: no.

- Update the default Project Area options and descriptions; existing Projects
  keep their options and values. Breaking / action required: no.

- Measure checkout-only release tooling, execute existing release-train CLI
  scenarios in-process alongside subprocess checks, and enforce a separate
  checker coverage floor. Document `tools/` as the home for checkout-only
  maintainer scripts for releases, repository policy, and machine preparation;
  Python tools are measured by coverage, while the Bash macOS install-matrix
  preparation script is outside the Python coverage report.
  Breaking / action required: no.
- Correct branch-name enforcement documentation: configuring an active ruleset
  does not prove push-time rejection; the required Issue Branch Policy status
  gates nonconforming PRs merging into the default branch. No runtime behavior
  changes. Breaking / action required: no.
- Explain branch/worktree prune retention with grouped full inventories,
  disjoint totals, partial outcomes and diagnostics at actual waits. Distinguish
  GitHub branch deletion from local tracking-ref removal, including push side
  effects and excluded symbolic/detached entries. Breaking / action required: no.
- Make agents responsible for the owned PR-review lifecycle, durable review
  roots and attended cleanup reporting. Record #2752's reviewed legacy-ref
  evidence and separate maintainer-directed migration gate; S1 deletes no
  legacy refs. Breaking / action required: no.
- Document the GitHub Actions event policy and dispatch fallback required for
  Issue Branch Policy in public repositories. Breaking / action required: yes,
  for public repositories.
- Name the filter and visible-column drift when `basectl gh project views --write`
  updates a standard view in place. Breaking / action required: no.
- Make manual Project-view findings give a complete UI action for date-field
  sorts, groupings and board columns. Breaking / action required: no.

- Group intentionally unverified runtime checks in normal project-check text,
  distinguish static inspection from requested runtime checks, and retain real
  findings. Add grouped DEBUG details under `-v`, preserve manifest targets and
  verification mode in rerun hints, and keep JSON, doctor/workspace output,
  saved evidence and consent unchanged. Breaking / action required: no.

- Create standard Project views with REST-compatible fields, then apply their
  full display-column order through GraphQL and verify it by readback. Report
  grouping or sorting on Created, Updated, and Closed as manual UI settings;
  these settings never trigger view recreation.

- Record the one-PR `Part of` exception for acceptance that needs a merged
  change, link its PR only after merge, and limit the accepted Project-column
  gap to multi-PR issues under DESIGN v1.8 and implementation plan v4.8.
  Document `basectl gh pr create --no-fixes` and the Stage 1 link audits.
  Breaking / action required: no.
- Keep Pull request linked to issue and Sync with issue status off on Base
  Projects under DESIGN v1.7 and implementation plan v4.7. Project doctor
  reports an enabled linked-PR workflow on GraphQL and explicitly skips that
  check on REST fallback. Breaking / action required: yes. Doctor now exits 1
  when the workflow is enabled; turn it off in the Project's Workflows settings.
- Use organization issue fields for Base's own issue Priority and Effort defaults,
  with `Medium` and `Small` as the configured values.
- Save default `basectl export-context` bundles under checkout-specific Base
  cache paths so same-named checkouts do not overwrite one another; explicit
  output paths remain unchanged.
- Move a linked GitHub Project issue to `In Progress` when
  `basectl gh issue start` begins work, and preserve the handoff with a visible
  warning when no Project item is linked.
- Clarify `basectl trust` help for workspace scope and approval actions, and make
  workspace status reasons identify stale approval.
- Make project-less terminal `basectl trust status` output a compact workspace
  table with blocked projects first, short reasons, and an aggregate summary.

### Fixed

- Restore stable source-release updates for tags absent locally. Verify exact
  origin tag identity, refuse unsafe local tags with recovery guidance, and
  make same-tag dry runs preview local reconciliation without origin access.
  Breaking / action required: no.
- Preserve recorded Project-view targets throughout journal recovery. Report
  successful recovery with current-spec differences and exit 1, naming the
  follow-up reconciliation command. Breaking / action required: no.

- Return option-specific usage errors (exit 2) instead of an internal error
  when `basectl history` or `history --report` receives a `--last` window
  reaching before year 0001 or a `--since`/`--until` date that overflows UTC
  conversion. `basectl logs last-failed --lines` above `sys.maxsize - 1`
  is now a usage error before history is read, even when no failure is
  recorded; the no-failure case previously exited 0. Previously accepted
  windows such as `--last 739000d` and `--since 0002-01-01` still work.
  Breaking / action required: no.
- Fail field-copy verification when an attempted write is missing or mismatched
  in readback, or the refreshed population or source values drift. Preserve
  original write expectations and report original/readback item counts,
  unverifiable writes and distinct drift items. Breaking / action required: no.
- Resolve detached-review metadata and the default peer root correctly from
  repository subdirectories, including linked and review worktrees. Refuse
  unresolved metadata paths before fetching or changing review artifacts.
  Breaking / action required: no.
- Prevent source-release upgrades from overwriting ignored local files,
  including ancestor and descendant collisions and filenames with non-ASCII,
  whitespace or glob characters. Preserve unrelated local content and refuse
  before checkout or setup when path inspection fails. Breaking / action
  required: no.

- Preserve post-merge, reused/fork-name and post-close branch tips during branch
  and worktree prune unless coverage is verified. Compare local refs and remote
  leases against the inspected OID; preserve candidates when verification is
  unavailable and report failed or partial outcomes. `--closed-unmerged` covers
  only the recorded closed head and its ancestors. Keep branches reserved by
  rebase/bisect operations, including `rebase --update-refs` and missing checkout
  directories, and preserve existing gone-upstream outcomes.
  Breaking / action required: no.

- Complete `--no-defaults`, `--effort`, `--risk-tier`, `--start-date` and
  `--target-date` for `basectl gh project issue set-fields` in Bash and Zsh,
  and check its completions against its help. Breaking / action required: no.
- Preserve the existing review checkout when `basectl gh review fetch --refresh`
  fails, validating the fetched head before replacement and restoring the old
  checkout after local failures. Breaking / action required: no.
- Show `--no-defaults` in all `set-fields` usage lines and explain how
  configured defaults can replace existing field values in its help.
  Breaking / action required: no.
- Stability compatibility: add the existing `set-fields --no-defaults` flag
  to the Stable command baseline; the flag is additive and needs no migration.
  Breaking / action required: no.

- Retain locally committed review work when refresh ownership or OID checks fail.
  Refuse missing or mismatched ownership metadata, branch-attached checkouts and
  failed inspections before fetching; recheck ownership and original OIDs before
  removal to preserve commits made during fetch. Explain how to save commits and
  detach at the recorded head before retrying. Breaking / action required: no.

- Stability compatibility: re-enroll the existing required workspace-test
  counts.blocked field in the Stable schema baseline after #2709 dropped it;
  the field is unchanged and needs no migration. Breaking / action required: no.
- Report a non-uv project venv's Python major.minor change as `BASE-P050` in
  workspace check and doctor when `--verify-project-runtime` is requested, with
  recreate guidance and dependent pip artifacts left unverified. Preserve static
  non-execution, patch upgrades and uv behavior. Breaking / action required: no.

- Accept working virtual environments after Homebrew Python patch upgrades
  remove the creation-time executable recorded in `pyvenv.cfg`, avoiding
  unnecessary `--recreate-venv` errors in setup, check, and doctor. Require a
  recreate when the running Python major.minor differs from the recorded version.
- Stop project setup with `--recreate-venv` guidance when an existing project
  virtual environment now runs a different Python major.minor than the one
  recorded in its `pyvenv.cfg`, instead of failing in bootstrap with
  `No module named pip`. This also applies when `python.requires_python` is not
  set. Breaking / action required: no.
- Keep displayed organization issue fields separate from Project fields in
  configure, doctor, field copying, set-fields, readiness and both Intake
  transports. Resolve genuine standard fields before Legacy fields, including
  unset-source readiness and Intake, and reject configure clashes before writes.
  Breaking / action required: no.

- Find newly added Project items by ID in Project Intake, avoiding the 1,000-item
  list limit while preserving bounded retries for genuine visibility delays.
- Make `set-fields --risk-tier`, `--start-date`, and `--target-date` set their
  issue fields, and reject unrecognized command-line field keys.
- Resolve `gh project doctor` and `configure` schema config from the checkout
  only when every target coordinate matches its origin repository. Discovered
  config never applies item defaults; explicit `--config` remains required.
  Preserve Legacy priority/size fields without reporting or recreating duplicate
  standard fields, and make configure's dry-run schema and defaults accurate.
- Refuse branch/worktree pruning when attached worktree metadata is invalid,
  reporting the affected path while preserving the local branch for recovery.
- Run activation-source discovery with Base's interpreter while preserving the
  selected project's manifest and activation context.
- Use the same readable blocked-trust explanations in workspace test preflight,
  individual project command diagnostics, and `basectl trust status`.
- Make `basectl workspace test` preflight manifest-command trust across the
  entire selected set before running any project test, and report explicit
  blocked, not-run, start, completion, and dry-run states.
- Stability compatibility: publish workspace-test JSON schema version 2 so
  automation can distinguish trust-blocked and not-run projects from tests
  that actually executed.
- Reconcile pinned Base runtime requirements after Homebrew upgrades even when
  the formula version is unchanged, using the newly linked executable.

### Added

- Add a repository-root `CLAUDE.md` that imports the canonical `AGENTS.md`
  guidance for Claude Code sessions. Breaking / action required: no.
- Stability compatibility: add `basectl gh project views` and its `--write`,
  `--recreate`, and `--journal` options to the Stable command contract. It
  previews Base's four standard views by default; `--write` applies supported
  changes, and recreation requires an append-only journal. Breaking / action
  required: no.
- Stability compatibility: add `basectl gh project doctor --config <path>` to
  the Stable command contract and shell completions. Existing invocations need
  no migration; pass `--config` to select a file explicitly instead of discovery.
- Let eligible repositories use organization issue fields for Priority, Effort,
  Risk tier and dates through `.github/base-project.yml`, and copy values
  between Project and issue fields with `basectl gh project issue copy-fields`.
  The migration is dry-run by default and requires a before-state export for
  writes.
- Stability compatibility: enroll `basectl gh project issue copy-fields` and
  the new configured issue-field options in the Stable command baseline.
- Upgrade clean, detached Base source checkouts to a reviewed later stable tag
  with `basectl update --release <tag>`, including a preview and setup recovery.
- Stability compatibility: enroll the new `basectl gh review fetch` and
  `basectl gh review prune` command contracts, including the migration path
  from ordinary local `pr-*` branches to namespaced detached review refs.

## [1.10.5] - 2026-10-14

### Added

- Add release-train preflight coverage for release preparation, remote
  immutable-release and tag-peel gates, BOM defaults, and malformed manifests.
- Bind the Ecosystem Release BOM Base version to the release-train candidate.

### Fixed

- Make downstream version-bump automation retry transient GitHub API failures,
  use REST mutations, and verify the resulting issue and pull request state.
- Make the finding-ID registry scan ignore stale generated Python bytecode.
- Enforce cross-surface release-version consistency and draft-first publication
  recovery so immutable releases receive their assets before publication.

## [1.10.4] - 2026-10-13

### Fixed

- Published the packaged-install version identity correction as an
  asset-complete recovery release after the v1.10.3 immutable release could
  not receive its BOM assets.
- Retained the regression coverage that prevents an enclosing Git checkout
  from changing the version reported by a packaged Base installation.

## [1.10.3] - 2026-10-13

### Fixed

- Keep packaged Base installs on the published version when the install
  directory is nested inside an unrelated Git checkout, including the
  Homebrew layout.
- Add regression coverage for packaged version identity and the enclosing
  repository case found during the v1.10.2 Homebrew readback.

## [1.10.2] - 2026-10-13

### Added

- Added the repeatable patch-release dogfood sequence to the cross-repository
  release-train playbook, including single-component and all-component pin
  changes.

### Fixed

- Recovered the governed release path after v1.10.1 by publishing immutable
  release BOM assets atomically with the GitHub Release creation flow.
- Aligned the release manifest, BOM workflow defaults, version identity, and
  current-release documentation on Base 1.10.2.

## [1.10.1] - 2026-10-13

### Added

- Added a versioned cross-repository release-train policy, machine-readable
  participant manifest, read-only preflight, and workflow gate for milestone,
  immutable-reference, BOM, and public-readback checks.
- Added the repository-local `base-release-train` Codex skill source with
  explicit mutation and publication boundaries.

### Changed

- Updated the release BOM workflow default to the released `base-demo` v0.2.1
  commit and corrected stale Base context metadata.
- Aligned release-pinned provider, development-line, and native-Windows
  documentation with the current 1.10.1 release, 1.11.0 development line, and
  v1.12.0 Windows target.

## [1.10.0] - 2026-10-10

- PR policy examples now use only labels that Base manages or documents; the
  dead `breaking-change` mapping was removed and governance coverage checks for
  future unknown label triggers.

### Added

- Added `basectl workspace test` for workspace-wide test execution with stable
  machine-readable output for automation.

- Added `basectl uninstall` with verification and safer completion reporting.

- Added repository review-policy configuration and project test-requirements
  declarations with preflight support for uv-managed extras.

- Added `basectl version --all` and `--all --json` to inspect active component
  versions, provider paths, Git revisions, and dirty state even when providers
  or the Base Python environment are unavailable.

### Changed
- CLI help now accepts a trailing bare `help` token on nested commands, and
  project-taking commands expose `--project` so a project named `help` remains
  addressable.

- Security CI now checks tracked Bash sources, managed startup files, and Zsh
  syntax instead of leaving shell startup files outside the blocking coverage.

- Expanded workspace update and checkout validation to reject projects that
  escape the configured root, target the wrong upstream branch, or use an
  ancestor checkout; empty clone/update plans now produce actionable summaries.

- Standardized command option parsing, diagnostics, status rendering, project
  selection, and JSON envelopes across the expanded setup, workspace, history,
  repository, and GitHub command surfaces.

- Clarified the supported platform boundary: the coordinated release baseline
  covers macOS and Ubuntu/Debian, while native Windows and WSL2 guidance is
  explicitly staged or limited rather than presented as universal support.

- Stability compatibility: added the `--test-requirements-sha256` trust approval
  flag to the stable command baseline, with migration guidance for consumers that
  treat the machine-readable baseline as the source of truth.

- Stability compatibility now enrolls every documented Stable command, preserves
  baseline exceptions when regenerating the fixture, and documents the completed
  report and usage-error behavior for `version` in the shared inspection-v1 enum.

- Stability compatibility: publish the workspace test JSON schema and validate
  the command's stable envelope against it.

### Fixed

- Corrected uninstall-all ordering so the Base runtime is removed only after all
  selected project uninstall operations complete.

- Preserved workspace context and report integrity across failed test/demo
  resolution, malformed optional state, duplicate managed repositories, logical
  aliases, and latest-check records; failed record writes are now visible without
  changing project-health semantics.

- Hardened trust and diagnostics boundaries by requiring verified test-requirement
  extras, binding approvals to requirement digests, containing generated exports,
  and redacting credentials and secret parameters from subprocess/workspace
  reports.

- Strengthened release BOM validation for schema, identity, participant evidence,
  platform consistency, canonical artifacts, digest sidecars, and staged assets
  before publication; release-tag failures now have safe local recovery guidance.

- Improved malformed configuration and encoding errors, GitHub Project transport
  recovery, installer checksum verification, and first-mile platform checks so
  failures are reported as actionable domain diagnostics.

### Notes

- The coordinated release baseline covers macOS and Ubuntu/Debian. Native Windows
  and WSL2 guidance is staged or limited rather than presented as universal
  released compatibility; release publication uses the provider pins recorded by
  the release BOM.

## [1.9.0] - 2026-09-08

### Added

- Published the Base-owned v1.9.0 ecosystem compatibility BOM, recording
  immutable Base v1.9.0, `base-cli` 0.4.3, `base-bash-libs` 2.1.0, and
  `base-demo` 0.1.0 pins. Required combinations passed on Ubuntu 24.04 and
  macOS 14, with deterministic `release-bom.json` and `release-bom.sha256`
  release artifacts.

- Stability compatibility: added v1.8.0-provenance contract fixtures and a
  required CI check for stable command flags, JSON shapes, published schemas,
  and doctor/check finding IDs. The accepted v1.9.0 development baseline
  records the pre-existing retirement of `repo init --copyright-holder` and
  the clarified meanings of `BASE-D105` and `BASE-P142`. The gate now probes
  command help from the shipped Bash implementations, compares the accepted
  fixture with v1.8.0 provenance, and rejects placeholder migration entries.

- Published the Stable schema for `basectl workspace agent-brief --format json`
  at `docs/schemas/workspace-agent-brief.json` and added a CI contract test to
  prevent output drift.

- Enforced repository secret scanning and provider push protection, with a
  required checksum-pinned Gitleaks history scan for generic patterns and
  rotate-first maintainer response guidance.

- Added opt-in `--closed-unmerged` cleanup to `basectl gh branch prune` and
  `basectl gh worktree prune`, with explicit PR-state classification and
  retention details for open, closed-unmerged, and no-PR branches.

### Changed

- Made `basectl workspace configure` preview-only unless `--apply` is given,
  and added targeted project selection and stable JSON output to
  `basectl workspace update`, with clearer clone summaries.

- Added a top-level aggregate status to `basectl workspace status --format
  json`, using the existing `error`, `warn`, and `ok` precedence while
  preserving per-project fields.

- Align development dependencies and source-checkout CI workflows with the
  released `base-cli` `0.4.3` provider.

- Documented stable release versus contributor source installation and made
  mutable source checkouts report the next development line with their Git
  revision instead of reusing the latest published version identity.
- Aligned public option parsing with the shared `arg_parse` contract across
  lifecycle, documentation, prompt, update-profile, devcontainer,
  devenv-report, and issue-readiness commands while preserving pass-through
  boundaries, public options, and project validation.
- Relicensed Base prospectively under Apache-2.0 starting with v1.9.0 to reduce
  adoption friction for companies with copyleft-averse license review. Existing
  MIT and AGPL releases retain their original licenses.
- Made `basectl repo init` generate Apache-2.0 licenses by default for new
  repositories.
- Documented the deliberate mutable Homebrew installer default, its runtime
  disclosure, and the paired URL/SHA-256 override path for managed environments.
- Added explicit project-originated IDE mutation consent through
  `--allow-project-ide-mutations`, with complete app, extension, and user-setting
  plans in setup dry-run output; `--yes` does not grant this consent.
- Documented and exposed the manifest-only command-trust scope, including
  warnings that referenced scripts and Git state are not independently bound
  to approval.

### Fixed

- Contained mutating workspace commands within the configured workspace root,
  kept AI-context exports within project files, and redacted credentials and
  secret parameters from workspace repository and manifest-source diagnostics.

- Preserved inherited run-bundle and history ownership when delegated child
  commands finish, so child commands no longer mutate parent metadata.

- Validated release commit provenance before publication and added safe recovery
  when a tag push fails after local tag creation.

- Workspace init and pull now share one local `file://` parser that decodes
  spaces, Unicode, and literal percent signs exactly once while rejecting
  malformed encodings and remote authorities.

- Workspace checks now surface each failed latest-check record write, including
  stable JSON/YAML warnings, while preserving project-health exit semantics and
  successful records from the same run.

- Prevented rejected `basectl` usage invocations from retaining run bundles,
  logs, or history rows; an explicitly named nonexistent `basectl test` project
  now returns usage status `2`, while accepted-command failures remain
  observable and inherited parent bundles remain untouched.
- Batched branch and worktree GitHub PR-state verification through one
  paginated REST read per prune invocation, avoiding one GraphQL query per
  branch and failing the scan closed when that read is unavailable.
- Suppressed the redundant `BASE-P142` `pyproject.toml` dependency warning for
  projects that explicitly delegate Python dependency synchronization to uv.

## [1.8.0] - 2026-08-15

### Added

- Restored the deprecated `basectl ci setup|check|doctor` and
  `--verbose-wrapper` compatibility aliases for the v1.x contract; new
  automation should use the canonical `--ci` and `--debug-wrapper` forms.

### Changed

- Align the published Base CLI provider used by development dependencies and
  CI checkout workflows with `base-cli` `0.4.2`.

- Treat GitHub's unsupported `branch_name_pattern` response as a capability
  warning during `basectl repo configure`, preserving the issue-branch policy
  workflow fallback instead of failing the whole repository configuration.
- Updated Base CI and source-checkout contract coverage to consume the
  published `base-bash-libs` v2.0.0 GA release commit.
- Refined basectl logs with comma-separated --command filters, the
  --latest path action, and the explicit last-failed report command.
- Clarified basectl logs action conflicts and help for --latest, --tail, and
  --open.

### Fixed

- Aligned Base's self-repository baseline checks and workspace agent brief with
  `base_manifest.yaml`'s `./bin/base-test` validation contract while retaining
  `tests/validate.sh` for generated repositories.

- Preserved `basectl check` diagnostics and exit status when the optional
  latest-check record cannot be written, with stable JSON and text warnings.

- Separated `basectl workspace check`'s readiness renderer from
  `basectl workspace doctor`'s actionable finding renderer while preserving the
  shared read-only workspace checks and JSON diagnostic shape.

- Continue `basectl onboard` through project discovery and manifest trust
  status when `basectl doctor` reports remaining findings.
- Kept helper-backed Bash defaults and runtime prompts shell-local so child
  shells no longer report missing prompt helper functions.
- Corrected Bash startup's readonly `BASE_HOME` detection to inspect only
  variable attributes, allowing refreshed profile snippets to replace writable
  Homebrew paths while keeping genuine mismatch recovery diagnostics specific.
- Prevented `basectl activate` from reusing a virtual environment override owned
  by a different active project.
- Unified human-readable `basectl doctor` output across Base and project
  findings, including shared status styling and removal of redundant headings.
- Tightened `basectl doctor` text spacing, aligned fix continuations, and
  rendered final summaries as INFO logs.
- Made `basectl history --command` accept comma-separated command filters with
  the same normalization and validation as `basectl logs --command`.
- Preserved complete `basectl history` log paths, including filenames, in
  interactive terminal tables.
- Replaced the generic setup-only summary after failed checks with guidance to
  follow each finding's fix and rerun the check; activation-backed environment
  checks now mention project activation.
- Kept `basectl history` and `basectl logs` terminal tables aligned when command,
  project, or run-ID values exceed their compact minimum widths.
- Render blocking `basectl check` findings, remediation lines, and failure
  summaries as `ERROR` in text output while preserving `WARN` for non-blocking
  findings.
- Finalized `basectl activate` run bundles and history after the runtime shell
  exits, while isolating commands entered in the shell from the activation run
  context.
- Show the names and retention reasons for ordinary unmerged branches during
  local and GitHub remote branch pruning.
- Reported GitHub merge-verification failures separately from unmerged branches
  during branch and worktree pruning, while retaining every unverified cleanup
  candidate and returning a nonzero status for incomplete prune scans.
- Consolidated each public invocation into one run ID, one `run.json`, and one
  `logs/primary.log`; delegated Bash/Python phases now share the DEBUG-level
  diagnostic stream and produce one history row. Legacy internal logs and
  history rows are ignored by discovery and reporting.
- Restored local-time defaults for interactive Python CLI logs so Bash and
  Python output from one local run share a clock. `--utc-wrapper` remains the
  explicit UTC mode, while persisted history, run metadata, and run IDs remain
  canonical UTC; updated the cache, observability, and Base CLI documentation.

## [1.7.0] - 2026-07-17

### Added

- Added stable, versioned `--format json` inspection envelopes for `basectl
  repo check`, `basectl release check`, `basectl gh issue readiness`, and
  `basectl gh branch stale`, including structured findings and controlled
  usage or upstream failures without changing text defaults or exit policy.
- Added consistent explicit, positional, and nearest-manifest project selection
  to `basectl run`, `build`, `test`, and `demo`; run/build now expose stable
  read-only JSON lists and Bash/Zsh complete manifest command and target names.
- Added `basectl workspace agent-brief` to report local repository baseline,
  agent-guidance, AI-context, environment, and validation evidence for a workspace
  handoff as read-only text or stable JSON.
- Added `--ci` mode to `basectl setup`, `basectl check`, and `basectl doctor`
  as the preferred CI-safe command surface while keeping `basectl ci` as a
  compatibility alias.
- Added `bootstrap.sh --ensure-bash` to verify or install only the Bash 4.2+
  prerequisite on macOS and Ubuntu/Debian before the full Base setup path is
  available.
- Added `basectl workspace onboarding` to summarize first-day repository
  readiness, missing clone actions, and project setup/check/test commands from
  a workspace manifest without mutating repositories.
- Added `basectl devcontainer` to preview or write `.devcontainer/devcontainer.json`
  from Base project manifests, with JSON output that reports supported,
  unsupported, and ambiguous manifest fields.
- Added `basectl devenv-report` to classify Base manifest fields as supported,
  unsupported, lossy, or project-owned for Nix/devenv adoption planning without
  generating files or requiring Nix.
- Added `basectl history --report` to generate local Markdown or JSON activity
  summaries from recent command history and log metadata without dumping raw
  logs or uploading telemetry.
- Added a bounded `copilot-setup-steps` workflow and documentation for optional
  GitHub Copilot cloud-agent setup without changing normal local development or
  CI behavior.
- Added `basectl repo init --agent-ready` to seed `AGENTS.md` and `skills.md`
  alongside the standard repo baseline.
- Added `basectl repo check --agent-ready` to verify the agent-ready repo
  guidance contract without changing default baseline checks.
- Added `basectl gh issue readiness` to check issue body sections, labels,
  assignees, and optional GitHub Project fields before assigning agentic
  implementation work.
- Added explicit, repeatable `basectl repo init --language <csv>` profiles that
  record normalized `project.languages` metadata and opt Python baselines into
  `python.manager: uv`.
- Added shared issue-backed branch validation to `basectl gh pr create` and an
  active GitHub ruleset that rejects noncanonical non-default branch names.
- Added a trusted Issue Branch Policy workflow and required PR-head status that
  verify the branch prefix matches the referenced issue's single category
  label, including for raw Git and third-party AI tools. The workflow rejects
  impossible dates, aggregates open pull requests sharing a commit, queues
  head-SHA-serialized default-branch revalidation after issue relabeling or
  synchronization, and binds enforcement to the GitHub Actions integration.

### Changed

- Required Base runtime startup to use the corrected 1.x `base-bash-libs`
  release line at version 1.3.0 or newer, with clear rejection of stale or
  incompatible library checkouts.
- Updated Base CI to consume the published `base-bash-libs` v1.3.0 release
  commit.

- Migrated generic Git branch, worktree, upstream, merge, remote, and default
  branch consumers to canonical `git_*` helpers and synchronized CI with the
  merged `base-bash-libs` implementation.

- Migrated generic branch, worktree, default-branch, upstream, merge, and
  remote inspection consumers to the canonical `git_*` APIs from
  `base-bash-libs`, leaving `base_gh_*` as the command-facing wrapper layer.
- Registered every Python-owned remote shell installer in one policy and added
  paired URL/SHA-256 overrides for verified uv and mise bootstrap on
  Debian-family Linux, while explicitly disclosing unverified mutable defaults.
- Clarified CI-safe setup/readiness/diagnostics help and docs so `--ci` mode is
  not confused with running tests, launching GitHub Actions, or creating
  Ubuntu/Multipass VMs.
- Changed Base-owned `repo init`, `repo agent-guidance`, and `repo
  installer-template` pull request flows to require an issue number and create
  canonical issue-backed branches.
- Changed `basectl gh issue start` and `basectl gh pr create` to fail closed for
  missing, ambiguous, inaccessible, or mismatched issue category metadata, and
  aligned `issue start` repository selection with explicit `--repo`/`-R`,
  `GH_REPO`, then `origin` precedence.

### Fixed

- Aligned `basectl` leaf help, exact-command argument errors, and Bash/Zsh
  completions, including scoped release options and GitHub Project flags, while
  grouping root help around the first-run and daily project journeys.
- Stopped shell-only project setup, check, doctor, workspace status, and
  onboarding from requiring a project virtual environment solely to host
  Base's own Python control-plane dependencies. Manifests that explicitly
  declare `python:` or a `python-package` artifact keep the existing project
  Python environment behavior.
- Made `basectl onboard --yes` reach unattended setup consent and added a
  read-only, workspace-wide manifest trust review step that never grants trust
  automatically or prompts for metadata-only manifests.
- Made the legacy `basectl ci setup|check|doctor` compatibility syntax pass
  arguments directly to the canonical lifecycle parsers, restoring option,
  help, validation, and exit-code parity.
- Required explicit relative or absolute paths for Base runtime scripts so a
  same-named file in the current directory cannot shadow a `basectl` control
  command.
- Reported `basectl setup`, `check`, and `doctor` runtime chain diagnostics up
  front and rejected x86_64 Base virtual environments under Apple Silicon
  Homebrew before profile setup reaches later `brew install` steps.
- Hardened Ubuntu GitHub Actions package installs against hosted-runner
  third-party apt source failures before Base test jobs install their tools.

## [1.6.1] - 2026-07-04

### Added

- Added `basectl trust status|allow|revoke` to inspect and manage local
  manifest-command approval records under Base-managed state.
- Enforced manifest-command trust before `basectl test`, `run`, `build`,
  `demo`, and `activate` execute project-owned manifest code, while preserving
  dry-run and list inspection paths before approval.

### Changed

- Surfaced pinned Homebrew installer variables in the default first-mile
  bootstrap path so security-conscious users can choose a verified installer
  before running the mutable official Homebrew installer.
- Reused the external `base-bash-libs` GitHub CLI helpers in `basectl gh` and
  `basectl repo`, and updated the pinned CI dependency to the helper-library
  commit that provides them.
- Reused `base-bash-libs` temp-file cleanup helpers in post-bootstrap Bash
  commands that create pull request bodies, CI capture files, setup probes, and
  profile comparison files.
- Reused `base-bash-libs` argument and string helpers in focused Bash
  subcommands, including export-context option parsing, CSV joins, and setup
  profile splitting.

### Fixed

- Clarified `basectl repo init` help and docs so current-checkout usage,
  GitHub setup, local commits, pushes, and the `--pr` workflow are no longer
  conflated.

## [1.6.0] - 2026-07-04

### Added

- Added an explicit `linux-lab` prerequisite profile that checks and installs
  Multipass via Homebrew cask for local Ubuntu lab VMs without creating VM
  instances during Base setup.

### Changed

- Bound Base CI source-checkout jobs to the published `base-bash-libs` v1.1.0
  release commit.

### Fixed

- Stopped `basectl` from continuing under Rosetta when it resolves native
  Apple Silicon Homebrew at `/opt/homebrew`, so setup fails early with Bash
  recovery guidance instead of breaking during a later `brew install`.
- Replaced stray shell `run` calls in setup's virtualenv and apt install paths
  with direct command execution so spawned `basectl setup` runs do not depend on
  a test-harness helper.
- Stopped default project checks from failing Ubuntu/Linux acceptance solely
  because manifest-declared IDE extension CLIs such as `code` are not on `PATH`;
  IDE extension diagnostics now run with the developer profile.
- Made the `tool:bats-core` project artifact platform-aware on Ubuntu/Debian,
  mapping it to the system `bats` package instead of planning a Homebrew
  `brew install bats-core` command.
- Preflighted `mise` trust before `basectl setup` runs `mise install`, so
  untrusted project configs fail with a Base recovery message instead of raw
  lower-level `mise install` output.
- Bootstrapped `mise` during Ubuntu/Debian project setup when a manifest
  declares a project-owned mise config, while keeping the mutation guarded by
  `--dry-run` review and `--yes`.
- Bootstrapped `uv` during Ubuntu/Debian project setup when a manifest
  explicitly opts into `python.manager: uv` or `runner: uv`, while keeping the
  mutation guarded by `--dry-run` review and `--yes`.
- Allowed repeated Ubuntu/Debian `basectl setup` runs without `--yes` when all
  apt prerequisites are already installed, while still requiring `--yes` before
  Base mutates apt-managed system packages.
- Made `basectl setup --profile dev`, `check --profile dev`, and
  `doctor --profile dev` use apt-backed BATS, GitHub CLI, and ShellCheck
  handling on Ubuntu/Debian instead of requiring Homebrew.
- Made explicit project setup/check routing ignore active-project virtualenv
  overrides from a different shell project, so commands such as
  `basectl setup base-demo` cannot accidentally reuse the `base` venv.
- Made project Brewfile delegates platform-aware: macOS still runs Homebrew
  `brew bundle`, while Ubuntu/Debian skips Brewfile setup/check as a warning so
  uv-managed projects can proceed through `uv sync`.

## [1.5.0] - 2026-07-02

### Added

- Added `BASE_PLATFORM` runtime metadata so Linux distribution-family support
  can be represented without overloading the coarse `BASE_OS=linux` contract.
- Added Ubuntu/Debian source-checkout CI validation and documented the
  accepted Ubuntu 24.04 ARM64 Parallels validation path.
- Added Linux-aware `basectl check` and `basectl doctor` prerequisite
  diagnostics for Python venv support, Git, GitHub CLI, BATS, ShellCheck, jq,
  and Go on Ubuntu/Debian.

### Changed

- Centralized setup/check platform dispatch so macOS, Ubuntu/Debian, unknown
  Linux, and unsupported platforms are routed through explicit platform-policy
  helpers instead of scattered command conditionals.
- Changed Ubuntu/Debian setup behavior to fail conservatively with manual
  prerequisite guidance until full apt-backed bootstrap support is implemented.
- Updated compatibility, Linux-support, IDE-boundary, and forge-boundary docs
  to reflect Ubuntu/Debian runtime support and the remaining non-goals.

### Fixed

- Scrubbed activate override variables in the source-checkout test harness so
  local shell state does not leak into BATS validation on Ubuntu or macOS.

## [1.4.0] - 2026-07-01

### Added

- Added a contract registry and contract check runner, then wired those checks
  into the default local and CI validation path.
- Broadened CI coverage for high-level workflows, supported Python minors,
  macOS shell surfaces, Project Intake behavior, and safe portions of macOS
  install validation.

### Changed

- Consolidated shared command helpers for project execution, GitHub repository
  parsing, workspace clone handling, command history, and log display.
- Reduced subprocess usage in shell prompts, GitHub helpers, update-profile
  newline checks, setup profile normalization, and timestamp formatting.
- Continued splitting large Python command surfaces into focused modules while
  adopting shared `ExitCode` handling across production engines.

### Fixed

- Made `basectl check` warn when Homebrew reports installed Xcode Command Line
  Tools are outdated or incomplete, matching the existing `basectl doctor`
  finding while keeping the check non-blocking.
- Fixed `basectl export-context --format zip --output <directory>` so directory
  outputs resolve to the default archive filename instead of leaking filesystem
  exceptions.
- Fixed redirected-stdin prompt handling for onboarding and the self-demo, and
  made BATS reusable-library fixture resolution portable across source
  checkouts.
- Replaced remaining runtime `assert` guards and implicit failures in Python
  paths with explicit runtime errors, exit codes, or documented policies.
- Added timeouts to subprocess-heavy release, workspace, setup, Project Intake,
  and diagnostic paths so failures stay bounded.
- Aligned setup, doctor, and Python-backed subcommand output streams with the
  documented stdout/stderr contract.

### Security

- Pinned GitHub Actions and the `base-bash-libs` CI dependency, declared
  minimal workflow permissions, and hardened generated repository workflows
  against drift from Base CI policy.
- Added project installer template integrity verification and surfaced skipped
  checksum verification clearly.
- Avoided shell-interpolated AI installer URLs and rejected or warned on
  cleartext HTTP workspace repository URLs.
- Created Python CLI log files with restrictive permissions atomically.

### Documentation

- Refreshed command reference, architecture, execution model, bootstrap,
  contributor setup, GitHub workflow, Project metadata, doctor findings,
  observability, and Linux-support posture documentation to match the shipped
  command surface.
- Documented the future `base_cli` extraction boundary, production
  `AssertionError` policy, CI setup JSON stderr replay contract, and intentional
  blocking behavior in `basectl logs`.

## [1.3.0] - 2026-06-28

### Added

- Added `basectl docs` as a convenience shortcut to open the Base GitHub README
  documentation entrypoint, with `--show-url` for non-browser contexts.
- Added CI setup JSON rendering and a documented CI supply-chain hardening
  policy for Base-managed bootstrap paths.
- Added project Python runtime diagnostics and release title placeholder
  validation.
- Added optional pinned Homebrew installer support for first-mile bootstrap
  environments that need a verified installer source.
- Added direct coverage for Base command helpers, source guards, completions,
  bootstrap, install, and command-dispatch lifecycle behavior.

### Changed

- Standardized the `basectl` public command lifecycle around space-separated
  long options, compact usage errors, consistent help routing, and explicit
  command-level logging options.
- Routed Python command packages through the shared `base_cli` lifecycle and
  moved project command metadata, CI JSON rendering, and GitHub Project issue
  defaults into Python-backed helpers.
- Improved shell and completion performance by caching project-name completion
  results, reducing Git prompt subprocess work, and reducing setup/profile
  subprocess use.
- Split repository helper ownership into focused `repo installer-template` and
  `repo agent-guidance` modules, and centralized project command execution
  helpers for `test`, `build`, `run`, and `demo`.
- Hardened GitHub and Homebrew workflow handling with structured Homebrew trust
  parsing, bounded GitHub authentication diagnostics, release-publish recovery
  guidance, and portable GitHub Bash helper documentation.
- Improved Base maintainability by normalizing Bash source guards, making the
  Base home verification contract explicit, enforcing Python future annotation
  standards, and using explicit error handling in `base-test`.

### Fixed

- Fixed nested and top-level completion parity gaps across Bash and Zsh.
- Fixed inherited `basectl update` source-guard state so repeated sourced
  command execution does not leak between invocations.
- Fixed interactive prompt handling so redirected stdin does not block
  onboarding and self-demo prompts from reading the terminal.
- Fixed diagnostic probe duplication and bounded subprocess probes for Base
  diagnostics.
- Fixed sensitive value exposure in `basectl config show` and setup command
  argument logging.
- Fixed `base_cli` history records to use the effective argv for displayed
  command history.

## [1.2.0] - 2026-06-24

### Added

- Added `basectl workspace init` to clone a workspace repository, read its
  workspace configuration, and clone the repositories declared by that
  workspace.
- Added `basectl prompt list` and `basectl prompt product-self-review` to render
  repo-owned Markdown prompts for periodic AI-assisted Base workflow reviews.
- Added a local command-history index for Python-backed Base command runs.
- Added manifest-declared PR policy support for Base-managed GitHub PR helpers.
- Added project Python version requirements and declarative artifact registry
  support for Base-managed artifacts.

### Changed

- Added `ctx.workspace_root` to `base_cli.Context` so workspace-aware commands
  can use the configured workspace root without reaching through user config.
- Improved `basectl repo clone`, `repo check`, `repo configure`, and
  `gh issue create|start` diagnostics so repository workflow failures include
  clearer update, chmod, origin, Project-field, and worktree-command guidance.
- Made `basectl repo configure` warn when Homebrew reports the local GitHub CLI
  package is outdated, pointing users to `basectl setup --profile dev`.
- Made lifecycle command usage errors compact and consistent, returning exit
  code `2` for `setup`, `check`, `doctor`, `onboard`, and `update-profile`.
- Made idempotent `basectl setup` reconciliation quieter when no action is
  required.
- Added `base_cli.testing.invoke(..., manifest={...})` for project-aware tests
  that need a fixture `base_manifest.yaml`.
- Added optional stream and formatter overrides to `base_cli.configure_logger`
  for tests and CI wrappers that need to capture or reshape user-facing logs.
- Added `base_cli.App(help=...)` support for subcommand group help text.
- Added standard `--quiet` / `-q` support to `base_cli.App` to suppress INFO
  output on the user-facing stream while preserving warnings, errors, and
  persistent DEBUG log detail.
- Documented the `base-bash-libs` Homebrew/core readiness path, including the
  formula-name audit command and future `basefoundry` dependency plan.
- Documented the `basectl setup` parallelism evaluation and the decision to
  keep mutating setup serial until a setup-plan/preflight layer exists.
- Corrected 1.1.0 documentation status, source-checkout `base-bash-libs`
  prerequisites, future-design banners, and CI bootstrap package guidance.

### Fixed

- Fixed `basectl prompt -v <name>` so the verbose flag no longer counts as a
  second prompt argument.
- Added actionable recovery guidance when `basectl update-profile` detects a
  runtime `BASE_HOME` mismatch.
- Fixed workspace reports for uv-managed project virtual environments and
  broken project virtualenv detection.
- Fixed project `--recreate-venv` repair and fail-fast runtime directory
  handling for check diagnostics.
- Allowed standard `base_cli.App` options such as `--debug` and
  `--environment` before subcommand names.
- Made `base_cli.option(..., dry_run=True)` reject duplicate dry-run markers on
  the same command function.
- Made default `base_cli.App(max_log_files=...)` log retention prune by
  timestamp-prefixed run-id filename instead of filesystem modification time.

## [1.1.0] - 2026-06-21

### Changed

- Suppressed pip self-upgrade notices during Base-managed pip installs so
  setup output stays focused on Base actions and real install failures.
- Made live workflow docs and installer examples main-ready, using default-branch
  URLs for raw GitHub install scripts and `main` for contributor branch
  examples.
- Documented the boundary for optional personal shell defaults such as color
  aliases, navigation shortcuts, signing helpers, and strict shell modes.
- Improved opt-in Bash and Zsh completion ergonomics for interactive shell
  defaults.
- Added conservative pager and terminal usability behavior to opt-in shell
  defaults.
- Enriched opt-in shell history defaults for `basectl update-profile --defaults`.
- Made Homebrew-managed `version: latest` profile and project artifacts report
  outdated installed packages during `check`/`doctor` and upgrade them during
  `setup`.
- Renamed the Base-managed GitHub Project metadata schema from `base-roadmap`
  to `base-project`.
- Made `basectl repo configure` report missing `BASE_PROJECT_TOKEN` Project
  intake secrets and improved generated workflow diagnostics when the Actions
  token cannot see repo Projects.
- Made Homebrew-managed `basectl update` preflight tap trust before upgrading
  Base when Homebrew requires trust for the tap-owned `base-bash-libs`
  dependency.
- Removed Base's bundled reusable Bash `std`, `file`, and `git` libraries;
  Base now requires external `base-bash-libs` through an explicit override,
  sibling checkout, or Homebrew package.

### Fixed

- Made Homebrew artifact dry-run tests independent of the developer machine's
  installed or outdated Homebrew formulae.

## [1.0.5] - 2026-06-18

### Added

- Added `BASE_BASH_LIBS_SOURCE` and `BASE-D007` diagnostics so `basectl check`
  and `basectl doctor` report whether Base is using external reusable Bash
  libraries or the bundled fallback.
- Added BATS coverage proving Base can bootstrap from external
  `base-bash-libs` when bundled reusable Bash library directories are absent.

### Changed

- Documented Homebrew tap trust for Base and standalone `base-bash-libs`
  installs, and updated direct Base upgrade examples to use
  `brew upgrade --no-ask basefoundry/base/base`.

### Fixed

- Fixed Bash library readiness BATS assertions so they pass both with a sibling
  `base-bash-libs` checkout and with bundled fallback.

## [1.0.4] - 2026-06-17

### Changed

- Made Base resolve reusable Bash libraries from an external `base-bash-libs`
  checkout or Homebrew package when available, while keeping the bundled
  `lib/bash` tree as a fallback.
- Documented the standalone `base-bash-libs` install path, Base's consumption
  contract, and the migration gate for eventually removing bundled reusable
  Bash libraries.

## [1.0.3] - 2026-06-17

### Changed

- Made `basectl repo init` print visible next steps when GitHub setup is skipped
  because no repository was provided or inferred.
- Made `basectl repo clone` print the Base baseline check hint only when the
  cloned repository contains `base_manifest.yaml`.
- Made `basectl repo agent-guidance` detect the target repository default
  branch before falling back to `main`.
- Made `basectl repo agent-guidance` print a visible created/unchanged summary
  when existing guidance files are left untouched.
- Made `basectl repo installer-template` write `./install.sh` by default and
  added `--print`/`--stdout` for the stdout template view.
- Added dirty-worktree and repository-root fix hints for `basectl repo`
  subcommands that create pull requests.
- Clarified `basectl repo init` and `repo configure` help to say Base-managed
  GitHub settings are safe to re-run and do not remove outside settings.
- Made live `basectl repo configure` runs print a structured action summary for
  repository settings, labels, branch protection, and Project metadata.
- Made `basectl repo check` print visible success/failure summaries with counts
  and repair commands when files are missing.
- Made `basectl repo init --pr` print next steps after opening a baseline pull
  request, including the command to rerun after merge.
- Clarified `basectl repo init` and `repo configure` help to distinguish local
  baseline updates, optional GitHub repo creation, and GitHub-side repair.
- Made `basectl ci setup --format json` include compact `output_lines` on
  setup failures so CI consumers keep intermediate diagnostic context.
- Standardized Bash CLI usage errors on `print_error` and changed unknown
  config, projects, release, and workspace commands to return usage status
  without fatal stack traces.

## [1.0.2] - 2026-06-16

### Added

- Added `basectl repo clone` for workspace-aware cloning of one GitHub
  repository into the configured Base workspace.
- Added `--pr` support to `basectl repo agent-guidance` and
  `basectl repo installer-template` so optional generated helper files can be
  committed on predictable branches and opened as draft pull requests.
- Added `basectl workspace clone --manifest <path>` for manifest-driven
  workspace checkout, with dry-run support and optional repositories gated by
  `--include-optional`.
- Added a generated Project intake workflow so Base-managed repos can
  idempotently add externally-created issues to their repo Project and apply
  default Project fields.
- Added explicit uv-managed Python project support with `python.manager: uv`,
  delegated `uv sync` setup, uv diagnostics, and command-level `runner: uv`
  support for test, run, demo, and build commands.

### Changed

- Changed `basectl update` to accept an optional project name, so
  `basectl update <project>` updates that project checkout and then runs
  `basectl setup <project>`, while omitting the project keeps the existing
  Base update behavior.

### Fixed

- Fixed `basectl gh` to run the requested GitHub command before using
  `gh auth status` diagnostics, avoiding false failures when the status probe
  is transiently unavailable.

## [1.0.1] - 2026-06-15

### Added

- Added Base's own `.github/base-project.yml` so Base issues get repo Project
  defaults through the same reviewed config file as other Base-managed repos.
- Added `base_cli.ExitCode` constants for Base's standard command return
  values.
- Added `cwd` support to `base_cli.testing.invoke()` so tests can run commands
  from an explicit project context without leaking the process working
  directory.
- Added `assert_executable` to `lib_std.sh` for explicit executable path checks.
- Added a test-local `BASE_CACHE_DIR` default to `base_cli.testing.invoke()`
  when `home` is supplied, with explicit environment overrides still honored.
- Added `run --quiet` to suppress expected `--no-exit` failure warnings in
  probe-style Bash checks.
- Added `ctx.dry_run` and `base_cli.option(..., dry_run=True)` so commands can
  explicitly connect nonstandard preview flags to Base's no-durable-write mode.
- Added `base_cli.App(max_log_files=...)` to let high-frequency CLIs prune old
  default log files during startup.
- Added `ctx.user_config` so Python commands can read typed user config without
  re-parsing `~/.base.d/config.yaml`.
- Added `base_cli.App.subcommand()` so one Python CLI can expose multiple
  Base-managed entry points.
- Added `docs/product-assessment.md` as a maintained review of Base's
  originality, usefulness, adoption potential, and engineering-skill evidence.

### Changed

- Moved the README license notice out of the opening product summary and made
  the MIT-to-AGPL version boundary explicit.
- Made `basectl repo init` generate AGPL-3.0-or-later licenses for new
  repositories.
- Relicensed Base prospectively from MIT to AGPL-3.0-or-later.
- Aligned bootstrap and installer candidate-list splitting with the scoped
  `IFS=: read -ra` Bash pattern.
- Clarified that `basectl activate` starts a Bash runtime shell and that
  `BASE_ACTIVATE_SHELL` must point to Bash.
- Normalized Base's built-in default, developer, and SRE profile manifest
  names to the same safe project-name syntax enforced for project manifests.
- Made `base_cli` log source paths prefer the active project root before
  falling back to the process working directory.

### Fixed

- Made `basectl repo configure` create missing Project intake support files for
  older Base-managed repositories.
- Made `basectl repo init` generate repo-specific AGPL license files without
  copying Base's own application notice into new repositories.
- Made `basectl repo configure` apply `.github/base-project.yml`
  `issue_defaults` to existing repo Project issue items that are missing those
  values.
- Reported a clear error when `BASE_ACTIVATE_SHELL` points to a non-Bash shell.
- Made setup BATS command helpers run with noninteractive stdin so PTY-backed
  test runs exercise recovery guidance consistently.
- Redacted compound secret-like command-output assignments such as
  `GITHUB_TOKEN=...`, `DB_PASSWORD=...`, and
  `AWS_SECRET_ACCESS_KEY=...` from setup failure summaries and debug logs.
- Rejected path-unsafe `project.name` values in `base_manifest.yaml` before
  they can be used in Base-managed state paths.
- Removed `eval` from Bash `.baserc` guard variable snapshots while preserving
  Bash 4.2 compatibility.
- Replaced `install.sh` shell strict mode with explicit installer command
  failure handling.
- Corrected the `git_get_current_branch` usage message to name the current
  helper.
- Avoided subshell timestamp formatting in Bash `LOG_UTC` logging.
- Made `lib_std.sh` yes/no prompts read from the controlling terminal so
  redirected stdin stays available to the caller.
- Compared `lib_std.sh` Bash major and minor versions arithmetically so older
  major versions with two-digit minors cannot bypass the Bash 4.2 minimum.
- Resolved `lib_std.sh` relative imports without changing directories so
  failing imports cannot leave the caller on the script directory stack.
- Bounded `lib_std.sh` log caller stack walking so unusual stdlib-only frame
  chains cannot scan indefinitely while finding a source location.
- Made Bash `lib_std.sh` logging honor `LOG_UTC=1` so wrapper-driven Bash and
  Python logs use the same timestamp zone.
- Made `lib_std.sh` color initialization check stderr when deciding whether
  log colors can be rendered, so redirected stdout does not disable colored
  logs while stderr is still a terminal.
- Made `base_cli.App` reject duplicate command registrations instead of
  silently overwriting the first command.
- Made `basectl doctor` warn when Homebrew reports installed Xcode Command Line
  Tools are outdated or incomplete.

## [1.0.0] - 2026-06-14

### Added

- Added `docs/why-base.md` as a concise evaluator page comparing Base with
  adjacent developer-environment tools.
- Documented Base's `uv` ecosystem boundary in `docs/tool-boundaries.md`.
- Clarified the Homebrew and source checkout install choices for users who
  already have Homebrew, Git, and Bash.
- Added a one-page command quick reference for the current `basectl` command
  surface.
- Added `.github/base-project.yml` to the standard `basectl repo init`
  baseline so repo Project taxonomy and issue defaults can move through the
  same review path as other repository files.
- Added repo Project metadata handoff to `basectl gh issue create` so new
  issues are added to the repo Project with defaults from
  `.github/base-project.yml` when the repository is known.

### Changed

- Changed `basectl repo` help to show command-specific options for each
  subcommand instead of one shared option list.
- Changed `basectl repo init --pr` to continue into GitHub-side configuration
  when the generated baseline is already present, while still stopping after
  opening a pull request when file changes are needed.
- Updated the Homebrew release process to require bottle publishing for
  supported macOS installs before accepting the 1.0 upgrade rehearsal.
- Removed the stale `CLAUDE.md` agent guide in favor of the canonical
  `AGENTS.md` guidance.

### Fixed

- Copied missing GitHub Project item field values into repo-specific Projects
  during `basectl repo configure` migrations, preserving existing target values.
- Made `assert_not_null` reject invalid variable-name arguments without logging
  the raw value, and clarified that callers must pass variable names.
- Made `lib_std.sh` dry-run handling treat `DRY_RUN` and `dry_run` values of
  `true`, `1`, `yes`, and `on` consistently, avoiding accidental live execution.
- Fixed documentation drift for `basectl logs` syntax, project virtual
  environment location, and README coverage of the `basectl ci` command.
- Made `basectl activate` prefer a uv project's repo-local `.venv` when
  `pyproject.toml` and `uv.lock` are present, avoiding a misleading
  Base-managed virtual environment in activated shells.

## [0.4.4] - 2026-06-12

### Added

- Protected default branches by default during `basectl repo configure`, with
  `--no-protect-default-branch` for repositories that intentionally skip the
  Base-managed ruleset.
- Added Base-managed GitHub Project metadata configuration through
  `basectl repo init`, `basectl repo configure`, and the lower-level
  `basectl gh project` surface.
- Added diagnostic workflow guidance for preserving failure evidence and
  routing follow-up fixes.

### Fixed

- Changed `basectl repo configure` to warn instead of fail when GitHub reports
  that default branch rulesets are unavailable for a private repository's plan.
- Made `basectl test base` package-aware so Homebrew-installed Base runs the
  packaged Python test layer and skips source-checkout-only BATS tests with
  clear guidance.

## [0.4.3] - 2026-06-11

### Added

- Added opt-in pull request creation for `basectl repo init --pr` so generated
  repository baselines can move through review before merge.

### Changed

- Changed `basectl update` to detect Homebrew-managed Base installs, hand off
  only to `brew upgrade basefoundry/base/base`, preserve non-mutating dry-run
  output, and run setup with inherited Base environment variables cleared.

### Fixed

- Fixed `basectl repo agent-guidance` so it works from a repository directory
  without an explicit path and shows command-specific help.

## [0.4.2] - 2026-06-10

### Fixed

- Improved Bash startup recovery guidance when an existing shell still has a
  stale readonly `BASE_HOME` after a Homebrew upgrade.

## [0.4.1] - 2026-06-10

### Fixed

- Preserved explicit Homebrew `opt` symlink paths for `BASE_HOME` and
  Base-managed shell startup snippets after upgrades, avoiding stale versioned
  `Cellar` paths that can disappear after `brew cleanup`.

## [0.4.0] - 2026-06-10

### Added

- Added the local observability model for future command history, last-error
  explanation, and diagnostic report surfaces.
- Added read-only workspace manifest support for `basectl workspace status`,
  `check`, and `doctor` with `--manifest <path>`.
- Added guarded `basectl release publish` for annotated Git tags and GitHub
  Releases, including post-publish Homebrew handoff reporting.
- Added read-only `basectl release check|plan|notes` commands backed by
  manifest-owned release metadata.
- Added a text-first Base newcomer orientation deck and documented the optional
  PDF/PPTX export path.
- Added opt-in project Git `origin` reachability diagnostics with
  `basectl check|doctor <project> --remote-network`.
- Added an explicit `ai` prerequisite profile for Codex CLI and Claude Code
  setup, check, doctor, onboard, and shell completion flows.
- Added first-run seeding of `~/.base.d/config.yaml` with
  `workspace.root: ~/work` during `basectl setup`.
- Added `basectl export-context` for deterministic local Markdown and Zip
  bundles from a project's `.ai-context/` directory.

### Changed

- Expanded `basectl repo init` to seed portable project Git workflow guidance
  and a standard pull request template for Base-managed repositories.

### Fixed

- Replaced stale pre-1.0 rewrite guidance in the architecture repository
  conventions with current GitHub release and Homebrew tap ownership.
- Removed a hardcoded issue number from the 1.0 Homebrew upgrade reminder in
  `basectl release`.
- Kept `basectl ci setup --format json` output focused on a clean setup summary
  instead of embedding the delegated setup log stream.
- Validated workspace manifest repo URLs when a `repos[].url` value is provided.
- Removed forbidden shell strict mode from the project installer template.

## [0.3.0] - 2026-06-06

### Added

- Added a first-mile bootstrap documentation page and contributor setup guidance
  for source-based Base development.
- Added the workspace manifest design document to define the future team-shared
  repo-set contract and its relationship to discovered local projects.
- Added `basectl workspace check` and `basectl workspace doctor` for read-only
  project diagnostics across discovered workspace projects.
- Added named prerequisite profiles for `basectl setup/check/doctor/onboard`,
  using `--profile <list>` as the single profile selection surface and adding an
  initial local-only `sre` profile.
- Expanded `STANDARDS.md` into a broader Base contributor standard covering
  architecture layering, Bash, Python CLIs, `base-wrapper`, manifests, testing,
  documentation, and GitHub workflow.
- Added Go CLI guidance to `STANDARDS.md`, including Cobra as the default
  framework recommendation and Base's orchestration boundary for Go commands.
- Added `basectl repo init/check/configure` to create, validate, and configure
  a standard Base-managed repository baseline.
- Added GitHub remote branch cleanup to `basectl gh branch prune --remote` so
  safe merged branches can be deleted from GitHub before stale `origin/*` refs
  are pruned locally.
- Added `basectl gh worktree prune` for dry-run-by-default cleanup of stale,
  merged Git worktrees from PR trains.
- Added `basectl logs` to list, print, open, and tail recent Base CLI runtime
  logs.
- Added `basectl workspace status` as the first read-only workspace-level
  project health summary.
- Added `bootstrap.sh` as a first-mile macOS bootstrapper for installing
  Homebrew, Git, Bash, and Base before handing off to `basectl`.
- Added a top-level FAQ for common first-run and product questions.
- Added optional shell startup integration for sibling
  `base-platform-tools` checkouts.

### Changed

- Extracted shared `basectl run`, `basectl test`, and `basectl demo` project
  command helpers into one Bash helper module.
- Changed `base_logs` to use `base_cli.App` without default persistent log
  creation, so `basectl logs -v` enables debug diagnostics without adding a
  self-log entry.
- Changed `basectl demo` to infer the current project from the nearest
  `base_manifest.yaml` when the project argument is omitted.
- Changed `basectl repo init --repo` to create private GitHub repositories by
  default, with explicit `--public` and `--private` visibility flags.
- Updated Base-managed shell profile sections to use shorter `>>> base: ...`
  markers, clearer overwrite guidance, and quoted source paths.
- Moved the optional `caff` and `sort-in-place` utility CLIs out of Base and
  into `basefoundry/base-platform-tools`.

### Fixed

- Pretty-printed workspace JSON output for `basectl workspace status`, `check`,
  and `doctor`.
- Fixed `basectl gh` authentication diagnostics to include the underlying
  `gh auth status` output when GitHub access fails.
- Converted `bootstrap.sh` away from shell strict mode to explicit command
  failure checks that match Base shell standards.
- Clarified `BASE-H001` required-environment findings as repeated rule
  instances keyed by `(id, name)` and report empty required variables as empty.
- Removed the placeholder `BASE-P000` default from `ArtifactCheck` so project
  doctor findings must declare explicit stable IDs.
- Updated the README status section to match the current `0.4.0` release.
- Fixed `basectl repo init` to create new repositories under the configured
  workspace root instead of the caller's current directory.
- Fixed `basectl repo init --dry-run` to explicitly report planned GitHub
  repository creation or explain why GitHub creation is skipped.
- Fixed `basectl repo` dry-run output to print readable quoted GitHub command
  arguments instead of backslash-escaped words.
- Fixed `basectl update` to allow harmless untracked files while still blocking
  tracked local changes.
- Fixed `basectl gh branch prune` output to report worktree-attached and
  upstream-protected branches as clear skips instead of raw Git errors.
- Fixed `basectl gh branch prune` and `basectl gh worktree prune` to recognize
  squash-merged PR branches through GitHub when Git ancestry is not enough.
- Fixed `bin/base-test` to stop invoking migrated utility CLI test suites.

## [0.2.0] - 2026-05-30

### Added

- Added documentation for the no-hooks manifest boundary and future setup hook
  criteria.
- Added the design target for a future structured `python:` manifest section.
- Added the user-local IDE preference design for `~/.base.d/config.yaml`.
- Added documentation guidance for using `mise` with Go and Java projects.
- Added documentation for the boundary between `basectl onboard` and
  project-owned installers.
- Added a repo-owned `bin/base-test` runner and declared it through
  `base_manifest.yaml` so Base can dogfood `basectl test base`.
- Added GitHub CLI authentication diagnostics to developer prerequisite checks.
- Added `basectl test <project> -- <args...>` passthrough for delegated test
  command arguments.

### Changed

- Updated `basectl test` to warn when a project virtual environment is missing
  before running a project's test command.
- Changed the mise manifest check to report a warning instead of a full pass
  when Base has verified only the config file and `mise` CLI availability.
- Updated contributor test documentation to use `pytest` and the Base dogfood
  test command.

### Fixed

- Fixed `basectl gh issue` shell completions to use `--category` and the
  current GitHub workflow labels.
- Replaced an optimized-away Python `assert` in project test command resolution
  with an explicit invariant error.
- Isolated `base_cli` tests from ambient `BASE_CACHE_DIR` overrides.

## [0.1.0] - 2026-05-29

### Added

- Added `basectl` as the umbrella command for Base workspace operations.
- Added project setup through `basectl setup [project]`, including the Bash
  bootstrap layer and Python manifest reconciliation layer.
- Added project health checks through `basectl check [project]` and deeper
  diagnostics through `basectl doctor [project]`.
- Added `basectl activate <project>` for project-specific runtime subshells.
- Added `basectl projects list` for workspace project discovery.
- Added `basectl test <project>` for manifest-declared project test commands.
- Added `basectl onboard` for guided first-run Base setup.
- Added `basectl clean` for pruning Base runtime artifacts from the cache root.
- Added `basectl update` and `basectl update-profile` for repo updates and
  shell profile wiring.
- Added Bash and Zsh completions for `basectl`.
- Added Base manifests with support for curated artifacts, default artifacts,
  developer prerequisite manifests, Brewfile delegation, mise installation, and
  project test commands.
- Added Base-owned Python and Bash helper libraries for writing project CLIs and
  scripts consistently.
- Added macOS-oriented cache separation under `~/Library/Caches/base`.
- Added Homebrew tap packaging support for installing Base through Homebrew.

### Changed

- Standardized project virtual environments under `~/.base.d/<project>/.venv`.
- Standardized Base logs on stderr so command stdout can remain scriptable.
- Moved public product backlog tracking from `TODO.md` into GitHub Issues.

### Security

- Restricted Base Python CLI log files to user-only permissions.
- Hardened setup and CI behavior around environment escape hatches, JSON output,
  shell quoting, and pinned CI Python dependencies.

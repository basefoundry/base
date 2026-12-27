# Base Workflow Context

> **Legacy AI-context transition — 23 December 2026.** This file is **live navigation with a frozen portion**; only navigation above the historical markers is maintained.
> Snapshot source: `66d5fc532166f43250a233a1dcb59f6ce817877b`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).

## Live navigation

- [Issue, branch, PR and review rules](../docs/github-workflow.md), including
  [superseded-PR cleanup](../docs/github-workflow.md#superseded-pull-requests).
- [Issue fingerprint for authors and reviewers](../docs/github-workflow.md#issue-fingerprint).
- [Governance design](../docs/governance/DESIGN.md),
  [Base profile](../docs/governance/BASE-PROFILE.md) and
  [delivery plan](../docs/governance/IMPLEMENTATION-PLAN.md).
- [Validation](../docs/testing.md) and [release process](../docs/release-process.md).
- [Area definition, qualification and vocabulary proposals](../docs/governance/DESIGN.md#103-areas-labels-and-views);
  [shared purposes](../cli/python/base_github_projects/project_model.py) and
  [Area boundaries, path map and S1/S2 split](../docs/design/development-governance.md#area-path-map).

- [Documentation inventory](../docs/documentation-inventory.md): original
  **20/21 December 2026** capture; Base sources/public heads and eight public
  Projects’ Area/Initiative options refreshed **23 December 2026**. The 865 public
  records retain opaque restricted coverage; other Project/restricted evidence
  keeps its dates and limits. Section 8 holds #2834’s S1 reorganization map;
  merging S1 is Ramesh’s approval of it. Dated evidence, not continuous sync or
  semantic certification.

## Historical workflow summary

Everything between the markers below is frozen source text. Its old update,
release and workflow instructions are historical, including links. Use the live
canonical pointers above for current work.

<!-- frozen-summary:start -->
## Pre-Edit Workflow Gate

Before modifying Base files, follow the canonical [pre-edit workflow
gate](../docs/github-workflow.md#pre-edit-workflow-gate). It distinguishes
issue-backed implementation from read-only investigation, design discussion,
and explicitly local-only work; implementation begins in an issue-backed
worktree rather than on `main`.

## Issue-First Work

Base uses GitHub Issues as the public product backlog. Use the canonical
[GitHub Workflow](../docs/github-workflow.md) for issue labels, assignment,
repo-named Project metadata and status, readiness, API-budget safeguards, and
repository workflow configuration. Keep this file focused on AI-context-specific
guidance, including agent-ready repo baselines, and link there instead of
copying those rules.

The [review policy](../docs/github-workflow.md#review-policy) requires the issue loop for new/Backlog/Triage-to-Ready work and the PR loop for every PR. The existing Ready-or-later set at the 9 December decision keeps maintainer Ready until a fingerprint-equivalent contract/Type change or Ramesh returns it to Triage; metadata moves and freshness expiry alone do not trigger review. No invented verdict or missing-verdict inventory. Authors respond, independent reviewers verify, and Ramesh owns Ready, Done and merge. Manual shared-account provenance continues until verified App configuration/readback, then App identity applies.

Governance has priority, not a feature freeze; lower-priority work is permitted but is neither a governance gate nor exit evidence. The narrow explicitly designated urgent path retains both loops and private-advisory safeguards. Release-class waivers/bake timing never waive issue/PR review. See [plan §1.1](../docs/governance/IMPLEMENTATION-PLAN.md#11-review-loops-priority-and-transition-rules) and DESIGN decision 38 for scope, closeout and the separate trimming pass.

The settled [#2745 conventions](../docs/governance/DESIGN.md#71-risk-tiers)
distinguish Ready-contract Risk assessments from record-only values and assign
missing closure-time Risk to the maintainer. Start date remains optional, with
no backfill after the one-time sweep. Follow the bounded historical label/title
exceptions in DESIGN §§4.1/10.3; other retirements preserve closed history. The
[implementation plan](../docs/governance/IMPLEMENTATION-PLAN.md#step-9a-one-time-base-issue-cleanup--package-27-2745)
retires the 1.11 cleanup gate while retaining separate direction and safety requirements for S2/S3 writes.

Project Intake prefers the standard `gh project` path, then uses the REST
Projects API when GraphQL quota exhaustion or owner resolution makes that path
unavailable. Both transports preserve existing non-empty planning fields and
must verify Status, Priority, Size, Area, and Initiative before success.

The shared Area purposes and Base effective vocabulary follow the
[Area boundaries/path map](../docs/architecture.md#area-path-map). Classify by
responsibility and record secondary impacts; implementation language, tests and
topical documentation do not determine Area. #2832 S1 changes repository
choices; live Project retirement/remapping remains separately authorized S2.

## Branch And Worktree Flow

Use the canonical [branch and worktree
flow](../docs/github-workflow.md#worktrees) for branch naming, worktree
location, review lifetime, and cleanup. This context file does not repeat
those repository-wide rules.

PR reviews follow the canonical [owned review
lifecycle](../docs/github-workflow.md#review-worktrees). Acquire/refresh only
through `basectl gh review fetch`; use the peer root or a durable custom root
recorded in the private handoff and reused on every later operation. If the
sandbox cannot write the peer root, stop and ask; never substitute scratch
directories or ad-hoc PR refs. Retain/report open and uncertain checkouts.
The post-merge agent, or the next attended repository session if none handled
the merge, owns the hygiene check. D2 permits only same-session preview/apply
of metadata-owned, merged, OID-verified review checkouts with matching scope,
followed by a report. It grants no closed-unmerged, raw Git or unattended
cleanup authority. Until #2747 is merged and verified, agent review cleanup
uses only `gh review prune`; later broader cleanup needs its own authorization.
#2752's private migration evidence and S2 apply have separate maintainer
acceptance gates; a guidance PR merge alone does not complete S1.

## Pull Requests

Use [DESIGN §§8.1–8.3](../docs/governance/DESIGN.md#81-issue-to-pr-relationship):
exactly one owning issue and slice; Fixes for single-PR acceptance before merge,
Part of for every multi-slice PR (including the last) or merged-change acceptance,
and Refs only for non-owning traceability. In Review requires every slice's
reviewable evidence; a draft/first PR alone is insufficient. The
[Base profile](../docs/governance/BASE-PROFILE.md) owns configured role bindings.
Unrelated target-branch changes alone do not invalidate unchanged approved
content; exact-head/base-only verification, material-change re-review and fresh
integration/merge-result/check evidence follow DESIGN §§8.5–8.6. Do not manufacture
change records; keep required evidence/provenance truthful.

Pull requests are issue-backed by default and scoped to one issue. Follow the
canonical [GitHub Workflow](../docs/github-workflow.md) for PR creation,
required body sections, metadata, and issue/Project tracking. Keep this file's
AI-context-specific guidance separate from that repository-wide policy.

When a replacement PR supersedes another, follow the canonical [superseded PR
closure procedure](../docs/github-workflow.md#superseded-pull-requests).

## Validation

Prefer the narrowest check that proves the change, then broaden when shared
behavior is touched.

The `Tests` workflow validates pull requests and pushes to `main`; it does not
run a duplicate push workflow for feature branches. Its concurrency group uses
the pull-request number, or the Git ref for default-branch runs, so superseded
commits cancel without affecting unrelated pull requests.

Every `base-bash-libs` checkout in that workflow uses one immutable GA revision.
The workflow contract test guards against an RC or mixed dependency pin
returning across the platform and source-checkout jobs.

The `Security scanners` lane is mandatory within the required
`Core product validation` aggregate. In addition to Bandit,
pip-audit, and ShellCheck, it runs the checksum-pinned Gitleaks release through
`tests/scan-secrets.sh`; findings are fully redacted. GitHub secret scanning and
provider push protection are the repository-native first layer, while Gitleaks
covers generic patterns unavailable through this repository's GitHub plan.

First-mile Homebrew installation remains mutable by default and logs that
policy. Managed environments can opt into checksum verification with paired
installer URL and SHA-256 overrides; the bootstrap documentation records why
Base does not hard-code a checksum for Homebrew's independently changing
`HEAD` installer.

Common commands:

```bash
git diff --check
basectl test base
```

Python tests run with:

```bash
BASE_CLI_SOURCE_DIR=../base-cli/lib/python \
PYTHONPATH=../base-cli/lib/python:cli/python \
python -m pytest
```

Python CI measures `cli/python` and checkout-only release tooling in `tools/`.
Release-train CLI scenarios execute in-process alongside subprocess assertions
so their coverage is measured. CI writes `coverage.json` and runs
`python -m tests.coverage_gate coverage.json`. The gate keeps separate 85%
statement, 76% branch, and 84% combined floors, plus release-train checker
floors of 72% statements, 57% branches, and 67% combined; see
[`docs/testing.md`](../docs/testing.md) for the reproducible command and Bash
coverage policy.

The shared `base_cli` framework is maintained in the standalone `base-cli`
repository. Source-checkout tests resolve it from `BASE_CLI_SOURCE_DIR`, a
sibling `../base-cli/lib/python` checkout, or the installed `base-cli`
development dependency; Base no longer provides an in-tree copy.

The scheduled/manual `Base Demo E2E` workflow runs the macOS 14 setup, check,
test, and non-interactive demo loop against the external
`basefoundry/base-demo` repository. It enables the demo's full-validation mode,
provisions Go and OpenJDK 17, and asserts live HTTP markers for the Go, Python,
Gradle, and Maven fixtures. The workflow prints the immutable Base, demo,
`base-cli`, and `base-bash-libs` commits used for each run. Keep its failure
ownership visible: `Base bug` covers Base dispatch/runtime failures, while
`base-demo manifest needs updating` covers manifest, artifact, or declared
command drift.

Integration tests live under `tests/integration/` and run against temporary
homes, workspaces, and fake projects. Add integration coverage for
cross-command workflows, setup/check/doctor interactions, shell profile
behavior, installation layout assumptions, or public behavior that cannot be
proven by a focused unit test.

The local macOS install matrix is a maintainer-run validation boundary, not a
hosted CI job. Review `tools/macos_matrix_admin.sh --dry-run` before applying
the one-time account and sudoers contract, then use `bin/base-matrix` to run
versioned scenarios through `sudo -n -u <matrix-account> -i`. Admin setup publishes
complete, validated rollback state atomically before changing configuration.
Setup and removal reject invalid saved state, including during dry runs; recover
original values from trusted records rather than guessing from configured
accounts. The saved state is root-only, so dry runs after setup need sudo.
Scenario working directories stay inside the checkout and are applied
after login-shell startup.
All four accounts must be able to read and enter the checkout and traverse its
parents. Runas is checked without entering the checkout; a separate checkout
precondition blocks with `matrix.checkout.inaccessible` and names the path when
access fails. A timeout sends SIGTERM through sudo and allows a 10-second grace
period before SIGKILL; the fallback warns that matrix processes may remain.
Partial timeout output is redacted into the log.
Cells run serially because their commands may mutate shared Homebrew or checkout
state. Persisted result logs are redacted and mode `0600`; real Homebrew
upgrades and user-owned shell state remain outside ordinary CI.

Documentation-only changes usually need `git diff --check`.
First external PRs should start from an issue labeled `good first issue`.
Contributor-facing guidance lives in `CONTRIBUTING.md`; the workflow policy and
starter-issue criteria live in `docs/github-workflow.md`.
When running the full source-checkout suite from a linked issue worktree under
`~/work/base-worktrees/<slug>`, set the reusable library path explicitly:

```bash
BASE_BASH_LIBS_DIR=~/work/base-bash-libs/lib/bash env -u BASE_HOME ./bin/base-test
```

## Release Flow

The downstream demo updater uses the strict v1 supported-dependency input
contract in `docs/downstream-dependency-inputs.md`. Pins are not compatibility
proof: changed inputs invalidate prepared BOM results, and no-op retries retain
existing evidence. Base #2256 separately owns hosted credential verification.

Base releases are explicit ceremonies. Ordinary PRs do not update `VERSION` or
`DEVELOPMENT_VERSION`. `VERSION` is the latest published release, while
`DEVELOPMENT_VERSION` names the next development line used by untagged source
checkouts. Release-prep PRs update `VERSION`, README release text, and
`CHANGELOG.md`; after publication, advance `DEVELOPMENT_VERSION` for the next
development line.

Repositories that publish versioned artifacts can opt into the shared release
contract with `basectl repo configure --release --repo <owner/name>`. The
command adds missing release metadata and an agent-facing
`docs/release-process.md` guide without overwriting repository-specific
release declarations or instructions. Use `basectl repo check --release` to
verify adoption before starting release preparation.

The `basectl release check|plan|notes` commands are read-only inspection
commands. `basectl release publish` is guarded and creates the annotated tag and
GitHub Release after checks pass. The Homebrew tap update happens in
`basefoundry/homebrew-base` after the Base tag and GitHub Release exist.
Coordinated ecosystem releases additionally pass `--bom <path>` to `release
check` and `release publish`. The BOM is the authoritative cross-repository
attestation: required rows must use immutable commits and report passing
evidence, while moving-source rows are advisory and non-blocking. Validate and
fingerprint a record with `bin/base-release-bom`; component tags must match their
versions, the releasing component commit must match the release, and every
combination participant must declare that platform. Check, dry-run, and publish
validate the canonical BOM and any supplied digest sidecar. Publication stages
that verified pair and release notes before tagging, then uploads the snapshot
without rereading source inputs. Post-tag recovery is incomplete until the
original reviewed BOM and digest are attached and verified.
Supported macOS tap releases should publish Homebrew bottles before the tap PR
is merged: run the tap's `Build Base Bottles` workflow from the tap release
branch, let it upload bottle assets to the tap release `base-vX.Y.Z`, and commit
the generated `bottle do` stanza back to `Formula/base.rb`.
Homebrew formula audits should be run by formula name, for example
`brew audit --new --formula basefoundry/base/base` and
`brew audit --new --formula basefoundry/base/base-bash-libs`. Keep
`base-bash-libs` core-ready as a standalone dependency so a future
Homebrew/core `basefoundry` formula can declare `depends_on "base-bash-libs"`.
Setup parallelism should follow `docs/setup-parallelism.md`: model setup as a
deterministic plan and parallelize only read-only preflight/planning work before
considering mutating installers.

Project-originated IDE app, extension, and global user-setting mutations are a
separate setup consent boundary. `basectl setup --dry-run` must be reviewed,
and applying the plan requires `--allow-project-ide-mutations`; `--yes` alone
does not authorize it. Manifest command trust is bound to the
`base_manifest.yaml` SHA-256 and the declared local `test.requirements`
SHA-256. Changes to either require re-approval; status and execution guidance
still warns that referenced scripts, direct executable files, Git HEAD, and
uncommitted working-tree changes are not independently verified or invalidating
inputs.

## AI Context Maintenance

The [Documentation Inventory](../docs/documentation-inventory.md) retains the
**20 December 2026** capture and **21 December 2026** re-verification, with
bounded corrections on **22 December 2026**. Its source/ownership graph, class
triggers and producer evidence retain explicit pins and origin limits. The
post-capture Area-source change on main is recorded in the inventory; no corpus
repin or policy adoption is implied. Independent review, Ramesh’s intent review
and after-merge acceptance remain. Canonical policy stays in its owning docs.

Every meaningful PR should evaluate whether `.ai-context/` needs an update.
Expected updates include command changes, architecture changes, workflow
changes, manifest schema changes, release/status changes, and durable product
decisions.

Base provider validation covers both release-pinned base-cli v0.5.1 and compatible
moving sources. The pinned release remains authoritative. Base-owned Python
entrypoints preflight adapter capabilities and identify incompatible selected
sources; see `docs/testing.md` for the installed, explicit, and sibling matrix.
<!-- frozen-summary:end -->

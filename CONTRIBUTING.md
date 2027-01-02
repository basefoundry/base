# Contributing to Base

Base is a developer tooling repository. Contributions should keep the project
opinionated, testable, and useful as a local operating contract for deterministic
readiness and handoff across independent Git repositories. The durable product
loop is inventory -> prepare -> verify -> trust -> onboard -> hand off.

## License

Base is distributed under Apache-2.0 starting with v1.9.0. Earlier releases
retain the license stated in their release documentation. Unless a separate
written agreement says otherwise, contributions submitted for inclusion in Base
are accepted under the Apache-2.0 terms.

## AI-Assisted Development

Coding agents should follow [AGENTS.md](AGENTS.md). It points to the same
workflow and standards in this guide while capturing Base-specific instructions
for issue-backed work, validation, and design-only sessions.

Claude Code uses [CLAUDE.md](CLAUDE.md) to import the same canonical
`AGENTS.md` guidance. Start Claude Code from the repository or issue-worktree
root: the adapter and `AGENTS.md` then load at launch, and `/context all` lists
both under **Memory files**. A session started in a parent directory loads
neither at launch. Claude Code loads them on demand only after the session
reads, writes or edits a file in this checkout, and on-demand files are not
listed under **Memory files**, so `/context all` cannot confirm them. Until
then, the session works without Base's agent rules, so restart it from the
repository or issue-worktree root before beginning work. See [Claude Code's
instruction-loading documentation](https://code.claude.com/docs/en/memory) for
loading and import behavior.

## Workflow

Use the [GitHub Workflow](docs/github-workflow.md) for the complete
issue-backed workflow, including labels, repo-named Project status, branch and
worktree rules, PR linking, review, supersession, and cleanup. In brief, start
from an issue, implement off `main` in a dedicated worktree for internal work
or an ordinary fork branch for external contributions, keep the PR scoped to
its sole owning issue, and follow [Cleaning up one PR](docs/github-workflow.md#cleaning-up-one-pr)
after every internal merge, including individual slices. Use PR-scoped
`basectl` previews and check authority before applying. External contributors
retain control of their own forks and local checkouts.

For a bug, feature, task or documentation correction, choose **Planned work**
in the [issue chooser](https://github.com/basefoundry/base/issues/new/choose).
Describe the problem under a plain title. Include reproduction details for a bug,
or who needs the feature and why. Leave labels to the maintainer. A planner
completes the [manual Ready checklist](docs/github-workflow.md#manual-ready-checklist)
even for a blank, CLI, API or connector submission. Use
[Discussions](https://github.com/orgs/basefoundry/discussions) for help and
[private reporting](SECURITY.md) for vulnerabilities.

New contributors should start with the [First External
Change](docs/contributor-first-change.md) guide. It uses ordinary fork, clone,
branch, focused-test, and pull-request commands; the internal `basectl` and
dedicated-worktree workflow remains available for deeper maintainer work.

Review uses the current-head rules in the [workflow review policy](docs/github-workflow.md#review-policy).
Use independent review until the [Base activation checkpoint](docs/governance/IMPLEMENTATION-PLAN.md#activation-and-rollback)
is satisfied. Then record the applicable review at both issue and PR stages
under [DESIGN §6.5](docs/governance/DESIGN.md#65-base-review-routing).
External contributions retain independent review. For each delegated action
verify the applicable review and both actors’ rights under
[the delegation procedure](docs/github-workflow.md#delegated-ready-and-merge).
Unrelated target-branch movement alone does not invalidate unchanged approved
content; material changes need re-review, and fresh integration/check evidence
still gates merge. Keep all required validation and provenance truthful.

## Contributor Setup

On a fresh macOS machine, use `bootstrap.sh` in source mode so the repository is
available for local edits:

```bash
curl -fsSL https://raw.githubusercontent.com/basefoundry/base/HEAD/bootstrap.sh | bash -s -- --source
git clone https://github.com/basefoundry/base-bash-libs.git ~/work/base-bash-libs
git clone https://github.com/basefoundry/base-cli.git ~/work/base-cli
~/work/base/bin/basectl setup --profile dev
~/work/base/bin/basectl update-profile
exec "$SHELL" -l
```

`bootstrap.sh` installs missing first-mile prerequisites such as Homebrew, Git,
and Bash 4.2+ before handing off to `basectl`. `basectl setup --profile dev`
installs developer prerequisites such as BATS, the GitHub CLI, and ShellCheck. See
[First-Mile Bootstrap](docs/bootstrap.md) for install modes and boundaries.

Base source development resolves reusable Bash libraries from the sibling
`~/work/base-bash-libs` checkout and the standalone Python framework from the
`~/work/base-cli` checkout. If either checkout already exists, update it instead
of cloning a second copy. The Bash checkout is required by the source-checkout
suite; the `base-cli` checkout is also required by the Python test command
shown below.

## First External PR

For the complete public fork path and the distinction between documentation,
focused component, and full Base contributions, see [First External
Change](docs/contributor-first-change.md). Start implementation with a **Ready
issue plus maintainer direction**. A Ready issue the maintainer advertises with
`good first issue` or `help wanted` is standing direction for any outside
contributor while it remains Ready. For any other Ready issue, a maintainer
comment or assignment must direct that contributor's stated scope. An open,
unadvertised or non-Ready issue, a claim comment alone, or a label on a non-Ready
issue does not supply direction. See [Claiming work](docs/community-triage.md#claiming-work)
for coordination and the unchanged fork mechanics/gates. A good first contribution
should be real Base work, but it should also be small enough to review without
private maintainer context: documentation corrections, narrow test coverage,
small fixture updates, or tightly scoped command-output polish are usually good
fits.

Before opening the PR:

1. Read the issue acceptance notes and ask for clarification on the issue when
   the expected result is not explicit.
2. Use the issue branch and worktree workflow for internal Base implementation.
   External fork contributors may follow the ordinary fork/branch path in the
   First External Change guide; Base supplies the independent reviewer.
3. Make the smallest change that satisfies the issue.
4. Run the narrowest validation command that proves the change.

For documentation-only starter issues, `git diff --check` is usually enough.
For Python-only changes, run the focused pytest target with the standalone
`base-cli` source path used by CI:

```bash
BASE_CLI_SOURCE_DIR=../base-cli/lib/python \
PYTHONPATH=../base-cli/lib/python:cli/python \
python -m pytest
```

For shell command or runtime changes, run the focused BATS test when one exists
and broaden only when the change crosses command boundaries.

When the full source-checkout suite is needed from a linked worktree under
`~/work/base-worktrees`, export the reusable Bash library path first:

```bash
BASE_BASH_LIBS_DIR=~/work/base-bash-libs/lib/bash \
BASE_CLI_SOURCE_DIR=~/work/base-cli/lib/python \
env -u BASE_HOME ./bin/base-test
```

## Running Tests

CI selects a [focused documentation suite](docs/testing.md#documentation-only-pull-requests)
only for verified edits to seven named files. Run `python -m tests.docs_suite`
with the same Python environment as the full suite. Check the Tests summary
for the selected route and omitted jobs. A docs label cannot select it.
Policy changes still require the applicable independent and maintainer reviews.

Run the narrowest relevant checks first, then broaden when the change touches
shared behavior.

Common checks:

```bash
basectl test base
git diff --check
```

Use the integration suite when a change affects cross-command workflows,
workspace discovery, setup/check/doctor behavior, shell profile wiring, or
installation layout assumptions. See [Testing](docs/testing.md) for the testing
layers and integration-test boundaries.

Use `basectl setup --profile dev` to install developer prerequisites such as
BATS, the GitHub CLI, and ShellCheck. Use `basectl check --profile dev` or
`basectl doctor --profile dev` to diagnose missing developer tools.

Shell files should pass ShellCheck. Python changes should pass the existing
Python tests and lint workflows.

For the two [generated workflows](docs/testing.md#comparing-generated-workflows),
edit the template, reproduce the whole copy and compare from a trusted checkout.

## Code Standards

Follow [STANDARDS.md](STANDARDS.md). In particular:

- Keep Bash control flow explicit. Do not rely on `set -e`.
- Keep command implementations under `cli/bash/commands/<command>/`.
- Keep Base-owned Python packages and integration helpers under `cli/python/`,
  following [Python Package Ownership](docs/python-package-ownership.md). The reusable `base_cli` framework is maintained in the
  standalone `base-cli` repository.
- Put tests next to the command, library, or package they validate.
- Keep public command launchers in `bin/` thin.

## Artifact Registry Changes

Base's curated tool artifact registry lives in:

```text
lib/base/artifact-registry.yaml
cli/python/base_setup/registry.py
```

`lib/base/artifact-registry.yaml` is the registry data file where built-in tool
artifact definitions are declared. `cli/python/base_setup/registry.py` is the
Python loader that validates and exposes that YAML data to setup and check
code.

Python package artifacts are pass-through PyPI package names; they do not need
registry entries unless Base needs special handling for them.

When adding or changing a built-in tool artifact:

- Add or update the registry entry.
- Add tests for lookup and setup/check behavior.
- Keep ordinary Homebrew tools in project `Brewfile` delegation when Base does
  not need to manage the artifact directly.
- Keep project-specific setup logic in the project repository, not in Base.

## Pull Request Checklist

Before opening a PR:

- Internal branch names follow `<category>/<issue>-<YYYYMMDD>-<slug>`, with
  the category matching the issue. This is recommended for external forks;
  the first-change guide describes current check compatibility pending #2840.
- The PR has exactly one owning issue and one planned slice. Other issue
  references are non-owning traceability; verify their resolution separately.
- The PR body explains what changed and how it was validated.
- Relevant BATS and Python tests pass.
- Documentation is updated when behavior or user-facing commands change.
- Keep canonical docs current. Routine issues/PRs do not update frozen AI-context
  summaries or supply a separate context-impact checkbox/no-impact explanation.
  Maintain live decisions/prompts/navigation when directly affected; direct
  `.ai-context/**` changes retain `AI Context Impact`. See
  [the context transition](docs/governance/DESIGN.md#129-ai-context--decided).
- Use `Fixes #<issue>` only for a single PR with acceptance evidence before
  merge. Every multi-slice PR (including the last), a single PR requiring
  merged-change evidence, and any PR that an agent will merge
  ([delegated merge](docs/github-workflow.md#delegated-ready-and-merge)) uses `Part of #<issue>` plus `--no-fixes` when using
  `basectl gh pr create`. `Refs` is non-owning traceability only.
- Use the [shared PR template](.github/pull_request_template.md) for GitHub
  and Base CLI drafts. Map the slice to its acceptance criteria. Fill all ten
  [impact categories](docs/github-workflow.md#pr-body-sections) with evidence
  or a reasoned `No impact`. Put tests in 6 and `needs-demo` details in 7.
- Include a release note or reasoned `none` with `Breaking / action required:
  yes` or `no` and any user action. Identify the rollback and review starting
  point. State what was unverified and link the author’s review evidence.
- Name one accountable Author and retain all Assisted-by credits. Preserve
  handoffs. Keep session IDs and reviewer verdicts in separate records.

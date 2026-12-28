# Testing

Base uses three test layers. Prefer the narrowest layer that proves the behavior,
then broaden when a change crosses command or runtime boundaries.

The `Tests` GitHub Actions workflow runs for every pull request and for pushes
to `main`. Feature-branch pushes do not start a second copy of the pull-request
workflow. Concurrency is scoped to the pull-request number, or to the Git ref
for default-branch runs, so a newer commit cancels only the superseded run for
the same change.

## Monitoring CI

For a queued PR, pass the known Actions run ID and the expected full head.
For a release job, select the release budget and exact job name. For example:

```bash
basectl gh watch --repo basefoundry/base --run "$PR_RUN" --sha "$PR_HEAD"
basectl gh watch --repo basefoundry/base --run "$BOM_RUN" --sha "$CANDIDATE" --release --job "$BOM_JOB" --retries 0
```

Follow [retry ownership and recovery](github-workflow.md#retry-ownership-and-recovery).
Test retry behavior with stub responses and a fake clock, never live reruns.

## Documentation-only pull requests

The default route is `full`. Only a same-repository PR to Base main can use
`docs`. Both its merge-base-to-head changes and the actual base-to-merge
changes must be nonempty content edits to existing regular, non-executable
UTF-8 text files in this list.

- `AGENTS.md` and `CONTRIBUTING.md`
- `docs/github-workflow.md` and `docs/first-run-troubleshooting.md`
- `docs/governance/DESIGN.md`, `docs/governance/IMPLEMENTATION-PLAN.md`
  and `docs/governance/BASE-PROFILE.md`

The six-file change in [#2930](https://github.com/basefoundry/base/pull/2930)
and a troubleshooting guide correction illustrate the eligible scope.
Adding a script, changing file mode, adding, deleting or moving a file, or
touching any other path requires full validation. This includes other Markdown,
generated files and release inputs. Empty, oversized (over 1 MB), binary or
ambiguous evidence cannot qualify. Forks and pushes to main keep full coverage.

| Job | Full | Docs | Reason |
|---|---|---|---|
| Classify, stable compatibility, security | Pass | Pass | Require evidence, compatibility and scanning on either route. |
| Python 3.10–3.13 and coverage | Pass | Skip | Product code and coverage inputs are unchanged. Run the focused suite instead. |
| Documentation contracts | Skip | Pass | The full Python suite already includes these tests. |
| BATS and integration | Pass | Skip | Shell, installation and runtime paths are unchanged. Repository-generation fixtures assert generated output, not the edited prose. |
| macOS smoke | Run | Skip | No setup, shell or platform changes. Avoid allocating a runner. |
| Ubuntu pinned and moving provider suites | Run | Skip | No source installation or provider changes. |
| Core product validation | Pass | Pass | Require the exact core results above. Report platform jobs separately. |
| Windows contract | Run | Run | Includes documentation assertions alongside runtime checks. |
| Branch policy, release checks, lint and other workflows | Existing triggers | Existing triggers | No exemption outside Tests. |

Run `python -m tests.docs_suite` with the Python setup below. The suite covers
documentation, links, AI-context pointers, workflow and contributor contracts,
governance anchors, selector and gate tests. AGENTS and CONTRIBUTING also
signal file presence to workspace inventory, so removing either cannot qualify.
Review dependency coverage before expanding the list or adding a consumer.
Passing these tests does not establish semantic policy approval.

### Evidence and rollback

The read-only workflow runs the classifier from the base checkout in isolated
Python. It fetches Git objects without checking out or executing PR content,
checks the live main, head and merge refs and verifies merge parents. The
aggregate checks the repository, event and revision tuple and repeats the
comparison for a claimed exemption. Missing evidence selects full validation.
A failed classifier cannot authorize skips or pass the gate. Inspect the Tests
summary and each provider job for actual results. Never retry an intentional
skip as runner loss or count an omitted platform as tested.

An ordinary pull request workflow can itself be edited by a contributor.
The classifier cannot defend against replacement of the workflow that calls it.
Changes to workflows, tests and selection logic require full validation and
independent and maintainer review of the actual workflow and check provenance.
Do not trust a green context alone. Recheck the current merge result before
merge, including after main advances. Rerun on a fresh revision if stale.

On an unsafe omission stop affected merges. Restore unconditional full
validation through a reviewed rollback, rerun affected revisions and verify
both required contexts and platform evidence. For #2932 record the merged
workflow revision, comparable runs, route, runner requests and elapsed times
on authorized samples before closing the issue. Release evidence stays separate.

## Regression And Completion Evidence

Bug fixes should start with a failing test, fixture, or reproduction whenever
practical. The useful proof is not just that the final test passes, but that the
test or reproduction failed for the expected reason before the fix.

Use this order for behavior changes and bug fixes:

1. Reproduce the symptom with the narrowest command or test.
2. Identify the root cause before changing code.
3. Add or update the focused test, fixture, or reproduction.
4. Verify the test fails for the expected reason.
5. Implement the smallest fix that addresses the root cause.
6. Rerun the focused verification, then broaden only when shared behavior is
   touched.

If an automated regression test is not practical, record the manual reproduction
and the final verification command in the PR. Do not claim a bug is fixed,
tests pass, or a contract is preserved without fresh output from the current
checkout or worktree.

## Diagnostic Workflow

When a failure crosses Base boundaries, inspect current state before running
commands that intentionally change the checkout or machine. Start with narrow
diagnostics in this order:

```bash
basectl check <project>
basectl doctor <project>
basectl test <project>
```

`basectl check` and `basectl doctor` are non-mutating diagnostics. They should
not install dependencies, rewrite shell profiles, change manifests, or mutate
repositories. By default they inspect static project state and report executable
runtime checks as unverified. After reviewing the runtime and tool configuration,
use `--verify-project-runtime` to run those checks. See
[Runtime verification consent](manifest-command-trust.md#runtime-verification-consent).

Map each symptom to its likely ownership before changing code:

- Shell startup/profile changes: `lib/shell/` and
  `cli/bash/commands/basectl/subcommands/update_profile.sh`.
- Runtime shell behavior: `lib/bash/runtime/`.
- Public command dispatch and Bash command behavior: `bin/basectl`,
  `cli/bash/commands/basectl/`, and nearby BATS tests.
- Manifest and project-discovery behavior: `base_manifest.yaml`,
  `cli/python/` and integration tests when multiple commands
  interact.
- Python CLI and helper behavior: `cli/python/`.

## Python Unit Tests

Base-owned packages live under `cli/python/`; top-level contract tests live in
`tests/`. The standalone provider path ending in `base-cli/lib/python` is a
separate, real source root used to test the external `base-cli` checkout.

Python engine and helper behavior lives under `cli/python/**/tests/` and
the top-level `tests/` contract checks. These tests should cover parsing,
manifest merging, artifact decisions, JSON output, and error handling without launching public
shell commands. Monorepo-wide contract checks that inspect `STANDARDS.md`,
scan all production packages, or invoke shell files live under the top-level
`tests/` directory so they are not mistaken for tests of an installed Python
distribution.

Base supports the release-pinned `base-cli` v0.5.1 provider and compatible moving
source checkouts. CI runs a full Ubuntu source suite for each, plus installed
and explicit-source capability checks. Moving-source compatibility is a
development gate; the pinned release remains authoritative for release evidence.
The same checks run locally using the commands below.

From a Base source checkout with the standalone `base-cli` checkout next to it,
run the Python suite with the same source roots used by CI:

```bash
BASE_CLI_SOURCE_DIR=../base-cli/lib/python \
PYTHONPATH=../base-cli/lib/python:cli/python \
python -m pytest
```

If `base-cli` is not at `../base-cli`, replace that path in both assignments
with the absolute path to its `lib/python` directory. `BASE_CLI_SOURCE_DIR`
must point at a directory containing `base_cli/__init__.py`. The pinned
`base-cli` package installed from `requirements-dev.txt` is useful for package
metadata and tooling, but it is not a substitute for this source checkout:
the documented suite imports source-level APIs that the package does not
provide.

The Python CI job also measures coverage for production code under
`cli/python` and checkout-only release tooling under `tools/`:

```bash
BASE_CLI_SOURCE_DIR=../base-cli/lib/python \
PYTHONPATH=../base-cli/lib/python:cli/python \
python -m pytest \
  --cov=cli/python \
  --cov=tools \
  --cov-report=term-missing \
  --cov-report=json:coverage.json
python -m tests.coverage_gate coverage.json
```

The shared [coverage configuration](../.coveragerc) excludes Python test
modules, package initializers, and `__main__.py` entrypoints from the measured
source set and enables branch measurement. The release-train checker's existing
CLI scenarios also execute in-process, asserting matching exit status and JSON
against their end-to-end subprocess runs. Its remote checks run in-process too.
The ratchet checks the JSON report
separately at 85% statements, 76% branches, and 84% combined coverage. These
whole-point floors preserve the existing statement gate and leave a small
cross-version margin below the original measured 87.51%, 76.99%, and 84.94%
baseline. It also requires `tools/release_train_check.py` in the JSON report and
checks it separately at 72% statements, 57% branches, and 67% combined coverage.
Those floors reflect the existing tests' measured 72.12%, 57.63%, and 67.70%,
from those same scenarios; a checker regression cannot hide in suite totals.
The terminal report keeps per-file missing lines and partial branches visible,
while the ratchet prints every metric and names any failed threshold.

This is a regression guard, not a claim that every module has ideal behavioral
coverage. Raise a floor deliberately as lower-covered areas gain focused tests;
do not lower one merely to make a change pass. To prove the failure behavior
locally without changing production code, run
`python -m pytest tests/test_coverage_gate.py -k fails`.

## Bash Command And Runtime Tests

BATS tests next to Bash commands and Base runtime helpers cover shell parsing,
dispatch, small command contracts, and failure messages. Keep these focused on
one command or helper at a time. Reusable Bash library tests live in the
standalone `base-bash-libs` repository.

Before running source-checkout BATS tests for the first time, clone the reusable
Bash library and shared Python framework checkouts next to Base:

```bash
git clone https://github.com/basefoundry/base-bash-libs.git ~/work/base-bash-libs
git clone https://github.com/basefoundry/base-cli.git ~/work/base-cli
```

From a source checkout, run the full command/library suite through:

```bash
env -u BASE_HOME ./bin/base-test
```

`bin/base-test` preflights the Bash dependency before starting the
source-checkout BATS suite. The full suite expects Base to resolve the external
reusable Bash libraries and the standalone `base-cli` package. A normal
`~/work/base` checkout uses sibling `~/work/base-bash-libs` and
`~/work/base-cli`
automatically. A linked issue worktree under `~/work/base-worktrees/<slug>` is a
nonstandard layout because the sibling lookup would search
`~/work/base-worktrees/base-bash-libs` and `~/work/base-worktrees/base-cli`.
For the standard contributor checkout shape, point Base at the reusable Bash
library explicitly and either place `base-cli` at the expected sibling path or
set `BASE_CLI_SOURCE_DIR`:

```bash
BASE_BASH_LIBS_DIR=~/work/base-bash-libs/lib/bash \
BASE_CLI_SOURCE_DIR=~/work/base-cli/lib/python \
env -u BASE_HOME ./bin/base-test
```

`basectl test base` delegates to the same runner when the `base` project
resolves to a source checkout. In a packaged install such as Homebrew,
`basectl test base` is package-aware: it runs the packaged Python test layer and
skips source-checkout-only BATS and integration tests with a message pointing
back to the source checkout command above.

### Declared test requirements

A project can declare a repository-local Python requirements file alongside its
test command:

```yaml
test:
  command: pytest tests/
  requirements: requirements-dev.txt
```

Base supports direct package names with optional exact `==` versions in this
file. Package extras such as `package[feature]==1.0` are unsupported and produce
`BASE-P180`; Base cannot verify their dependencies from the base distribution
alone. Declare the required direct packages explicitly, or use the project's
dependency manager for extras. `basectl setup <project>` installs the file into the routed project
virtual environment. `basectl check <project>` and `basectl doctor <project>`
validate the requirements file statically and report package readiness as
unverified (`BASE-P181`). Add `--verify-project-runtime` after reviewing the
project runtime to probe installed packages. `basectl test <project>` requires
manifest command approval before running that executable preflight and starts
the test command only when the environment is ready. Paths outside the project root, unsupported requirement
syntax, and uv-managed projects using this field fail closed; uv projects
should declare test dependencies in `pyproject.toml` and use `uv sync`. If
the test dependencies are an optional uv group, declare it directly in the
manifest so setup and test use the same environment contract:

```yaml
test:
  command: ./tests/full_validate.sh
  runner: uv
  uv_extras: [dev, benchmark]
```

Base then selects those groups during `basectl setup <project>` and invokes
the test through `uv run --extra ...`, without requiring a separate manual
installation step.

`basectl setup --dry-run --manifest <path>` previews virtualenv creation and
requirements installation even before the project's virtualenv exists. The
preview runs through Base's interpreter and does not create, recreate, or
install into the project environment; `--recreate-venv --dry-run` also preserves
an existing environment.

Base deliberately uses command-focused BATS regression coverage plus ShellCheck
as the Bash equivalent instead of a line percentage. Contributors changing a
public command or runtime branch must add or update a focused BATS assertion,
then run that test and the full `bin/base-test` suite. Linux CI runs the complete
BATS command matrix and ShellCheck on tracked shell files, so missing behavioral
coverage or unsafe shell changes block the pull request.

This policy avoids adding `kcov` or `bashcov`, whose tracing and platform
requirements would make the macOS/Linux signal inconsistent and whose sourced
shell-line percentages do not establish command behavior. Revisit the decision
if a portable tool can report command-path coverage without changing Base's
runtime behavior; until then, command-focused tests are the reviewed coverage
unit and the required CI signal.

## Integration Tests

Integration tests live under `tests/integration/`. They run real `basectl`
launchers against a temporary `HOME`, temporary workspace, copied Base runtime,
and fake project repositories. External platform tools such as `brew` and
`xcode-select` are stubbed so the suite stays deterministic, network-free, and
safe for local machines and CI.

Add integration coverage when a change affects:

- workspace discovery across Base and project repositories
- `basectl setup`, `check`, `doctor`, or `test` working together
- shell profile update behavior
- installation layout assumptions, including Homebrew-style Base homes
- public command behavior that cannot be proven by a single command unit test

The default integration suite should not install real Homebrew packages, edit
real shell startup files, depend on network access, or mutate repositories
outside the temporary BATS workspace.

## External Base Demo E2E

The [Base Demo E2E workflow](../.github/workflows/base-demo-e2e.yml) runs the
macOS product loop against the real `basefoundry/base-demo` repository on a
nightly schedule and through `workflow_dispatch`. It sets up and checks the
demo, approves its reviewed manifest, then runs the declared test and
non-interactive demo commands. The job provisions Go and OpenJDK 17, sets
`BASE_DEMO_FULL_VALIDATION=1`, and requires the Go, Python, Gradle, and Maven
live HTTP markers from the demo test log. Use the workflow input to validate a
specific `base-demo` branch, tag, or commit; the log records the exact Base,
demo, `base-cli`, and `base-bash-libs` commits used on the macOS 14 support
platform. The hosted job currently runs on the pinned macOS 15 runner because
the macOS 14 image is being retired.

This job is intentionally separate from Base's own test matrix because it
validates an external manifest and project contract. Its grouped CI output
labels the likely owner as either `Base bug` or `base-demo manifest needs
updating`, while keeping a per-command temporary log path available during the
runner for triage.

Run only integration tests with:

```bash
BASE_INTEGRATION_PYTHON="$HOME/.base.d/base/.venv/bin/python" \
  bats tests/integration/base_workflows.bats
```

## Comparing generated workflows

Base copies two workflow templates byte for byte. The
[sidecar](../governance/generated-artifacts.json) declares the whole-file scope,
source, output, writer and versioned reproduction procedure for each pair.
The writers in [repo.sh](../cli/bash/commands/basectl/subcommands/repo.sh)
implement `copy-v1` by streaming the template without substitutions.

| Authoritative template | Generated Base workflow |
| --- | --- |
| `templates/issue-branch-policy.yml` | `.github/workflows/issue-branch-policy.yml` |
| `templates/project-intake.yml` | `.github/workflows/project-intake.yml` |

Edit the template first. Reproduce the corresponding workflow by copying that
entire file unchanged, including line endings. Review both paths together.
Other files and mixed manual/generated sections stay outside this comparison.
Keep reviewing manual sources against implementation until each has its own
generator and check under [DESIGN §12.8](governance/DESIGN.md#128-reference-and-release-notes--decided).

### Local comparison

Use a trusted Base checkout containing the reviewed helper. Choose a separate,
stable, read-only candidate snapshot under a trusted parent directory. Use an
unprivileged account without credentials and a trusted Python 3.10+ interpreter
on macOS or Linux. Start in the trusted checkout. Replace the example absolute
path with the candidate root. Never run the candidate's copy of the helper.

```bash
python3 -I -S -B tests/generated_artifacts.py /absolute/path/to/candidate
```

Isolated startup excludes candidate imports, site initialization and bytecode
writes. The trusted [helper](../tests/generated_artifacts.py) accepts only its
fixed declarations. It reads UTF-8 JSON up to 4 KiB and compares each raw file
up to 1 MiB. It uses no candidate command, Git operation, network request or
file write. The allowlist does not follow instructions in submitted data.

- `match` on stdout means the template and workflow bytes agree. Review their
  behavior and the writer separately. Matching bytes establish neither safety
  nor who edited them.
- `WARNING drift` on stderr identifies the pair to inspect. Check the proposed
  source and reproduce the copy in your authoring checkout.
- `WARNING incomplete` means comparison could not establish consistency.
  Check the sidecar against the trusted declaration, then check access, sizes
  and file types. Use nonempty regular files without symbolic or hard links.
  Missing or ambiguous provenance invalidates both pairs. Repeated reads can
  detect instability but cannot guarantee a snapshot against concurrent writers.

For example, changing only the intake template should report a match for branch
policy and a drift warning for intake. Findings exit zero. Inspect both records,
as exit status alone cannot establish a match. Invalid argument count exits 2.
Run `python3 -m pytest -q tests/test_generated_artifacts.py` for the synthetic
fork and reader fixtures.

This comparison is local and advisory. Existing workflow tests still apply.
For rollback, resume manual byte comparison and revert the marker, helper,
fixtures and guidance together. No deployed state changes. See
[the implementation plan](governance/IMPLEMENTATION-PLAN.md#8-document-ownership-release-notes-and-stage-end-control)
for shared checks and hosted rollout boundaries.

## Contract Checks

Contract checks are the narrow review-hardening layer for documented behavior
that has drifted in past reviews: workflow policy, workspace manifest URL
policy, project installer integrity, and CLI docs/help/completion alignment.
They are mapped in [Base Contracts](contracts.md).

Run the current contract slice with:

```bash
tests/contracts/run.sh
```

Use this runner before or during large review-batch triage, and for PRs that
edit the mapped contract areas. It composes existing focused tests and should
stay smaller than the full source-checkout suite.

### Comparing pinned and moving base-cli providers

Keep the release pin intact in `requirements-dev.txt`. Clone an independent
pinned checkout and run Base's complete suite with each provider explicitly:

```bash
git clone --branch v0.5.1 --depth 1 https://github.com/basefoundry/base-cli.git ../base-cli-pinned
env -u BASE_HOME BASE_CLI_SOURCE_DIR=../base-cli-pinned/lib/python ./bin/base-test
env -u BASE_HOME BASE_CLI_SOURCE_DIR=../base-cli/lib/python ./bin/base-test
```

For the documented sibling path, unset `BASE_CLI_SOURCE_DIR` and run
`env -u BASE_HOME ./bin/base-test` with `base-cli` next to Base. Set
`BASE_BASH_LIBS_DIR` too when that sibling is not present. To check installed
capabilities independently of source overrides, use the selected Python:

```bash
env -u BASE_CLI_RUNTIME_SOURCE_ROOT BASE_CLI_SOURCE=pip \
  ~/.base.d/base/.venv/bin/python -I \
  "$PWD/cli/python/base_cli_adapters/module_entrypoint.py" --check-provider
```

The check prints the selected provider location. Missing required capabilities
fail with repair guidance. A source override must be repaired or removed before
an installed pin can take effect; see [provider compatibility](base-cli.md#standalone-provider-resolution).

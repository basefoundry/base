# Manifest Command Trust

Base project manifests can declare commands that run project-owned shell code.
Those declarations are useful because they make project workflows discoverable,
but they also create a local trust boundary: cloning or pulling a repository
should not by itself imply consent to execute that repository's commands.

This document defines the allow model for manifest-declared command execution.

## Goals

- Require explicit local approval before first execution of manifest-declared
  project code from an unfamiliar repository.
- Keep read-only inspection paths available before approval.
- Re-require approval when the manifest command contract changes.
- Store approval in Base-managed local state, not in the project repository.
- Behave predictably in non-interactive shells and CI.

## Non-Goals

- Do not sandbox project commands.
- Do not claim that linting or approval makes hostile project code safe.
- Do not block read-only manifest validation or workspace reporting.
- Do not make workspace clone or workspace pull imply command execution trust.

## Commands Covered

Base requires an allow record before commands that execute manifest-declared
project code:

- `basectl test [project]`
- `basectl run [project] <command>`
- `basectl build [project] [target...]`
- `basectl demo [project]`
- `basectl activate <project>` when it will source `activate.source` entries

These paths remain allowed before approval because they inspect or report
without executing project runtimes or delegated tool configuration:

- `basectl projects list`
- `basectl workspace status`, `check`, and `doctor`
- `basectl run [project] --list`
- `basectl build [project] --list`
- `basectl test [project] --dry-run`
- `basectl run [project] <command> --dry-run`
- `basectl build [project] [target...] --dry-run`
- `basectl demo [project] --dry-run`
- `basectl check [project]` and `basectl doctor [project]`
- `basectl export-context [project]`

Setup delegates such as Brewfiles, `mise install`, and artifacts are separate
trust boundaries. Project-originated IDE mutations have their own explicit
approval boundary: `basectl setup --dry-run` shows the complete app, extension,
and user-settings plan, and applying that plan requires
`--allow-project-ide-mutations`. `--yes` never supplies this approval. This
keeps command execution trust and machine-wide IDE mutation consent separate.

`mise` configuration trust remains owned by mise. A disposable CI checkout that
declares `.mise.toml` must explicitly trust that reviewed file before running
`basectl setup`; use a path-scoped command such as `mise trust
/workspace/base-demo/.mise.toml`. This does not trust the user's whole home
directory, and it does not grant Base manifest-command approval. CI should keep
this provider trust step separate from `basectl trust allow <project>`.

## Runtime verification consent

Project `check` and `doctor`, workspace `check` and `doctor`, and workspace
status/onboarding inspect manifests, files, and environment presence by default.
An executable file is reported as `present_unverified`, not proof of a working
runtime. Package inventories and Brewfile, mise, or uv configuration checks
remain unverified when they would execute project-controlled inputs.

After reviewing the project interpreter and tool configuration, opt in for one
invocation:

```bash
basectl check --manifest /absolute/project/base_manifest.yaml --verify-project-runtime
basectl workspace doctor --workspace /absolute/workspace --verify-project-runtime
```

`--verify-project-runtime` permits those probes to execute code. It is supported
only by project and workspace check/doctor. `--yes` and a saved manifest command
approval never enable it implicitly. The identity below excludes ambient
interpreters, installed packages and undeclared tool configuration. Test execution
requires manifest command approval before its executable requirements preflight.

Base-owned inspection modules run with Python's isolated import mode and the
selected Base/base-cli source roots. They preserve the current directory for
project discovery without importing modules from that directory or inherited
`PYTHONPATH`. Base uses its own interpreter even in an active project environment;
`BASE_SETUP_VENV_DIR` can select that Base environment. The selected Base runtime
and explicit provider source overrides remain trusted inputs.

## Trust Identity

Inspect from a trusted Base checkout outside the target. A test on a linked
worktree, detached checkout or stack member requires approval for that exact
revision. Manual worktrees and review checkouts follow the same rule. A
workspace test checks each selected target before starting the first test
and checks it again immediately before launch.

| Target | `test`, including `workspace test` | `run`, `build`, `demo`, `activate` |
| --- | --- | --- |
| Primary checkout on a branch | Path and digests | Path and digests |
| Linked, detached or stack | Revision and clean state | Path and digests until S2 |

For example, updating a primary branch without changing the manifest or
requirements keeps its approval. A review refresh changing only a tracked
script at the same path blocks tests with `head_changed`. Review the new
source, check the exact target root and inspect the identity again. These
steps are for operators authorized to execute project code. Reviewers must
continue to follow the [review restrictions](github-workflow.md#review-worktrees).

```bash
basectl trust status demo --workspace /work/reviews --format json
basectl test demo --workspace /work/reviews --dry-run
# Only after reviewing the source and pin from revision.identity_sha256
basectl trust allow demo --workspace /work/reviews --identity-sha256 "$REVIEWED_PIN"
```

A missing or mismatched pin writes no approval. Use `--other-commands` on
`trust status` and `trust allow` to select the separate path-based scope for
a revision-bound project. This never grants revision-bound test approval.
A caller selecting stack members must set `BASE_TEST_STACK=1` throughout
inspection, approval and execution, including for attached branches.
This input can only require the tighter scope. Stack orchestration and
aggregate plan approval remain separate work.

### Path and digests

The key combines canonical root and manifest path with the raw SHA-256
digests of the manifest and declared test requirements. Git HEAD and a
sanitized remote, when available, are audit metadata in this mode.

> Approval is bound to the base_manifest.yaml SHA-256 and declared local test
> requirements SHA-256. Manifest or declared test requirements changes invalidate
> approval; referenced scripts, direct executable files, Git HEAD, and uncommitted
> working-tree changes are not independently verified or bound to approval. Re-review
> those inputs before execution after repository changes.

### Revision and clean state

> Test approval binds the exact Git HEAD, tree, tracked files, declared inputs and
> controller. Staged, tracked and non-ignored untracked changes block tests.
> Ignored artifacts are reported separately. Other manifest commands still require
> separate manifest and test-requirements approval.

Revision records use schema 2 and allow only `test`. The digest covers a
sorted JSON object with `identity_version: 2`, canonical project root and
manifest, repository common Git directory, mode, commit, tree, clean flag
and the external controller's absolute launcher, digest and Git revision.
The sorted `inputs` map binds `manifest`, `test_requirements`,
`dependency_bindings` (resolved paths and digests of declared requirements,
mise configuration and activation sources), and `runtime` (resolved virtual
environment location and uv selection). Extra or unsupported inputs, including
future workspace and BOM bindings, invalidate the match. Schema 1 cannot
authorize a revision-bound test.

The controller compares the full resolved command protocol with the reviewed
route. A workspace child receives the root, identity digest, controller and
plan digest through `BASE_TEST_EXPECTED_PLAN`. The trusted launcher verifies
these constraints and current approval before the requirements probe and
again before running the command. An external controller needs a readable
Git revision. A controller within the target cannot grant its own approval.

A blocked status explains the cause, including `worktree_dirty`,
`submodule_unsupported`, `head_missing`, `git_unavailable`, `runtime_changed`
or `controller_changed`. Resolve the cause and inspect again. The workspace
JSON includes the initial `trust_preflight` per test, and `detail` identifies
a later launch refusal. `ignored_count` counts Git's ignored entries, including
directories. Ignored content outside the declared bindings, installed tools,
virtual environment contents, PATH and other ambient inputs still require
operator scrutiny. Concurrent edits after a check remain possible.

Example excerpt from the status of a linked test target, with the digest abbreviated:

```json
{
  "status": "blocked",
  "reason": "head_changed",
  "revision": {"identity_version": 2, "mode": "linked", "identity_sha256": "<sha256>", "ignored_count": 1},
  "trust_scope": {
    "approval_basis": "revision_v2",
    "commands": ["test"],
    "manifest_changes_invalidate": true,
    "declared_test_requirements_changes_invalidate": true,
    "referenced_script_changes_invalidate": true,
    "direct_executable_file_changes_invalidate": true,
    "git_head_changes_invalidate": true,
    "working_tree_changes_invalidate": true
  }
}
```

The script and executable flags cover tracked files in this mode.

## Local State

Base stores allow records under Base-managed local state:

```text
~/.base.d/trust/manifest-commands/
  <identity-key>.json
```

Path-based records use schema version `1`:

```json
{
  "schema_version": 1,
  "allowed_at": "2026-07-03T12:00:00Z",
  "allowed_by": "local-user",
  "base_version": "1.5.0",
  "project": {
    "name": "demo",
    "root": "/Users/rameshhp/work/demo",
    "manifest": "/Users/rameshhp/work/demo/base_manifest.yaml",
    "manifest_sha256": "<sha256>",
    "git_root": "/Users/rameshhp/work/demo",
    "origin": "https://github.com/example/demo.git",
    "head": "<commit-sha>"
  },
  "allowed_commands": ["test", "run", "build", "demo", "activate"]
}
```

Writes should be atomic: write a temporary file in the same directory, then
rename it into place. Base should never write allow records into project
repositories.

## User-Facing Flow

Use the focused trust command to inspect, allow, or revoke approval:

```bash
basectl trust status [project] [--workspace <path>] [--format text|json] [--other-commands]
basectl trust allow <project> [--workspace <path>] \
  [--identity-sha256 <sha256> | --other-commands] [--manifest-sha256 <sha256>] [--test-requirements-sha256 <sha256>]
basectl trust revoke <project> [--workspace <path>]
```

With a project, `trust status` reports that one manifest. Without a project, it
reports every discovered project whose manifest declares an executable test,
run, build, demo, or activation surface. Metadata-only manifests are omitted so
workspace onboarding does not suggest unnecessary approval.

In the default terminal text view without a project, `trust status` prints a
compact workspace table with blocked projects first, a short reason for each
status, and aggregate allowed/blocked counts. It states the trust-scope limit
once and points to `basectl trust status <project>` for the detailed identity,
review, and allow guidance. An explicit project keeps the detailed text report;
JSON/YAML/CSV/TSV workspace output keeps its existing schema and columns. The
summary labels `Approval stale: manifest` and `Approval stale: test reqs` mean
the corresponding manifest-command or declared test-requirements contract
changed since approval.

For schema-v1 compatibility, explicit single-project JSON continues to report
the underlying allow-record state, including `status: blocked` and an
`allow_command` for a metadata-only manifest. Human text reports that approval
is not required, and the project-less workspace view omits that manifest. The
existing `status`, `reason`, and conditional `allow_command`/`record` meanings
are unchanged.

`basectl trust allow` prints the exact identity being approved and requires the
supplied `--manifest-sha256` to match when that option is present. That flag is
useful for scripted, non-interactive approval after a prior review step.

When the manifest declares a test-requirements file, the identity also includes
its raw SHA-256 digest. Supply `--test-requirements-sha256` to require that
reviewed file to match before approval. For a command-bearing project whose
manifest has test requirements, automation should bind both inputs:

```bash
basectl trust allow base-demo \
  --manifest-sha256 "$EXPECTED_BASE_MANIFEST_SHA256" \
  --test-requirements-sha256 "$EXPECTED_TEST_REQUIREMENTS_SHA256"
```

The requirements guard is only applicable when the manifest resolves a
requirements file. A missing or mismatched digest fails closed; it does not
infer trust from a file name, Git revision, or the requirements file's encoding.
This guard protects the file used by the test preflight. Revision approval
also covers tracked scripts.

Use `basectl trust revoke demo` **before** refreshing to remove the current
revision record. Restoring a previously approved clean revision can match
its saved record again. Restore that exact identity to revoke it in S1.
S2 adds stale per-head management. Revocation also removes all path-based
approval records for the resolved
canonical project root and manifest path, including earlier manifest and
declared test-requirements revisions. Same-named projects in other checkouts
retain their approvals. Repeating revocation is safe. Unidentified malformed
records are left untouched and cannot supply a valid approval; a record read
or deletion failure is reported as an error instead of successful revocation.

When execution is blocked, commands fail before project environment activation
and before changing into project directories:

```text
ERROR: Manifest-declared commands are not allowed for project 'demo' on this machine.
Project root: /Users/rameshhp/work/demo
Manifest: /Users/rameshhp/work/demo/base_manifest.yaml
Manifest SHA-256: <sha256>
Origin: https://github.com/example/demo.git

Review first:
  basectl run demo --list
  basectl build demo --list
  basectl test demo --dry-run
  basectl demo demo --dry-run
  Inspect activate.source entries in /Users/rameshhp/work/demo/base_manifest.yaml before running 'basectl activate demo'.

Allow after review:
  basectl trust allow demo --manifest-sha256 <sha256>
```

If a record exists for the same project root but a different manifest digest,
the error says the manifest command contract changed and shows both the recorded
and current digest.

## Non-Interactive And CI Behavior

Manifest command execution must fail closed in non-interactive shells when no
matching allow record exists. It should not prompt, wait for input, or infer
trust from `CI=true`.

For a primary attached checkout, an authorized CI job can explicitly allow
the reviewed digests. A detached CI checkout also requires a trusted external
controller and the reviewed revision pin described above.

```bash
basectl trust allow base-demo --manifest-sha256 "$EXPECTED_BASE_MANIFEST_SHA256"
basectl test base-demo
```

If a workflow cannot precompute the digest, it may run `basectl trust status
base-demo --format json` first, review the emitted `manifest_sha256` in a prior
step, and then call `trust allow` with that digest.

`basectl trust status <project> --format json` returns a structured payload:

```json
{
  "schema_version": 1,
  "status": "blocked",
  "reason": "not_allowed",
  "project": {
    "name": "demo",
    "root": "/Users/rameshhp/work/demo",
    "manifest": "/Users/rameshhp/work/demo/base_manifest.yaml",
    "manifest_sha256": "<sha256>",
    "origin": "https://github.com/example/demo.git",
    "head": "<commit-sha>"
  },
  "trust_scope": {
    "approval_basis": "base_manifest.yaml_sha256+declared_test_requirements_sha256",
    "declared_test_requirements_changes_invalidate": true,
    "manifest_changes_invalidate": true,
    "referenced_script_changes_invalidate": false,
    "direct_executable_file_changes_invalidate": false,
    "git_head_changes_invalidate": false,
    "working_tree_changes_invalidate": false
  },
  "allow_command": "basectl trust allow demo --manifest-sha256 <sha256>"
}
```

The project-less workspace form preserves each project payload under a
versioned collection:

```json
{
  "schema_version": 1,
  "projects": [
    {
      "schema_version": 1,
      "status": "blocked",
      "reason": "not_allowed",
      "project": {
        "name": "demo",
        "manifest_sha256": "<sha256>"
      },
      "allow_command": "basectl trust allow demo --manifest-sha256 <sha256>"
    }
  ]
}
```

Execution commands print the text block above and exit non-zero; JSON remains on
`basectl trust status --format json`.

## Implementation Slices

1. [#1381](https://github.com/basefoundry/base/issues/1381): add trust identity
   computation, local JSON storage, and `basectl trust status|allow|revoke` with
   Python unit tests.
2. [#1382](https://github.com/basefoundry/base/issues/1382): add Bash
   enforcement before `test`, `run`, `build`, `demo`, and activation source
   execution. Preserve `--dry-run` and `--list` inspection paths.
3. [#1973](https://github.com/basefoundry/base/issues/1973): require explicit
   consent for project-originated IDE app, extension, and user-setting
   mutations; show the complete dry-run plan; and document that command trust
   is bound to the manifest digest only.
4. [#2642](https://github.com/basefoundry/base/issues/2642) S1 adds exact
   revision approval for tests in linked, detached and stack targets.

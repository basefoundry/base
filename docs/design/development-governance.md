# Development Governance Design

Status: implemented architecture

## Purpose

Keep issue-backed delivery, independent review, repository metadata and maintainer authority consistent and auditable.

Requirements: [PRD — Repository And Release Workflow](../product-requirements.md#repository-and-release-workflow) ([S2 input lines 187–201](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L187-L201)).

## Boundaries

GitHub issues, pull requests and Projects remain the durable execution state. Area names classify responsibility rather than implementation language. Author preparation, independent review, Ready and merge are separate authorities. [DESIGN §14.7](../governance/DESIGN.md#147-human-approval-gates) defines when the maintainer can delegate the last two; this design grants neither.

## Concepts

One owning issue may have named slices. A PR states its issue relationship and impact. The shared Area vocabulary and longest-prefix path map provide primary classification while secondary impacts remain explicit. Dated rollout instructions below are historical provenance, not current authorization.

## How it works

[`base_github_projects`](../../cli/python/base_github_projects/) supplies Project modeling and integration. The [Base profile](../governance/BASE-PROFILE.md) identifies configured tools/accounts, [DESIGN](../governance/DESIGN.md) owns governance rules, and [GitHub Workflow](../github-workflow.md) defines their operational application. The original vocabulary and marker-delimited tables move together below without changing their cells.

Historical reading note: #2832 S1 rollout statements below retain their original dated context; consult live Project state and the linked reconciliation for subsequent work. The shared option definitions remain the single purpose catalog.

### Area path map

The approved #2832 S1 proposal is `2832-S1-P1-20261221`, mapping-record SHA-256
`8ec31d2bb4303a81d3f900caa348fd88c3bfe844d7b19f3c208d1f64681c1ff2`. The [S1 inventory and open-item remap](../governance/reconciliations/2832-s1.md)
records its capture and approval provenance. S1 establishes the repository
contract; live Project definitions and assignments remain unchanged until the
separately authorized S2. #2676 extends this subsection; #2834 owns later
documentation reorganization. This does not settle broader O6/O7 document homes.

Use the [canonical Area definition and qualification rule](../governance/DESIGN.md#103-areas-labels-and-views)
to classify the responsibility a change serves. A command's language, namespace,
tests or topical documentation do not determine its Area. Record
secondary impacts separately; this map is a primary responsibility anchor, not
proof that a change affects only one Area. Mixed singleton files retain their
primary anchor, with other responsibilities assessed for the actual change.



#### Effective vocabulary and boundaries

All fourteen Areas below are **shared**; Base has no Base-specific Area extras.
Their one-line purposes are recorded once as the [shared option purposes](../../cli/python/base_github_projects/project_model.py).
The effective set is those shared options plus any repository-specific extras;
Base's `.github/base-project.yml` and issue form list the effective set in full.
The table records boundaries, not a second active-purpose catalog.

<!-- area-vocabulary:start -->

| Area | Placement | Scope | Exclusions | Examples |
| --- | --- | --- | --- | --- |
| Workspace | Shared | Repository-set discovery, membership, multi-repository state, coordination and stack composition. | Single-repository baseline mechanics (Repository Management); shared context delivery (Onboarding & Handoff). | workspace status; stack plan; #1578 |
| Project Contract | Shared | Project-level model/loader/schema/versioning, validated configuration and dependency declarations. | Executing/reconciling declarations (Provisioning/Execution Runtime); workflow policy encoded in them (Development Governance). | #1610; #1613; #2643 |
| Provisioning | Shared | Dependency/artifact reconciliation, IDE/environment adapters, project readiness and setup probes. | Installing/updating Base itself (Release & Distribution); shared diagnostic evidence mechanisms (Diagnostics & Observability). | setup project; #1574; #947 |
| Execution Runtime | Shared | Launchers, interpreter/provider selection, subprocess environment, explicit activation and shell startup. | Generic libraries owned by base-cli/base-bash-libs; common CLI presentation (CLI Experience). | base-wrapper; activate; #1611 |
| CLI Experience | Shared | Shared command metadata and interface standards across commands. | A command's functional behavior, which stays with its owning responsibility. | #1606; common help/completions |
| Diagnostics & Observability | Shared | Common diagnostic envelopes, finding registry, evidence persistence, logs/history, usage accounting. | Feature-specific checks and every JSON output; those stay with their capability. | history/logs; #2577; #2864 |
| Onboarding & Handoff | Shared | First-day guidance, workspace briefs, local context exports, prompts and handoff bundles. | Review authority/policy (Development Governance); documentation publishing/search machinery (Documentation). | export-context; agent-brief; #1562 |
| Repository Management | Shared | Single-repository creation, clone, remote/baseline repair and scaffold mechanics. | Multi-repository coordination (Workspace); governing issue/review policy (Development Governance). | repo init; #2736; #2737 |
| Development Governance | Shared | Issues, PRs, reviews, Project schemas/views, claims, policy and governed delivery automation. | Security authorization boundaries (Security & Trust); general-purpose shared logging (Diagnostics & Observability). | gh review; Project views; #2832 |
| Security & Trust | Shared | Authorization and trust decisions, security boundaries, threat models, hardening and scanner policy. | Every security-related fix or test in another capability. | trust allow; #2642; #2589 |
| Release & Distribution | Shared | The product itself and its runtime dependencies, release BOM, publishing and lifecycle delivery. | Preparing a user's project dependencies (Provisioning); shared matrix strategy (Quality Engineering). | bootstrap/update/uninstall; release BOM |
| Quality Engineering | Shared | Shared runners, fixtures, canaries, coverage, matrix strategy, CI reliability and platform evidence. | A feature's ordinary tests and topical docs. | base-matrix; #2791; #2827 |
| Documentation | Shared | Canonical document organization, indexes/search, generated-document provenance and drift machinery. | Every Markdown change or topical guide; those follow the documented capability. | #2675; #2834; #2586 |
| Product | Shared | Product intent, whole-product architecture, platform decisions, roadmap, community and adoption evidence. | Operational policy, feature work, tests and docs merely defaulted to Product. | PRD; #1616; #2271 |

<!-- area-vocabulary:end -->

Project Contract supplies declarations to Provisioning and Execution Runtime;
Security & Trust guards execution and authorization. Capabilities publish
evidence through Diagnostics & Observability for Onboarding & Handoff.
Repository Management owns individual baseline mechanics; Development Governance
owns issue/review/Project policy. Quality Engineering and Documentation own
shared mechanisms, while ordinary tests and topical guides follow their feature.
Base consumes generic framework/library behavior from `base-cli` and
`base-bash-libs`; those repositories retain ownership of their reusable code.



#### Historical options and replacement

Workspace (`8584d949`) and Product (`81ea81f3`) keep their names, IDs, GRAY colors
and existing source purposes. Their originally empty live descriptions are
filled only by S2. No clarify disposition changes their meaning.

The following ten options leave active repository choices in S1. Their **live
retirement dates are pending S2**. Keep each original Project-local ID, name and
color, every closed assignment, and the exported original live description.
Never rename/recolor/delete an option or repurpose its historical meaning.
When a Project-local zero-open-use gate passes, record its actual UTC retirement
date in the linked issue journal and mark its description
`Retired <date>; use <replacement>.` followed
by its original purpose. Use the linked item-level remap for split cases.

| Historical option | Original ID | Color | Original purpose | Destinations in approved open-item rows | Live retirement date |
| --- | --- | --- | --- | --- | --- |
| Manifest | `506c9f7e` | GRAY | Manifest schema and project contract handling. | Project Contract; Provisioning; Repository Management; Security & Trust | Pending S2 |
| Runtime | `38960876` | GRAY | Activation, shell runtime, and environment behavior. | Execution Runtime | Pending S2 |
| Python | `ff38065e` | GRAY | Python command packages and shared Python helpers. | Workspace; Project Contract; Quality Engineering | Pending S2 |
| Shell | `30a600fd` | GRAY | Shell libraries, completions, and startup files. | Execution Runtime; Quality Engineering | Pending S2 |
| Docs | `017e569c` | GRAY | Documentation and AI context. | Diagnostics & Observability; Onboarding & Handoff; Development Governance; Quality Engineering; Documentation; Product | Pending S2 |
| CI | `7d31131a` | GRAY | Continuous integration and validation automation. | Execution Runtime; Development Governance; Release & Distribution; Quality Engineering; Documentation | Pending S2 |
| Packaging | `5a8e5611` | GRAY | Release, Homebrew, installer, and distribution work. | Development Governance; Release & Distribution; Quality Engineering | Pending S2 |
| CLI | `e1fb6dc9` | GRAY | Command surface and user-facing CLI behavior. | Workspace; Execution Runtime; CLI Experience; Diagnostics & Observability; Onboarding & Handoff; Development Governance; Release & Distribution; Quality Engineering; Documentation | Pending S2 |
| Setup | `e615ff7c` | GRAY | Installation, setup, check, and doctor behavior. | Provisioning; Release & Distribution; Quality Engineering; Product | Pending S2 |
| Security | `4edeb054` | GRAY | Permission, secret-handling, and hardening work. | Development Governance; Security & Trust | Pending S2 |

The destination column describes this open-item snapshot, not a blanket
classification rule. Shell/Python code follows its function, including runtime
integration, common CLI behavior and feature-specific responsibilities. Setup
splits project preparation, Base distribution and shared diagnostics; topical
docs/tests follow their feature. Use the complete prefix/item maps for these
splits. Actual per-Project retirement dates belong in S2's issue journal; S2
changes no repository content.

S2 creates twelve new GRAY options, preserves the two kept options, and retains
the ten historical options: fourteen active and twenty-four physical options per
Project. On Projects #7 and #10, S2 preserves the original options in their
relative order and appends new active options in the approved vocabulary order.
Ramesh accepted this ordering in the
[A2 disposition](https://github.com/basefoundry/base/issues/2832#issuecomment-7950980541).
Option IDs and translation/rollback keys are always scoped by Project and field,
even where original option IDs coincide.



#### Prefix rules

Each row below is one literal repository-relative prefix. The **longest matching
prefix** decides; there are no globs or Area aliases. A `Mixed` directory has
exception rows for its functional descendants. Directory rows can be fully
shadowed by those exceptions while still documenting the boundary. `Unmapped`
requires a reason. New tracked paths must resolve without adding another catalog.

<!-- area-path-map:start -->

| Prefix | Area | Boundary / reason |
| --- | --- | --- |
| `.ai-context/` | Onboarding & Handoff | Mixed; longer prefixes select functional owners |
| `.ai-context/ARCHITECTURE.md` | Onboarding & Handoff | Example exception for the mixed directory's default responsibility. |
| `.ai-context/prompts/product-self-review.md` | Product | Functional responsibility. |
| `.codex/skills/base-release-train/` | Release & Distribution | Functional responsibility. |
| `.codexignore` | Development Governance | Functional responsibility. |
| `.coveragerc` | Quality Engineering | Functional responsibility. |
| `.github/` | Development Governance | Mixed; longer prefixes select functional owners |
| `.github/workflows/` | Development Governance | Mixed; inherited default, with explicit functional exceptions |
| `.github/workflows/base-check.yml` | Quality Engineering | Functional responsibility. |
| `.github/workflows/base-demo-e2e.yml` | Quality Engineering | Functional responsibility. |
| `.github/workflows/copilot-setup-steps.yml` | Onboarding & Handoff | Functional responsibility. |
| `.github/workflows/downstream-version-bumps.yml` | Release & Distribution | Functional responsibility. |
| `.github/workflows/ecosystem-release-bom.yml` | Release & Distribution | Functional responsibility. |
| `.github/workflows/issue-branch-policy.yml` | Development Governance | Example exception for the mixed directory's default responsibility. |
| `.github/workflows/pylint.yml` | Quality Engineering | Functional responsibility. |
| `.github/workflows/release-train-policy.yml` | Release & Distribution | Functional responsibility. |
| `.github/workflows/skills.yml` | Onboarding & Handoff | Functional responsibility. |
| `.github/workflows/tests.yml` | Quality Engineering | Functional responsibility. |
| `.github/workflows/windows-contract.yml` | Quality Engineering | Functional responsibility. |
| `.gitignore` | Quality Engineering | Functional responsibility. |
| `.pylintrc` | Quality Engineering | Functional responsibility. |
| `.release/` | Release & Distribution | Functional responsibility. |
| `AGENTS.md` | Development Governance | Functional responsibility. |
| `base_init.sh` | Execution Runtime | Functional responsibility. |
| `base_manifest.yaml` | Project Contract | Functional responsibility. |
| `bin/` | Execution Runtime | Mixed; default public execution launchers |
| `bin/base-matrix` | Quality Engineering | Functional responsibility. |
| `bin/base-release-` | Release & Distribution | Functional responsibility. |
| `bin/base-test` | Quality Engineering | Functional responsibility. |
| `bin/base-wrapper` | Execution Runtime | Example exception for the mixed directory's default responsibility. |
| `bootstrap.sh` | Release & Distribution | Functional responsibility. |
| `CHANGELOG.md` | Release & Distribution | Functional responsibility. |
| `CLAUDE.md` | Development Governance | Functional responsibility. |
| `cli/` | CLI Experience | Mixed; command index/interface default |
| `cli/bash/` | CLI Experience | Mixed; inherited default, with explicit functional exceptions |
| `cli/bash/commands/` | CLI Experience | Mixed; inherited default, with explicit functional exceptions |
| `cli/bash/commands/basectl/` | CLI Experience | Mixed; umbrella CLI |
| `cli/bash/commands/basectl/subcommands/` | Execution Runtime | Mixed; project execution default |
| `cli/bash/commands/basectl/subcommands/activate.sh` | Execution Runtime | Example exception for the mixed directory's default responsibility. |
| `cli/bash/commands/basectl/subcommands/check.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/ci.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/clean.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/config.sh` | Project Contract | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/demo.sh` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/devcontainer.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/devenv_report.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/docs.sh` | Documentation | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/doctor.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/export_context.sh` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_branch_worktree.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_issue_readiness.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_issue.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_pr.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_changed_paths.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_protected_paths.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh_review.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/gh.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/github_policy.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/history.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/inspection_json.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/logs.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/onboard.sh` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/projects.sh` | Workspace | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/prompt.sh` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/release.sh` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_agent_guidance.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_clone.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_github_settings.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_init.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_installer_template.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo_pr.sh` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/repo.sh` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_check_results.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_common.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_diagnostics_fallback.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_doctor_visual.sh` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_linux_debian.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_macos_homebrew.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_profiles.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_project_artifacts.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup_venv.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/setup.sh` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/trust.sh` | Security & Trust | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/uninstall.sh` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/update.sh` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/version.sh` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/subcommands/workspace.sh` | Workspace | Functional responsibility. |
| `cli/bash/commands/basectl/tests/` | Quality Engineering | Mixed; shared test harness default |
| `cli/bash/commands/basectl/tests/activate.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/basectl_helpers.bash` | Quality Engineering | Example exception for the mixed directory's default responsibility. |
| `cli/bash/commands/basectl/tests/build.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/check.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/ci.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/clean.bats` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/command_protocol_fixtures.bash` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/command-protocol.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/completions.bats` | CLI Experience | Functional responsibility. |
| `cli/bash/commands/basectl/tests/config.bats` | Project Contract | Functional responsibility. |
| `cli/bash/commands/basectl/tests/demo.bats` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/tests/devcontainer.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/devenv-report.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/diagnostics_module_fixture.bash` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/diagnostics-fallback.bats` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/docs.bats` | Documentation | Functional responsibility. |
| `cli/bash/commands/basectl/tests/doctor.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/export-context.bats` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/tests/fixtures/shell-only/` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/gh-branch-worktree.bats` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/tests/gh-review.bats` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/tests/gh.bats` | Development Governance | Functional responsibility. |
| `cli/bash/commands/basectl/tests/help.bats` | CLI Experience | Functional responsibility. |
| `cli/bash/commands/basectl/tests/history.bats` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/inspection-json.bats` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/lifecycle-usage.bats` | CLI Experience | Functional responsibility. |
| `cli/bash/commands/basectl/tests/logs.bats` | Diagnostics & Observability | Functional responsibility. |
| `cli/bash/commands/basectl/tests/manifest-command-trust.bats` | Security & Trust | Functional responsibility. |
| `cli/bash/commands/basectl/tests/onboard.bats` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/tests/project-command-helpers.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/projects.bats` | Workspace | Functional responsibility. |
| `cli/bash/commands/basectl/tests/prompt.bats` | Onboarding & Handoff | Functional responsibility. |
| `cli/bash/commands/basectl/tests/release.bats` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/tests/repo-installer-template.bats` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/tests/repo.bats` | Repository Management | Functional responsibility. |
| `cli/bash/commands/basectl/tests/run.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/runtime-dispatch.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/runtime-shell.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/setup-command.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/setup-common.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/setup.bats` | Provisioning | Functional responsibility. |
| `cli/bash/commands/basectl/tests/test.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/trust.bats` | Security & Trust | Functional responsibility. |
| `cli/bash/commands/basectl/tests/uninstall.bats` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/tests/update-profile.bats` | Execution Runtime | Functional responsibility. |
| `cli/bash/commands/basectl/tests/update.bats` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/tests/version.bats` | Release & Distribution | Functional responsibility. |
| `cli/bash/commands/basectl/tests/workspace.bats` | Workspace | Functional responsibility. |
| `cli/python/` | Execution Runtime | Mixed; shared execution integration default |
| `cli/python/base_clean/` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_adapters/` | CLI Experience | Mixed; longer prefixes select functional owners |
| `cli/python/base_cli_adapters/finished_history.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_adapters/history.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_adapters/module_entrypoint.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/paths.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/protocol.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/provider.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/run_index.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_adapters/runtime.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/tests/` | CLI Experience | Mixed; inherited default, with explicit functional exceptions |
| `cli/python/base_cli_adapters/tests/test_command_filters.py` | CLI Experience | Example exception for the mixed directory's default responsibility. |
| `cli/python/base_cli_adapters/tests/test_finished_history.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_adapters/tests/test_module_entrypoint.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/tests/test_provider.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_cli_adapters/tests/test_run_index.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_cli_profile.py` | CLI Experience | Functional responsibility. |
| `cli/python/base_config/` | Project Contract | Functional responsibility. |
| `cli/python/base_dev/` | Provisioning | Functional responsibility. |
| `cli/python/base_devcontainer/` | Provisioning | Functional responsibility. |
| `cli/python/base_devenv/` | Provisioning | Functional responsibility. |
| `cli/python/base_export_context/` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_github_projects/` | Development Governance | Functional responsibility. |
| `cli/python/base_history/` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_logs/` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_matrix/` | Quality Engineering | Functional responsibility. |
| `cli/python/base_pr_policy/` | Development Governance | Functional responsibility. |
| `cli/python/base_projects/` | Workspace | Mixed; longer prefixes select functional owners |
| `cli/python/base_projects/build_targets.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/command_helpers.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/manifest_contract.py` | Project Contract | Functional responsibility. |
| `cli/python/base_projects/project_commands.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/project_dispatch.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/test_preflight.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/tests/` | Workspace | Mixed; inherited default, with explicit functional exceptions |
| `cli/python/base_projects/tests/test_build_targets.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/tests/test_check_record_identity.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_projects/tests/test_command_helpers.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/tests/test_engine.py` | Workspace | Example exception for the mixed directory's default responsibility. |
| `cli/python/base_projects/tests/test_inspection_runtime_consent.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_projects/tests/test_optional_json_state.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_projects/tests/test_project_dispatch.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_projects/tests/test_workspace_agent_brief.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_projects/tests/test_workspace_onboarding.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_projects/workspace_agent_brief.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_projects/workspace_onboarding.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_prompt/` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_release/` | Release & Distribution | Functional responsibility. |
| `cli/python/base_setup/` | Provisioning | Mixed; longer prefixes select functional owners |
| `cli/python/base_setup/check_records.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/ci_json.py` | Quality Engineering | Functional responsibility. |
| `cli/python/base_setup/command_lint.py` | Quality Engineering | Functional responsibility. |
| `cli/python/base_setup/demo.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_setup/diagnostics.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/finding_explanations.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/git_commands.py` | Repository Management | Functional responsibility. |
| `cli/python/base_setup/git_remote_parse.py` | Repository Management | Functional responsibility. |
| `cli/python/base_setup/git_remote.py` | Repository Management | Functional responsibility. |
| `cli/python/base_setup/github_manifest.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_build.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_checks.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_loader.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_model.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_reader_common.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_release.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_schema.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/manifest_trust_guidance.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_setup/manifest_trust.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_setup/manifest.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/process.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_setup/project_routing.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_setup/pyproject.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/registry.py` | Project Contract | Artifact declaration catalog/schema. |
| `cli/python/base_setup/release_title.py` | Release & Distribution | Functional responsibility. |
| `cli/python/base_setup/remote_installers.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_setup/safe_writes.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_setup/tests/` | Provisioning | Mixed; inherited default, with explicit functional exceptions |
| `cli/python/base_setup/tests/__init__.py` | Provisioning | Example exception for the mixed directory's default responsibility. |
| `cli/python/base_setup/tests/test_bootstrap.py` | Release & Distribution | Functional responsibility. |
| `cli/python/base_setup/tests/test_check_text_output.py` | CLI Experience | Functional responsibility. |
| `cli/python/base_setup/tests/test_ci_json.py` | Quality Engineering | Functional responsibility. |
| `cli/python/base_setup/tests/test_ci_supply_chain_policy.py` | Quality Engineering | Functional responsibility. |
| `cli/python/base_setup/tests/test_command_lint.py` | Quality Engineering | Functional responsibility. |
| `cli/python/base_setup/tests/test_demo.py` | Onboarding & Handoff | Functional responsibility. |
| `cli/python/base_setup/tests/test_diagnostics_payloads.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/tests/test_diagnostics.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/tests/test_finding_explanations.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/tests/test_git_remote_parse.py` | Repository Management | Functional responsibility. |
| `cli/python/base_setup/tests/test_git_remote.py` | Repository Management | Functional responsibility. |
| `cli/python/base_setup/tests/test_manifest_checks.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/tests/test_manifest_input_errors.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/tests/test_manifest_structure.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/tests/test_manifest.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/tests/test_process_redaction.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_setup/tests/test_project_routing.py` | Execution Runtime | Functional responsibility. |
| `cli/python/base_setup/tests/test_pyproject.py` | Project Contract | Functional responsibility. |
| `cli/python/base_setup/tests/test_remote_installers.py` | Security & Trust | Functional responsibility. |
| `cli/python/base_setup/tests/test_shared_check_primitives.py` | Diagnostics & Observability | Functional responsibility. |
| `cli/python/base_setup/text.py` | CLI Experience | Functional responsibility. |
| `cli/python/base_trust/` | Security & Trust | Local manifest-command authorization and trust-store ownership. |
| `cli/python/base_uninstall/` | Release & Distribution | Functional responsibility. |
| `cli/python/base_version/` | Release & Distribution | Functional responsibility. |
| `conftest.py` | Quality Engineering | Functional responsibility. |
| `CONTRIBUTING.md` | Development Governance | Functional responsibility. |
| `demo/` | Onboarding & Handoff | Functional responsibility. |
| `DEVELOPMENT_VERSION` | Release & Distribution | Functional responsibility. |
| `docs/` | Documentation | Mixed; documentation system, indexes and publishing default |
| `docs/adopter-golden-path.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/architecture.md` | Product | Functional responsibility. |
| `docs/artifact-adapter-registry.md` | Project Contract | Functional responsibility. |
| `docs/assets/base-self-demo.cast` | Onboarding & Handoff | Functional responsibility. |
| `docs/base-bash-libs-migration-matrix.md` | Execution Runtime | Functional responsibility. |
| `docs/base-bash-libs.md` | Execution Runtime | Functional responsibility. |
| `docs/base-cli.md` | Execution Runtime | Functional responsibility. |
| `docs/base-managed-demo-project.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/basectl-ci.md` | Quality Engineering | Functional responsibility. |
| `docs/basectl-onboard.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/bootstrap.md` | Release & Distribution | Functional responsibility. |
| `docs/cache-ownership-and-layout.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/check-parallelism.md` | Provisioning | Functional responsibility. |
| `docs/ci-supply-chain-policy.md` | Security & Trust | Functional responsibility. |
| `docs/command-reference.md` | CLI Experience | Functional responsibility. |
| `docs/community-support.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/community-triage.md` | Development Governance | Functional responsibility. |
| `docs/contracts.md` | Product | Functional responsibility. |
| `docs/contributor-first-change.md` | Development Governance | Functional responsibility. |
| `docs/copilot-cloud-agent.md` | Development Governance | Functional responsibility. |
| `docs/demo-maintenance.md` | Quality Engineering | Functional responsibility. |
| `docs/devcontainer-export.md` | Provisioning | Functional responsibility. |
| `docs/devenv-report.md` | Provisioning | Functional responsibility. |
| `docs/doctor-findings.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/downstream-dependency-inputs.md` | Release & Distribution | Functional responsibility. |
| `docs/downstream-release-smoke-test.md` | Release & Distribution | Functional responsibility. |
| `docs/ecosystem-map.md` | Product | Functional responsibility. |
| `docs/ecosystem-policy.md` | Release & Distribution | Functional responsibility. |
| `docs/engineering-self-critique.md` | Product | Functional responsibility. |
| `docs/execution-model.md` | Execution Runtime | Functional responsibility. |
| `docs/first-run-troubleshooting.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/github-bash-helper-boundary.md` | Execution Runtime | Functional responsibility. |
| `docs/github-workflow.md` | Development Governance | Functional responsibility. |
| `docs/governance.md` | Development Governance | Functional responsibility. |
| `docs/governance/` | Development Governance | Functional responsibility. |
| `docs/homebrew-upgrade-rehearsal.md` | Release & Distribution | Functional responsibility. |
| `docs/ide-bootstrapping.md` | Provisioning | Functional responsibility. |
| `docs/inspection-json.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/json-output-quickstart.md` | CLI Experience | Functional responsibility. |
| `docs/linux-support.md` | Provisioning | Functional responsibility. |
| `docs/local-config.md` | Project Contract | Functional responsibility. |
| `docs/macos-install-matrix.md` | Quality Engineering | Functional responsibility. |
| `docs/macos-install-validation.md` | Quality Engineering | Functional responsibility. |
| `docs/manifest-command-trust.md` | Security & Trust | Functional responsibility. |
| `docs/observability.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/output-formats.md` | CLI Experience | Functional responsibility. |
| `docs/presentations/` | Documentation | Mixed; inherited default, with explicit functional exceptions |
| `docs/presentations/base-newcomer-orientation.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/presentations/README.md` | Documentation | Example exception for the mixed directory's default responsibility. |
| `docs/product-assessment.md` | Product | Functional responsibility. |
| `docs/product-requirements.md` | Product | Functional responsibility. |
| `docs/project-demo-workflow.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/project-installers.md` | Provisioning | Functional responsibility. |
| `docs/python-manifest.md` | Project Contract | Functional responsibility. |
| `docs/python-package-ownership.md` | Execution Runtime | Functional responsibility. |
| `docs/release-bom.md` | Release & Distribution | Functional responsibility. |
| `docs/release-process.md` | Release & Distribution | Functional responsibility. |
| `docs/release-stabilization-policy.md` | Release & Distribution | Functional responsibility. |
| `docs/release-train.md` | Release & Distribution | Functional responsibility. |
| `docs/remote-installer-policy.md` | Security & Trust | Functional responsibility. |
| `docs/repo-baseline.md` | Repository Management | Functional responsibility. |
| `docs/repo-command-ownership.md` | Repository Management | Functional responsibility. |
| `docs/review-governance.md` | Development Governance | Functional responsibility. |
| `docs/runtime-environment.md` | Execution Runtime | Functional responsibility. |
| `docs/schemas/` | Workspace | Mixed; workspace declaration schemas default |
| `docs/schemas/macos-matrix-` | Quality Engineering | Functional responsibility. |
| `docs/schemas/release-bom.schema.json` | Release & Distribution | Functional responsibility. |
| `docs/schemas/workspace-agent-brief.json` | Onboarding & Handoff | Functional responsibility. |
| `docs/schemas/workspace-manifest.json` | Workspace | Example exception for the mixed directory's default responsibility. |
| `docs/schemas/workspace-status.json` | Workspace | Functional responsibility. |
| `docs/schemas/workspace-test.json` | Workspace | Functional responsibility. |
| `docs/schemas/workspace-update.json` | Workspace | Functional responsibility. |
| `docs/setup-common-ownership.md` | Provisioning | Functional responsibility. |
| `docs/setup-hooks.md` | Provisioning | Functional responsibility. |
| `docs/setup-parallelism.md` | Provisioning | Functional responsibility. |
| `docs/shell-startup.md` | Execution Runtime | Functional responsibility. |
| `docs/source-control-and-forge-support.md` | Product | Functional responsibility. |
| `docs/stability-baseline/` | Quality Engineering | Functional responsibility. |
| `docs/stability-tiers.md` | Quality Engineering | Functional responsibility. |
| `docs/superpowers/` | Documentation | Mixed; historical documentation indexes default |
| `docs/superpowers/plans/` | Documentation | Mixed; inherited default, with explicit functional exceptions |
| `docs/superpowers/plans/2026-06-07-pyproject-diagnostics.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/plans/2026-06-08-check-json-contract.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-agent-guidance-baseline.md` | Development Governance | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-ide-diagnostic-cache.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-parallel-base-check-probes.md` | Provisioning | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-project-git-remote-reachability.md` | Repository Management | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-project-installer-template.md` | Repository Management | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-release-assistant-foundation.md` | Release & Distribution | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-remote-installer-policy.md` | Security & Trust | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-setup-output-logs.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/plans/2026-06-09-workspace-manifests.md` | Workspace | Functional responsibility. |
| `docs/superpowers/plans/2026-06-10-ai-context-pack.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/superpowers/plans/2026-06-10-release-publish.md` | Release & Distribution | Functional responsibility. |
| `docs/superpowers/plans/2026-06-11-default-branch-protection.md` | Development Governance | Functional responsibility. |
| `docs/superpowers/plans/2026-06-11-github-project-roadmap-metadata.md` | Development Governance | Functional responsibility. |
| `docs/superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md` | Execution Runtime | Functional responsibility. |
| `docs/superpowers/plans/2026-06-15-uv-managed-python-projects.md` | Provisioning | Functional responsibility. |
| `docs/superpowers/plans/2026-06-24-gh-outdated-repo-configure.md` | Repository Management | Functional responsibility. |
| `docs/superpowers/plans/2026-07-01-forge-support-boundaries.md` | Product | Functional responsibility. |
| `docs/superpowers/specs/` | Documentation | Mixed; inherited default, with explicit functional exceptions |
| `docs/superpowers/specs/2026-06-07-pyproject-diagnostics-design.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/specs/2026-06-08-check-json-contract-design.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-agent-guidance-baseline-design.md` | Development Governance | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-ide-diagnostic-cache-design.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-parallel-base-check-probes-design.md` | Provisioning | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-project-installer-template-design.md` | Repository Management | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-remote-installer-policy-design.md` | Security & Trust | Functional responsibility. |
| `docs/superpowers/specs/2026-06-09-setup-output-logs-design.md` | Diagnostics & Observability | Functional responsibility. |
| `docs/superpowers/specs/2026-06-10-ai-context-pack-design.md` | Onboarding & Handoff | Functional responsibility. |
| `docs/superpowers/specs/2026-06-10-release-publish-design.md` | Release & Distribution | Functional responsibility. |
| `docs/superpowers/specs/2026-06-15-uv-managed-python-projects-design.md` | Provisioning | Functional responsibility. |
| `docs/technical-overview.md` | Product | Functional responsibility. |
| `docs/testing.md` | Quality Engineering | Functional responsibility. |
| `docs/tool-boundaries.md` | Product | Functional responsibility. |
| `docs/uninstall.md` | Release & Distribution | Functional responsibility. |
| `docs/upgrading.md` | Release & Distribution | Functional responsibility. |
| `docs/why-base.md` | Product | Functional responsibility. |
| `docs/windows-support.md` | Quality Engineering | Functional responsibility. |
| `docs/workspace-manifest.md` | Workspace | Functional responsibility. |
| `FAQ.md` | Onboarding & Handoff | Functional responsibility. |
| `governance/` | Development Governance | Functional responsibility. |
| `install.sh` | Release & Distribution | Functional responsibility. |
| `lib/` | Execution Runtime | Mixed; Base runtime integration default |
| `lib/base/` | Provisioning | Mixed; prerequisite declarations default |
| `lib/base/artifact-registry.yaml` | Project Contract | Functional responsibility. |
| `lib/base/base_bash_libs_runtime.sh` | Execution Runtime | Functional responsibility. |
| `lib/base/base_cli_runtime.sh` | Execution Runtime | Functional responsibility. |
| `lib/base/homebrew_install.sh` | Release & Distribution | Functional responsibility. |
| `lib/base/README.md` | Provisioning | Example exception for the mixed directory's default responsibility. |
| `lib/bash/` | Execution Runtime | Mixed; inherited default, with explicit functional exceptions |
| `lib/bash/README.md` | Execution Runtime | Example exception for the mixed directory's default responsibility. |
| `lib/bash/version/` | Release & Distribution | Functional responsibility. |
| `lib/shell/` | Execution Runtime | Mixed; inherited default, with explicit functional exceptions |
| `lib/shell/base_defaults.sh` | Execution Runtime | Example exception for the mixed directory's default responsibility. |
| `lib/shell/completions/` | CLI Experience | Functional responsibility. |
| `LICENSE` | Unmapped | Legal license grant; no product/engineering responsibility. |
| `pytest.ini` | Quality Engineering | Functional responsibility. |
| `README.md` | Onboarding & Handoff | Functional responsibility. |
| `requirements-dev.txt` | Quality Engineering | Functional responsibility. |
| `SECURITY.md` | Security & Trust | Functional responsibility. |
| `skills.md` | Development Governance | Functional responsibility. |
| `STANDARDS.md` | Quality Engineering | Functional responsibility. |
| `templates/` | Repository Management | Mixed; repo scaffolding default |
| `templates/base-review-policy.yml` | Development Governance | Functional responsibility. |
| `templates/issue-branch-policy.yml` | Development Governance | Functional responsibility. |
| `templates/licenses/Apache-2.0` | Repository Management | Example exception for the mixed directory's default responsibility. |
| `templates/project-intake.yml` | Development Governance | Functional responsibility. |
| `tests/` | Quality Engineering | Mixed; common test infrastructure default |
| `tests/base_cli_runtime.bats` | Execution Runtime | Functional responsibility. |
| `tests/base_init.bats` | Execution Runtime | Functional responsibility. |
| `tests/bootstrap.bats` | Release & Distribution | Functional responsibility. |
| `tests/contracts/` | Workspace | Mixed; workspace contract default |
| `tests/contracts/run.sh` | Workspace | Example exception for the mixed directory's default responsibility. |
| `tests/contracts/test_workspace_agent_brief_schema.py` | Onboarding & Handoff | Functional responsibility. |
| `tests/fixtures/` | Quality Engineering | Mixed; inherited default, with explicit functional exceptions |
| `tests/fixtures/downstream/` | Release & Distribution | Functional responsibility. |
| `tests/fixtures/macos_matrix/trivial.json` | Quality Engineering | Example exception for the mixed directory's default responsibility. |
| `tests/fixtures/project-` | Development Governance | Functional responsibility. |
| `tests/fixtures/release-bom-` | Release & Distribution | Functional responsibility. |
| `tests/github_workflow_test_support.py` | Development Governance | Functional responsibility. |
| `tests/install.bats` | Release & Distribution | Functional responsibility. |
| `tests/project_field_identity_support.py` | Development Governance | Functional responsibility. |
| `tests/scan-secrets.sh` | Security & Trust | Functional responsibility. |
| `tests/test_adopter_golden_path_docs.py` | Onboarding & Handoff | Functional responsibility. |
| `tests/test_base_cli_command_protocol_bash.py` | Execution Runtime | Functional responsibility. |
| `tests/test_base_cli_docs.py` | CLI Experience | Functional responsibility. |
| `tests/test_base_cli_exit_code_adoption.py` | CLI Experience | Functional responsibility. |
| `tests/test_base_cli_profile.py` | CLI Experience | Functional responsibility. |
| `tests/test_base_cli_public_command_lifecycle.py` | CLI Experience | Functional responsibility. |
| `tests/test_base_cli_python_standards.py` | CLI Experience | Functional responsibility. |
| `tests/test_bootstrap_docs.py` | Release & Distribution | Functional responsibility. |
| `tests/test_command_reference_flags.py` | CLI Experience | Functional responsibility. |
| `tests/test_community_issue_templates.py` | Development Governance | Functional responsibility. |
| `tests/test_community_support_docs.py` | Onboarding & Handoff | Functional responsibility. |
| `tests/test_community_triage_docs.py` | Development Governance | Functional responsibility. |
| `tests/test_contributor_first_change_docs.py` | Development Governance | Functional responsibility. |
| `tests/test_docs_version.py` | Release & Distribution | Functional responsibility. |
| `tests/test_doctor_findings_docs.py` | Diagnostics & Observability | Functional responsibility. |
| `tests/test_downstream_release_smoke_test_docs.py` | Release & Distribution | Functional responsibility. |
| `tests/test_downstream_version_bump.py` | Release & Distribution | Functional responsibility. |
| `tests/test_ecosystem_map_docs.py` | Product | Functional responsibility. |
| `tests/test_ecosystem_policy_docs.py` | Release & Distribution | Functional responsibility. |
| `tests/test_finding_id_contract.py` | Diagnostics & Observability | Functional responsibility. |
| `tests/test_first_run_troubleshooting_docs.py` | Onboarding & Handoff | Functional responsibility. |
| `tests/test_github_workflows.py` | Development Governance | Functional responsibility. |
| `tests/test_governance_docs.py` | Development Governance | Functional responsibility. |
| `tests/test_issue_branch_policy_workflow.py` | Development Governance | Functional responsibility. |
| `tests/test_json_output_quickstart_docs.py` | CLI Experience | Functional responsibility. |
| `tests/test_linux_support_docs.py` | Provisioning | Functional responsibility. |
| `tests/test_observability_docs.py` | Diagnostics & Observability | Functional responsibility. |
| `tests/test_project_intake_workflow.py` | Development Governance | Functional responsibility. |
| `tests/test_release_train_check.py` | Release & Distribution | Functional responsibility. |
| `tests/test_remote_installer_policy.py` | Security & Trust | Functional responsibility. |
| `tests/test_secret_scanning_contract.py` | Security & Trust | Functional responsibility. |
| `tests/test_setup_common_ownership_docs.py` | Provisioning | Functional responsibility. |
| `tests/test_version_consistency_check.py` | Release & Distribution | Functional responsibility. |
| `tests/test_workspace_update_docs.py` | Workspace | Functional responsibility. |
| `tools/` | Release & Distribution | Mixed; release check tooling default |
| `tools/macos_matrix_admin.sh` | Quality Engineering | Functional responsibility. |
| `tools/release_train_check.py` | Release & Distribution | Example exception for the mixed directory's default responsibility. |
| `VERSION` | Release & Distribution | Functional responsibility. |

<!-- area-path-map:end -->



#### Mixed-directory example resolutions

Each example resolves through a longer exception than its mixed-directory row.

<!-- area-path-examples:start -->

| Mixed directory | Area | Example | Winning prefix |
| --- | --- | --- | --- |
| `.ai-context/` | Onboarding & Handoff | `.ai-context/ARCHITECTURE.md` | `.ai-context/ARCHITECTURE.md` |
| `.ai-context/` | Product | `.ai-context/prompts/product-self-review.md` | `.ai-context/prompts/product-self-review.md` |
| `.github/` | Onboarding & Handoff | `.github/workflows/copilot-setup-steps.yml` | `.github/workflows/copilot-setup-steps.yml` |
| `.github/` | Development Governance | `.github/workflows/issue-branch-policy.yml` | `.github/workflows/issue-branch-policy.yml` |
| `.github/` | Release & Distribution | `.github/workflows/downstream-version-bumps.yml` | `.github/workflows/downstream-version-bumps.yml` |
| `.github/` | Quality Engineering | `.github/workflows/base-check.yml` | `.github/workflows/base-check.yml` |
| `.github/workflows/` | Onboarding & Handoff | `.github/workflows/copilot-setup-steps.yml` | `.github/workflows/copilot-setup-steps.yml` |
| `.github/workflows/` | Development Governance | `.github/workflows/issue-branch-policy.yml` | `.github/workflows/issue-branch-policy.yml` |
| `.github/workflows/` | Release & Distribution | `.github/workflows/downstream-version-bumps.yml` | `.github/workflows/downstream-version-bumps.yml` |
| `.github/workflows/` | Quality Engineering | `.github/workflows/base-check.yml` | `.github/workflows/base-check.yml` |
| `bin/` | Execution Runtime | `bin/base-wrapper` | `bin/base-wrapper` |
| `bin/` | Release & Distribution | `bin/base-release-bom` | `bin/base-release-` |
| `bin/` | Quality Engineering | `bin/base-matrix` | `bin/base-matrix` |
| `cli/` | Workspace | `cli/bash/commands/basectl/subcommands/projects.sh` | `cli/bash/commands/basectl/subcommands/projects.sh` |
| `cli/` | Project Contract | `cli/bash/commands/basectl/subcommands/config.sh` | `cli/bash/commands/basectl/subcommands/config.sh` |
| `cli/` | Provisioning | `cli/bash/commands/basectl/subcommands/check.sh` | `cli/bash/commands/basectl/subcommands/check.sh` |
| `cli/` | Execution Runtime | `cli/bash/commands/basectl/subcommands/activate.sh` | `cli/bash/commands/basectl/subcommands/activate.sh` |
| `cli/` | CLI Experience | `cli/bash/commands/basectl/README.md` | `cli/bash/commands/basectl/` |
| `cli/` | Diagnostics & Observability | `cli/bash/commands/basectl/subcommands/clean.sh` | `cli/bash/commands/basectl/subcommands/clean.sh` |
| `cli/` | Onboarding & Handoff | `cli/bash/commands/basectl/subcommands/demo.sh` | `cli/bash/commands/basectl/subcommands/demo.sh` |
| `cli/` | Repository Management | `cli/bash/commands/basectl/subcommands/repo.sh` | `cli/bash/commands/basectl/subcommands/repo.sh` |
| `cli/` | Development Governance | `cli/bash/commands/basectl/subcommands/gh.sh` | `cli/bash/commands/basectl/subcommands/gh.sh` |
| `cli/` | Security & Trust | `cli/bash/commands/basectl/subcommands/trust.sh` | `cli/bash/commands/basectl/subcommands/trust.sh` |
| `cli/` | Release & Distribution | `cli/bash/commands/basectl/subcommands/release.sh` | `cli/bash/commands/basectl/subcommands/release.sh` |
| `cli/` | Quality Engineering | `cli/bash/commands/basectl/tests/basectl_helpers.bash` | `cli/bash/commands/basectl/tests/basectl_helpers.bash` |
| `cli/` | Documentation | `cli/bash/commands/basectl/subcommands/docs.sh` | `cli/bash/commands/basectl/subcommands/docs.sh` |
| `cli/bash/` | Workspace | `cli/bash/commands/basectl/subcommands/projects.sh` | `cli/bash/commands/basectl/subcommands/projects.sh` |
| `cli/bash/` | Project Contract | `cli/bash/commands/basectl/subcommands/config.sh` | `cli/bash/commands/basectl/subcommands/config.sh` |
| `cli/bash/` | Provisioning | `cli/bash/commands/basectl/subcommands/check.sh` | `cli/bash/commands/basectl/subcommands/check.sh` |
| `cli/bash/` | Execution Runtime | `cli/bash/commands/basectl/subcommands/activate.sh` | `cli/bash/commands/basectl/subcommands/activate.sh` |
| `cli/bash/` | CLI Experience | `cli/bash/commands/basectl/README.md` | `cli/bash/commands/basectl/` |
| `cli/bash/` | Diagnostics & Observability | `cli/bash/commands/basectl/subcommands/clean.sh` | `cli/bash/commands/basectl/subcommands/clean.sh` |
| `cli/bash/` | Onboarding & Handoff | `cli/bash/commands/basectl/subcommands/demo.sh` | `cli/bash/commands/basectl/subcommands/demo.sh` |
| `cli/bash/` | Repository Management | `cli/bash/commands/basectl/subcommands/repo.sh` | `cli/bash/commands/basectl/subcommands/repo.sh` |
| `cli/bash/` | Development Governance | `cli/bash/commands/basectl/subcommands/gh.sh` | `cli/bash/commands/basectl/subcommands/gh.sh` |
| `cli/bash/` | Security & Trust | `cli/bash/commands/basectl/subcommands/trust.sh` | `cli/bash/commands/basectl/subcommands/trust.sh` |
| `cli/bash/` | Release & Distribution | `cli/bash/commands/basectl/subcommands/release.sh` | `cli/bash/commands/basectl/subcommands/release.sh` |
| `cli/bash/` | Quality Engineering | `cli/bash/commands/basectl/tests/basectl_helpers.bash` | `cli/bash/commands/basectl/tests/basectl_helpers.bash` |
| `cli/bash/` | Documentation | `cli/bash/commands/basectl/subcommands/docs.sh` | `cli/bash/commands/basectl/subcommands/docs.sh` |
| `cli/bash/commands/` | Workspace | `cli/bash/commands/basectl/subcommands/projects.sh` | `cli/bash/commands/basectl/subcommands/projects.sh` |
| `cli/bash/commands/` | Project Contract | `cli/bash/commands/basectl/subcommands/config.sh` | `cli/bash/commands/basectl/subcommands/config.sh` |
| `cli/bash/commands/` | Provisioning | `cli/bash/commands/basectl/subcommands/check.sh` | `cli/bash/commands/basectl/subcommands/check.sh` |
| `cli/bash/commands/` | Execution Runtime | `cli/bash/commands/basectl/subcommands/activate.sh` | `cli/bash/commands/basectl/subcommands/activate.sh` |
| `cli/bash/commands/` | CLI Experience | `cli/bash/commands/basectl/README.md` | `cli/bash/commands/basectl/` |
| `cli/bash/commands/` | Diagnostics & Observability | `cli/bash/commands/basectl/subcommands/clean.sh` | `cli/bash/commands/basectl/subcommands/clean.sh` |
| `cli/bash/commands/` | Onboarding & Handoff | `cli/bash/commands/basectl/subcommands/demo.sh` | `cli/bash/commands/basectl/subcommands/demo.sh` |
| `cli/bash/commands/` | Repository Management | `cli/bash/commands/basectl/subcommands/repo.sh` | `cli/bash/commands/basectl/subcommands/repo.sh` |
| `cli/bash/commands/` | Development Governance | `cli/bash/commands/basectl/subcommands/gh.sh` | `cli/bash/commands/basectl/subcommands/gh.sh` |
| `cli/bash/commands/` | Security & Trust | `cli/bash/commands/basectl/subcommands/trust.sh` | `cli/bash/commands/basectl/subcommands/trust.sh` |
| `cli/bash/commands/` | Release & Distribution | `cli/bash/commands/basectl/subcommands/release.sh` | `cli/bash/commands/basectl/subcommands/release.sh` |
| `cli/bash/commands/` | Quality Engineering | `cli/bash/commands/basectl/tests/basectl_helpers.bash` | `cli/bash/commands/basectl/tests/basectl_helpers.bash` |
| `cli/bash/commands/` | Documentation | `cli/bash/commands/basectl/subcommands/docs.sh` | `cli/bash/commands/basectl/subcommands/docs.sh` |
| `cli/bash/commands/basectl/` | Workspace | `cli/bash/commands/basectl/subcommands/projects.sh` | `cli/bash/commands/basectl/subcommands/projects.sh` |
| `cli/bash/commands/basectl/` | Project Contract | `cli/bash/commands/basectl/subcommands/config.sh` | `cli/bash/commands/basectl/subcommands/config.sh` |
| `cli/bash/commands/basectl/` | Provisioning | `cli/bash/commands/basectl/subcommands/check.sh` | `cli/bash/commands/basectl/subcommands/check.sh` |
| `cli/bash/commands/basectl/` | Execution Runtime | `cli/bash/commands/basectl/subcommands/activate.sh` | `cli/bash/commands/basectl/subcommands/activate.sh` |
| `cli/bash/commands/basectl/` | CLI Experience | `cli/bash/commands/basectl/tests/completions.bats` | `cli/bash/commands/basectl/tests/completions.bats` |
| `cli/bash/commands/basectl/` | Diagnostics & Observability | `cli/bash/commands/basectl/subcommands/clean.sh` | `cli/bash/commands/basectl/subcommands/clean.sh` |
| `cli/bash/commands/basectl/` | Onboarding & Handoff | `cli/bash/commands/basectl/subcommands/demo.sh` | `cli/bash/commands/basectl/subcommands/demo.sh` |
| `cli/bash/commands/basectl/` | Repository Management | `cli/bash/commands/basectl/subcommands/repo.sh` | `cli/bash/commands/basectl/subcommands/repo.sh` |
| `cli/bash/commands/basectl/` | Development Governance | `cli/bash/commands/basectl/subcommands/gh.sh` | `cli/bash/commands/basectl/subcommands/gh.sh` |
| `cli/bash/commands/basectl/` | Security & Trust | `cli/bash/commands/basectl/subcommands/trust.sh` | `cli/bash/commands/basectl/subcommands/trust.sh` |
| `cli/bash/commands/basectl/` | Release & Distribution | `cli/bash/commands/basectl/subcommands/release.sh` | `cli/bash/commands/basectl/subcommands/release.sh` |
| `cli/bash/commands/basectl/` | Quality Engineering | `cli/bash/commands/basectl/tests/basectl_helpers.bash` | `cli/bash/commands/basectl/tests/basectl_helpers.bash` |
| `cli/bash/commands/basectl/` | Documentation | `cli/bash/commands/basectl/subcommands/docs.sh` | `cli/bash/commands/basectl/subcommands/docs.sh` |
| `cli/bash/commands/basectl/subcommands/` | Workspace | `cli/bash/commands/basectl/subcommands/projects.sh` | `cli/bash/commands/basectl/subcommands/projects.sh` |
| `cli/bash/commands/basectl/subcommands/` | Project Contract | `cli/bash/commands/basectl/subcommands/config.sh` | `cli/bash/commands/basectl/subcommands/config.sh` |
| `cli/bash/commands/basectl/subcommands/` | Provisioning | `cli/bash/commands/basectl/subcommands/check.sh` | `cli/bash/commands/basectl/subcommands/check.sh` |
| `cli/bash/commands/basectl/subcommands/` | Execution Runtime | `cli/bash/commands/basectl/subcommands/activate.sh` | `cli/bash/commands/basectl/subcommands/activate.sh` |
| `cli/bash/commands/basectl/subcommands/` | Diagnostics & Observability | `cli/bash/commands/basectl/subcommands/clean.sh` | `cli/bash/commands/basectl/subcommands/clean.sh` |
| `cli/bash/commands/basectl/subcommands/` | Onboarding & Handoff | `cli/bash/commands/basectl/subcommands/demo.sh` | `cli/bash/commands/basectl/subcommands/demo.sh` |
| `cli/bash/commands/basectl/subcommands/` | Repository Management | `cli/bash/commands/basectl/subcommands/repo.sh` | `cli/bash/commands/basectl/subcommands/repo.sh` |
| `cli/bash/commands/basectl/subcommands/` | Development Governance | `cli/bash/commands/basectl/subcommands/gh.sh` | `cli/bash/commands/basectl/subcommands/gh.sh` |
| `cli/bash/commands/basectl/subcommands/` | Security & Trust | `cli/bash/commands/basectl/subcommands/trust.sh` | `cli/bash/commands/basectl/subcommands/trust.sh` |
| `cli/bash/commands/basectl/subcommands/` | Release & Distribution | `cli/bash/commands/basectl/subcommands/release.sh` | `cli/bash/commands/basectl/subcommands/release.sh` |
| `cli/bash/commands/basectl/subcommands/` | Documentation | `cli/bash/commands/basectl/subcommands/docs.sh` | `cli/bash/commands/basectl/subcommands/docs.sh` |
| `cli/bash/commands/basectl/tests/` | Workspace | `cli/bash/commands/basectl/tests/projects.bats` | `cli/bash/commands/basectl/tests/projects.bats` |
| `cli/bash/commands/basectl/tests/` | Project Contract | `cli/bash/commands/basectl/tests/config.bats` | `cli/bash/commands/basectl/tests/config.bats` |
| `cli/bash/commands/basectl/tests/` | Provisioning | `cli/bash/commands/basectl/tests/check.bats` | `cli/bash/commands/basectl/tests/check.bats` |
| `cli/bash/commands/basectl/tests/` | Execution Runtime | `cli/bash/commands/basectl/tests/activate.bats` | `cli/bash/commands/basectl/tests/activate.bats` |
| `cli/bash/commands/basectl/tests/` | CLI Experience | `cli/bash/commands/basectl/tests/completions.bats` | `cli/bash/commands/basectl/tests/completions.bats` |
| `cli/bash/commands/basectl/tests/` | Diagnostics & Observability | `cli/bash/commands/basectl/tests/clean.bats` | `cli/bash/commands/basectl/tests/clean.bats` |
| `cli/bash/commands/basectl/tests/` | Onboarding & Handoff | `cli/bash/commands/basectl/tests/demo.bats` | `cli/bash/commands/basectl/tests/demo.bats` |
| `cli/bash/commands/basectl/tests/` | Repository Management | `cli/bash/commands/basectl/tests/repo-installer-template.bats` | `cli/bash/commands/basectl/tests/repo-installer-template.bats` |
| `cli/bash/commands/basectl/tests/` | Development Governance | `cli/bash/commands/basectl/tests/gh-branch-worktree.bats` | `cli/bash/commands/basectl/tests/gh-branch-worktree.bats` |
| `cli/bash/commands/basectl/tests/` | Security & Trust | `cli/bash/commands/basectl/tests/manifest-command-trust.bats` | `cli/bash/commands/basectl/tests/manifest-command-trust.bats` |
| `cli/bash/commands/basectl/tests/` | Release & Distribution | `cli/bash/commands/basectl/tests/release.bats` | `cli/bash/commands/basectl/tests/release.bats` |
| `cli/bash/commands/basectl/tests/` | Quality Engineering | `cli/bash/commands/basectl/tests/basectl_helpers.bash` | `cli/bash/commands/basectl/tests/basectl_helpers.bash` |
| `cli/bash/commands/basectl/tests/` | Documentation | `cli/bash/commands/basectl/tests/docs.bats` | `cli/bash/commands/basectl/tests/docs.bats` |
| `cli/python/` | Workspace | `cli/python/base_projects/__init__.py` | `cli/python/base_projects/` |
| `cli/python/` | Project Contract | `cli/python/base_config/__init__.py` | `cli/python/base_config/` |
| `cli/python/` | Provisioning | `cli/python/base_dev/__init__.py` | `cli/python/base_dev/` |
| `cli/python/` | Execution Runtime | `cli/python/base_cli_adapters/module_entrypoint.py` | `cli/python/base_cli_adapters/module_entrypoint.py` |
| `cli/python/` | CLI Experience | `cli/python/base_cli_adapters/__init__.py` | `cli/python/base_cli_adapters/` |
| `cli/python/` | Diagnostics & Observability | `cli/python/base_clean/__init__.py` | `cli/python/base_clean/` |
| `cli/python/` | Onboarding & Handoff | `cli/python/base_export_context/__init__.py` | `cli/python/base_export_context/` |
| `cli/python/` | Repository Management | `cli/python/base_setup/git_commands.py` | `cli/python/base_setup/git_commands.py` |
| `cli/python/` | Development Governance | `cli/python/base_github_projects/__init__.py` | `cli/python/base_github_projects/` |
| `cli/python/` | Security & Trust | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` |
| `cli/python/` | Release & Distribution | `cli/python/base_release/__init__.py` | `cli/python/base_release/` |
| `cli/python/` | Quality Engineering | `cli/python/base_matrix/__init__.py` | `cli/python/base_matrix/` |
| `cli/python/base_cli_adapters/` | Execution Runtime | `cli/python/base_cli_adapters/module_entrypoint.py` | `cli/python/base_cli_adapters/module_entrypoint.py` |
| `cli/python/base_cli_adapters/` | CLI Experience | `cli/python/base_cli_adapters/tests/test_command_filters.py` | `cli/python/base_cli_adapters/tests/test_command_filters.py` |
| `cli/python/base_cli_adapters/` | Diagnostics & Observability | `cli/python/base_cli_adapters/finished_history.py` | `cli/python/base_cli_adapters/finished_history.py` |
| `cli/python/base_cli_adapters/tests/` | Execution Runtime | `cli/python/base_cli_adapters/tests/test_module_entrypoint.py` | `cli/python/base_cli_adapters/tests/test_module_entrypoint.py` |
| `cli/python/base_cli_adapters/tests/` | CLI Experience | `cli/python/base_cli_adapters/tests/test_command_filters.py` | `cli/python/base_cli_adapters/tests/test_command_filters.py` |
| `cli/python/base_cli_adapters/tests/` | Diagnostics & Observability | `cli/python/base_cli_adapters/tests/test_finished_history.py` | `cli/python/base_cli_adapters/tests/test_finished_history.py` |
| `cli/python/base_projects/` | Workspace | `cli/python/base_projects/tests/test_engine.py` | `cli/python/base_projects/tests/test_engine.py` |
| `cli/python/base_projects/` | Project Contract | `cli/python/base_projects/manifest_contract.py` | `cli/python/base_projects/manifest_contract.py` |
| `cli/python/base_projects/` | Execution Runtime | `cli/python/base_projects/build_targets.py` | `cli/python/base_projects/build_targets.py` |
| `cli/python/base_projects/` | Diagnostics & Observability | `cli/python/base_projects/tests/test_check_record_identity.py` | `cli/python/base_projects/tests/test_check_record_identity.py` |
| `cli/python/base_projects/` | Onboarding & Handoff | `cli/python/base_projects/tests/test_workspace_agent_brief.py` | `cli/python/base_projects/tests/test_workspace_agent_brief.py` |
| `cli/python/base_projects/` | Security & Trust | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` |
| `cli/python/base_projects/tests/` | Workspace | `cli/python/base_projects/tests/test_engine.py` | `cli/python/base_projects/tests/test_engine.py` |
| `cli/python/base_projects/tests/` | Execution Runtime | `cli/python/base_projects/tests/test_build_targets.py` | `cli/python/base_projects/tests/test_build_targets.py` |
| `cli/python/base_projects/tests/` | Diagnostics & Observability | `cli/python/base_projects/tests/test_check_record_identity.py` | `cli/python/base_projects/tests/test_check_record_identity.py` |
| `cli/python/base_projects/tests/` | Onboarding & Handoff | `cli/python/base_projects/tests/test_workspace_agent_brief.py` | `cli/python/base_projects/tests/test_workspace_agent_brief.py` |
| `cli/python/base_projects/tests/` | Security & Trust | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` | `cli/python/base_projects/tests/test_inspection_runtime_consent.py` |
| `cli/python/base_setup/` | Project Contract | `cli/python/base_setup/github_manifest.py` | `cli/python/base_setup/github_manifest.py` |
| `cli/python/base_setup/` | Provisioning | `cli/python/base_setup/tests/__init__.py` | `cli/python/base_setup/tests/__init__.py` |
| `cli/python/base_setup/` | Execution Runtime | `cli/python/base_setup/process.py` | `cli/python/base_setup/process.py` |
| `cli/python/base_setup/` | CLI Experience | `cli/python/base_setup/tests/test_check_text_output.py` | `cli/python/base_setup/tests/test_check_text_output.py` |
| `cli/python/base_setup/` | Diagnostics & Observability | `cli/python/base_setup/check_records.py` | `cli/python/base_setup/check_records.py` |
| `cli/python/base_setup/` | Onboarding & Handoff | `cli/python/base_setup/demo.py` | `cli/python/base_setup/demo.py` |
| `cli/python/base_setup/` | Repository Management | `cli/python/base_setup/git_commands.py` | `cli/python/base_setup/git_commands.py` |
| `cli/python/base_setup/` | Security & Trust | `cli/python/base_setup/manifest_trust.py` | `cli/python/base_setup/manifest_trust.py` |
| `cli/python/base_setup/` | Release & Distribution | `cli/python/base_setup/release_title.py` | `cli/python/base_setup/release_title.py` |
| `cli/python/base_setup/` | Quality Engineering | `cli/python/base_setup/ci_json.py` | `cli/python/base_setup/ci_json.py` |
| `cli/python/base_setup/tests/` | Project Contract | `cli/python/base_setup/tests/test_manifest.py` | `cli/python/base_setup/tests/test_manifest.py` |
| `cli/python/base_setup/tests/` | Provisioning | `cli/python/base_setup/tests/__init__.py` | `cli/python/base_setup/tests/__init__.py` |
| `cli/python/base_setup/tests/` | Execution Runtime | `cli/python/base_setup/tests/test_process_redaction.py` | `cli/python/base_setup/tests/test_process_redaction.py` |
| `cli/python/base_setup/tests/` | CLI Experience | `cli/python/base_setup/tests/test_check_text_output.py` | `cli/python/base_setup/tests/test_check_text_output.py` |
| `cli/python/base_setup/tests/` | Diagnostics & Observability | `cli/python/base_setup/tests/test_diagnostics.py` | `cli/python/base_setup/tests/test_diagnostics.py` |
| `cli/python/base_setup/tests/` | Onboarding & Handoff | `cli/python/base_setup/tests/test_demo.py` | `cli/python/base_setup/tests/test_demo.py` |
| `cli/python/base_setup/tests/` | Repository Management | `cli/python/base_setup/tests/test_git_remote.py` | `cli/python/base_setup/tests/test_git_remote.py` |
| `cli/python/base_setup/tests/` | Security & Trust | `cli/python/base_setup/tests/test_remote_installers.py` | `cli/python/base_setup/tests/test_remote_installers.py` |
| `cli/python/base_setup/tests/` | Release & Distribution | `cli/python/base_setup/tests/test_bootstrap.py` | `cli/python/base_setup/tests/test_bootstrap.py` |
| `cli/python/base_setup/tests/` | Quality Engineering | `cli/python/base_setup/tests/test_ci_json.py` | `cli/python/base_setup/tests/test_ci_json.py` |
| `docs/` | Workspace | `docs/schemas/workspace-manifest.json` | `docs/schemas/workspace-manifest.json` |
| `docs/` | Project Contract | `docs/artifact-adapter-registry.md` | `docs/artifact-adapter-registry.md` |
| `docs/` | Provisioning | `docs/check-parallelism.md` | `docs/check-parallelism.md` |
| `docs/` | Execution Runtime | `docs/base-bash-libs-migration-matrix.md` | `docs/base-bash-libs-migration-matrix.md` |
| `docs/` | CLI Experience | `docs/command-reference.md` | `docs/command-reference.md` |
| `docs/` | Diagnostics & Observability | `docs/cache-ownership-and-layout.md` | `docs/cache-ownership-and-layout.md` |
| `docs/` | Onboarding & Handoff | `docs/adopter-golden-path.md` | `docs/adopter-golden-path.md` |
| `docs/` | Repository Management | `docs/repo-baseline.md` | `docs/repo-baseline.md` |
| `docs/` | Development Governance | `docs/community-triage.md` | `docs/community-triage.md` |
| `docs/` | Security & Trust | `docs/ci-supply-chain-policy.md` | `docs/ci-supply-chain-policy.md` |
| `docs/` | Release & Distribution | `docs/bootstrap.md` | `docs/bootstrap.md` |
| `docs/` | Quality Engineering | `docs/basectl-ci.md` | `docs/basectl-ci.md` |
| `docs/` | Documentation | `docs/presentations/README.md` | `docs/presentations/README.md` |
| `docs/` | Product | `docs/architecture.md` | `docs/architecture.md` |
| `docs/presentations/` | Onboarding & Handoff | `docs/presentations/base-newcomer-orientation.md` | `docs/presentations/base-newcomer-orientation.md` |
| `docs/presentations/` | Documentation | `docs/presentations/README.md` | `docs/presentations/README.md` |
| `docs/schemas/` | Workspace | `docs/schemas/workspace-manifest.json` | `docs/schemas/workspace-manifest.json` |
| `docs/schemas/` | Onboarding & Handoff | `docs/schemas/workspace-agent-brief.json` | `docs/schemas/workspace-agent-brief.json` |
| `docs/schemas/` | Release & Distribution | `docs/schemas/release-bom.schema.json` | `docs/schemas/release-bom.schema.json` |
| `docs/schemas/` | Quality Engineering | `docs/schemas/macos-matrix-result.json` | `docs/schemas/macos-matrix-` |
| `docs/superpowers/` | Workspace | `docs/superpowers/plans/2026-06-09-workspace-manifests.md` | `docs/superpowers/plans/2026-06-09-workspace-manifests.md` |
| `docs/superpowers/` | Provisioning | `docs/superpowers/plans/2026-06-09-parallel-base-check-probes.md` | `docs/superpowers/plans/2026-06-09-parallel-base-check-probes.md` |
| `docs/superpowers/` | Execution Runtime | `docs/superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md` | `docs/superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md` |
| `docs/superpowers/` | Diagnostics & Observability | `docs/superpowers/plans/2026-06-07-pyproject-diagnostics.md` | `docs/superpowers/plans/2026-06-07-pyproject-diagnostics.md` |
| `docs/superpowers/` | Onboarding & Handoff | `docs/superpowers/plans/2026-06-10-ai-context-pack.md` | `docs/superpowers/plans/2026-06-10-ai-context-pack.md` |
| `docs/superpowers/` | Repository Management | `docs/superpowers/plans/2026-06-09-project-git-remote-reachability.md` | `docs/superpowers/plans/2026-06-09-project-git-remote-reachability.md` |
| `docs/superpowers/` | Development Governance | `docs/superpowers/plans/2026-06-09-agent-guidance-baseline.md` | `docs/superpowers/plans/2026-06-09-agent-guidance-baseline.md` |
| `docs/superpowers/` | Security & Trust | `docs/superpowers/plans/2026-06-09-remote-installer-policy.md` | `docs/superpowers/plans/2026-06-09-remote-installer-policy.md` |
| `docs/superpowers/` | Release & Distribution | `docs/superpowers/plans/2026-06-09-release-assistant-foundation.md` | `docs/superpowers/plans/2026-06-09-release-assistant-foundation.md` |
| `docs/superpowers/` | Product | `docs/superpowers/plans/2026-07-01-forge-support-boundaries.md` | `docs/superpowers/plans/2026-07-01-forge-support-boundaries.md` |
| `docs/superpowers/plans/` | Workspace | `docs/superpowers/plans/2026-06-09-workspace-manifests.md` | `docs/superpowers/plans/2026-06-09-workspace-manifests.md` |
| `docs/superpowers/plans/` | Provisioning | `docs/superpowers/plans/2026-06-09-parallel-base-check-probes.md` | `docs/superpowers/plans/2026-06-09-parallel-base-check-probes.md` |
| `docs/superpowers/plans/` | Execution Runtime | `docs/superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md` | `docs/superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md` |
| `docs/superpowers/plans/` | Diagnostics & Observability | `docs/superpowers/plans/2026-06-07-pyproject-diagnostics.md` | `docs/superpowers/plans/2026-06-07-pyproject-diagnostics.md` |
| `docs/superpowers/plans/` | Onboarding & Handoff | `docs/superpowers/plans/2026-06-10-ai-context-pack.md` | `docs/superpowers/plans/2026-06-10-ai-context-pack.md` |
| `docs/superpowers/plans/` | Repository Management | `docs/superpowers/plans/2026-06-09-project-git-remote-reachability.md` | `docs/superpowers/plans/2026-06-09-project-git-remote-reachability.md` |
| `docs/superpowers/plans/` | Development Governance | `docs/superpowers/plans/2026-06-09-agent-guidance-baseline.md` | `docs/superpowers/plans/2026-06-09-agent-guidance-baseline.md` |
| `docs/superpowers/plans/` | Security & Trust | `docs/superpowers/plans/2026-06-09-remote-installer-policy.md` | `docs/superpowers/plans/2026-06-09-remote-installer-policy.md` |
| `docs/superpowers/plans/` | Release & Distribution | `docs/superpowers/plans/2026-06-09-release-assistant-foundation.md` | `docs/superpowers/plans/2026-06-09-release-assistant-foundation.md` |
| `docs/superpowers/plans/` | Product | `docs/superpowers/plans/2026-07-01-forge-support-boundaries.md` | `docs/superpowers/plans/2026-07-01-forge-support-boundaries.md` |
| `docs/superpowers/specs/` | Provisioning | `docs/superpowers/specs/2026-06-09-parallel-base-check-probes-design.md` | `docs/superpowers/specs/2026-06-09-parallel-base-check-probes-design.md` |
| `docs/superpowers/specs/` | Diagnostics & Observability | `docs/superpowers/specs/2026-06-07-pyproject-diagnostics-design.md` | `docs/superpowers/specs/2026-06-07-pyproject-diagnostics-design.md` |
| `docs/superpowers/specs/` | Onboarding & Handoff | `docs/superpowers/specs/2026-06-10-ai-context-pack-design.md` | `docs/superpowers/specs/2026-06-10-ai-context-pack-design.md` |
| `docs/superpowers/specs/` | Repository Management | `docs/superpowers/specs/2026-06-09-project-installer-template-design.md` | `docs/superpowers/specs/2026-06-09-project-installer-template-design.md` |
| `docs/superpowers/specs/` | Development Governance | `docs/superpowers/specs/2026-06-09-agent-guidance-baseline-design.md` | `docs/superpowers/specs/2026-06-09-agent-guidance-baseline-design.md` |
| `docs/superpowers/specs/` | Security & Trust | `docs/superpowers/specs/2026-06-09-remote-installer-policy-design.md` | `docs/superpowers/specs/2026-06-09-remote-installer-policy-design.md` |
| `docs/superpowers/specs/` | Release & Distribution | `docs/superpowers/specs/2026-06-10-release-publish-design.md` | `docs/superpowers/specs/2026-06-10-release-publish-design.md` |
| `lib/` | Project Contract | `lib/base/artifact-registry.yaml` | `lib/base/artifact-registry.yaml` |
| `lib/` | Provisioning | `lib/base/README.md` | `lib/base/README.md` |
| `lib/` | Execution Runtime | `lib/base/base_bash_libs_runtime.sh` | `lib/base/base_bash_libs_runtime.sh` |
| `lib/` | CLI Experience | `lib/shell/completions/basectl_completion.sh` | `lib/shell/completions/` |
| `lib/` | Release & Distribution | `lib/base/homebrew_install.sh` | `lib/base/homebrew_install.sh` |
| `lib/base/` | Project Contract | `lib/base/artifact-registry.yaml` | `lib/base/artifact-registry.yaml` |
| `lib/base/` | Provisioning | `lib/base/README.md` | `lib/base/README.md` |
| `lib/base/` | Execution Runtime | `lib/base/base_bash_libs_runtime.sh` | `lib/base/base_bash_libs_runtime.sh` |
| `lib/base/` | Release & Distribution | `lib/base/homebrew_install.sh` | `lib/base/homebrew_install.sh` |
| `lib/bash/` | Execution Runtime | `lib/bash/README.md` | `lib/bash/README.md` |
| `lib/bash/` | Release & Distribution | `lib/bash/version/README.md` | `lib/bash/version/` |
| `lib/shell/` | Execution Runtime | `lib/shell/base_defaults.sh` | `lib/shell/base_defaults.sh` |
| `lib/shell/` | CLI Experience | `lib/shell/completions/basectl_completion.sh` | `lib/shell/completions/` |
| `templates/` | Repository Management | `templates/licenses/Apache-2.0` | `templates/licenses/Apache-2.0` |
| `templates/` | Development Governance | `templates/base-review-policy.yml` | `templates/base-review-policy.yml` |
| `tests/` | Workspace | `tests/contracts/run.sh` | `tests/contracts/run.sh` |
| `tests/` | Provisioning | `tests/test_linux_support_docs.py` | `tests/test_linux_support_docs.py` |
| `tests/` | Execution Runtime | `tests/base_cli_runtime.bats` | `tests/base_cli_runtime.bats` |
| `tests/` | CLI Experience | `tests/test_base_cli_docs.py` | `tests/test_base_cli_docs.py` |
| `tests/` | Diagnostics & Observability | `tests/test_doctor_findings_docs.py` | `tests/test_doctor_findings_docs.py` |
| `tests/` | Onboarding & Handoff | `tests/contracts/test_workspace_agent_brief_schema.py` | `tests/contracts/test_workspace_agent_brief_schema.py` |
| `tests/` | Development Governance | `tests/fixtures/project-field-identity.json` | `tests/fixtures/project-` |
| `tests/` | Security & Trust | `tests/scan-secrets.sh` | `tests/scan-secrets.sh` |
| `tests/` | Release & Distribution | `tests/bootstrap.bats` | `tests/bootstrap.bats` |
| `tests/` | Quality Engineering | `tests/fixtures/macos_matrix/trivial.json` | `tests/fixtures/macos_matrix/trivial.json` |
| `tests/` | Product | `tests/test_ecosystem_map_docs.py` | `tests/test_ecosystem_map_docs.py` |
| `tests/contracts/` | Workspace | `tests/contracts/run.sh` | `tests/contracts/run.sh` |
| `tests/contracts/` | Onboarding & Handoff | `tests/contracts/test_workspace_agent_brief_schema.py` | `tests/contracts/test_workspace_agent_brief_schema.py` |
| `tests/fixtures/` | Development Governance | `tests/fixtures/project-field-identity.json` | `tests/fixtures/project-` |
| `tests/fixtures/` | Release & Distribution | `tests/fixtures/downstream/base-demo-6c050bd.json` | `tests/fixtures/downstream/` |
| `tests/fixtures/` | Quality Engineering | `tests/fixtures/macos_matrix/trivial.json` | `tests/fixtures/macos_matrix/trivial.json` |
| `tools/` | Release & Distribution | `tools/release_train_check.py` | `tools/release_train_check.py` |
| `tools/` | Quality Engineering | `tools/macos_matrix_admin.sh` | `tools/macos_matrix_admin.sh` |

<!-- area-path-examples:end -->

The approved inventory resolves all 727 tracked paths through 444 rules:
726 classified and `LICENSE` intentionally unmapped as the legal license grant.
There are no uncovered paths, prefixes matching no file, or inactive targets.
All 32 mixed directories have exception examples for every represented Area.
Ten structural directory rows are fully shadowed by their explicit children;
this is distinct from a prefix matching no tracked file. S1's current-head test
rechecks all tracked files, including new evidence/tests, rather than treating
these dated counts as a permanent assertion.

---



### GitHub and Repository Conventions

These conventions are a supporting workflow pack for the operating contract;
they are not the core readiness category.

- Base uses a public GitHub repository at `basefoundry/base`.
- GitHub Issues are the official product backlog for bugs, feature requests,
  release work, maintenance, and documentation follow-up.
- `basectl release` manages annotated tags and GitHub Releases for Base using
  the manifest-owned release metadata in `base_manifest.yaml`.
- The Homebrew tap at `basefoundry/homebrew-base` owns the formula that installs
  published Base releases.
- Homebrew tap updates happen after each GitHub Release and remain a manual
  handoff. `basectl release` prints the required tap follow-up when the project
  manifest declares Homebrew metadata.

---

## Contracts

[DESIGN §§8.1–8.3](../governance/DESIGN.md#81-issue-to-pr-relationship) defines issue relationships and slice lifecycle; [Review Policy](../github-workflow.md#review-policy) distinguishes review validity from current merge evidence. [BASE-PROFILE](../governance/BASE-PROFILE.md) owns configured provenance. The marker tables above are the existing machine-read classification contract.

## Decisions

The path-map provenance is recorded with [Area path map](#area-path-map); the current vocabulary boundaries remain above. [Repository Management](repository-management.md) owns baseline operations while governance owns lifecycle policy. No new active-purpose catalog or ADR is created here.

## Known limits and open questions

Documentation paths continue to classify through the existing `docs/` prefix until [#2676](https://github.com/basefoundry/base/issues/2676) extends the accepted map. This split does not change Project definitions, Area assignments or authorization gates. Historical options above are not active shared Areas.

## Testing

[`test_area_path_map.py`](../../tests/test_area_path_map.py) reads the unchanged marker tables and checks all tracked paths. [`base_github_projects/tests`](../../cli/python/base_github_projects/tests/) covers Project behavior; [Testing](../testing.md) documents workflow validation.

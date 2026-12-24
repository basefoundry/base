# Base Documentation

This directory holds design, architecture, and operational documentation for
Base. The top-level [README](../README.md) is the product front door, and
[FAQ.md](../FAQ.md) answers common first-run and product questions. This page is
the documentation map.

For contribution workflow, branch naming, tests, and PR expectations, see
[CONTRIBUTING.md](../CONTRIBUTING.md).

For an existing installation, see [Upgrading Base](upgrading.md), including
Homebrew, mutable source, stable tags, and recovery after setup failures.

For the public support front door, discussion categories, response target, and
discussion-to-issue workflow, see [Community Support](community-support.md).

For contribution entry, shared labels, starter issues, the handoff to Base's
canonical issue lifecycle and monthly support-review cadence, see
[Community Support and Contributions](community-triage.md).

For the public fork workflow and the three contributor paths, see
[First External Change](contributor-first-change.md).

For GitHub labels, milestones, Projects, issue assignment, branch names, and
worktree-based PR trains, see [GitHub Workflow](github-workflow.md).

For removal scope, retained history, and verification, see
[Uninstall And Retention](uninstall.md).

For release preparation, tagging, GitHub Releases, and the Homebrew tap update,
see [Release Process](release-process.md).

For cross-repository release milestones, immutable pins, BOM gates, and public
readback, see [Cross-Repository Release Train](release-train.md).

For the smallest consumer-side identity, installer, and read-only command check,
see [Downstream Release Smoke Test](downstream-release-smoke-test.md).

For the dependency versions and immutable installer inputs selected by the
downstream release smoke test, see [Demo Dependency Inputs](downstream-dependency-inputs.md).

For the canonical cross-repository platform, license, provider, and release
immutability policy, see [Ecosystem Platform, License, and Release Policy](ecosystem-policy.md).

For the repository roles, starting-point decision tree, support matrix, and
compatibility boundaries, see the [Base Foundry Ecosystem Map](ecosystem-map.md).

For self-guided or live walkthrough material, see
[Presentations](presentations/README.md).

For the behavior boundaries of the Base Bash-libs dogfooding work, see the
[Base Bash-libs Migration Matrix](base-bash-libs-migration-matrix.md).

Base's product outcome is a local operating contract for deterministic readiness
and handoff across independent Git repositories. The durable loop is
inventory -> prepare -> verify -> trust -> onboard -> hand off. See [Why Base](why-base.md)
for the concise product framing; the map below links to the deeper references.

## Internal Planning Artifacts

The `docs/superpowers/` directory contains agent-written planning artifacts
such as implementation plans and feature specs. These files are useful for
understanding how a change was shaped, but they are not the canonical product
contract. Treat the mapped documents below, the top-level README, FAQ, and
CHANGELOG as the normative documentation for shipped Base behavior.

## Naming Convention

Use stable topic names for documentation files:

- `architecture.md` for the broad product and system architecture.
- `<feature>.md` for focused feature designs such as `ide-bootstrapping.md`.
- `<domain>-<topic>.md` when a shorter topic name would be ambiguous.
- Avoid generic names such as `design.md` once the subject is known.

Document titles can still say whether a page is a design, model, boundary, or
reference. The filename should answer "what is this about?"

## Core Documents

- [Documentation Inventory](documentation-inventory.md) retains the **20/21 December 2026**
  cross-surface capture, with Base sources/public heads and eight public Projects’
  Area/Initiative options refreshed **23 December 2026**. Its 865 public records
  retain opaque restricted coverage; other Project/restricted evidence keeps its
  declared dates and limits. Section 8 holds #2834’s S1 reorganization map;
  merging S1 is Ramesh’s approval of it. Dated evidence, not live synchronization
  or semantic certification.
- [Why Base](why-base.md) is the concise evaluator page for why Base exists,
  what it gives a multi-repo workspace, and how it compares with adjacent
  developer-environment tools.
- [Product Requirements](product-requirements.md) is the canonical product
  requirements document for Base's accepted product intent, target users,
  durable requirements, non-goals, success criteria, and PRD maintenance rules.
- [Product Assessment](product-assessment.md) records the maintained assessment
  of Base's originality, usefulness, adoption potential, and creator/engineering
  skill evidence.
- [Maintainer Continuity and Contributor Governance](governance.md) records the
  current continuity position and the practical path toward a broader maintainer
  base.
- [Team Review Governance](review-governance.md) defines the opt-in repository
  review policy boundary and its GitHub enforcement authority.
- [Base Ecosystem Governance Design](governance/DESIGN.md) and its
  [implementation plan](governance/IMPLEMENTATION-PLAN.md) separate approved
  governance requirements from implementation status, release gates and open
  proposals. The single [Base profile](governance/BASE-PROFILE.md) records actual
  tool/account defaults and Base exceptions. #2803 closes only after Ramesh
  explicitly accepts the merged DESIGN and PLAN.
- [Engineering Self-Critique](engineering-self-critique.md) explains how the
  Base ecosystem separates product judgment, threat-model evidence, release
  provenance, and adoption claims in public writing.
- [Command Quick Reference](command-reference.md) is the one-page lookup table
  for the current `basectl` command surface and important flags.
- [Output Formats](output-formats.md) defines the shared text and machine-readable
  report format contract used by `basectl` inspection commands.
- [JSON Output Quickstart](json-output-quickstart.md) shows a small, safe
  `basectl check --format json` read for shell automation.
- [Stability Tiers](stability-tiers.md) defines which command, JSON, finding ID,
  generated artifact, and helper surfaces are stable, experimental, or internal.
- [Inspection JSON](inspection-json.md) defines the shared stable envelope and
  command-specific schemas for read-only control-plane inspection output.
- [Technical Overview](technical-overview.md) is the scannable product and
  technical reference: workspace shape, tech stack, three-layer architecture,
  manifest contract, command tables, and file locations.
- [Architecture](architecture.md) describes Base's product direction, command
  model, environment model, manifest shape, and repository conventions.
- [Source Control And Forge Support](source-control-and-forge-support.md)
  defines Base's Git-only, GitHub-primary support contract and the expected
  behavior for non-GitHub Git repositories.
- [First-Mile Bootstrap](bootstrap.md) documents `bootstrap.sh`, install mode
  selection, handoff commands, and contributor setup.
- [First-run Troubleshooting](first-run-troubleshooting.md) starts from common
  setup, provider, diagnostic, and permission symptoms and points to the
  canonical recovery guidance.
- [Base Adopter Golden Path](adopter-golden-path.md) defines and validates the
  shortest supported install-to-verified-project-PR journey.
- [Clean macOS Install Validation](macos-install-validation.md) defines the
  repeatable Homebrew and source checkout validation checklist.
- [Local macOS Install Matrix](macos-install-matrix.md) defines the guarded
  four-account scenario runner and maintainer-only account preparation.
- [Execution Model](execution-model.md) documents the current `basectl` runtime,
  dispatch order, public launchers, and runtime shell behavior.
- [Linux Support](linux-support.md) defines the Ubuntu/Debian runtime support,
  apt-backed setup path, and bootstrap boundaries.
- [Native Windows Support Contract](windows-support.md) defines the proposed
  PowerShell-first contract, staged parity model, compatibility matrix, and
  boundaries for future native Windows work.
- [Runtime Environment](runtime-environment.md) is the canonical reference for
  Base-managed environment variables, `~/.baserc`, and mutability rules.
- [Shell Startup Files](shell-startup.md) documents the marked Bash/Zsh dotfile
  sections, profile layering, startup debugging, and optional shell defaults.
- [Cache Ownership And Layout](cache-ownership-and-layout.md) defines the
  clean-slate Base-versus-project cache boundary and proposed run bundles.
- [Base Bash Libraries](base-bash-libs.md) documents the standalone
  `base-bash-libs` package, Base's external reusable-library consumption path,
  Homebrew/core readiness path, and the post-migration boundary.
- [GitHub Bash Helper Boundary](github-bash-helper-boundary.md) records what
  GitHub CLI shell behavior can move to `base-bash-libs` and what must stay in
  Base or Python.
- [Local Observability](observability.md) defines runtime logs, the shipped
  local command history index, `basectl history --report`, and future diagnostic
  report work beyond raw runtime logs.
- [Release Process](release-process.md) defines the Base release ceremony,
  version-file policy, GitHub Release flow, and Homebrew tap follow-up.
- [Cross-Repository Release Train](release-train.md) defines the shared
  milestone, immutable-reference, BOM, and public-readback gates used before
  a Base ecosystem release.
- [Ecosystem Release BOM](release-bom.md) defines the immutable cross-repository
  compatibility and release-provenance record.
- [Release Stabilization and Independent Review Policy](release-stabilization-policy.md)
  defines candidate, bake, high-impact review, waiver, and urgent-patch rules.
- [Homebrew Upgrade Rehearsal](homebrew-upgrade-rehearsal.md) defines the
  durable consumer upgrade rehearsal for every release, with pre-1.0 rehearsal
  records preserved as historical reference.
- [Testing](testing.md) explains Base's Python, BATS, and hermetic integration
  test layers.
- [Base Contracts](contracts.md) maps documented behavior contracts to their
  source of truth and executable enforcement checks.
- [CI Supply Chain Policy](ci-supply-chain-policy.md) defines GitHub Action
  pinning, Python dependency auditing, and package-manager trust boundaries for
  repository workflows.
- [Tool Boundaries](tool-boundaries.md) records ecosystem decisions for tools
  such as `mise`, `direnv`, Homebrew, IDEs, Docker, and dotfile managers.
- [Python Package Ownership](python-package-ownership.md) maps focused
  `cli/python/` package boundaries and compatibility facade expectations.

## Audit Records

- [Documentation Alignment Audit (November 2026)](documentation-alignment-audit-2026-11.md)
  records the evidence-backed crosswalk for the remaining design and
  implementation documentation candidates.

## Presentations

- [Base Presentations](presentations/README.md) documents the presentation
  source-of-truth and export policy.
- [Base Newcomer Orientation](presentations/base-newcomer-orientation.md)
  introduces Base as a local operating contract for deterministic readiness and
  handoff across independent repositories.

## Feature And Boundary Documents

- [IDE Bootstrapping](ide-bootstrapping.md) covers project IDE manifests,
  supported IDEs, extensions, additive settings, and diagnostics.
- [Local Config](local-config.md) covers user-local Base config, precedence,
  sync guidance, and the user/project boundary.
- [Project Installers](project-installers.md) defines how project-owned
  installers should use Base without moving product-specific logic into Base.
- [Artifact Adapter Registry](artifact-adapter-registry.md) documents the
  bundled declarative registry and adapter boundary for Base-managed artifacts.
- [Python Manifest Section](python-manifest.md) records the structured Python
  manifest shape, uv adoption paths, and its relationship to `python-package`
  artifacts.
- [Devcontainer Export](devcontainer-export.md) documents the read-only
  Dev Containers export preview, guarded write path, and unsupported field
  reporting.
- [Nix/devenv Compatibility Report](devenv-report.md) documents the
  report-only manifest classification for Nix/devenv planning.
- [Repository Baseline](repo-baseline.md) documents `basectl repo init`,
  `basectl repo check`, `basectl repo configure`, and the optional
  `basectl repo agent-guidance` layer for standardizing new Base-managed
  repositories.
- [Copilot Cloud-Agent Guardrails](copilot-cloud-agent.md) records the optional
  GitHub Copilot setup workflow and why repository hooks are deferred.
- [`basectl repo` Ownership Map](repo-command-ownership.md) maps the current
  `repo.sh` responsibility boundaries and records the safe split direction.
- [Remote Installer Policy](remote-installer-policy.md) defines the allowed
  remote shell installer URLs, opt-in boundaries, dry-run behavior, and logging
  expectations for setup paths.
- [Manifest Command Trust](manifest-command-trust.md) defines the local allow
  model for executing project-owned manifest commands from unfamiliar
  repositories.
- [Workspace Manifest](workspace-manifest.md) defines the local team-shared
  repository set contract and `basectl workspace --manifest` reporting behavior.
- [Setup Hooks Boundary](setup-hooks.md) records why Base does not support
  arbitrary manifest setup hooks yet.
- [`basectl setup` parallelism](setup-parallelism.md) records why setup stays
  serial for mutating installers and what planning/preflight work should come
  first.
- [`setup_common.sh` Ownership Reduction](setup-common-ownership.md) maps the
  setup/check shared helper responsibilities and records the safe extraction
  path for reducing Bash ownership without adding shell fragments by topic.
- [`basectl onboard`](basectl-onboard.md) captures the guided setup experience
  and its relationship to project installers.
- [CI-safe mode](basectl-ci.md) defines `--ci` setup/readiness/diagnostic
  behavior and its relationship to Linux runtime support.
- [`basectl check` parallelism](check-parallelism.md) documents the shipped
  base-probe concurrency model and its deterministic rendering constraints.
- [Doctor Finding IDs](doctor-findings.md) is the stable reference for
  `BASE-D*`, `BASE-P*`, `BASE-H*`, and `BASE-W*` finding identifiers emitted by
  `basectl doctor --format json`.
- [Base-managed demo project](base-managed-demo-project.md) defines the proof
  project criteria for showing Base's complete workspace workflow.
- [Project Demo Workflow](project-demo-workflow.md) documents `demo.script`,
  `basectl demo`, Base's self-demo, and the `base-demo` reference repository.
- [Demo Maintenance](demo-maintenance.md) defines the `needs-demo` label and PR
  convention for keeping executable demos aligned with product changes.
- [base_cli Runtime Package](base-cli.md) describes the Python CLI foundation
  used by Base and Base-supported project CLIs.
- [GitHub Workflow](github-workflow.md) documents how Base uses GitHub Issues,
  labels, milestones, Projects, worktrees, and PR trains.

## Area Designs

- [Workspace](design/workspace.md)
- [Project Contract](design/project-contract.md)
- [Provisioning](design/provisioning.md)
- [Execution Runtime](design/execution-runtime.md)
- [CLI Experience](design/cli-experience.md)
- [Diagnostics & Observability](design/diagnostics-and-observability.md)
- [Onboarding & Handoff](design/onboarding-and-handoff.md)
- [Repository Management](design/repository-management.md)
- [Development Governance](design/development-governance.md)
- [Security & Trust](design/security-and-trust.md)
- [Release & Distribution](design/release-and-distribution.md)
- [Quality Engineering](design/quality-engineering.md)
- [Documentation](design/documentation.md)
- [Product](design/product.md)

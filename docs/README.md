# Base Documentation

Base is a local operating contract for deterministic readiness and handoff across
independent Git repositories. Its durable loop is
inventory -> prepare -> verify -> trust -> onboard -> hand off.

Start with the [product overview](../README.md), then choose a reader goal below.
The [FAQ](../FAQ.md) gives brief answers that link directly to the owning guides.
Topic pages keep their stable paths; the Area designs explain how the pieces fit.

## Installation

Begin with the [installation chooser](bootstrap.md#quick-start); recipes remain
together on the bootstrap page. Windows material describes a proposed native
support contract, not a supported native runtime.

- [First-Mile Bootstrap](bootstrap.md)
- [Homebrew Upgrade Rehearsal](homebrew-upgrade-rehearsal.md)
- [Linux support](linux-support.md)
- [Local macOS Install Matrix](macos-install-matrix.md)
- [Clean macOS Install Validation](macos-install-validation.md)
- [Remote Installer Policy](remote-installer-policy.md)
- [Uninstall And Retention](uninstall.md)
- [Upgrading Base](upgrading.md)
- [Native Windows Support Contract](windows-support.md)

## Project setup and use

Area entry points: [Workspace](design/workspace.md),
[Project Contract](design/project-contract.md), [Provisioning](design/provisioning.md),
[Execution Runtime](design/execution-runtime.md), and
[Onboarding & Handoff](design/onboarding-and-handoff.md).

### Feature And Boundary Documents

- [Base FAQ](../FAQ.md)
- [Base](../README.md)
- [Base Adopter Golden Path](adopter-golden-path.md)
- [Artifact Adapter Registry](artifact-adapter-registry.md)
- [Base Bash-Libs Migration Matrix](base-bash-libs-migration-matrix.md)
- [Base Bash Libraries](base-bash-libs.md)
- [base_cli Runtime Package](base-cli.md)
- [Base-managed Demo Project](base-managed-demo-project.md)
- [`basectl onboard`](basectl-onboard.md)
- [basectl check parallelism](check-parallelism.md)
- [basectl Quick Reference](command-reference.md)
- [Copilot Cloud-Agent Guardrails](copilot-cloud-agent.md)
- [Demo Maintenance](demo-maintenance.md)
- [Devcontainer Export](devcontainer-export.md)
- [Nix/devenv Compatibility Report](devenv-report.md)
- [Demo dependency inputs v1](downstream-dependency-inputs.md)
- [Downstream release smoke test](downstream-release-smoke-test.md)
- [Base Execution Model](execution-model.md)
- [IDE Bootstrapping](ide-bootstrapping.md)
- [Local Config](local-config.md)
- [Project Demo Workflow](project-demo-workflow.md)
- [Project Installers](project-installers.md)
- [Python Manifest Section](python-manifest.md)
- [Repository Baseline](repo-baseline.md)
- [`basectl repo` Ownership Map](repo-command-ownership.md)
- [Base Runtime Environment](runtime-environment.md)
- [Setup Hooks Boundary](setup-hooks.md)
- [basectl setup parallelism](setup-parallelism.md)
- [Shell Startup Files](shell-startup.md)
- [Source Control And Forge Support](source-control-and-forge-support.md)
- [Stability Tiers](stability-tiers.md)
- [Workspace Manifest](workspace-manifest.md)

### Presentations

- [Base Presentations](presentations/README.md)
- [Base Newcomer Orientation](presentations/base-newcomer-orientation.md)

### Schemas

- [macos-matrix-result.json](schemas/macos-matrix-result.json)
- [macos-matrix-scenario.json](schemas/macos-matrix-scenario.json)
- [release-bom.schema.json](schemas/release-bom.schema.json)
- [workspace-agent-brief.json](schemas/workspace-agent-brief.json)
- [workspace-manifest.json](schemas/workspace-manifest.json)
- [workspace-status.json](schemas/workspace-status.json)
- [workspace-test.json](schemas/workspace-test.json)
- [workspace-update.json](schemas/workspace-update.json)

## Troubleshooting

- [Base Cache Ownership And Layout](cache-ownership-and-layout.md)
- [Doctor Finding IDs](doctor-findings.md)
- [First-run troubleshooting](first-run-troubleshooting.md)
- [Inspection JSON](inspection-json.md)
- [JSON output quickstart](json-output-quickstart.md)
- [Local Observability Model](observability.md)
- [basectl output formats](output-formats.md)

## Architecture

### Core Documents

- [Base Architecture](architecture.md)
- [Base Contracts](contracts.md)
- [Base Foundry Ecosystem Map](ecosystem-map.md)
- [Base Product Assessment](product-assessment.md)
- [Base Product Requirements](product-requirements.md)
- [Base — Technical and Product Overview](technical-overview.md)
- [Base Ecosystem Boundaries](tool-boundaries.md)
- [Why Base](why-base.md)

### Area Designs

- [Workspace Design](design/workspace.md)
- [Project Contract Design](design/project-contract.md)
- [Provisioning Design](design/provisioning.md)
- [Execution Runtime Design](design/execution-runtime.md)
- [CLI Experience Design](design/cli-experience.md)
- [Diagnostics & Observability Design](design/diagnostics-and-observability.md)
- [Onboarding & Handoff Design](design/onboarding-and-handoff.md)
- [Repository Management Design](design/repository-management.md)
- [Development Governance Design](design/development-governance.md)
- [Security & Trust Design](design/security-and-trust.md)
- [Release & Distribution Design](design/release-and-distribution.md)
- [Quality Engineering Design](design/quality-engineering.md)
- [Documentation Design](design/documentation.md)
- [Product Design](design/product.md)

## Contribution

Start with [First External Change](contributor-first-change.md) for the public fork
workflow or [Contributing](../CONTRIBUTING.md) for the contributor setup and tests.

### Contributor and agent map

Start with the [work loop](governance/DESIGN.md#0-summary).
Use [review policy](github-workflow.md#review-policy) for independent review
until [activation](governance/IMPLEMENTATION-PLAN.md#activation-and-rollback),
then follow [review routing](governance/DESIGN.md#65-base-review-routing).

| Task | Who acts | Where to look |
| --- | --- | --- |
| Report a vulnerability | Reporter | [Private reporting](../SECURITY.md) |
| Define and review work | Issue author and reviewer | [Issue contract](governance/DESIGN.md#4-issues), [issue fingerprint](github-workflow.md#issue-fingerprint), [issue review](governance/DESIGN.md#6-issue-review-loop) |
| Set Ready | Maintainer, or an agent for a named batch | [Human approval gates](governance/DESIGN.md#147-human-approval-gates), [steps](github-workflow.md#delegated-ready-and-merge) |
| Decide overrides and Done | Maintainer | [Lifecycle](governance/DESIGN.md#5-lifecycle), [roles and escalation](governance/DESIGN.md#61-roles-and-reviewer-independence) |
| Check the change against current behavior | Implementer | [Architecture](architecture.md), [Area designs](#area-designs), [contracts](contracts.md), [user guides](#project-setup-and-use), [command reference](command-reference.md) |
| Trace or propose a decision | Author and accepting maintainer | [Decision index](decisions/README.md), [earlier register](../.ai-context/DECISIONS.md), [decision process](governance/DESIGN.md#11-decision-records) |
| Open and review a PR | PR author and reviewer | [Pull requests](github-workflow.md#pull-requests), [reviewer duties](governance/DESIGN.md#9-reviewer-rule-sets), [Base roles](governance/BASE-PROFILE.md#roles-and-identity) |
| Verify and merge | Maintainer, or an agent for a named batch | [Merge gate](governance/DESIGN.md#86-merge-gate), [human approval gates](governance/DESIGN.md#147-human-approval-gates), [attended cleanup](github-workflow.md#cleaning-up-one-pr) |

For optional snapshots, live navigation and prompts see
[context navigation and decision evidence](#context-navigation-and-decision-evidence).
Check current facts at the sources above.

### Contributor references

Module-local references below stay at their owning paths.

- [Base Release Train](../.codex/skills/base-release-train/SKILL.md)
- [GitHub Copilot Instructions](../.github/copilot-instructions.md)
- [.github/pull_request_template.md](../.github/pull_request_template.md)
- [AI Agent Guidance](../AGENTS.md)
- [Changelog](../CHANGELOG.md)
- [Claude Code Instructions](../CLAUDE.md)
- [Contributing to Base](../CONTRIBUTING.md)
- [Base Standards](../STANDARDS.md)
- [`basectl`](../cli/bash/commands/basectl/README.md)
- [Community Support](community-support.md)
- [Community Support and Contributions](community-triage.md)
- [First External Change](contributor-first-change.md)
- [GitHub Bash Helper Boundary](github-bash-helper-boundary.md)
- [Maintainer Continuity and Contributor Governance](governance.md)
- [Python Package Ownership](python-package-ownership.md)
- [`setup_common.sh` Ownership Reduction](setup-common-ownership.md)
- [Testing](testing.md)
- [`lib/`](../lib/README.md)
- [Base Internal Manifests](../lib/base/README.md)
- [`lib/bash`](../lib/bash/README.md)
- [Runtime Bash Rcfile](../lib/bash/runtime/README.md)
- [`lib_version.sh`](../lib/bash/version/README.md)
- [Skills](../skills.md)

## Governance and operations

DESIGN states approved requirements and proposals; IMPLEMENTATION-PLAN tracks
implementation and release gates; BASE-PROFILE records configured tools and roles.
They remain in their existing governance homes.

- [Security Policy](../SECURITY.md)
- [CI-Safe Mode](basectl-ci.md)
- [CI Supply Chain Policy](ci-supply-chain-policy.md)
- [Base Ecosystem Platform, License, and Release Policy](ecosystem-policy.md)
- [GitHub Workflow](github-workflow.md)
- [Base Governance Profile](governance/BASE-PROFILE.md)
- [Architecture decision records](decisions/README.md) — decisions by date, area and status, with the template for new records.
- [Base Governance Design](governance/DESIGN.md)
- [Base Ecosystem Governance Implementation Plan](governance/IMPLEMENTATION-PLAN.md)
- [Manifest Command Trust](manifest-command-trust.md)
- [Ecosystem release BOM](release-bom.md)
- [Release Process](release-process.md)
- [Release Stabilization and Independent Review Policy](release-stabilization-policy.md)
- [Cross-Repository Release Train](release-train.md)
- [Team Review Governance](review-governance.md)

## Planning and audit records

### Audit Records

The inventory and dated audits record evidence at their stated capture dates;
they do not imply live synchronization or adoption.

- [Documentation Inventory](documentation-inventory.md) retains the **20/21 December 2026**
  cross-surface capture, with Base sources/public heads and eight public Projects’
  Area/Initiative options refreshed **23 December 2026**. Its 865 public records
  retain opaque restricted coverage; other Project/restricted evidence keeps its
  declared dates and limits. Section 8 holds #2834’s S1 reorganization map;
  merging S1 is Ramesh’s approval of it. Dated evidence, not live synchronization
  or semantic certification.

- [Documentation Alignment Audit (November 2026)](documentation-alignment-audit-2026-11.md)
- [Engineering Self-Critique: Evidence, Threat Models, and Provenance](engineering-self-critique.md)
- [Governance issue map — 23 December 2026](governance/ISSUE-MAP.md)
- [Governance scope and dependency reconciliation — 6 December 2026](governance/reconciliations/2026-12-06.md)
- [Area vocabulary S1 inventory and approved remap](governance/reconciliations/2832-s1.md)
- [Governance design audit prompt](../governance/prompts/governance-design-audit.md) — live, protected operational prompt (#2803 home); executes no audit itself.

### Internal Planning Artifacts

The following agent-written plans and specs are historical planning artifacts,
not current product contracts.

- [Pyproject Diagnostics Implementation Plan](superpowers/plans/2026-06-07-pyproject-diagnostics.md) — historical planning artifact.
- [Check JSON Contract Implementation Plan](superpowers/plans/2026-06-08-check-json-contract.md) — historical planning artifact.
- [Agent Guidance Baseline Implementation Plan](superpowers/plans/2026-06-09-agent-guidance-baseline.md) — historical planning artifact.
- [IDE Diagnostic Cache Implementation Plan](superpowers/plans/2026-06-09-ide-diagnostic-cache.md) — historical planning artifact.
- [Parallel Base Check Probes Implementation Plan](superpowers/plans/2026-06-09-parallel-base-check-probes.md) — historical planning artifact.
- [Project Git Remote Reachability Implementation Plan](superpowers/plans/2026-06-09-project-git-remote-reachability.md) — historical planning artifact.
- [Project Installer Template Implementation Plan](superpowers/plans/2026-06-09-project-installer-template.md) — historical planning artifact.
- [Release Assistant Foundation Implementation Plan](superpowers/plans/2026-06-09-release-assistant-foundation.md) — historical planning artifact.
- [Remote Installer Policy Implementation Plan](superpowers/plans/2026-06-09-remote-installer-policy.md) — historical planning artifact.
- [Setup Output Logs Implementation Plan](superpowers/plans/2026-06-09-setup-output-logs.md) — historical planning artifact.
- [Workspace Manifests Implementation Plan](superpowers/plans/2026-06-09-workspace-manifests.md) — historical planning artifact.
- [AI Context Pack Implementation Plan](superpowers/plans/2026-06-10-ai-context-pack.md) — historical planning artifact.
- [Guarded Release Publish Implementation Plan](superpowers/plans/2026-06-10-release-publish.md) — historical planning artifact.
- [Default Branch Protection Implementation Plan](superpowers/plans/2026-06-11-default-branch-protection.md) — historical planning artifact.
- [GitHub Project Roadmap Metadata Implementation Plan](superpowers/plans/2026-06-11-github-project-roadmap-metadata.md) — historical planning artifact.
- [Lib Std Log And Path Splitting Implementation Plan](superpowers/plans/2026-06-14-lib-std-log-and-path-splitting.md) — historical planning artifact.
- [uv-Managed Python Projects Implementation Plan](superpowers/plans/2026-06-15-uv-managed-python-projects.md) — historical planning artifact.
- [Gh Outdated Repo Configure Implementation Plan](superpowers/plans/2026-06-24-gh-outdated-repo-configure.md) — historical planning artifact.
- [Forge Support Boundaries Implementation Plan](superpowers/plans/2026-07-01-forge-support-boundaries.md) — historical planning artifact.
- [Pyproject Diagnostics Design](superpowers/specs/2026-06-07-pyproject-diagnostics-design.md) — historical planning artifact.
- [Check JSON Contract Design](superpowers/specs/2026-06-08-check-json-contract-design.md) — historical planning artifact.
- [Agent Guidance Baseline Design](superpowers/specs/2026-06-09-agent-guidance-baseline-design.md) — historical planning artifact.
- [IDE Diagnostic Cache Design](superpowers/specs/2026-06-09-ide-diagnostic-cache-design.md) — historical planning artifact.
- [Parallel Base Check Probes Design](superpowers/specs/2026-06-09-parallel-base-check-probes-design.md) — historical planning artifact.
- [Project Installer Template Design](superpowers/specs/2026-06-09-project-installer-template-design.md) — historical planning artifact.
- [Remote Installer Policy Design](superpowers/specs/2026-06-09-remote-installer-policy-design.md) — historical planning artifact.
- [Setup Output Logs Design](superpowers/specs/2026-06-09-setup-output-logs-design.md) — historical planning artifact.
- [AI Context Pack Design](superpowers/specs/2026-06-10-ai-context-pack-design.md) — historical planning artifact.
- [Guarded Release Publish Design](superpowers/specs/2026-06-10-release-publish-design.md) — historical planning artifact.
- [uv-Managed Python Projects Design](superpowers/specs/2026-06-15-uv-managed-python-projects-design.md) — historical planning artifact.

### Context navigation and decision evidence

The retained context pack mixes live navigation and decisions with dated frozen
snapshots. Canonical documents remain current authority.

- [Base Architecture Context](../.ai-context/ARCHITECTURE.md) — frozen historical snapshot.
- [Base Command Context](../.ai-context/COMMANDS.md) — frozen historical snapshot.
- [Base Decisions Context](../.ai-context/DECISIONS.md) — live register for earlier decisions, including sources for migrated records.
- [Base AI Context Index](../.ai-context/INDEX.md) — live navigation.
- [Base Project Context](../.ai-context/PROJECT.md) — frozen historical snapshot.
- [AI Context Directory](../.ai-context/README.md) — live navigation.
- [Base Status Context](../.ai-context/STATUS.md) — frozen historical snapshot.
- [Base Workflow Context](../.ai-context/WORKFLOWS.md) — live canonical pointers; duplicate prose frozen.
- [Base Product Self-Review](../.ai-context/prompts/product-self-review.md) — operational prompt.

### Supporting records and assets

- [assets/base-self-demo.cast](assets/base-self-demo.cast)
- [governance/reconciliations/2026-12-06.json](governance/reconciliations/2026-12-06.json)
- [stability-baseline/current.json](stability-baseline/current.json)
- [stability-baseline/v1.8.0.json](stability-baseline/v1.8.0.json)

### Naming Convention

Use stable topic names for documentation files:

- `architecture.md` for the broad product and system architecture.
- `<feature>.md` for focused feature designs such as `ide-bootstrapping.md`.
- `<domain>-<topic>.md` when a shorter topic name would be ambiguous.
- Avoid generic names such as `design.md` once the subject is known.

Document titles can still say whether a page is a design, model, boundary, or
reference. The filename should answer "what is this about?"

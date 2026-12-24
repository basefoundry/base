# Base Architecture

Status: maintained architecture reference
Last reviewed: 2026-12-24

## Overview

Base is an opinionated macOS-primary implementation of a local operating
contract for independent Git repositories. It provides the inventory,
readiness, trust, onboarding, and handoff evidence needed to operate that repo
set through one CLI interface. The current implementation support contract
covers macOS plus narrow Ubuntu/Debian source-checkout runtime and apt-backed
setup paths. Ubuntu/Debian on WSL2 follows that supported Linux contract; it
does not provide native Windows support. Broader Linux distribution support
and native Windows are not in scope today. Native Windows has a separate staged
proposal in
[Native Windows Support Contract](windows-support.md); it must not be treated as
supported until its native launcher and command subset have passed that contract.

The governing philosophy: **solve your own problem elegantly first**. Base is
built for a specific workflow: multiple peer Git repositories under a shared
parent directory, each declaring their dependencies through a simple manifest,
all managed through a unified interface. GitHub is the first-class forge
automation target today. Non-GitHub Git repositories can still use Base's local
project loop after they exist locally, but GitHub workflow automation remains
GitHub-specific. The exact contract lives in
[Source Control And Forge Support](source-control-and-forge-support.md).

---

## Component interaction

```mermaid
flowchart LR
    User[Person or agent] --> CLI[basectl]
    Inputs[Workspace and project manifests] --> CLI
    CLI --> Inspect[Inventory and readiness evidence]
    CLI --> Runtime[Base and project runtime routing]
    Runtime --> Tools[Project commands and external tools]
    Inspect --> Handoff[Onboarding and handoff views]
    CLI --> Packs[Repository, GitHub and release workflows]
```

The diagram separates inspection, execution and supporting workflows. Detailed
command contracts remain in their focused references; the Area designs explain
the implemented boundaries and link to those contracts.

## Area designs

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

## Source coverage

Each row corresponds to one of the 47 headings in the accepted S1 architecture
coverage map. Kept sections remain active; split rows link both the implemented
home and the explicitly proposed material. Candidate rationale stays here.

| Original anchor | Current home |
|---|---|
| [`base-architecture`](#base-architecture) | [Retained here](#base-architecture) |
| [`overview`](#overview) | [Retained here](#overview) |
| [`product-direction`](#product-direction) | [design/product.md#product-direction](design/product.md#product-direction) |
| [`core-principles`](#core-principles) | [Retained here](#core-principles) |
| [`repository-structure`](#repository-structure) | [design/workspace.md#repository-structure](design/workspace.md#repository-structure) |
| [`area-path-map`](#area-path-map) | [design/development-governance.md#area-path-map](design/development-governance.md#area-path-map) |
| [`effective-vocabulary-and-boundaries`](#effective-vocabulary-and-boundaries) | [design/development-governance.md#effective-vocabulary-and-boundaries](design/development-governance.md#effective-vocabulary-and-boundaries) |
| [`historical-options-and-replacement`](#historical-options-and-replacement) | [design/development-governance.md#historical-options-and-replacement](design/development-governance.md#historical-options-and-replacement) |
| [`prefix-rules`](#prefix-rules) | [design/development-governance.md#prefix-rules](design/development-governance.md#prefix-rules) |
| [`mixed-directory-example-resolutions`](#mixed-directory-example-resolutions) | [design/development-governance.md#mixed-directory-example-resolutions](design/development-governance.md#mixed-directory-example-resolutions) |
| [`shell-support`](#shell-support) | [design/product.md#shell-support](design/product.md#shell-support) |
| [`command-surface--basectl-as-control-plane`](#command-surface--basectl-as-control-plane) | [Retained here](#command-surface--basectl-as-control-plane) |
| [`command-domain-responsibilities`](#command-domain-responsibilities) | [design/cli-experience.md#command-domain-responsibilities](design/cli-experience.md#command-domain-responsibilities) |
| [`project-activation-model--subshell-design`](#project-activation-model--subshell-design) | [design/execution-runtime.md#project-activation-model--subshell-design](design/execution-runtime.md#project-activation-model--subshell-design) |
| [`why-subshells`](#why-subshells) | [Retained here](#why-subshells) |
| [`activation-flow`](#activation-flow) | [design/execution-runtime.md#activation-flow](design/execution-runtime.md#activation-flow) |
| [`basectl-activate--intelligence`](#basectl-activate--intelligence) | [design/execution-runtime.md#basectl-activate--intelligence](design/execution-runtime.md#basectl-activate--intelligence) |
| [`shell-environment-layers`](#shell-environment-layers) | [design/execution-runtime.md#shell-environment-layers](design/execution-runtime.md#shell-environment-layers) |
| [`shell-layer-1--dotfile-integration`](#shell-layer-1--dotfile-integration) | [design/execution-runtime.md#shell-layer-1--dotfile-integration](design/execution-runtime.md#shell-layer-1--dotfile-integration) |
| [`shell-layer-2--base-runtime-environment`](#shell-layer-2--base-runtime-environment) | [design/execution-runtime.md#shell-layer-2--base-runtime-environment](design/execution-runtime.md#shell-layer-2--base-runtime-environment) |
| [`shell-layer-3--project-specific-environment`](#shell-layer-3--project-specific-environment) | [design/execution-runtime.md#shell-layer-3--project-specific-environment](design/execution-runtime.md#shell-layer-3--project-specific-environment) |
| [`dotfile-management`](#dotfile-management) | [design/execution-runtime.md#dotfile-management](design/execution-runtime.md#dotfile-management) |
| [`directory-change-behavior`](#directory-change-behavior) | [design/execution-runtime.md#directory-change-behavior](design/execution-runtime.md#directory-change-behavior) |
| [`prompt-design`](#prompt-design) | [design/execution-runtime.md#prompt-design](design/execution-runtime.md#prompt-design) |
| [`project-name-in-prompt`](#project-name-in-prompt) | [design/execution-runtime.md#project-name-in-prompt](design/execution-runtime.md#project-name-in-prompt) |
| [`git-branch-in-prompt`](#git-branch-in-prompt) | [design/execution-runtime.md#git-branch-in-prompt](design/execution-runtime.md#git-branch-in-prompt) |
| [`why-not-show-python-venv-in-prompt`](#why-not-show-python-venv-in-prompt) | [Retained here](#why-not-show-python-venv-in-prompt) |
| [`python-virtual-environments`](#python-virtual-environments) | [design/execution-runtime.md#python-virtual-environments](design/execution-runtime.md#python-virtual-environments) |
| [`base-venv`](#base-venv) | [design/execution-runtime.md#base-venv](design/execution-runtime.md#base-venv) |
| [`project-venv`](#project-venv) | [design/execution-runtime.md#project-venv](design/execution-runtime.md#project-venv) |
| [`key-distinction`](#key-distinction) | [design/execution-runtime.md#key-distinction](design/execution-runtime.md#key-distinction) |
| [`project-manifest`](#project-manifest) | [design/project-contract.md#project-manifest](design/project-contract.md#project-manifest) · [design/project-contract.md#known-limits-and-open-questions](design/project-contract.md#known-limits-and-open-questions) |
| [`project-model-scope`](#project-model-scope) | [design/project-contract.md#project-model-scope](design/project-contract.md#project-model-scope) |
| [`parent-child-manifest-inheritance`](#parent-child-manifest-inheritance) | [Retained here](#parent-child-manifest-inheritance) |
| [`project-groups-sharing-a-manifest`](#project-groups-sharing-a-manifest) | [Retained here](#project-groups-sharing-a-manifest) |
| [`multiple-projects-within-a-single-repository`](#multiple-projects-within-a-single-repository) | [Retained here](#multiple-projects-within-a-single-repository) |
| [`workspace-manifest`](#workspace-manifest) | [design/project-contract.md#workspace-manifest](design/project-contract.md#workspace-manifest) |
| [`caching-project-definitions`](#caching-project-definitions) | [Retained here](#caching-project-definitions) |
| [`workspace-operations`](#workspace-operations) | [design/workspace.md#workspace-operations](design/workspace.md#workspace-operations) |
| [`doctor-and-observability`](#doctor-and-observability) | [design/diagnostics-and-observability.md#doctor-and-observability](design/diagnostics-and-observability.md#doctor-and-observability) · [design/diagnostics-and-observability.md#known-limits-and-open-questions](design/diagnostics-and-observability.md#known-limits-and-open-questions) |
| [`mac-bootstrap-sequence`](#mac-bootstrap-sequence) | [Retained here](#mac-bootstrap-sequence) · [design/release-and-distribution.md#mac-bootstrap-sequence](design/release-and-distribution.md#mac-bootstrap-sequence) |
| [`github-and-repository-conventions`](#github-and-repository-conventions) | [design/development-governance.md#github-and-repository-conventions](design/development-governance.md#github-and-repository-conventions) |
| [`adoption-signals`](#adoption-signals) | [design/product.md#adoption-signals](design/product.md#adoption-signals) |
| [`utility-scripts-and-extras`](#utility-scripts-and-extras) | [design/cli-experience.md#utility-scripts-and-extras](design/cli-experience.md#utility-scripts-and-extras) · [design/cli-experience.md#known-limits-and-open-questions](design/cli-experience.md#known-limits-and-open-questions) |
| [`what-base-is-not`](#what-base-is-not) | [design/product.md#what-base-is-not](design/product.md#what-base-is-not) |
| [`settled-design-references`](#settled-design-references) | [design/product.md#settled-design-references](design/product.md#settled-design-references) |
| [`relationship-to-banyanlabs`](#relationship-to-banyanlabs) | [design/product.md#known-limits-and-open-questions](design/product.md#known-limits-and-open-questions) |

## Compatibility navigation

The [accepted S1 coverage map](documentation-inventory.md#compatibility-and-coverage-docsarchitecturemd-s2-retained-split)
records the source-to-design split. Older architecture links below remain routes
to the current homes. These routes contain links only; retained rationale follows
under its own headings.

<a id="product-direction"></a>

[Product Direction](design/product.md#product-direction)

<a id="repository-structure"></a>

[Repository Structure](design/workspace.md#repository-structure)

<a id="area-path-map"></a>

[Area path map](design/development-governance.md#area-path-map)

<a id="effective-vocabulary-and-boundaries"></a>

[Effective vocabulary and boundaries](design/development-governance.md#effective-vocabulary-and-boundaries)

<a id="historical-options-and-replacement"></a>

[Historical options and replacement](design/development-governance.md#historical-options-and-replacement)

<a id="prefix-rules"></a>

[Prefix rules](design/development-governance.md#prefix-rules)

<a id="mixed-directory-example-resolutions"></a>

[Mixed-directory example resolutions](design/development-governance.md#mixed-directory-example-resolutions)

<a id="shell-support"></a>

[Shell Support](design/product.md#shell-support)

<a id="command-domain-responsibilities"></a>

[Command-Domain Responsibilities](design/cli-experience.md#command-domain-responsibilities)

<a id="project-activation-model--subshell-design"></a>

[Project Activation Model — Subshell Design](design/execution-runtime.md#project-activation-model--subshell-design)

<a id="activation-flow"></a>

[Activation Flow](design/execution-runtime.md#activation-flow)

<a id="basectl-activate--intelligence"></a>

[`basectl activate` — Intelligence](design/execution-runtime.md#basectl-activate--intelligence)

<a id="shell-environment-layers"></a>

[Shell Environment Layers](design/execution-runtime.md#shell-environment-layers)

<a id="shell-layer-1--dotfile-integration"></a>

[Shell Layer 1 — Dotfile Integration](design/execution-runtime.md#shell-layer-1--dotfile-integration)

<a id="shell-layer-2--base-runtime-environment"></a>

[Shell Layer 2 — Base Runtime Environment](design/execution-runtime.md#shell-layer-2--base-runtime-environment)

<a id="shell-layer-3--project-specific-environment"></a>

[Shell Layer 3 — Project-Specific Environment](design/execution-runtime.md#shell-layer-3--project-specific-environment)

<a id="dotfile-management"></a>

[Dotfile Management](design/execution-runtime.md#dotfile-management)

<a id="directory-change-behavior"></a>

[Directory Change Behavior](design/execution-runtime.md#directory-change-behavior)

<a id="prompt-design"></a>

[Prompt Design](design/execution-runtime.md#prompt-design)

<a id="project-name-in-prompt"></a>

[Project Name in Prompt](design/execution-runtime.md#project-name-in-prompt)

<a id="git-branch-in-prompt"></a>

[Git Branch in Prompt](design/execution-runtime.md#git-branch-in-prompt)

<a id="python-virtual-environments"></a>

[Python Virtual Environments](design/execution-runtime.md#python-virtual-environments)

<a id="base-venv"></a>

[Base Venv](design/execution-runtime.md#base-venv)

<a id="project-venv"></a>

[Project Venv](design/execution-runtime.md#project-venv)

<a id="key-distinction"></a>

[Key Distinction](design/execution-runtime.md#key-distinction)

<a id="project-manifest"></a>

[Project Manifest](design/project-contract.md#project-manifest) · [Proposed material](design/project-contract.md#known-limits-and-open-questions)

<a id="project-model-scope"></a>

[Project Model Scope](design/project-contract.md#project-model-scope)

<a id="workspace-manifest"></a>

[Workspace manifest](design/project-contract.md#workspace-manifest)

<a id="workspace-operations"></a>

[Workspace Operations](design/workspace.md#workspace-operations)

<a id="doctor-and-observability"></a>

[Doctor And Observability](design/diagnostics-and-observability.md#doctor-and-observability) · [Proposed material](design/diagnostics-and-observability.md#known-limits-and-open-questions)

<a id="github-and-repository-conventions"></a>

[GitHub and Repository Conventions](design/development-governance.md#github-and-repository-conventions)

<a id="adoption-signals"></a>

[Adoption Signals](design/product.md#adoption-signals)

<a id="utility-scripts-and-extras"></a>

[Utility Scripts and Extras](design/cli-experience.md#utility-scripts-and-extras) · [Proposed material](design/cli-experience.md#known-limits-and-open-questions)

<a id="what-base-is-not"></a>

[What Base Is Not](design/product.md#what-base-is-not)

<a id="settled-design-references"></a>

[Settled Design References](design/product.md#settled-design-references)

<a id="relationship-to-banyanlabs"></a>

[Relationship to Banyanlabs](design/product.md#known-limits-and-open-questions)

## Retained rationale

The following source sections remain verbatim at their existing anchors as
decision/rationale candidates. They are historical architecture rationale, not
new ADRs; [#2666](https://github.com/basefoundry/base/issues/2666) owns a separately
approved migration. Area design Decisions sections link here without duplicating
the alternatives. The bootstrap rationale retains its original heading below.

## Core Principles

- **Opinionated over flexible** — Base makes decisions for you. Fewer choices means
  less complexity and easier maintenance. If you disagree with the decisions, use a
  different tool.
- **Problem-first** — technology choices follow real problems encountered during
  development, not the other way around.
- **Ship incrementally** — start minimal, use it yourself, let the tool grow organically
  through real use.
- **Idempotent by design** — running any setup command multiple times should produce
  the same result safely.
- **Orchestrate, do not replace** — Base should discover, sequence, validate,
  and explain mature tools rather than absorb their full configuration models.
- **Observable and diagnosable** — Base commands should make local state and
  failures understandable through clear output, stable finding IDs, JSON where
  useful, and inspectable logs.

---

## Command Surface — `basectl` as Control Plane

The most important command-surface decision in Base: **the product is Base, the
control-plane command is `basectl`**.

`basectl` is the public entrypoint. It is a normal executable command that
establishes the Base runtime before dispatching to Bash scripts or Python
layers. This keeps the product name and the control-plane action separate:

- `basectl setup`
- `basectl check`
- `basectl doctor`
- `basectl update-profile`
- `basectl projects list`
- `basectl workspace status`
- `basectl activate`
- `basectl run`
- `basectl test`
- `basectl build`
- `basectl demo`
- `basectl release`
- `basectl logs`

Shebang-based Bash scripts can also use:

```bash
#!/usr/bin/env basectl
```

In that mode, `basectl` wraps the script in the Base environment, sources it,
and calls its `main` function.

The current dispatch and runtime contract is documented in
[execution-model.md](execution-model.md).

## Historical activation and prompt rationale

These retained candidates come from [Project Activation Model](design/execution-runtime.md#project-activation-model--subshell-design) and [Prompt Design](design/execution-runtime.md#prompt-design).

### Why Subshells

Activating a project environment means setting shell variables, aliases, functions, and
activating a Python virtual environment. The naive approach of activate/deactivate
(like Python venv) does not scale to the full richness of a shell environment. Tracking
and restoring arbitrary shell state on deactivation is complex and error-prone.

The solution: **spawn a Bash runtime shell** when activating a project. The
project environment lives inside that shell. The user works in that shell. When
done, they `exit` (or Ctrl-D) and return to their base shell. No deactivation
logic required. No state restoration complexity.

This does not require a distinct shell function. A normal `basectl activate <project>`
command can validate the target and launch the Bash runtime shell.

### Why Not Show Python Venv in Prompt

The project name in the prompt implies the Python virtual environment — if a project is
active, its venv is active. Showing both would be redundant. The prompt stays clean.

---

## Historical project-model rationale

These retained candidates come from [Project Model Scope](design/project-contract.md#project-model-scope); parent-child inheritance, shared manifests and sub-repository projects are rejected extensions, while caching is an implemented optimization.

### Parent-child manifest inheritance

A child project that inherits its parent's manifest looks attractive for sharing
common artifacts across related projects. Base already has two manifest layers
that address this need: `lib/base/default_manifest.yaml` for shared bootstrap
defaults and each project's own `base_manifest.yaml`. A third layer creates an
inheritance chain where diagnosing "why is this artifact installed?" requires
tracing provenance across files rather than reading one manifest. It also
introduces discovery-order coupling — a child is broken in a non-obvious way
when its parent is not checked out.

The right escalation path: if the need is for shared Homebrew tools, use
Brewfile delegation. If the need is for shared Python packages, declare them in
each project's manifest. If Base ever needs an org-level layer, introduce a
workspace-level manifest at the parent directory rather than reaching for
inheritance.

### Project groups sharing a manifest

If two projects share a manifest they are probably not two separate projects —
they are one project with two source trees. A group concept introduces a new
entity (group vs. project vs. member) with no clear semantics for which project
gets activated when the user runs `basectl activate`. Closely coupled components
should either be treated as one project or kept as independent projects that
happen to declare the same artifacts.

### Multiple projects within a single repository

Scanning a repository tree for nested `base_manifest.yaml` files makes
`basectl projects list` traverse potentially thousands of directories. It also
conflicts with the activation model — `basectl activate <project>` assumes a
project root is a repository root, so one active context maps cleanly to one
directory. Sub-repo manifests blur that mapping in ways that affect the prompt,
PATH manipulation, and virtual environment selection.

What already works: `discover_manifest` in the standalone
[`base-cli` package](https://github.com/basefoundry/base-cli/blob/main/lib/python/base_cli/paths.py)
walks upward from the current directory, so a manifest anywhere in a repository subtree
is found when `basectl` is invoked from that directory. The gap is only in
`basectl projects list`, which enumerates workspace siblings rather than trees.
If a specific monorepo layout genuinely needs enumeration, the least-invasive
path is to scan exactly one additional level and require explicit opt-in from a
parent manifest rather than auto-discovering everything.

### Caching project definitions

Base keeps project discovery flat: it scans direct children of the workspace
root for `base_manifest.yaml` files instead of traversing repository trees. That
keeps discovery predictable, but repeated YAML parsing still shows up in
project-aware commands and shell completion.

The implemented cache is intentionally narrow. Base stores discovered project
metadata under `base/cache/discovery/`, keyed by the resolved workspace path.
On each discovery run it still checks the immediate workspace
children, but it reuses cached project names and paths when the manifest path,
mtime, and size set is unchanged. A new checkout, manifest edit, or manifest
removal changes that key data and forces a fresh parse.

This cache is an optimization, not an authority. The manifest files remain the
source of truth, and corrupt or unwritable cache files are ignored.

---

## Mac Bootstrap Sequence

[Current bootstrap steps](design/release-and-distribution.md#mac-bootstrap-sequence).

Homebrew installation follows Homebrew's official `install/HEAD/install.sh`
bootstrap command. That means Base intentionally trusts Homebrew's mutable
installer entry point instead of pinning a commit SHA. Pinning would reduce
installer mutability, but would also make Base responsible for tracking
Homebrew installer updates and could diverge from Homebrew's documented support
path. Environments with stricter supply-chain policy should preinstall Homebrew
through managed workstation provisioning before invoking `basectl setup`.

---

## Document history

*This is a living document. See [CHANGELOG.md](../CHANGELOG.md) for the dated
history of architecture and command-surface changes.*

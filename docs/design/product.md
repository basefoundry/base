# Product Design

Status: implemented architecture

## Purpose

Keep Base focused on deterministic local readiness and handoff across independent repositories, with explicit responsibility tiers and support boundaries.

Requirements: [PRD — Product Thesis](../product-requirements.md#product-thesis) ([S2 input lines 19–46](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L19-L46)).

## Boundaries

Base orchestrates declared inputs and existing tools. It does not become an application platform, agent runtime, general dotfile manager or replacement build system. Supporting repository and release workflows remain distinct from the core outcome.

## Concepts

The durable loop is inventory, prepare, verify, trust, onboard and hand off. Determinism concerns declared inputs, inspection order and evidence; it does not promise hermetic environments or transactional mutation. Product requirements, support policy and implementation evidence have separate authority.

## How it works

[Technical Overview](../technical-overview.md) explains the operating loop and component relationships. The design links in the [architecture overview](../architecture.md) describe how the implemented Areas contribute; the original product direction and boundaries follow below.

### Product Direction

Base's long-term product shape is a local operating contract for deterministic
readiness and handoff across independent Git repositories. It should make a
folder of sibling repositories understandable, locally ready, explicitly
trusted, easy to onboard, and transferable without becoming a replacement for
Homebrew, `mise`, Docker, GitHub CLI, IDEs, agent runtimes, or project-owned
build systems.

The coherent product loop is:

```text
inventory -> prepare -> verify -> trust -> onboard -> hand off
```

Here, deterministic means explicit inspection order, stable findings or
machine-readable structures, and clear next actions from declared inputs and
observable local state. It does not mean hermetic builds, byte-for-byte
environments, or transactional multi-repository mutation.

The product responsibility tiers are:

1. The core outcome: deterministic local readiness and handoff.
2. The enabling execution contract: `base_manifest.yaml`, `basectl`,
   `base-wrapper`, activation, and declared project commands.
3. Supporting workflow packs: repository baselines plus GitHub and release
   conventions.
4. Adapters: environment managers, IDEs, containers, Nix/devenv, and AI tools.

These are architecture responsibility tiers, not separately installed
packages. Major features should strengthen the outcome loop. A command does not
become core merely because `basectl` dispatches it.

---



### Shell Support

Base supports two shells:

- **bash** — primary scripting shell. All orchestration scripts run in bash. Default for
  all base internals.
- **zsh** — supported for interactive use. Power users who prefer zsh for their
  interactive shell are accommodated.

Fish, tcsh, ksh, and other shells are explicitly out of scope for now. If real demand
emerges, support can be added later.

---



### Adoption Signals

Base should measure product readiness through concrete local workflows:

- one-command install works on a clean supported macOS machine
- a public demo project can be cloned, set up, checked, tested, diagnosed, and
  demonstrated by Base
- a technically adjacent user can complete guided onboarding without reading
  private internal notes
- a second human or coding agent can reconstruct readiness and recent local
  evidence without an undocumented maintainer briefing
- multiple project types are supported through adapters instead of
  special-case code
- `doctor` identifies and explains the most common local failure modes
- JSON output is stable enough for automation and CI smoke checks

These are not analytics goals. They are acceptance signals for whether Base is
becoming useful beyond one personal machine.

---



### What Base Is Not

For the canonical non-goals and ecosystem boundary, see
[Tool Boundaries](../tool-boundaries.md#what-base-is-not).

---



### Settled Design References

Several questions from the early architecture pass now have dedicated reference
documents:

- Workspace manifest location, trust, clone, pull, and team-onboarding policy
  are covered by [Workspace Manifest](../workspace-manifest.md).
- Non-Python projects stay inside the Base manifest command contract and use
  project-owned tools through `basectl run`, `basectl test`, `mise`, or direct
  shell commands. See [Tool Boundaries](../tool-boundaries.md) and
  [Python Manifest Section](../python-manifest.md).
- Docker and dev container integration remain coexistence and orchestration
  topics rather than Base-owned container management. See
  [Tool Boundaries](../tool-boundaries.md).

Remaining questions should be tracked as GitHub Issues when they become concrete
enough to affect a project or release.

---

## Contracts

[Product Requirements](../product-requirements.md) is the current requirement source. [Tool Boundaries](../tool-boundaries.md), [Source Control And Forge Support](../source-control-and-forge-support.md) and the [architecture support boundary](../architecture.md#overview) constrain product claims.

## Decisions

The retained [Core Principles](../architecture.md#core-principles) and [control-plane rationale](../architecture.md#command-surface--basectl-as-control-plane) explain the adopted product shape. These source candidates remain distinct from a future ADR migration.

## Known limits and open questions

The following Banyanlabs relationship is explicitly **proposed** future integration, not an implemented product dependency or current installer claim:

### Relationship to Banyanlabs

Base is the prerequisite for banyanlabs. Banyanlabs (a multi-cloud, polyglot DevOps
learning environment) will be a Base-managed project — it will have a base manifest
declaring all its infrastructure tool dependencies. Base handles the bootstrapping.
Banyanlabs handles the learning environment. A Banyanlabs-specific installer can
bootstrap or locate Base, clone the project, and call `basectl setup` with
friendlier product-specific messaging. See [Project Installers](../project-installers.md)
for that boundary. Base must ship first.

---

## Testing

The [PRD success criteria](../product-requirements.md#success-criteria) define outcome evidence; [Testing](../testing.md) defines automated checks. [`test_windows_support_docs.py`](../../tests/test_windows_support_docs.py) guards the explicit support boundary across all fourteen designs.

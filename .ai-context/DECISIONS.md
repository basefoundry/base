# Base Decisions Context

> **Legacy AI-context transition — 23 December 2026.** This file is a **live decision register** until its accepted migration; sibling duplicate summaries are frozen.
> Snapshot source: `66d5fc532166f43250a233a1dcb59f6ce817877b`. Canonical sources win; frozen
> summaries are not refreshed. Correct live assets only. Current release and
> documentation: [VERSION](../VERSION), [documentation index](../docs/README.md),
> and [live issues/PRs](https://github.com/basefoundry/base/issues).
> File-specific canonical routes: [DESIGN.md#115-existing-decision-material--decided](../docs/governance/DESIGN.md#115-existing-decision-material--decided), [DESIGN.md#129-ai-context--decided](../docs/governance/DESIGN.md#129-ai-context--decided), [2860#issuecomment-7935520108](https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108).

This file records durable decisions that should shape future product and
architecture discussion.

## Product And Scope

- Base is a local operating contract for deterministic readiness and handoff
  within a project, including across independent Git repositories when the
  project spans more than one; macOS remains the primary platform.
- Ubuntu/Debian runtime support, source-checkout CI validation, and apt-backed
  setup for conservative Base prerequisites are implemented. Ubuntu/Debian
  under WSL2 follows that Linux contract; broader Linux distribution and
  non-Ubuntu/Debian WSL support remain outside the current contract. Keep
  platform details in `docs/linux-support.md`.
- Native Windows is deferred with no scheduled release. Phase 0 may
  define and test the contract, but the native launcher and read-only command
  subset remain deferred until their platform adapters exist. Git Bash is not a
  native Windows tier, and WSL2 remains a Linux runtime path.
- Base should solve the author's real multi-repo workflow elegantly while
  keeping single-repository project adoption low-friction; it should not become
  a broad general-purpose platform.
- Base should strengthen the loop
  `inventory -> prepare -> verify -> trust -> onboard -> hand off`.
- Repository discovery, clone or synchronization, status, and command fan-out
  are shared primitives. Base's distinction is the semantic readiness, trust,
  lifecycle, onboarding, and handoff contract layered above them.
- Deterministic means explicit order, stable findings or machine-readable
  structures, and clear next actions from declared inputs and inspectable local
  state. It does not claim hermetic or transactional multi-repo behavior.
- `base_manifest.yaml`, `basectl`, `base-wrapper`, activation, and declared
  commands are the enabling execution contract. Repository/GitHub/release
  behavior is a supporting workflow pack. Environment/IDE/container/AI
  behavior remains adapter-owned.
- Project repositories stay independent. Base must not turn the workspace into
  a monorepo.

## Command And Runtime

- The product is Base; the control-plane command is `basectl`.
- Public launchers in `bin/` stay thin.
- Bash owns shell runtime, setup/check/doctor orchestration, and command
  dispatch.
- Python owns structured parsing, project discovery, manifest logic, and
  reusable CLI behavior.
- The shared `base_cli` framework is maintained and released by the standalone
  `basefoundry/base-cli` repository. Base owns provider selection and command
  integration, resolving an explicit source root, a sibling checkout, or the
  installed `base-cli` distribution; it does not carry an in-tree copy.
- Base Python command engines use the Base-owned `base_cli_app()` adapter,
  which passes an explicit `base_cli_profile()` to newer `base_cli.App`
  releases and preserves compatibility with older installed releases. Base-specific
  discovery, configuration, runtime, and history policies do not belong to the
  reusable framework.
- Python CLIs run through `base-wrapper` so venv and `PYTHONPATH` behavior is
  consistent.
- Python-to-Bash command metadata uses the strict versioned
  `BASE_COMMAND_PROTOCOL_V1` transport with named typed fields. Bash callers
  request it explicitly, validate it without `jq`, and do not fall back to
  positional tab-delimited parsing; default text output remains human-facing.
- Base shell code should use explicit error handling and should not rely on
  `set -e`, `set -u`, or `set -o pipefail`.
- Base treats remote-installer consent and integrity as separate decisions.
  Python-owned installer definitions live in one registry; managed uv and mise
  overrides require paired URL/SHA-256 values and execute the verified bytes.
  First-mile Homebrew installers stay independent of Python and are aligned by
  contract tests.
- Supported Bash installation is first-mile Base bootstrap behavior, not a
  reusable `base-bash-libs` responsibility. `bootstrap.sh --ensure-bash`
  repairs only the Bash 4.2+ prerequisite, using Homebrew on macOS and apt on
  Ubuntu/Debian, while `base-bash-libs` remains passive with version checks and
  recovery guidance only.

## Activation And Environment

- Project activation uses a subshell rather than deactivate logic.
- `BASE_HOME` is the Base install root, not the workspace root. When callers
  provide an explicit Homebrew `opt` symlink path, Base preserves that logical
  path instead of normalizing it to a versioned `Cellar` path.
- Project discovery uses configured `workspace.root` when present, then falls
  back to the parent of `BASE_HOME` in source-checkout layouts.
- `~/.baserc` is user-managed and narrow; it is not a general shell startup
  file.
- `~/.base.d/profile.conf` is generated by `basectl update-profile` and should
  not be hand-edited.

## Tool Boundaries

- Base orchestrates Homebrew, `mise`, IDEs, Docker/Compose, project task
  runners, and similar tools. It should not replace them.
- External bootstrap or multi-repository formats remain authoritative. Proposed
  adapters or imports must not be described as shipped behavior and must not
  create a second Base-owned source of truth.
- Ordinary Homebrew packages should move toward Brewfile delegation unless Base
  needs special handling.
- uv support is explicit: `python.manager: uv` opts a project into uv-managed
  setup and `.venv` ownership, while command-level `runner: uv` is independent
  and may be used in composite projects.
- `project.languages` is additive project taxonomy, not a toolchain ownership
  contract. `repo init --language` is explicit and allowlisted; selecting
  `python` may generate `python.manager: uv`, but other language values do not
  imply unsupported setup or check behavior.
- uv adoption cleanup is manual: when a project moves from Base-managed Python
  to `python.manager: uv`, Base ignores stale `~/.base.d/<project>/.venv`
  directories but does not delete them automatically.
- Build tool provisioning should be profile-driven or project-declared, not
  hardcoded inside `basectl build`.
- New tool families such as AI developer tools should stay explicit and
  opt-in.
- Host VM tooling should stay explicit and opt-in. The `linux-lab` profile may
  install and check Multipass on macOS hosts, but Base setup should not create
  or mutate VM instances automatically.
- AI agent harnesses such as Codex CLI, Claude Code, Cursor agents, Omnigent,
  and Pi-like tools are optional adjacent tools. Base may help install or check
  explicit AI prerequisites, export portable context, render repo-owned prompts,
  and provide local evidence for handoff. The workspace agent brief is a
  shipped local read-only report; the issue-oriented bundle remains planned in
  #1562. Base should not become a live agent runtime, session server, sandbox,
  provider/account manager, or cost-policy engine.

## Repository Workflow

- [#2857](https://github.com/basefoundry/base/issues/2857) establishes
  [DESIGN §10.3](../docs/governance/DESIGN.md#103-areas-labels-and-views) as the
  single Area definition and qualification/proposal rule; the
  [architecture classification guidance](../docs/design/development-governance.md#area-path-map)
  links to it. Area describes an enduring responsibility, distinct from an
  Initiative's objective. Keeping the principles in canonical governance makes
  future vocabulary proposals reviewable without duplicating the concrete
  catalog or tying policy to a migration issue. The rule applies outside #2832,
  with no current-vocabulary requalification or changes to its migration/gates.
  The [independent issue review](https://github.com/basefoundry/base/issues/2857#issuecomment-7954499691)
  and this S1 amendment retain the existing issue/PR acceptance path.

- GitHub Issues are the durable product backlog and activity tracker.
- Work should use issue-backed branches and dedicated worktrees.
- Every non-default branch name must include an allowed category, issue number,
  date, and slug. The trusted `base/issue-branch-policy` status validates the
  shape and real calendar date after a PR exists and, when required, blocks
  nonconforming PRs from merging into the default branch. GitHub branch-name
  metadata restrictions need Enterprise support; an API-accepted, active ruleset
  alone does not prove push-time enforcement.
  [#2569](https://github.com/basefoundry/base/issues/2569) reproduced accepted
  invalid ref writes on Base's Free plan. See the canonical
  [enforcement boundaries](../docs/github-workflow.md#branch-names).
- The category prefix must match the issue's single standard category label.
  Base verifies that through `basectl gh` and the required, GitHub-Actions-bound
  `base/issue-branch-policy` PR-head status; issue relabeling refreshes matching
  open PRs automatically.
- Base dogfoods `basectl gh` when it supports the needed workflow.

### Community Support and Contributions — 23 December 2026

- O10's settled public title is **Community Support and Contributions** at the
  retained `docs/community-triage.md` path. Support is an activity; Base community
  and internal contributors share the canonical lifecycle and Ready/direction
  requirements. Other repositories retain their own contribution guidance until
  adoption; shared support routes, labels and private reporting remain.
- The fork-direction decision distinguishes maintainer-advertised Ready work from
  other Ready work directed to a contributor's stated scope; claims coordinate,
  not authorize. No new state, approval step or fork tooling/vendor requirement.
- Preserve existing paths/anchors and support safeguards. Base-only S2 guidance
  follows accepted S1 evidence; package completion and merge remain maintainer-owned.

Sources: [Q1–Q5](https://github.com/basefoundry/base/issues/2671#issuecomment-7935044033), [R3-F1](https://github.com/basefoundry/base/issues/2671#issuecomment-7952653036),
[S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959),
[independent verification](https://github.com/basefoundry/base/issues/2671#issuecomment-7990759494) and
[Ramesh's S1 acceptance/S2 direction](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448).
Canonical rules: [DESIGN §5](../docs/governance/DESIGN.md#5-lifecycle) and
[contribution entry](../docs/community-triage.md).

## AI Context

- `.ai-context/` is a curated AI orientation layer, not a replacement for
  canonical docs.
- The context pack should remain public-repo-safe and should not contain
  secrets, tokens, private customer data, or private local notes.
- Provider upload is separate from context maintenance. Base should not promise
  Claude, ChatGPT, or Gemini upload support until official supported write APIs
  are confirmed.

### Legacy context maintenance transition — 22 December 2026

See [ADR-0001](../docs/decisions/0001-legacy-context-maintenance.md) for the decision and rationale.

[Maintainer decisions M1–M6](https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108)
retire routine context update/separate-impact/checkbox/no-impact duties for Base
issues and PRs. Canonical documentation remains current; duplicate summaries are
frozen. README/INDEX/WORKFLOWS retain only live navigation outside historical
portions; this decision list and operational prompts remain maintained.

Existing historical links stay unchanged, with only individually evidenced
validation exceptions proposed for review. The current exporter remains working;
#2875 owns compatibility-reviewed retirement and #2688 later cleanup after
released/verified retirement and migration of needed assets. General ADR policy
and #2666's approved migration remain. See [DESIGN §12.9](../docs/governance/DESIGN.md#129-ai-context--decided).

Evidence: [independent issue Round 2](https://github.com/basefoundry/base/issues/2860#issuecomment-7954396995)
and [S1 implementation PR](https://github.com/basefoundry/base/pull/2879).

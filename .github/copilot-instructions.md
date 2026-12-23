# GitHub Copilot Instructions

Use `AGENTS.md` as the canonical workflow guidance for Base. These instructions
exist to point Copilot at the same repository-owned rules used by other coding
agents; they do not replace `AGENTS.md`, `CONTRIBUTING.md`, `STANDARDS.md`, or
the canonical documentation. `.ai-context/` is an optional legacy handoff with
dated snapshots and live navigation, decisions and prompts.

Keep Base focused as the local operating contract for deterministic readiness
and handoff across independent Git repositories. Its durable loop is inventory
-> prepare -> verify -> trust -> onboard -> hand off. Project application code,
project-specific setup, service behavior, and one-off local machine preferences
belong in the owning project unless Base is explicitly the right shared layer.

For implementation work, use Base's issue-backed workflow:

- choose or create the GitHub issue before editing;
- use the branch shape `<category>/<issue>-<YYYYMMDD>-<slug>`;
- do not replace the category with a Copilot-specific or generic agent prefix;
- name exactly one owning issue and planned slice; follow the
  `Fixes` / `Part of` / `Refs` rules in
  [DESIGN §8.2](../docs/governance/DESIGN.md#82-linking);
- keep Project metadata updated as described in `AGENTS.md`;
- keep canonical documentation current; routine issues/PRs need no frozen
  context refresh or separate context-impact/no-impact assessment. Maintain
  directly affected live context assets and retain the direct-path impact rule.

For a pull request superseded by another pull request, follow the
superseded-PR close-and-cleanup rule in `AGENTS.md` before ending the session.

Follow `CONTRIBUTING.md` for contribution flow and `STANDARDS.md` for coding
standards. Prefer existing Base helpers, structured parsers, and local command
patterns over new one-off conventions.

Use the narrowest relevant validation first:

- documentation-only changes: `git diff --check`;
- Python changes: use the standalone `base-cli` source checkout and run the
  focused pytest target with `BASE_CLI_SOURCE_DIR=../base-cli/lib/python` and
  `PYTHONPATH=../base-cli/lib/python:cli/python`;
- Bash command changes: run the focused BATS tests;
- general Base changes: run `basectl test base` when practical.

Copilot cloud-agent sessions may run `.github/workflows/copilot-setup-steps.yml`
before work starts. That workflow is only a lightweight environment guardrail;
pull requests still need the focused validation above and normal CI review.

Do not require GitHub Copilot for Base development, add personal Copilot or
Codex settings, store credentials, or introduce third-party agent methodology as
a repo requirement. Translate useful external workflow ideas into smaller
Base-native guidance.

# AI Agent Guidance

This file gives coding agents the repository-specific rules for Base. It is a
navigation layer over the existing contributor docs, not a replacement for
them.

## Working Agreement

- Follow `CONTRIBUTING.md` for workflow and `STANDARDS.md` for code standards.
- Keep Base focused as the local operating contract for deterministic readiness
  and handoff across independent Git repositories. Its durable loop is
  inventory -> prepare -> verify -> trust -> onboard -> hand off.
- Keep project-specific setup, service code, and application behavior in the
  owning project repository unless Base is explicitly the right shared layer.
- Adopt external agent workflow ideas only after translating them into
  Base-specific guidance. Do not vendor or require a third-party methodology
  when a smaller Base-native rule is enough.
- When the user explicitly says a session is design-only or asks for no code
  changes, stay in discussion mode and do not edit files.
- Surface unresolved product or architecture decisions instead of silently
  choosing defaults for broad changes.

## GitHub Workflow

Use one owning issue per PR and name its planned slice. Follow
[DESIGN §§8.1–8.3](docs/governance/DESIGN.md#81-issue-to-pr-relationship) for
Fixes/Part of/Refs and every-slice lifecycle; a first or draft PR alone does not
put the issue In Review. Use the [Base profile](docs/governance/BASE-PROFILE.md)
for configured tools/accounts rather than historical appendix rows. Review
validity versus fresh merge-result/check evidence follows the
[workflow review policy](docs/github-workflow.md#review-policy); do not invent
change records when no applicable change occurred. Keep independent issue/PR
review until [activation](docs/governance/IMPLEMENTATION-PLAN.md#activation-and-rollback).
Then self-review every issue and PR, reassess the actual diff and request
independent review under [DESIGN §6.5](docs/governance/DESIGN.md#65-base-review-routing).
Stop on uncertainty. Preserve provenance and maintainer Ready/Done/merge authority.

Before implementation, complete the [pre-edit workflow
gate](docs/github-workflow.md#pre-edit-workflow-gate) and use the
issue-backed worktree for internal implementation; the linked guide defines
the external fork path. Use the [GitHub Workflow](docs/github-workflow.md) for
the canonical issue, repo-named Project, branch, worktree, pull request, and
cleanup policy, including [superseded pull
requests](docs/github-workflow.md#superseded-pull-requests). This file adds
only the agent-specific repository guidance below.

For PR reviews, acquire and refresh checkouts only with `basectl gh review
fetch`, using the default peer review root. Do not create ad-hoc PR-head refs
in any namespace or detached review worktrees in tool scratch directories.
If the peer root is not writable in the agent sandbox, stop and ask for access
or a durable root; do not fall back to scratch directories or ad-hoc refs.
A custom `--root` must be durable, recorded in a private durable handoff and
passed consistently on later fetch, refresh and prune commands.

At round end, check the PR state and retain/report open or uncertain checkouts.
The post-merge agent owns the disposal attempt; if none handled the merge,
the next attended agent session checks owned-review hygiene before handoff.
Under [the review lifecycle](docs/github-workflow.md#review-worktrees) and D2,
an attended agent may apply `gh review prune --yes` only after a same-session
dry-run with the same root/PR scope, then report removals and exceptions.
That authority covers only metadata-owned, merged, OID-verified checkouts;
it excludes `--closed-unmerged`, raw Git deletion and unattended cleanup.
Until #2747 is merged and verified, route agent review cleanup only to
`gh review prune`. Broader branch/worktree cleanup still needs separate
authorization afterwards. Legacy migration apply under #2752 is a separate
maintainer-directed operation; S1 evidence is not deletion approval.

## Repository Release Contract

Repositories that publish versioned artifacts should opt into Base's release
standardization with `basectl repo configure --release --repo <owner/name>`.
This adds missing release metadata to `base_manifest.yaml` and a
`docs/release-process.md` guide without overwriting repository-specific release
content. Use `basectl repo check --release` to verify adoption, and read the
generated release guide before preparing a release.

## Validation

- Run the narrowest relevant checks first, then broaden when shared behavior is
  touched.
- For bug fixes, reproduce the symptom and identify the root cause before
  changing code. Prefer one focused hypothesis and one focused fix at a time.
- Do not claim work is fixed or complete without fresh verification output from
  the current checkout or worktree.
- For documentation-only changes, run `git diff --check`.
- For general Base changes, run `basectl test base` and `git diff --check`.
- For shell changes, include the relevant BATS tests and ShellCheck when
  available.
- For Python changes, run the relevant pytest target with Base's existing
  `PYTHONPATH` conventions.
- For setup, doctor, workspace discovery, profile, runtime shell, or
  cross-command behavior, run the matching integration checks described in
  `docs/testing.md`.
- If a required check cannot be run locally, say so in the PR and final
  summary.
- For review feedback, verify the suggestion against Base's architecture,
  product boundaries, and existing tests before implementing it.

## AI Context Maintenance

- Canonical docs are current authority. Base's duplicate `.ai-context/`
  summaries are dated historical snapshots; README/INDEX/WORKFLOWS provide live
  pointers, with WORKFLOWS duplicate prose explicitly frozen.
- Routine issues and PRs need no context update, separate context-impact
  assessment, checkbox or no-impact explanation. Keep normal documentation,
  decision, validation and review duties. Direct `.ai-context/**` changes still
  carry the manifest's `AI Context Impact` section.
- Keep `.ai-context/DECISIONS.md` live until its accepted migration, and keep
  operational prompts tied to current canonical evidence.
- `basectl export-context base --print` exports the retained mixed pack;
  `.ai-context/INDEX.md` controls order. It is an optional legacy handoff, not a
  current product/work-status source. Use `VERSION`, canonical docs and live
  GitHub records for current facts.
- Canonical sources win; frozen snapshots are not refreshed; correct live
  assets only. Leave existing historical links untouched. Propose the smallest
  scoped exception for a specific validation blocker; no directory-wide bypass.
- Keep all context public-repo-safe: no secrets, keys, tokens, private paths,
  customer data or personal notes. See [DESIGN §12.9](docs/governance/DESIGN.md#129-ai-context--decided).

## Change Boundaries

- Keep public launchers in `bin/` thin.
- Keep Bash command implementations under `cli/bash/commands/<command>/`.
- Keep Base-owned Python command packages under `cli/python/` and shared
  framework integration here; the reusable `base_cli` framework is maintained
  in the standalone `base-cli` repository.
- Use structured parsers or existing Base helpers instead of ad hoc text
  manipulation when the repo provides one.
- Keep stdout for user or automation output; send logs and diagnostics to
  stderr.
- Do not rely on `set -e`, `set -u`, or `set -o pipefail` in Base shell code.
- Do not add repo-level Codex settings for personal model, approval, or sandbox
  defaults. Those belong in the user's Codex configuration unless the change is
  explicitly about shared repository runtime behavior.

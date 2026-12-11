# Base AI Context Index

Recommended read order for an AI assistant:

1. `PROJECT.md` - start here for a compact understanding of Base.
2. `STATUS.md` - read next for current version and active development areas.
3. `ARCHITECTURE.md` - read when discussing design, boundaries, or runtime.
4. `COMMANDS.md` - read when discussing `basectl` behavior or command changes.
5. `WORKFLOWS.md` - read when doing repo work, PRs, validation, or releases.
6. `DECISIONS.md` - read when evaluating proposals against durable choices.
7. `README.md` - read when maintaining this context pack.
8. `prompts/product-self-review.md` - read when revising the maintained product
   assessment prompt.

## Canonical Sources

These context files summarize the live repository. Prefer the canonical sources
below when precise detail matters:

- `README.md` - product front door and current command overview.
- `docs/README.md` - documentation map.
- `docs/why-base.md` - concise product position and adjacent-tool chooser.
- `docs/product-assessment.md` - maintained evidence-backed product review.
- `docs/product-requirements.md` - accepted product intent, target users,
  durable requirements, non-goals, and PRD maintenance rules.
- `docs/bootstrap.md` - first-mile bootstrap behavior, including the targeted
  supported-Bash repair path.
- `docs/architecture.md` - product direction, command model, environment model,
  and repository conventions.
- `docs/execution-model.md` - `basectl` runtime and dispatch contract.
- `docs/runtime-environment.md` - Base-managed variables and mutability rules.
- `docs/tool-boundaries.md` - external tool boundary decisions.
- `docs/setup-common-ownership.md` - `setup_common.sh` responsibility map and
  safe extraction path.
- `docs/github-workflow.md` - issues, labels, milestones, Projects, branches,
  worktrees, PRs, and cleanup.
- `docs/testing.md` - validation layers and when to broaden tests.
- `docs/release-process.md` - release ceremony and Homebrew tap handoff.
- `CHANGELOG.md` - current release and unreleased changes.
- `AGENTS.md` - repo-specific instructions for AI coding agents.
- `CLAUDE.md` - Claude Code's adapter importing `AGENTS.md`. Start at the
  repository or issue-worktree root: both files load at launch and appear
  under **Memory files** in `/context all`. A parent-directory session loads
  neither at launch; they load on demand only after it reads, writes or edits
  a checkout file and never appear under **Memory files**, so `/context all`
  cannot confirm them. Until then, the session has none of Base's agent rules;
  restart at the repository or issue-worktree root before starting work. See
  CONTRIBUTING.md's AI-Assisted Development section for details.
- `.ai-context/prompts/` - repo-owned prompt templates rendered by
  `basectl prompt`.

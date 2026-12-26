# Release & Distribution Design

Status: implemented architecture

## Purpose

Publish versioned Base artifacts through explicit release checks and hand off distribution updates without hiding the release boundary.

Requirements: [PRD — Repository And Release Workflow](../product-requirements.md#repository-and-release-workflow) ([S2 input lines 187–201](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L187-L201)).

## Boundaries

Base release support is a supporting workflow pack. GitHub Releases and annotated tags publish the release; the Homebrew tap owns its formula and retains a separate manual follow-up. Project installers own project-specific messaging and service setup.

## Concepts

Manifest-owned release metadata identifies release configuration. Local release readiness and hosted release-train evidence are distinct. Bootstrap creates Base's own runtime; a declared project runtime remains a separate environment.

## How it works

[`base_release`](../../cli/python/base_release/) implements release operations; [`release_train_check.py`](../../tools/release_train_check.py) checks hosted release evidence. [`bootstrap.sh`](../../bootstrap.sh) provides bootstrap integration. [Release Process](../release-process.md) is the canonical release sequence; the current Mac first-run architecture follows below.

Repositories supply their complete canonical asset set with repeatable
`--asset` inputs on check/plan/publish. Base stages each input before tag or
GitHub mutations, uploads missing assets to a mutable draft, then verifies the
exact set, uploaded state, bytes and release metadata before publication,
immediately before the publication request, and after it. Format-specific
builders/verifiers remain in owning repositories. See the
[canonical asset contract](../release-process.md#canonical-release-assets).

### Mac Bootstrap Sequence

On a fresh Mac, installation and first-run setup use this sequence:

1. Check for Homebrew — install if missing
2. Check for Xcode CLI tools — install if missing
3. Install Python (target version) via Homebrew
4. Create Base's own virtual environment at `~/.base.d/base/.venv`
5. Install Base's Python bootstrap dependencies into `~/.base.d/base/.venv`
6. After `basectl setup` finishes, explicitly run `basectl update-profile` as a
   separate one-time shell-profile step; run it again only when updating
   Base-managed shell dotfiles
7. Scan the parent directory for peer repos with base manifests
8. For a shell-only setup target, run manifest reconciliation from Base's own
   venv without creating a project venv. For a target that explicitly declares
   project Python, seed its project venv with `bootstrap: true` default
   artifacts, then run reconciliation through `base-wrapper --project
   <project>`.

## Contracts

[Release Process](../release-process.md) defines version, changelog, tag, hosted-release and tap handoff requirements. [Project Installers](../project-installers.md) defines the downstream installer boundary. [Command Reference](../command-reference.md) owns release invocation and options.

Explicit-asset recovery without a BOM requires unchanged normal provenance:
clean default-branch HEAD equals live remote HEAD, and both annotated tags
peel to that independently established commit. Only existing-tag findings are
accommodated. The original sidecar-verified BOM remains the anchor for the
existing advanced-main recovery exception. See
[tagged release recovery](../release-process.md#recovering-a-tagged-release).

## Decisions

The retained [Mac bootstrap rationale](../architecture.md#mac-bootstrap-sequence) explains use of Homebrew's mutable official installer rather than a pinned installer commit. [Development Governance](development-governance.md#github-and-repository-conventions) records the separate Homebrew tap handoff.

## Known limits and open questions

A release does not automatically update the Homebrew tap. Environments with stricter installer policy must apply the retained bootstrap boundary; no stronger supply-chain or platform guarantee is added by this split.

## Testing

[`base_release/tests`](../../cli/python/base_release/tests/) covers release behavior and [`test_release_train_check.py`](../../tests/test_release_train_check.py) covers hosted evidence checks. [Testing](../testing.md) and [Release Process](../release-process.md) define validation gates.

# Execution Runtime Design

Status: implemented architecture

## Purpose

Execute Base control-plane work and project-owned commands in the intended environment, with explicit activation and a reversible interactive shell.

Requirements: [PRD — Activation And Runtime](../product-requirements.md#activation-and-runtime) ([S2 input lines 158–167](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L158-L167)).

## Boundaries

Bash owns shell startup and orchestration; Python owns structured parsing and output. Public launchers stay thin. Project environments do not replace Base's own control-plane environment, and ordinary shell startup does not activate a full project runtime.

## Concepts

Dotfile integration, the Base runtime and the active project are separate layers. `BASE_HOME` identifies the Base checkout; `BASE_PROJECT` identifies the active project. Exiting the activation subshell returns to the original shell.

## How it works

[`base_init.sh`](../../base_init.sh) initializes the runtime and [`base-wrapper`](../../bin/base-wrapper) routes execution. [Execution Model](../execution-model.md) is the current runtime reference; the moved architecture sections below retain the layer and activation explanation.

### Project Activation Model — Subshell Design



#### Activation Flow

```
basectl activate myproject
  ↓
1. Look up BASE_HOME, resolve the workspace root, and scan known projects
2. Validate myproject exists and has a valid manifest
3. Set BASE_PROJECT=myproject
4. Spawn a new Bash runtime shell
5. In that shell: load the Base runtime and user Bash startup with guardrails
6. In that shell: activate the project's Python virtual environment
7. In that shell: source manifest-declared activate.source scripts
8. Update the prompt to reflect the active project
9. User works in the Bash runtime shell
10. User exits → returns to base shell, prompt resets
```



#### `basectl activate` — Intelligence

- Takes a project name as argument (not a directory path)
- Works from any current directory — the user does not need to be in the project folder
- Base locates projects from explicit `--workspace`, configured `workspace.root`,
  or the parent of `$BASE_HOME` as a source-checkout fallback
- Validates that the target is a recognized Base project with a valid manifest

---



### Shell Environment Layers

Base separates ordinary shell startup from Base runtime activation.
These shell environment layers are distinct from the product responsibility
tiers above; their numbering is local to shell startup and runtime state.



#### Shell Layer 1 — Dotfile Integration

Applied by the user's normal Bash/Zsh startup files after running
`basectl update-profile`.

Contains:
- login-shell handoff for Bash (`~/.bash_profile` sources `~/.bashrc` with guardrails)
- interactive Bash/Zsh guardrails
- `BASE_HOME` derived from the sourced Base snippet
- Base `bin/` added to `PATH` so `basectl` is available after login
- optional sibling `base-platform-tools/bin` added to `PATH` when present
- optional shell defaults when the user runs `basectl update-profile --defaults`

This layer must not source `base_init.sh` and must not establish the full Base
runtime contract. It is only about Bash/Zsh startup behavior plus launcher
availability.



#### Shell Layer 2 — Base Runtime Environment

Applied when the user invokes `basectl`, `basectl activate <project>`, or
`basectl /path/to/script.sh`. Invoking `basectl` with no arguments in a terminal
starts the Base project runtime while preserving the caller's current
directory.

Contains:
- exported Base path contract such as `BASE_HOME`, `BASE_BIN_DIR`,
  `BASE_BASH_LIB_DIR`, `BASE_BASH_LIBS_DIR`, and `BASE_BASH_LIBS_SOURCE`
- OS and host metadata such as `BASE_OS`, `BASE_PLATFORM`, `BASE_HOST_ENV`, and `BASE_HOST`
- Base's Bash standard library
- `import_base_lib` for convention-based Base Bash library imports from the
  resolved reusable Bash library root
- PATH additions for Base's own executable entrypoints
- optional PATH additions for the local Base Platform Tools companion repo

This layer is established by `base_init.sh`, which is sourced only through the
`basectl` command path. The canonical variable reference and mutability policy
live in [Runtime Environment](../runtime-environment.md). The standalone
`base-bash-libs` install path and post-migration contract live in
[Base Bash Libraries](../base-bash-libs.md).



#### Shell Layer 3 — Project-Specific Environment

Applied inside the project subshell when `basectl activate <project>` is run.

Contains:
- Project-specific PATH additions
- Project-specific environment variables
- Project-specific aliases and functions
- Project-specific Python virtual environment activation
- Manifest-declared `activate.source` scripts
- `BASE_PROJECT` updated to the project name

Project-specific settings layer on top of the Base runtime environment. Settings
not overridden by the project inherit from Base. When the subshell exits, the
project layer disappears naturally — no explicit deactivation needed.



#### Dotfile Management

Base updates the user's real dotfiles by managing small marked sections. The preferred adoption model is:

```bash
basectl update-profile
```

By default, Base updates all four files:

| Dotfile | Base snippet | Purpose |
|---|---|---|
| `~/.bash_profile` | `lib/shell/bash_profile` | Login Bash bridge into `~/.bashrc` |
| `~/.bashrc` | `lib/shell/bashrc` | Interactive Bash startup |
| `~/.zprofile` | `lib/shell/zprofile` | Thin Zsh login startup |
| `~/.zshrc` | `lib/shell/zshrc` | Interactive Zsh startup |

Base does not symlink over the user's dotfiles and does not own content outside its clearly marked managed sections. The markers are intentionally explicit, for example:

```bash
# >>> base: bashrc managed >>>
# <<< base: bashrc managed <<<
```

Optional Base shell defaults are enabled explicitly with `basectl update-profile --defaults`.

---



### Directory Change Behavior

**Changing directory does not trigger environment changes.**

This is a deliberate design decision. Auto-activating environments on `cd` is confusing
because the intent behind a `cd` is ambiguous — the user may be casually navigating,
not intending to switch project context. Background logic running on every `cd` also
slows the shell and is error-prone.

The only things that change on `cd`:
- `$PWD` updates (built-in shell behavior)
- The directory portion of the prompt updates
- The git branch portion of the prompt updates dynamically (see Prompt section)

Everything else stays stable until the user explicitly runs `basectl activate <project>`.

---



### Prompt Design

The prompt shows three things, always:

```
[myproject: main] ~/projects/myproject/src $
```

| Element | Source | Behavior |
|---|---|---|
| Project name | `$BASE_PROJECT` | Static — set at activation, stays until subshell exits |
| Git branch | Dynamic query | Updates on every prompt render |
| Current directory | `$PWD` | Updates on every `cd` |



#### Project Name in Prompt

`BASE_PROJECT` is set by `basectl activate`. When the user invokes `basectl`
with no arguments in an interactive terminal, Base discovers the nearest
`base_manifest.yaml` above the current directory and activates that project
while preserving the current directory. If no manifest is found, it falls back
to the `base` project.

Once the subshell starts, `BASE_PROJECT` stays fixed until the shell exits. It
does not change dynamically when the user later runs `cd`.



#### Git Branch in Prompt

The git branch is **not stored in a variable**. It is queried dynamically each time the
prompt renders. This ensures the prompt reflects reality when the user runs `git
checkout` to switch branches inside the subshell.

Implementation in PS1:

```bash
_base_git_branch() {
  git symbolic-ref --quiet --short HEAD 2>/dev/null ||
    git rev-parse --short HEAD 2>/dev/null
}

PS1='[${BASE_PROJECT}: $(_base_git_branch)] \w $ '
```

Key decision: the branch is queried from the current directory at prompt render
time. This keeps the prompt honest when a Base runtime shell is started from a
nested project directory or when the user moves between repositories inside the
same shell.



### Python Virtual Environments



#### Base Venv

- Created once during `basectl setup`
- Lives at `~/.base.d/base/.venv`
- Used to run Base's own Python orchestration code (manifest parsing, project discovery,
  etc.)
- Not activated in the user's interactive shell by default — it runs internally when
  Base needs it



#### Project Venv

- Created per project during `basectl setup <project>` or `basectl setup` when scanning
  all projects
- Lives at `<project-root>/.venv` for non-Base projects by default
- Can be kept at `~/.base.d/<project>/.venv` with `python.venv_location: external`
- Activated automatically when `basectl activate <project>` spawns the project subshell
- Deactivated automatically when the subshell exits



#### Key Distinction

Only one Python venv can be active at a time. Base venv runs quietly in the background
for Base's own tools. Project venv is what the user interacts with. The two never
conflict because Base venv is not surfaced in the interactive shell.

---

## Contracts

[Execution Model](../execution-model.md) defines routing and environment precedence. [Python Manifest Section](../python-manifest.md) defines when a project runtime is required; [Manifest Command Trust](../manifest-command-trust.md) defines consent for declared code. Public commands remain in [Command Reference](../command-reference.md).

## Decisions

The retained [Why Subshells](../architecture.md#why-subshells) and [Why Not Show Python Venv in Prompt](../architecture.md#why-not-show-python-venv-in-prompt) explain the activation and prompt choices. Their original text remains at those source anchors.

## Known limits and open questions

Runtime migration boundaries are explicit in [Project Contract](project-contract.md#project-manifest), including the remaining #1611 work. Supported shell boundaries remain in [Shell Support](product.md#shell-support); platform boundaries remain in the [architecture overview](../architecture.md#overview) and [Execution Model](../execution-model.md).

## Testing

[`base_init.bats`](../../tests/base_init.bats) covers runtime initialization. [Testing](../testing.md) identifies wrapper, activation, shell-startup and cross-command integration coverage; these verify runtime behavior rather than treating documentation movement as a behavior change.

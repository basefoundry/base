# Base FAQ

## What Is Base?

Base is a local operating contract for deterministic readiness and handoff across
independent Git repositories, with the loop
`inventory -> prepare -> verify -> trust -> onboard -> hand off`.
See [Why Base](docs/why-base.md#why-base) for the product boundary and outcomes.

### Can Base help if my team has only one repository?

Yes; Base's setup, readiness, trusted-command and handoff contract also works for
one repository.
See [Why Base](docs/why-base.md#why-base) for the outcomes and workspace context.

### Can I use Base without GitHub?

Yes, Base's local project loop works with checked-out Git repositories, while
forge automation remains GitHub-primary.
See [Source Control And Forge Support](docs/source-control-and-forge-support.md#support-contract)
for the supported boundary and command behavior.

## First-Time Installation

### What should I run on a blank macOS or Ubuntu/Debian machine?

Use the [bootstrap quick start](docs/bootstrap.md#quick-start) on macOS or the
[Ubuntu/Debian source-bootstrap path](docs/linux-support.md#ubuntu-bootstrap),
which previews manual apt-backed setup.
For a Bash-only repair, follow the [bootstrap common options](docs/bootstrap.md#common-options).

### Why does bootstrap print commands instead of changing my shell automatically?

Bootstrap leaves shell integration to an explicit `basectl update-profile` step
so you can inspect the handoff before changing future shells.
Follow the [bootstrap quick start](docs/bootstrap.md#quick-start), using its
printed absolute launcher path if Base is not yet on `PATH`.

### When should I use bootstrap.sh, install.sh, Homebrew, or a source checkout?

Use bootstrap for first-mile prerequisites, Homebrew for a packaged install, a
source checkout for contribution, or `install.sh` for its scripted source setup.
See [install-path relationships](docs/bootstrap.md#relationship-to-other-install-paths)
and [direct install recipes](docs/bootstrap.md#direct-install-recipes), including
the [Homebrew recipe](docs/bootstrap.md#homebrew-install-recipe), for commands,
formula-name cautions and tap-trust guidance.

### How do I choose source mode or Homebrew mode during bootstrap?

Pass `--source` or `--brew`; without either, bootstrap preserves an existing
Homebrew install first, then an existing source checkout, and otherwise chooses source.
See [Install Mode](docs/bootstrap.md#install-mode) for the selection rules.

## Homebrew And Source Coexistence

### Can Homebrew-installed Base and source-cloned Base coexist?

Yes; the first `basectl` on `PATH` is active, and both installations normally
share user state.
Choose the [installation you intend to use](docs/upgrading.md#choose-the-installation-you-intend-to-upgrade)
and follow the [clean-machine preconditions](docs/macos-install-validation.md#clean-machine-preconditions)
when isolating consumer validation from a source checkout.

### Why does Homebrew install both basectl and base-wrapper?

Users normally invoke `basectl` or a project launcher; `base-wrapper` selects the
Python environment for packages launched by the command layer.
See [Python Command Launches](docs/execution-model.md#python-command-launches)
for the internal bridge and provider contract.

### Why does Base require an external base-bash-libs checkout or package?

Reusable Bash helpers belong to the standalone `base-bash-libs` package rather
than Base's project-readiness layer.
See the [current boundary](docs/base-bash-libs.md#current-boundary),
[standalone installation](docs/base-bash-libs.md#standalone-installation) and
[library-resolution order](docs/base-bash-libs.md#how-base-resolves-libraries).

### How do I know which basectl is active?

Use `command -v basectl` and `type -a basectl`, then use an absolute launcher path
when validating a particular installation.
See [Choose The Installation You Intend To Upgrade](docs/upgrading.md#choose-the-installation-you-intend-to-upgrade).

### How do I validate Homebrew Base from a source-managed shell?

Use an isolated `HOME`, clear the Base runtime variables, and invoke the
Homebrew-managed executable by its absolute path.
Follow the [Homebrew installation validation steps](docs/macos-install-validation.md#install).

### If I have both installs, which one should bootstrap prefer?

With no explicit mode, bootstrap preserves an existing Homebrew install before
an existing source checkout.
Pass `--source` or `--brew` to select a route explicitly; see
[Install Mode](docs/bootstrap.md#install-mode).

## Setup, Profile, And Diagnostics

### How do I upgrade an existing Base installation?

Choose the [upgrade route](docs/upgrading.md#upgrade-matrix) for your active
installation, distinguishing Base updates from consumer-project updates.
Check the [active installation](docs/upgrading.md#choose-the-installation-you-intend-to-upgrade)
and follow [readiness, trust and recovery](docs/upgrading.md#readiness-trust-and-recovery)
after the update.

### How do I uninstall Base-managed project state?

See [Uninstall And Retention](docs/uninstall.md#preview-apply-and-verify) for the preview/apply commands
and the full resource scope. Uninstall removes project run bundles while
retaining Base-level execution history.

### What is the difference between basectl setup and basectl update-profile?

`basectl setup` prepares declared prerequisites, while `basectl update-profile`
updates shell integration for new interactive shells.
See [Install And Bootstrap](docs/command-reference.md#install-and-bootstrap).

### What is the difference between basectl setup, basectl onboard, and basectl doctor?

`setup` prepares prerequisites, `onboard` guides Base's first run, and `doctor`
diagnoses local readiness problems.
See [the onboarding command relationships](docs/basectl-onboard.md#relationship-to-existing-commands).

### What is the difference between basectl check and basectl doctor?

Both are read-only: `check` is a quick readiness check with machine-readable
output, while `doctor` explains findings and suggested fixes.
See [Diagnostics And Logs](docs/command-reference.md#diagnostics-and-logs).

### After Homebrew installation, why do I still need basectl setup?

Homebrew installs Base's files; `basectl setup` prepares the local runtime and
other prerequisites.
Follow the [Homebrew install recipe](docs/bootstrap.md#homebrew-install-recipe).

### Why can setup fail on a Homebrew `brew link` conflict?

Existing Python shims can prevent Homebrew from linking a dependency.
Inspect the overwrite dry-run before replacing anything, following
[Homebrew link conflicts](docs/first-run-troubleshooting.md#homebrew-link-conflicts).

## Workspace Configuration

### How should I configure my workspace root?

Set `workspace.root` in `~/.base.d/config.yaml` to the directory containing your
repositories; Base preserves an existing config file or symlink.
See [Workspace Root](docs/local-config.md#workspace-root) for defaults and discovery.

### What belongs in Base versus a project-owned installer?

Base owns shared workspace and readiness primitives; the project owns its
product-specific setup, credentials, services and onboarding language.
See [Project Installer Responsibilities](docs/project-installers.md#responsibilities).

## Project Commands

### What is basectl demo?

`basectl demo <project>` runs the manifest's `demo.script` in the project environment.
See the [manifest contract](docs/project-demo-workflow.md#manifest-contract)
and [command behavior](docs/project-demo-workflow.md#command-behavior), including
non-interactive use.

### What does basectl repo init do?

It creates Base's standard repository baseline and can configure GitHub settings
when a repository is provided or inferred.
See [Repository Baseline Commands](docs/repo-baseline.md#commands) and the
[local baseline](docs/repo-baseline.md#local-baseline), including language selection
and dry-run behavior.

### How do I see health across all workspace projects?

Use `basectl workspace status`, `check` or `doctor` to inspect discovered projects
without letting one invalid manifest hide the rest.
See [the workspace command relationships](docs/workspace-manifest.md#relationship-to-workspace-commands)
for discovery and manifest behavior.

### How do I inspect logs from a failed Base command?

Use `basectl logs` to list, tail, filter or open command logs under the Base cache root.
See [the observability surface](docs/observability.md#current-surface),
[shipped commands](docs/observability.md#shipped-commands) and
[Diagnostics And Logs](docs/command-reference.md#diagnostics-and-logs) for options.

## Writing Base Scripts

### How should a project expose a Python CLI?

Expose an executable in the project's `bin/` directory that delegates package
execution to `base-wrapper` in the selected project environment.
See [Project Python Launchers](docs/execution-model.md#project-python-launchers)
for the complete launcher example and activation behavior.

### Should users invoke Python CLI packages directly?

Usually use a project-owned launcher so interpreter, environment and provider
selection stay consistent with Base setup and activation.
See [Python Command Launches](docs/execution-model.md#python-command-launches).

### Does base-wrapper work with uv-managed Python projects?

Yes, when the project environment has already been resolved; `base-wrapper`
does not run uv or read the manifest itself.
See [uv adoption](docs/python-manifest.md#base-managed-project-adopts-uv),
[project runtime variables](docs/runtime-environment.md#project-runtime-variables)
and [Python Command Launches](docs/execution-model.md#python-command-launches).

### What is the base_cli Python package for?

`base_cli` supplies shared Python CLI behavior such as logging, standard options,
configuration, discovery, redaction and test helpers.
See its [goals](docs/base-cli.md#goals) and
[standalone package boundary](docs/base-cli.md#standalone-package-boundary).

### How do I write a Bash script that uses Base's standard library?

Use `#!/usr/bin/env basectl`, define `main`, and let the interpreter initialize
the runtime and call it with the script arguments.
See [Script Arguments](docs/execution-model.md#script-arguments) for the complete
script, executable and explicit-launch forms.

### When should I source lib_std.sh directly instead?

Source it directly for a standalone Bash script that does not run through Base;
Base-native scripts use the `basectl` interpreter.
See [Script Arguments](docs/execution-model.md#script-arguments) and the
[standalone library installation](docs/base-bash-libs.md#standalone-installation).

## More Information

Useful starting points:

- [README](README.md) for the product overview and first-run guide.
- [Documentation Map](docs/README.md) for architecture and design docs.
- [Project Installers](docs/project-installers.md) for project-owned installer
  boundaries.
- [Tool Boundaries](docs/tool-boundaries.md) for ecosystem ownership decisions.

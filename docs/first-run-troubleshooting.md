# First-run troubleshooting

Use this page when the first `basectl` command does not produce the expected
result. Start with the symptom, collect only the requested non-secret evidence,
and follow the linked reference for the detailed contract.

## Decision tree

### The command is not available

Choose the command that matches how you run Base.

**Installed CLI** — Confirm that the launcher directory is on `PATH`, then run:

```bash
basectl check
```

If the shell still cannot find `basectl`, review the
[installation validation guide](macos-install-validation.md) or complete the
[first-mile bootstrap](bootstrap.md).

**Source checkout** — From the root of the Base repository, run:

```bash
./bin/basectl check
```

If the command is found but reports an unsupported shell, Python, or operating
system, continue with the matching branch below. Do not work around a support
guard by substituting an untested interpreter or shell.

### Bootstrap or installer reports unsupported macOS

Base currently supports macOS 14 Sonoma or newer. `bootstrap.sh` and `install.sh`
check the macOS version before probing or changing Homebrew, Git, Bash, or Base
state. For `bootstrap.sh`, this includes `--ensure-bash` and `--dry-run`.
Confirm the detected version with:

```bash
/usr/bin/sw_vers -productVersion
```

Upgrade to macOS 14 or newer if the hardware supports it, then rerun the
installer. Older macOS versions may work from a manually prepared source
checkout, but they are outside Base's tested support contract and cannot use
either first-mile installer.

### Check warns about the Ubuntu/Debian release baseline

The current coordinated Base release stack is tested on Ubuntu 24.04. Other
Ubuntu/Debian releases remain on the broader family support path, but
`basectl check` and `basectl doctor` report warning `BASE-D016` because the
release is outside the coordinated evidence. This warning does not block setup;
review [Linux Support](linux-support.md) before relying on that host for release
validation.

### `basectl check` reports an error

Run the read-only diagnostic command and preserve its finding IDs and suggested
fixes.

**Installed CLI** (on `PATH`)

```bash
basectl doctor
```

**Source checkout** (from the Base repository root)

```bash
./bin/basectl doctor
```

Use [Doctor Finding IDs](doctor-findings.md) to interpret a `BASE-*` finding.
Follow the finding's documented fix, then rerun `check` and `doctor`. If the
finding concerns a project-owned command or dependency, record the project,
version, operating system, exact command, exit status, and redacted output
before asking for help.

### Setup is needed or setup failed

Preview the changes without applying them.

**Installed CLI** (on `PATH`)

```bash
basectl setup --dry-run
```

**Source checkout** (from the Base repository root)

```bash
./bin/basectl setup --dry-run
```

Review the planned package, profile, and project actions. Then rerun the
appropriate setup command only after confirming that the changes are wanted.
Use [First-Mile Bootstrap](bootstrap.md), [Python Manifest](python-manifest.md),
or [Project Installers](project-installers.md) for the owning contract. If setup
fails, keep the error output and run `doctor`; do not repeatedly retry a
mutating command without checking the plan.

If setup failed while creating the Base virtual environment, fix the reported
Python error first. If `basectl doctor` then reports that pip cannot run
(`BASE-D004`), use `basectl setup --recreate-venv` to back up and rebuild the
Base environment. From a source checkout, use `./bin/basectl setup --recreate-venv`.

### Homebrew link conflicts

Prerequisite profiles can install ordinary Homebrew tools and, for explicitly
selected host profiles, Homebrew casks such as Multipass. A tool can pull a
Homebrew dependency that needs to be linked into Homebrew's prefix. If files
such as `/usr/local/bin/python3`, `/usr/local/bin/pip3`, or
`/usr/local/bin/idle3` already point at another Python installation, Homebrew
may stop with:

```text
Error: The `brew link` step did not complete successfully
```

Base reports Homebrew's suggested dry-run command when it sees this failure.
Run the dry-run first and inspect the files Homebrew would overwrite:

```bash
brew link --overwrite python@3.13 --dry-run
```

If the dry-run only lists stale files you are comfortable replacing, run the
same command without `--dry-run`, then rerun the Base setup command:

```bash
brew link --overwrite python@3.13
basectl setup --profile sre
```

Do not run the overwrite command blindly on a machine where those Python shims
are intentionally managed outside Homebrew.

### Bash or Python is missing or unsupported

Use [Linux Support](linux-support.md) for Ubuntu/Debian prerequisites and
[Clean macOS Install Validation](macos-install-validation.md) for the macOS
source-checkout and Homebrew paths. The [Runtime Environment](runtime-environment.md)
page documents provider selection and the variables that Base derives or accepts.

Native Windows is not part of the current Base runtime support contract; see
[Native Windows Support](windows-support.md) for the staged future boundary.

### A provider cannot be resolved

Check the effective provider and source mode reported by `check` or `doctor`,
then compare the result with [Runtime Environment](runtime-environment.md) and
[Ecosystem Platform, License, and Release Policy](ecosystem-policy.md). Base's
development checkout may intentionally use an explicit or sibling provider;
that moving-source mode is not release evidence. For a release or downstream
compatibility question, use the immutable component references recorded by the
[release BOM](release-bom.md).

### Cache, path, or permission errors occur

Do not delete a cache or change ownership blindly. First record the failing
path, command, user, operating system, and redacted diagnostic. Review
[Cache Ownership and Layout](cache-ownership-and-layout.md) and the
[Runtime Environment](runtime-environment.md), including the documented
`BASE_CACHE_DIR` override. If a project path, symlink, or permission boundary
is involved, include a minimal reproduction that uses a temporary directory.

### The report may contain sensitive information

Never paste credentials, tokens, private paths, or unredacted logs into a public
issue or discussion. Use the private [security reporting path](../SECURITY.md)
for vulnerabilities or sensitive conduct concerns. For ordinary adoption or
compatibility help, use the public [support path](community-support.md) with redacted
commands and output.

## What to include when asking for help

Include:

- the Base version or full source-checkout commit;
- the operating system and shell versions;
- the exact read-only command and exit status;
- the `BASE-*` finding ID, if one was emitted; and
- a short, redacted output excerpt plus the next command you expected to run.

Do not include secrets or assume that a third-party project failure is a Base
defect until the project-owned command and dependency boundary has been checked.

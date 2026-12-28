#!/usr/bin/env bats

load ./basectl_helpers.bash


@test "basectl prints help with --help" {
    run_basectl --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage: basectl [options] <command> [args...]"* ]]
    [[ "$output" == *"activate <project> [options]"* ]]
    [[ "$output" == *"setup [options] [project]"* ]]
    [[ "$output" == *"check [project] [options]"* ]]
    [[ "$output" == *"test [project] [options]"* ]]
    [[ "$output" == *"export-context [project] [options]"* ]]
    [[ "$output" == *"devcontainer [project] [options]"* ]]
    [[ "$output" == *"devenv-report [project] [options]"* ]]
    [[ "$output" == *"build [project] [target...] [options]"* ]]
    [[ "$output" == *"run [project] <command> [options]"* ]]
    [[ "$output" == *"repo <init|clone|check|configure|agent-guidance|installer-template> [options]"* ]]
    [[ "$output" == *"release <check|plan|notes|publish> --version <version> [options]"* ]]
    [[ "$output" == *"prompt <list|name> [options]"* ]]
    [[ "$output" == *"docs [options]"* ]]
    [[ "$output" == *"clean [--older-than <age>] [--keep-last <count>] [options]"* ]]
    [[ "$output" == *"logs [options]"* ]]
    [[ "$output" == *"history [options]"* ]]
    [[ "$output" == *"config <path|show|doctor>"* ]]
    [[ "$output" == *"trust <status|allow|revoke> [project] [options]"* ]]
    [[ "$output" == *"doctor [project] [options]"* ]]
    [[ "$output" == *"gh <area> <command> [options]"* ]]
    [[ "$output" == *"onboard [project] [options]"* ]]
    [[ "$output" == *"demo [project] [options]"* ]]
    [[ "$output" == *"update [project] [options]"* ]]
    [[ "$output" == *"projects list [options]"* ]]
    [[ "$output" == *"workspace <status|check|doctor|onboarding|agent-brief|clone|pull|update|init|configure|setup|test> [options]"* ]]
    [[ "$output" == *"Invoking \`basectl\` with no command starts a Base runtime shell"* ]]
    [[ "$output" == *"--version"* ]]
    [[ "$output" == *"Wrapper options:"* ]]
    [[ "$output" == *"--debug-wrapper"* ]]
    [[ "$output" == *"--verbose-wrapper"* ]]
    [[ "$output" == *"--utc-wrapper"* ]]
    [[ "$output" == *"--keep-temp"* ]]
    [[ "$output" == *"--color"* ]]
}

@test "basectl keeps verbose wrapper compatibility before runtime initialization" {
    run_basectl --verbose-wrapper --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
}

@test "basectl groups default help by user journey and describes supported setup platforms" {
    run_basectl --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Getting started:"* ]]
    [[ "$output" == *"Daily project loop:"* ]]
    [[ "$output" == *"Workspace and repositories:"* ]]
    [[ "$output" == *"Release and sharing:"* ]]
    [[ "$output" == *"Diagnostics and maintenance:"* ]]
    [[ "$output" == *"Install and bootstrap the local Base CLI environment on macOS or Ubuntu/Debian."* ]]
    [[ "$output" != *"environment on macOS."* ]]
}

@test "basectl ci requires a lifecycle command" {
    run_basectl ci

    [ "$status" -eq 2 ]
    [[ "$output" == *"CI command is required."* ]]
    [[ "$output" == *"basectl ci setup [project] [options]"* ]]
}

@test "basectl help omits legacy leftover commands" {
    run_basectl --help

    [ "$status" -eq 0 ]
    ! grep -Fqx '  run <command> [args...]' <<<"$output"
    ! grep -Fqx '  status' <<<"$output"
    ! grep -Fqx '  set-team TEAM' <<<"$output"
    ! grep -Fqx '  set-shared-teams TEAM...' <<<"$output"
    ! grep -Fqx '  man' <<<"$output"
    ! grep -Fqx '  embrace' <<<"$output"
    ! grep -Fqx '  install' <<<"$output"
    ! grep -Fqx '  shell' <<<"$output"
    grep -Fqx '  version' <<<"$output"
    grep -Fqx '  gh <area> <command> [options]' <<<"$output"
    grep -Fqx '  onboard [project] [options]' <<<"$output"
    grep -Fqx '  config <path|show|doctor>' <<<"$output"
    grep -Fqx '  build [project] [target...] [options]' <<<"$output"
    grep -Fqx '  run [project] <command> [options]' <<<"$output"
    grep -Fqx '  export-context [project] [options]' <<<"$output"
    grep -Fqx '  devcontainer [project] [options]' <<<"$output"
    grep -Fqx '  devenv-report [project] [options]' <<<"$output"
    grep -Fqx '  repo <init|clone|check|configure|agent-guidance|installer-template> [options]' <<<"$output"
    grep -Fqx '  release <check|plan|notes|publish> --version <version> [options]' <<<"$output"
    grep -Fqx '  prompt <list|name> [options]' <<<"$output"
    grep -Fqx '  docs [options]' <<<"$output"
    grep -Fqx '  logs [options]' <<<"$output"
    grep -Fqx '  history [options]' <<<"$output"
    grep -Fqx '  workspace <status|check|doctor|onboarding|agent-brief|clone|pull|update|init|configure|setup|test> [options]' <<<"$output"
    grep -Fqx '  trust <status|allow|revoke> [project] [options]' <<<"$output"
    [[ "$output" != *"-b DIR"* ]]
    [[ "$output" != *"Force install"* ]]
    [[ "$output" != *"-V"* ]]
}

@test "basectl help routes to command-specific help" {
    run_basectl help repo

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl repo init <name>"* ]]
    [[ "$output" != *"Usage: basectl [options] <command> [args...]"* ]]

    run_basectl help workspace

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl workspace <status|check|doctor|onboarding|agent-brief|clone|pull|update|init|configure|setup|test> [options]"* ]]
    [[ "$output" != *"Usage: basectl [options] <command> [args...]"* ]]

    run_basectl help release

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl release check --version <version>"* ]]
    [[ "$output" != *"Usage: basectl [options] <command> [args...]"* ]]
}

@test "basectl nested help matches the corresponding leaf help" {
    local direct_output
    local path

    for path in \
        "release check" \
        "release publish" \
        "config path" \
        "config show" \
        "gh issue start"; do
        run_basectl $path --help
        [ "$status" -eq 0 ]
        direct_output="$output"

        run_basectl help $path
        [ "$status" -eq 0 ]
        [ "$output" = "$direct_output" ]
    done
}

@test "every documented public leaf returns usage from --help" {
    local args=()
    local direct_output
    local path
    local path_output
    local -a paths=()

    if ! path_output="$(python3 - "$BASE_REPO_ROOT/docs/command-reference.md" <<'PY'
import sys
from pathlib import Path

seen = set()
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    if not line.startswith("| `basectl "):
        continue
    protected = line.replace(r"\|", "\x00")
    cells = [cell.replace("\x00", "|").strip() for cell in protected.strip().strip("|").split("|")]
    command = cells[0].strip("`")
    tokens = command.split()[1:]
    slash_index = next((index for index, token in enumerate(tokens) if "/" in token), None)
    if slash_index is not None:
        prefix = tokens[:slash_index]
        paths = [" ".join(prefix + [leaf]) for leaf in tokens[slash_index].split("/")]
    else:
        paths = []
        path = []
        for token in tokens:
            if token.startswith(("<", "[")):
                break
            if token.startswith("--"):
                continue
            path.append(token)
        paths.append(" ".join(path))
    for path in paths:
        if path and path not in seen:
            print(path)
            seen.add(path)
PY
    )"; then
        echo "failed to derive public help paths from docs/command-reference.md" >&2
        return 1
    fi
    mapfile -t paths <<<"$path_output"

    for path in "${paths[@]}"; do
        read -r -a args <<<"$path"
        run_basectl "${args[@]}" --help

        [ "$status" -eq 0 ]
        [[ "$output" == *"Usage:"* ]]
        direct_output="$output"

        run_basectl help "${args[@]}"
        [ "$status" -eq 0 ]
        [ "$output" = "$direct_output" ]

        run_basectl "${args[@]}" help
        [ "$status" -eq 0 ]
        [ "$output" = "$direct_output" ]
    done
}

@test "project-taking help exposes an explicit project escape hatch" {
    local command

    for command in check doctor setup update onboard devcontainer devenv-report export-context; do
        run_basectl "$command" --help
        [ "$status" -eq 0 ]
        [[ "$output" == *"--project"* ]]
    done

    for command in "trust status" "trust allow" "trust revoke"; do
        read -r -a args <<<"$command"
        run_basectl "${args[@]}" --help
        [ "$status" -eq 0 ]
        [[ "$output" == *"--project"* ]]
    done
}

@test "trust help describes status scope and approval effects" {
    local help_text

    run_basectl trust --help
    [ "$status" -eq 0 ]
    help_text="$(tr '\n' ' ' <<<"$output" | tr -s ' ')"
    [[ "$help_text" == *"Purpose:"*"Usage:"* ]]
    [[ "$help_text" == *"instead of the positional <project> argument"* ]]
    [[ "$help_text" == *"Status is read-only"* ]]
    [[ "$help_text" == *"compact blocked-first summary of discovered command-bearing projects"* ]]
    [[ "$help_text" == *"Allow records local approval"* ]]
    [[ "$help_text" == *"revoke removes local approval"* ]]
    [[ "$help_text" == *"workspace.root, then the parent of BASE_HOME"* ]]
    [[ "$help_text" != *"all discovered projects"* ]]

    run_basectl trust status --help
    [ "$status" -eq 0 ]
    help_text="$(tr '\n' ' ' <<<"$output" | tr -s ' ')"
    [[ "$help_text" == *"Usage:"*"Purpose:"* ]]
    [[ "$help_text" == *"Read-only trust inspection"* ]]
    [[ "$help_text" == *"command-bearing projects"* ]]
    [[ "$help_text" == *"Select a project explicitly instead of using [project]"* ]]
    [[ "$help_text" == *"Workspace to scan"* ]]
    [[ "$help_text" == *"workspace.root, then the parent of BASE_HOME"* ]]

    run_basectl trust allow demo --help
    [ "$status" -eq 0 ]
    help_text="$(tr '\n' ' ' <<<"$output" | tr -s ' ')"
    [[ "$help_text" == *"Usage:"*"Purpose:"* ]]
    [[ "$help_text" == *"Record local approval for the current manifest command contract"* ]]
    [[ "$help_text" == *"Workspace used to resolve the project"* ]]
    [[ "$help_text" != *scan* ]]

    run_basectl trust revoke demo --help
    [ "$status" -eq 0 ]
    help_text="$(tr '\n' ' ' <<<"$output" | tr -s ' ')"
    [[ "$help_text" == *"Usage:"*"Purpose:"* ]]
    [[ "$help_text" == *"Remove local manifest command approval"* ]]
    [[ "$help_text" == *"Workspace used to resolve the project"* ]]
    [[ "$help_text" != *scan* ]]
}

@test "command reference documents nested help and repo check release parity" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local repo_check_row

    grep -Fq 'Run `basectl help <nested path>` or append `--help` to that path' "$command_reference"
    repo_check_row="$(grep -F '| `basectl repo check [path]` |' "$command_reference")"
    [[ "$repo_check_row" == *'`--release`'* ]]
}

@test "basectl rejects equals-form long option values before command delegation" {
    run_basectl history --limit=2

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--limit' uses unsupported equals syntax. Use '--limit 2' instead."* ]]
    [[ "$output" != *"Project virtual environment Python was not found"* ]]

    run_basectl export-context demo --format=zip

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--format' uses unsupported equals syntax. Use '--format zip' instead."* ]]
    [[ "$output" != *"Project virtual environment Python was not found"* ]]
}

@test "basectl rejects Python standard options consistently before command delegation" {
    run_basectl logs --debug --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--debug' is not supported by basectl. Use '-v' for command-level debug logs or '--debug-wrapper' for wrapper startup logging."* ]]
    [[ "$output" != *"Project virtual environment Python was not found"* ]]

    run_basectl check --debug

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--debug' is not supported by basectl. Use '-v' for command-level debug logs or '--debug-wrapper' for wrapper startup logging."* ]]

    run_basectl logs --quiet --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--quiet' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]
    [[ "$output" != *"Project virtual environment Python was not found"* ]]

    run_basectl logs --log-file "$TEST_TMPDIR/base.log" --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--log-file' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]

    run_basectl logs --config "$TEST_TMPDIR/config.yaml" --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--config' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]

    run_basectl gh project --config "$TEST_TMPDIR/config.yaml"

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--config' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]

    run_basectl gh project issue copy-fields --config "$TEST_TMPDIR/config.yaml"

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--config' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]

    run_basectl logs --environment prod --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--environment' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]

    run_basectl logs --keep-temp --path

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--keep-temp' is not supported by basectl. Use command-specific options shown by 'basectl <command> --help'."* ]]
}

@test "canonical docs include current clone, update, and trust surfaces" {
    local reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local cli_readme="$BASE_REPO_ROOT/cli/bash/commands/basectl/README.md"
    local workspace_doc="$BASE_REPO_ROOT/docs/workspace-manifest.md"
    local trust_doc="$BASE_REPO_ROOT/docs/manifest-command-trust.md"
    local reference_text workspace_text trust_text cli_text

    reference_text="$(tr '\n' ' ' <"$reference" | tr -s ' ')"
    workspace_text="$(tr '\n' ' ' <"$workspace_doc" | tr -s ' ')"
    trust_text="$(tr '\n' ' ' <"$trust_doc" | tr -s ' ')"
    cli_text="$(tr '\n' ' ' <"$cli_readme" | tr -s ' ')"

    grep -Fq -- '| `basectl workspace clone` |' "$reference"
    grep -Fq -- '| `basectl repo clone ' "$reference"
    grep -Fq -- 'by delegating to `basectl repo clone`.' "$cli_readme"
    [[ "$workspace_text" == *'as an explicit clone plan. It clones missing required GitHub repositories by default'* ]]
    [[ "$workspace_text" == *'It does not clone repositories, run setup, create virtual'* ]]
    [ "$(grep -Fc -- '| `basectl update [project]` |' "$reference")" -eq 1 ]
    [[ "$cli_text" == *'`basectl update [project]` updates Base by default or the named project'* ]]
    grep -Fq -- '--release <tag>' "$reference"
    grep -Fq -- '| `basectl docs` |' "$reference"
    [[ "$reference_text" == *'`basectl trust status [project]` | Read-only inspection'* ]]
    [[ "$reference_text" == *'compact blocked-first summary for discovered command-bearing projects'* ]]
    [[ "$reference_text" == *'By default this scans `workspace.root`'* ]]
    [[ "$reference_text" == *'directory of `BASE_HOME`, which matches the source-checkout sibling-repo layout.'* ]]
    grep -Fq -- '| `basectl trust allow <project>` | Record local approval' "$reference"
    grep -Fq -- '| `basectl trust revoke <project>` | Remove local manifest command approval' "$reference"
    [[ "$trust_text" == *'including earlier manifest and declared test-requirements revisions'* ]]
    [[ "$trust_text" == *'Same-named projects in other checkouts retain their approvals.'* ]]
    [[ "$reference_text" == *'Use `--workspace <path>` to inspect a different workspace root'* ]]
}

@test "public command inventories include demo, run, and release" {
    local cli_readme="$BASE_REPO_ROOT/cli/bash/commands/basectl/README.md"
    local root_readme="$BASE_REPO_ROOT/README.md"

    grep -Fqx -- '- `basectl demo [project]`' "$root_readme"
    grep -Fqx -- '- `demo`' "$cli_readme"
    grep -Fqx -- '- `run`' "$cli_readme"
    grep -Fqx -- '- `release check/plan/notes/publish`' "$cli_readme"
}

@test "command reference documents workspace init help surface" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local workspace_init_row

    run_basectl workspace init --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl workspace init <workspace-source> [options]"* ]]

    workspace_init_row="$(grep -F '| `basectl workspace init <workspace-source>` |' "$command_reference")"
    [[ "$workspace_init_row" == *"Initialize a workspace from a workspace configuration repository"* ]]

    for flag in "--owner <owner>" "--path <path>" "--workspace <path>" "--manifest <path>" "--include-optional" "--dry-run"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$workspace_init_row" == *"$flag"* ]]
    done
}

@test "command reference documents workspace agent brief help surface" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local agent_brief_row

    run_basectl workspace agent-brief --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl workspace agent-brief [options]"* ]]

    agent_brief_row="$(grep -F '| `basectl workspace agent-brief` |' "$command_reference")"
    [[ "$agent_brief_row" == *"Report local baseline, agent-guidance, AI-context"* ]]

    for flag in "--workspace <path>" "--manifest <path>"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$agent_brief_row" == *"$flag"* ]]
    done
    [[ "$output" == *"--format <text|csv|tsv|yaml|json>"* ]]
    [[ "$agent_brief_row" == *'--format <text\|csv\|tsv\|yaml\|json>'* ]]
}

@test "command reference documents workspace setup help surface" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local workspace_setup_row

    run_basectl workspace setup --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl workspace setup [options]"* ]]

    workspace_setup_row="$(grep -F '| `basectl workspace setup` |' "$command_reference")"
    [[ "$workspace_setup_row" == *"Set up eligible repositories from a workspace manifest in manifest order"* ]]

    for flag in "--workspace <path>" "--manifest <path>" "--dry-run" "--yes"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$workspace_setup_row" == *"$flag"* ]]
    done
}

@test "command reference documents workspace update help surface" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local workspace_update_row

    run_basectl workspace update --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl workspace update [options]"* ]]
    [[ "$output" == *"Required roots that fail preflight are blocked"* ]]
    [[ "$output" == *"optional roots are skipped"* ]]
    [[ "$output" == *"Registered linked worktrees"* ]]
    [[ "$output" == *"nested under a primary root"* ]]

    workspace_update_row="$(grep -F '| `basectl workspace update` |' "$command_reference")"
    [[ "$workspace_update_row" == *"Run \`git pull --ff-only\` across present repositories in manifest order"* ]]

    for flag in "--workspace <path>" "--manifest <path>" "--repos <name[,name...]>" "--dry-run" "--format"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$workspace_update_row" == *"$flag"* ]]
    done
}

@test "command reference documents docs shortcut" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"

    grep -Fqx -- "| \`basectl docs\` | Open the Base documentation home page on GitHub. | \`--show-url\` |" "$command_reference"
}

@test "manifest trust docs define workspace stale-approval labels" {
    local trust_doc="$BASE_REPO_ROOT/docs/manifest-command-trust.md"
    local trust_text

    trust_text="$(tr '\n' ' ' <"$trust_doc" | tr -s ' ')"
    [[ "$trust_text" == *'`Approval stale: manifest`'* ]]
    [[ "$trust_text" == *'`Approval stale: test reqs`'* ]]
    [[ "$trust_text" == *'contract changed since approval'* ]]
}

@test "command reference documents trust commands" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"

    grep -Fqx -- "| \`basectl trust status [project]\` | Read-only inspection: show detailed trust guidance for one project, or a compact blocked-first summary for discovered command-bearing projects. | \`--project <name>\`, \`--workspace <path>\`, \`--format <text\\|csv\\|tsv\\|yaml\\|json>\`, \`--other-commands\` |" "$command_reference"
    grep -Fqx -- "| \`basectl trust allow <project>\` | Record local approval for the project's current manifest command contract on this machine. | \`--project <name>\`, \`--workspace <path>\`, \`--manifest-sha256 <sha256>\`, \`--test-requirements-sha256 <sha256>\`, \`--identity-sha256 <sha256>\`, \`--other-commands\` |" "$command_reference"
    grep -Fqx -- "| \`basectl trust revoke <project>\` | Remove local manifest command approval for one project. | \`--project <name>\`, \`--workspace <path>\` |" "$command_reference"
}

@test "command reference documents repo and Project configuration options" {
    local command_reference="$BASE_REPO_ROOT/docs/command-reference.md"
    local repo_init_row repo_configure_row project_configure_row

    repo_init_row="$(grep -F '| `basectl repo init <name>` |' "$command_reference")"
    run_basectl repo init --help

    [ "$status" -eq 0 ]
    for flag in \
        "--description <text>" \
        "--project <title>" \
        "--project-owner <login>" \
        "--project-schema <schema>" \
        "--copy-project-fields-from <title>" \
        "--initiative-option <name>" \
        "--no-protect-default-branch"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$repo_init_row" == *"$flag"* ]]
    done

    repo_configure_row="$(grep -F '| `basectl repo configure [path]` |' "$command_reference")"
    run_basectl repo configure --help

    [ "$status" -eq 0 ]
    for flag in \
        "--project <title>" \
        "--project-owner <login>" \
        "--project-schema <schema>" \
        "--copy-project-fields-from <title>" \
        "--initiative-option <name>" \
        "--replace-project" \
        "--no-protect-default-branch"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$repo_configure_row" == *"$flag"* ]]
    done

    project_configure_row="$(grep -F '| `basectl gh project configure` |' "$command_reference")"
    run_basectl gh project --help

    [ "$status" -eq 0 ]
    for flag in \
        "--schema base-project" \
        "--config <path>" \
        "--copy-fields-from <title>" \
        "--replace-project" \
        "--initiative-option <name>" \
        "--dry-run"; do
        [[ "$output" == *"$flag"* ]]
        [[ "$project_configure_row" == *"$flag"* ]]
    done
}

@test "basectl config prints help" {
    run_basectl config --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl config path"* ]]
    [[ "$output" == *"basectl config show"* ]]
    [[ "$output" == *"basectl config doctor"* ]]
}

@test "basectl config path prints default user config path without Python venv" {
    run_basectl config path

    [ "$status" -eq 0 ]
    [ "$output" = "$TEST_HOME/.base.d/config.yaml" ]
}

@test "basectl config show forwards standard Python lifecycle options" {
    local base_home="$TEST_TMPDIR/base-home"
    mkdir -p "$base_home/bin"
    cat > "$base_home/bin/base-wrapper" <<'EOF'
#!/usr/bin/env bash
printf 'display=%s\n' "${BASE_CLI_DISPLAY_COMMAND:-}"
printf 'args=%s\n' "$*"
EOF
    chmod +x "$base_home/bin/base-wrapper"

    run env \
        BASE_HOME="$base_home" \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/config.sh"
            base_config_subcommand_main show --debug --log-file /tmp/base-config.log
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"display=basectl config"* ]]
    [[ "$output" == *"args=--project base base_config show --debug --log-file /tmp/base-config.log"* ]]
}

@test "basectl config reports unknown command as a usage error" {
    run_basectl config unknown

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Unknown config command 'unknown'."* ]]
    [[ "$output" == *"Run 'basectl config --help' for usage."* ]]
    [[ "$output" != *"Usage:"* ]]
    [[ "$output" != *"FATAL"* ]]
    [[ "$output" != *"Encountered a fatal error"* ]]
}

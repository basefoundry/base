# shellcheck shell=bash
[[ -n "${_base_trust_subcommand_sourced:-}" ]] && return 0
_base_trust_subcommand_sourced=1
readonly _base_trust_subcommand_sourced

base_trust_subcommand_usage() {
    cat <<'EOF'
Purpose:
  Status is read-only: it shows detailed guidance for one project, or a compact
  blocked-first summary of discovered command-bearing projects when no project
  is supplied. Allow records local approval for manifest-declared commands;
  revoke removes local approval.
  See `basectl trust status <project>` for details on what approval covers.

Usage:
  basectl trust status [project] [options]
  basectl trust allow <project> [options]
  basectl trust revoke <project> [options]

Options:
  --project <name>              Select a project explicitly instead of the
                                positional <project> argument.
  --workspace <path>            Workspace for status discovery or project
                                resolution. Defaults to workspace.root, then
                                the parent of BASE_HOME.
  --format <text|csv|tsv|yaml|json>
                                Output format for status. Defaults to text.
  --identity-sha256 <sha256>  Require this reviewed test revision digest.
  --other-commands            Select separate path-only approval for non-test commands.
  --manifest-sha256 <sha256>    Expected manifest SHA-256 for allow.
  --test-requirements-sha256 <sha256>
                                Expected SHA-256 for the declared test-requirements file.
  -v                            Enable DEBUG logging for this subcommand.
  -h, --help                    Show this help text.
EOF
}

base_trust_leaf_usage() {
    local trust_command="$1"

    case "$trust_command" in
        status)
            cat <<'EOF'
Usage:
  basectl trust status [project] [options]

Purpose:
  Read-only trust inspection. Show detailed status for one project, or a
  compact blocked-first summary of discovered command-bearing projects when no
  project is supplied.

Options:
  --project <name>       Select a project explicitly instead of using [project].
  --other-commands       Inspect separate path-only approval for non-test commands.
  --workspace <path>     Workspace to scan for command-bearing projects.
                         Defaults to workspace.root, then the parent of BASE_HOME.
  --format <text|csv|tsv|yaml|json>
                        Output format. Defaults to text.
  -v                    Enable DEBUG logging for this subcommand.
  -h, --help            Show this help text.
EOF
            ;;
        allow)
            cat <<'EOF'
Usage:
  basectl trust allow <project> [options]

Purpose:
  Record local approval for the current manifest command contract on this
  machine. See `basectl trust status <project>` for approval-scope details.

Options:
  --project <name>            Select a project explicitly instead of using
                              <project>.
  --workspace <path>          Workspace used to resolve the project. Defaults
                              to workspace.root, then the parent of BASE_HOME.
  --identity-sha256 <sha256>  Require this reviewed test revision digest.
  --other-commands            Select separate path-only approval for non-test commands.
  --manifest-sha256 <sha256>  Require the current manifest to match this digest.
  --test-requirements-sha256 <sha256>
                              Require the declared test-requirements file to match this digest.
  -v                          Enable DEBUG logging for this subcommand.
  -h, --help                  Show this help text.
EOF
            ;;
        revoke)
            cat <<'EOF'
Usage:
  basectl trust revoke <project> [options]

Purpose:
  Remove local manifest command approval for one project.

Options:
  --project <name>      Select a project explicitly instead of using
                        <project>.
  --workspace <path>    Workspace used to resolve the project. Defaults
                        to workspace.root, then the parent of BASE_HOME.
  -v                    Enable DEBUG logging for this subcommand.
  -h, --help            Show this help text.
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

base_trust_usage_error() {
    base_trust_subcommand_usage >&2
    base_std_print_error "$*"
    return 2
}

base_trust_subcommand_main() {
    local trust_command="${1:-}"
    local wrapper="$BASE_HOME/bin/base-wrapper"
    local args=() project_name="" explicit_project="" option_name="" positional_project_count=0

    case "$trust_command" in
        ""|-h|--help|help)
            base_trust_subcommand_usage
            return 0
            ;;
        status|allow|revoke)
            args+=("$trust_command")
            shift
            ;;
        *)
            base_trust_usage_error "Unknown trust command '$trust_command'."
            return $?
            ;;
    esac

    while (($# > 0)); do
        case "$1" in
            --project)
                shift
                if [[ -z "${1:-}" ]]; then
                    base_trust_usage_error "Option '--project' requires an argument."
                    return $?
                fi
                if [[ -n "$explicit_project" ]]; then
                    base_trust_usage_error "The 'trust' command accepts only one project selection."
                    return $?
                fi
                explicit_project="$1"
                shift
                ;;
            --workspace|--format|--identity-sha256|--manifest-sha256|--test-requirements-sha256)
                option_name="$1"
                args+=("$1")
                shift
                if [[ -z "${1:-}" ]]; then
                    base_trust_usage_error "Option '$option_name' requires an argument."
                    return $?
                fi
                args+=("$1")
                shift
                continue
                ;;
            -h|--help)
                base_trust_leaf_usage "$trust_command"
                return $?
                ;;
            -v)
                args+=(--debug)
                shift
                ;;
            *)
                args+=("$1")
                if [[ "$1" != -* ]]; then
                    ((positional_project_count += 1))
                fi
                shift
                ;;
        esac
    done

    if [[ -n "$explicit_project" ]]; then
        if ((positional_project_count > 0)); then
            base_trust_usage_error "The 'trust' command accepts only one project selection."
            return $?
        fi
        args+=("$explicit_project")
    fi

    if [[ "$trust_command" != status || ${#args[@]} -gt 1 ]]; then
        project_name="${args[1]:-}"
    fi
    if [[ -n "$project_name" && "$project_name" != -* ]]; then
        export BASE_CLI_HISTORY_PROJECT="$project_name"
    fi

    [[ -x "$wrapper" ]] || base_std_fatal_error "Base Python wrapper '$wrapper' is missing or is not executable."
    BASE_TRUST_ACTIVE_PROJECT="${BASE_PROJECT:-}" \
        BASE_TRUST_ACTIVE_PROJECT_MANIFEST="${BASE_PROJECT_MANIFEST:-}" \
        BASE_CLI_DISPLAY_COMMAND="basectl trust" \
        "$wrapper" --project base base_trust "${args[@]}"
}

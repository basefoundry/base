#!/usr/bin/env bash

[[ -n "${_base_gh_subcommand_sourced:-}" ]] && return 0
_base_gh_subcommand_sourced=1
readonly _base_gh_subcommand_sourced

import_base_lib git/lib_git.sh
import_base_lib gh/lib_gh.sh
import_base_lib str/lib_str.sh
import_base_lib arg/lib_arg.sh

source "$BASE_HOME/cli/bash/commands/basectl/subcommands/github_policy.sh"
# shellcheck source=cli/bash/commands/basectl/subcommands/inspection_json.sh
source "$BASE_HOME/cli/bash/commands/basectl/subcommands/inspection_json.sh"
source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_branch_worktree.sh"
source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_prune_scope.sh"
# shellcheck source=cli/bash/commands/basectl/subcommands/gh_review.sh
source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_review.sh"

base_gh_load_module() {
    local function_name="$1"
    local module_name="$2"
    local helper_label="$3"
    local module_path

    if declare -F "$function_name" >/dev/null 2>&1; then
        return 0
    fi

    module_path="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/$module_name" || return 1
    [[ -f "$module_path" ]] || {
        base_std_log_error "$helper_label was not found at '$module_path'."
        return 1
    }
    # The module names and function names are fixed by the wrappers below.
    # shellcheck disable=SC1090
    source "$module_path"
}

base_gh_load_issue_readiness() {
    base_gh_load_module base_gh_issue_readiness gh_issue_readiness.sh "gh issue readiness helper"
}

base_gh_load_issue_module() {
    base_gh_load_module base_gh_issue_main gh_issue.sh "gh issue helper"
}

base_gh_load_pr_module() {
    base_gh_load_module base_gh_pr_main gh_pr.sh "gh pull request helper"
}

base_gh_usage() {
    cat <<'EOF'
Usage:
  basectl gh auth status [--hostname <host>]
  basectl gh auth refresh [--hostname <host>] [--scope <scope>]... [--scopes <scope,...>] [--clipboard]
  basectl gh issue list [gh options...]
  basectl gh issue create [--category <bug|enhancement|documentation|ci|security>] --title <title> [--body <body>] [--repo <owner/name>] [--assignee <login>|--no-assignee] [--size <T|S|M|L>] [--allow-cross-repo] [project options...]
  basectl gh issue readiness <number> [--mode <before-review|before-start>] [--repo <owner/name>] [--project-owner <login> --project-number <number>] [--format <text|json>]
  basectl gh issue start <number> [--category <bug|enhancement|documentation|ci|security>] [--title <title>] [--repo <owner/name>|-R <owner/name>] [--project <title>] [--project-owner <login>] [--no-project] [--allow-cross-repo]
  basectl gh pr preflight [--repo OWNER/REPO] [--head BRANCH] [--format text|json]
  basectl gh pr create [--no-fixes] [gh options...]
  basectl gh pr status [gh options...]
  basectl gh pr checks [gh options...]
  basectl gh watch --repo <owner/name> --run <id> --sha <full-sha> [--job <name>] [--release] [watch options]
  basectl gh pr ready [gh options...]
  basectl gh pr merge [gh options...]
  basectl gh delegation format | ready <issue> | pr_merge <pr>
  basectl gh pr protected-paths <number>
  basectl gh pr review-evidence <number> --trusted-record [--format <text|json>]
  basectl gh project doctor --project <title> [--owner <login>] [--schema base-project] [--config <path>]
  basectl gh project views --project <title> [--owner <login>] [--config <path>] [--write] [--recreate [--journal <path>]]
  basectl gh project configure --project <title> [--owner <login>] [--repo <owner/name>] [--schema base-project] [--config <path>] [--copy-fields-from <title>] [--replace-project] [--initiative-option <name>] [--dry-run]
  basectl gh project issue set-fields <number> --project <title> [--owner <login>] [--repo <owner/name>] [--config <path>] [--no-defaults] [--allow-cross-repo] [field options...]
  basectl gh project issue copy-fields --project <title> --direction <project-to-issue|issue-to-project> [--write --export <path>]
  basectl gh branch stale [--days <days>] [--format <text|json>]
  basectl gh branch prune [--dry-run] [--yes] [--remote] [--closed-unmerged] [--pr <number>]
  basectl gh worktree prune [--dry-run] [--yes] [--closed-unmerged] [--pr <number>]
  basectl gh review fetch <number> --name <slug> [--repo <owner/name>] [--root <path>] [--refresh]
  basectl gh review prune [--dry-run] [--yes] [--closed-unmerged] [--pr <number>] [--root <path>]

Purpose:
  Manage GitHub issues, pull requests, Project metadata, branch naming, and
  repository hygiene using Base's opinionated workflow.

Branch naming:
  <category>/<issue>-<YYYYMMDD>-<slug>

Issue create project options:
  --repo <owner/name>           Repository to create the issue in. Defaults to the origin remote.
  --category <category>         Issue label category. Defaults to enhancement.
  --assignee <login>            Assign the issue to a GitHub login.
  --no-assignee                 Do not assign the issue, even when repo config has a default.
  --project <title>             Project to update. Defaults to the repository name.
  --project-owner <login>       Project owner. Defaults to the repository owner.
  --size <T|S|M|L>              Project Size value; sets Effort when project.field_source is issue_fields. Defaults to .github/base-project.yml or S.
  --no-project                  Skip Project metadata updates.
  --allow-cross-repo            Allow an intentional update to a Project not linked to the issue repository.

Issue categories:
  bug, enhancement, documentation, ci, security

Notes:
  - This command requires the GitHub CLI (`gh`) for GitHub operations.
  - `auth status` reports credential state without displaying token values.
  - `auth refresh` updates stored credentials only. Environment tokens such as
    `GH_TOKEN` take precedence and must be rotated or unset separately.
  - Issues are unassigned unless --assignee is passed or .github/base-project.yml
    sets project.issue_defaults.assignee.
  - When the GitHub repo is known, issue create also adds the issue to the
    repo-named Project and applies defaults from .github/base-project.yml.
  - Issue start resolves its issue repository from --repo/-R, then GH_REPO,
    then the origin remote. It updates the linked Project to In Progress when
    available; use --no-project for an intentional Project-independent start.
  - PR creation auto-injects Fixes #<issue> when the branch follows the Base
    naming convention. If base_manifest.yaml declares github.pr, the generated
    body also follows that project policy. Pass --no-fixes to suppress body
    injection.
  - Pull request implementation work should happen in a dedicated worktree.
  - Review worktrees are detached and use refs/base-review/pr/<number>/<slug>.
  - Branch, worktree, and review pruning are dry-run by default and apply only when --yes is passed.
EOF
}

base_gh_auth_usage() {
    cat <<'EOF'
Usage:
  basectl gh auth status [--hostname <host>]
  basectl gh auth refresh [--hostname <host>] [--scope <scope>]... [--scopes <scope,...>] [--clipboard]

Purpose:
  Inspect GitHub authentication safely or refresh the stored credential for an
  active account.

Options:
  --hostname <host>       GitHub host. Defaults to github.com.
  --scope <scope>         Additional OAuth scope; repeat this option as needed.
  --scopes <scope,...>    Comma-separated additional OAuth scopes.
  --clipboard             Copy the one-time OAuth device code to the clipboard.
  -h, --help              Show this help text.

Notes:
  - Refresh is explicit and may open the GitHub browser/device authorization flow.
  - Refresh changes stored credentials only. GH_TOKEN/GITHUB_TOKEN (or their
    Enterprise variants) override stored credentials for the active process.
  - If the stored credential is invalid, run `gh auth login -h <host>` first.
EOF
}

base_gh_auth_environment_token_name() {
    local hostname="${1:-github.com}"

    case "$hostname" in
        github.com|*.ghe.com)
            if [[ -n "${GH_TOKEN:-}" ]]; then
                printf '%s\n' GH_TOKEN
                return 0
            fi
            if [[ -n "${GITHUB_TOKEN:-}" ]]; then
                printf '%s\n' GITHUB_TOKEN
                return 0
            fi
            ;;
        *)
            if [[ -n "${GH_ENTERPRISE_TOKEN:-}" ]]; then
                printf '%s\n' GH_ENTERPRISE_TOKEN
                return 0
            fi
            if [[ -n "${GITHUB_ENTERPRISE_TOKEN:-}" ]]; then
                printf '%s\n' GITHUB_ENTERPRISE_TOKEN
                return 0
            fi
            ;;
    esac

    return 1
}

base_gh_auth_environment_warning() {
    local hostname="${1:-github.com}"
    local token_name

    token_name="$(base_gh_auth_environment_token_name "$hostname")" || return 1
    base_std_log_warn "GitHub CLI is using $token_name from the environment. Stored credentials and 'basectl gh auth refresh' will not affect commands until this variable is unset or rotated at its source."
    return 0
}

base_gh_auth_status() {
    local hostname="${1:-github.com}"
    local output
    local status=0

    base_gh_require_command gh || return 1
    base_gh_auth_environment_warning "$hostname" || true
    output="$(gh auth status --hostname "$hostname" 2>&1)" || status=$?
    [[ -z "$output" ]] || printf '%s\n' "$output"
    ((status == 0)) && return 0

    if grep -Eqi 'lookup .*api\.[^[:space:]]+|error connecting|no such host|network' <<<"$output"; then
        base_std_log_warn "Unable to reach GitHub while checking authentication. Verify network or DNS and retry."
    elif grep -Eqi 'not logged in|invalid|failed to log in|bad credentials|401' <<<"$output"; then
        base_std_log_warn "GitHub authentication is unavailable for '$hostname'. Run 'gh auth login -h $hostname'."
    fi

    return "$status"
}

base_gh_auth_status_command() {
    local hostname="github.com"
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=("hostname|value|--hostname")
    local -A parsed_options=()

    while (($#)); do
        case "$1" in
            --hostname)
                if (($# < 2)) || [[ -z "$2" ]]; then
                    base_gh_usage_error base_gh_auth_usage "Option '$1' requires a host argument."
                    return $?
                fi
                parser_args+=("--hostname=$2")
                shift 2
                continue
                ;;
            -h|--help)
                base_gh_auth_usage
                return 0
                ;;
            *)
                base_gh_usage_error base_gh_auth_usage "Unknown auth status option '$1'."
                return $?
                ;;
        esac
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_usage_error base_gh_auth_usage "Could not parse auth status arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_usage_error base_gh_auth_usage "Unknown auth status option '${positionals[0]}'."
        return $?
    fi

    hostname="${parsed_options[hostname]:-github.com}"

    base_gh_auth_status "$hostname"
}

base_gh_auth_refresh_command() {
    local hostname="github.com"
    local clipboard=0
    local scopes_csv=""
    local token_name
    local args
    local status=0
    local scope_value
    local -a parser_args=() positionals=() scope_values=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "hostname|value|--hostname"
        "scope_values|repeatable|--scope"
        "clipboard|flag|--clipboard"
    )
    local -A parsed_options=()

    while (($#)); do
        case "$1" in
            --hostname)
                if (($# < 2)) || [[ -z "$2" ]]; then
                    base_gh_usage_error base_gh_auth_usage "Option '$1' requires a host argument."
                    return $?
                fi
                parser_args+=("--hostname=$2")
                shift 2
                continue
                ;;
            --scope)
                if (($# < 2)) || [[ -z "$2" ]]; then
                    base_gh_usage_error base_gh_auth_usage "Option '--scope' requires a scope argument."
                    return $?
                fi
                parser_args+=("--scope=$2")
                shift 2
                continue
                ;;
            --scopes)
                if (($# < 2)) || [[ -z "$2" ]]; then
                    base_gh_usage_error base_gh_auth_usage "Option '--scopes' requires a scope argument."
                    return $?
                fi
                parser_args+=("--scope=$2")
                shift 2
                continue
                ;;
            --clipboard)
                parser_args+=("--clipboard")
                shift
                continue
                ;;
            -h|--help)
                base_gh_auth_usage
                return 0
                ;;
            *)
                base_gh_usage_error base_gh_auth_usage "Unknown auth refresh option '$1'."
                return $?
                ;;
        esac
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_usage_error base_gh_auth_usage "Could not parse auth refresh arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_usage_error base_gh_auth_usage "Unknown auth refresh option '${positionals[0]}'."
        return $?
    fi

    hostname="${parsed_options[hostname]:-github.com}"
    clipboard="${parsed_options[clipboard]:-0}"
    for scope_value in "${scope_values[@]}"; do
        [[ -n "$scopes_csv" ]] && scopes_csv+=,
        scopes_csv+="$scope_value"
    done

    token_name="$(base_gh_auth_environment_token_name "$hostname")" || true
    if [[ -n "$token_name" ]]; then
        base_gh_error "Cannot refresh the stored GitHub credential while $token_name is set."
        base_std_log_warn "Unset $token_name for this process or rotate the environment token at its source, then retry."
        return 2
    fi

    base_gh_require_command gh || return 1
    args=(auth refresh --hostname "$hostname")
    [[ -z "$scopes_csv" ]] || args+=(--scopes "$scopes_csv")
    ((clipboard)) && args+=(--clipboard)
    base_cli_gh_run "${args[@]}" || status=$?
    ((status == 0)) || return "$status"
    printf "GitHub credentials refreshed for '%s'.\n" "$hostname"
}

base_gh_do_auth() {
    local command="${1:-}"
    shift || true

    case "$command" in
        status)
            base_gh_auth_status_command "$@"
            ;;
        refresh)
            base_gh_auth_refresh_command "$@"
            ;;
        -h|--help|help|"")
            base_gh_auth_usage
            ;;
        *)
            base_gh_usage_error base_gh_auth_usage "Unknown gh auth command '$command'."
            return $?
            ;;
    esac
}

base_gh_project_usage() {
    cat <<'EOF'
Usage:
  basectl gh project doctor --project <title> [--owner <login>] [--schema base-project] [--config <path>]
  basectl gh project views --project <title> [--owner <login>] [--config <path>] [--write] [--recreate [--journal <path>]]
  basectl gh project configure --project <title> [--owner <login>] [--repo <owner/name>] [--schema base-project] [--config <path>] [--copy-fields-from <title>] [--replace-project] [--initiative-option <name>] [--dry-run]
  basectl gh project issue set-fields <number> --project <title> [--owner <login>] [--repo <owner/name>] [--config <path>] [--no-defaults] [--allow-cross-repo] [field options...]

Purpose:
  Diagnose, preview standard views, configure, and update GitHub Project metadata for Base-managed repositories.

Notes:
  - Project operations delegate to Base's Python Project engine.
  - Use project issue set-fields to move issue cards through Backlog, In Progress, In Review, and Done.
  - Use --replace-project to replace a nonstandard repo Project from base-project-template.
    Already-standard Projects are left intact.
EOF
}

base_gh_project_leaf_usage() {
    local project_command="$1"

    case "$project_command" in
        doctor)
            cat <<'EOF'
Usage:
  basectl gh project doctor --project <title> [options]

Purpose:
  Inspect GitHub Project metadata against the Base Project schema.

Options:
  --project <title>  Project title to inspect.
  --owner <login>    Project owner.
  --schema base-project  Project schema. This is the only supported value.
  --config <path>    Project intake config; overrides checkout discovery.
  -h, --help         Show this help text.
EOF
            ;;
        views)
            cat <<'EOF'
Usage:
  basectl gh project views --project <title> [--owner <login>] [--config <path>] [--write] [--recreate [--journal <path>]]

Purpose:
  Preview Base's standard Project views by default; --write applies them. --recreate previews recreation, and applying it requires --journal.

Options:
  --project <title>  Project title to inspect.
  --owner <login>    Project owner.
  --config <path>    Project intake config; overrides checkout discovery.
  --write            Create missing views and issue fields; update supported settings in place.
  --recreate         Preview recreation; with --write, recreate views whose grouping or sort differs.
  --journal <path>   Append-only JSONL recovery journal for safe recreation.
  -h, --help         Show this help text.
EOF
            ;;
        configure)
            cat <<'EOF'
Usage:
  basectl gh project configure --project <title> [options]

Purpose:
  Create or repair Base-managed GitHub Project metadata.

Options:
  --project <title>           Project title to configure.
  --owner <login>             Project owner.
  --repo <owner/name>         Repository to link and backfill.
  --schema base-project       Project schema. This is the only supported value.
  --config <path>             Project intake config.
  --copy-fields-from <title>  Copy missing field values from another Project.
  --replace-project           Replace a nonstandard repository Project.
  --initiative-option <name>  Initiative option to seed.
  --dry-run                   Print planned changes.
  -h, --help                  Show this help text.
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

base_gh_project_issue_set_fields_usage() {
    cat <<'EOF'
Usage:
  basectl gh project issue set-fields <number> --project <title> --repo <owner/name> [--owner <login>] [--config <path>] [--no-defaults] [--allow-cross-repo] [--status <name>] [--priority <name>] [--area <name>] [--initiative <name>] [--size <T|S|M|L>|--effort <name>] [--risk-tier <name>] [--start-date <date>] [--target-date <date>] [--dry-run]

Purpose:
  Add or update Base Project field values for a GitHub issue.

Options:
  --project <title>     Project title to update.
  --repo <owner/name>   Repository containing the issue. Defaults to the origin remote when available.
  --owner <login>       Project owner. Defaults to the repository owner or Git remote owner.
  --config <path>       Project intake config including the repository field-source setting. Field options you omit are filled from its issue_defaults where one is set, replacing differing current values.
  --no-defaults         Write only the fields passed; don't fill the others from the config's issue defaults.
  --allow-cross-repo    Explicitly allow updating a Project that is not linked to the issue repository.
  --status <name>       Status option, such as Backlog, In Progress, In Review, or Done.
  --priority <name>     Priority option, from the configured Project or issue-field source.
  --area <name>         Area option.
  --initiative <name>   Initiative option.
  --size <T|S|M|L>      Legacy Project Size option; compatibility alias for Effort.
  --effort <name>       Effort issue-field value (Tiny, Small, Medium, Large).
  --risk-tier <name>    Risk tier issue-field value (when configured).
  --start-date <date>   Start date issue-field value (YYYY-MM-DD, when configured).
  --target-date <date>  Target date issue-field value (YYYY-MM-DD, when configured).
  --dry-run             Print the planned Project updates without applying them.
  -h, --help            Show this help text.
EOF
}

base_gh_project_issue_copy_fields_usage() {
    cat <<'EOF'
Usage:
  basectl gh project issue copy-fields --project <title> --direction <project-to-issue|issue-to-project> [--owner <login>]
    [--write --export <path>]

Purpose:
  Preview or copy Priority and Size/Effort values between Project items and issue fields.
  The default is a dry run. Writes require a before-state export.

Options:
  --project <title>     Project to copy values for.
  --owner <login>       Project owner. Defaults to the Git remote owner.
  --direction <value>   project-to-issue or issue-to-project.
  --write               Apply differing values. Without this flag, no values are changed.
  --export <path>       Required JSON path for the before-state snapshot when writing.
  -h, --help            Show this help text.
EOF
}

base_gh_branch_usage() {
    cat <<'EOF'
Usage:
  basectl gh branch stale [--days <days>] [--format <text|json>]
  basectl gh branch prune [--dry-run] [--yes] [--remote] [--closed-unmerged] [--pr <number>]

Purpose:
  Inspect stale branches and prune merged local or GitHub branches.

Note:
  Runs in dry-run mode by default. Pass --yes to apply changes.
  --dry-run and --yes are mutually exclusive; choose one when overriding the default.

Options:
  stale: --days <days>, --format <text|json>
  prune: --dry-run, --yes, --remote, --closed-unmerged, --pr <number>
  -h, --help     Show this help text.
EOF
}

base_gh_branch_leaf_usage() {
    local branch_command="$1"

    case "$branch_command" in
        stale)
            cat <<'EOF'
Usage:
  basectl gh branch stale [--days <days>] [--format <text|json>]

Purpose:
  Report local and origin branches older than the selected threshold.

Options:
  --days <days>        Minimum age in days. Defaults to 30.
  --format <text|json> Select human text or stable inspection JSON.
  -h, --help          Show this help text.
EOF
            ;;
        prune)
            cat <<'EOF'
Usage:
  basectl gh branch prune [options]

Purpose:
  Preview or remove safely merged local and GitHub branches.

Notes:
  Requires verified current-tip coverage; a matching PR branch name is insufficient.
  Unavailable verification retains the branch and exits nonzero.

Options:
  --dry-run          Preview branches that would be deleted (default).
  --yes              Delete selected branches after preview.
  --remote           Also clean selected GitHub branches and stale origin refs.
  --pr <number>      Limit cleanup to one verified PR with a unique source branch.
  --closed-unmerged  Include only tips covered by a closed PR's recorded head.
                     Commits beyond that head are retained.
  -h, --help         Show this help text.
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

base_gh_worktree_usage() {
    cat <<'EOF'
Usage:
  basectl gh worktree prune [--dry-run] [--yes] [--closed-unmerged] [--pr <number>]

Purpose:
  Prune safe merged worktrees and explicitly selected closed-unmerged worktrees.

Note:
  Runs in dry-run mode by default. Pass --yes to apply changes.
  --dry-run and --yes are mutually exclusive; choose one when overriding the default.
  Current-tip coverage is verified before removal; unavailable checks retain and fail.

Options:
  --dry-run          Preview worktrees that would be removed (default).
  --yes              Remove selected worktrees after preview.
  --pr <number>      Limit cleanup to one verified PR with a unique source branch.
  --closed-unmerged  Include only clean worktrees covered by a closed PR head.
                     Commits beyond that head are retained; remote branches remain.
  -h, --help         Show this help text.
EOF
}

base_gh_error() {
    base_std_print_error "$*"
}

base_gh_usage_error() {
    local usage_function="$1"
    shift

    base_gh_error "$*"
    "$usage_function" >&2
    return 2
}

base_gh_require_command() {
    local command="$1"
    local command_path

    if [[ "$command" == "gh" ]]; then
        base_gh_require_cli
        return $?
    fi

    base_std_command_path command_path "$command" && [[ -n "$command_path" ]] || {
        base_gh_error "Required command '$command' was not found on PATH."
        return 1
    }
}

base_gh_run() {
    local status=0

    base_gh_require_cli || return 1
    gh "$@" || status=$?
    ((status == 0)) && return 0

    base_gh_report_command_failure "$status" "$@" || true
    base_gh_auth_environment_warning github.com || true
    if [[ "${1:-}" == project ]]; then
        base_std_log_warn "GitHub Project operations require the 'project' scope for stored OAuth credentials."
        base_std_log_warn "Run 'basectl gh auth refresh --scope project' if the stored credential is active."
    fi

    return "$status"
}

base_cli_gh_run() {
    base_gh_run "$@"
}

base_gh_args_request_help() {
    local arg

    [[ "${1:-}" == "help" ]] && return 0
    for arg in "$@"; do
        case "$arg" in
            -h|--help) return 0 ;;
        esac
    done
    return 1
}

base_gh_require_git_repo() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        base_gh_error "Current directory is not inside a Git worktree."
        return 1
    }
}

base_gh_default_branch() {
    local base_default_branch repo_root

    repo_root="$(git rev-parse --show-toplevel 2>/dev/null || printf '.')"
    if base_git_detect_default_branch "$repo_root" base_default_branch; then
        printf '%s\n' "$base_default_branch"
        return 0
    fi

    printf '%s\n' main
}

base_gh_validate_category() {
    local category="$1"

    base_github_branch_category_is_valid "$category" && return 0
    base_gh_error "Invalid category '$category'. Expected one of: bug, enhancement, documentation, ci, security."
    return 2
}

base_gh_slug() {
    local input="$1"
    local char
    local i
    local previous_dash=1
    local slug=""

    input="${input,,}"
    for ((i = 0; i < ${#input}; i++)); do
        char="${input:i:1}"
        case "$char" in
            [a-z0-9])
                slug+="$char"
                previous_dash=0
                ;;
            *)
                if ((previous_dash == 0)); then
                    slug+="-"
                    previous_dash=1
                fi
                ;;
        esac
    done
    while [[ "$slug" == *- ]]; do
        slug="${slug%-}"
    done
    if [[ -z "$slug" ]]; then
        slug="work"
    fi
    slug="${slug:0:60}"
    while [[ "$slug" == *- ]]; do
        slug="${slug%-}"
    done
    [[ -n "$slug" ]] || slug="work"
    printf '%s\n' "$slug"
}

base_gh_issue_worktree_path() {
    local issue="$1" slug="$2"
    local repo_root repo_name repo_parent worktree_root slug_short

    repo_root="$(git rev-parse --show-toplevel)" || return 1
    repo_root="$(base_gh_resolve_physical_path "$repo_root")" || return 1
    repo_name="$(basename "$repo_root")"
    repo_parent="$(dirname "$repo_root")"
    worktree_root="$(base_gh_validate_worktree_root "$repo_parent/$repo_name-worktrees" "issue worktree root")" || return 1
    slug_short="${slug:0:40}"
    while [[ "$slug_short" == *- ]]; do
        slug_short="${slug_short%-}"
    done
    [[ -n "$slug_short" ]] || slug_short="work"

    printf '%s/%s-%s\n' "$worktree_root" "$issue" "$slug_short"
}

base_gh_issue_category() {
    local category
    local issue="$2"
    local repo="$1"
    local status

    category="$(base_github_issue_category "$repo" "$issue")"
    status=$?
    case "$status" in
        0)
            printf '%s\n' "$category"
            ;;
        2)
            base_gh_error "GitHub issue #$issue in '$repo' must have exactly one category label: bug, enhancement, documentation, ci, or security."
            return 2
            ;;
        3)
            base_gh_error "GitHub reference #$issue in '$repo' is a pull request, not an issue."
            return 2
            ;;
        *)
            base_gh_error "Unable to determine the category label for GitHub issue #$issue in '$repo'. Confirm that the issue exists and is accessible."
            return 1
            ;;
    esac
}

base_gh_issue_title() {
    local issue="$1"
    local repo="$2"

    base_github_issue_title "$repo" "$issue"
}

base_gh_issue_labels() {
    local issue="$1"
    local repo="$2"

    base_github_issue_labels "$repo" "$issue" 2>/dev/null || true
}

base_gh_pr_changed_paths() {
    local default_branch base_ref candidate

    default_branch="$(base_gh_default_branch)"
    for candidate in "origin/$default_branch" "$default_branch"; do
        if git rev-parse --verify --quiet "$candidate^{commit}" >/dev/null; then
            base_ref="$candidate"
            break
        fi
    done
    [[ -n "${base_ref:-}" ]] || return 0
    git diff --name-only "$base_ref"...HEAD
}

base_gh_infer_github_repo() {
    local github_repo repo_root

    repo_root="$(git rev-parse --show-toplevel 2>/dev/null || printf '.')"
    base_gh_infer_repo_from_origin "$repo_root" github_repo || return 1

    printf '%s\n' "$github_repo"
}

base_gh_normalize_github_repo() {
    local repo="$1"

    if [[ "$repo" == */*/* ]]; then
        repo="${repo#*/}"
    fi
    [[ "$repo" =~ ^[^/[:space:]]+/[^/[:space:]]+$ ]] || return 1
    printf '%s\n' "$repo"
}

# shellcheck disable=SC2120 # Prune uses the optional-argument origin/GH_REPO mode.
base_gh_pr_target_repo() {
    local repo="${GH_REPO:-}"

    while (($#)); do
        case "$1" in
            --repo|-R)
                shift
                (($#)) || return 2
                repo="$1"
                ;;
            --repo=*|-R=*)
                repo="${1#*=}"
                [[ -n "$repo" ]] || return 2
                ;;
        esac
        shift
    done

    if [[ -z "$repo" ]]; then
        repo="$(base_gh_infer_github_repo)" || return 1
    fi
    base_gh_normalize_github_repo "$repo"
}

base_gh_default_project_title() {
    local repo="$1"

    printf '%s\n' "${repo#*/}"
}

base_gh_project_owner_from_repo() {
    local repo="$1"

    printf '%s\n' "${repo%%/*}"
}

base_gh_project_config_path() {
    local root path

    root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -n "$root" ]] || return 1
    path="$root/.github/base-project.yml"
    [[ -f "$path" ]] || return 1
    printf '%s\n' "$path"
}

base_gh_manifest_path() {
    local root path

    root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -n "$root" ]] || return 1
    path="$root/base_manifest.yaml"
    [[ -f "$path" ]] || return 1
    printf '%s\n' "$path"
}

base_gh_issue_number_from_output() {
    local output="$1"
    local issue_number

    issue_number="$(printf '%s\n' "$output" | sed -nE 's#.*github.com/[^/]+/[^/]+/issues/([0-9]+).*#\1#p' | tail -n 1)"
    [[ -n "$issue_number" ]] || return 1
    printf '%s\n' "$issue_number"
}

base_gh_project_issue_set_fields() {
    local wrapper="${BASE_GH_PROJECT_WRAPPER:-$BASE_HOME/bin/base-wrapper}"

    [[ -x "$wrapper" ]] || {
        base_gh_error "Base Python wrapper '$wrapper' is missing or is not executable."
        return 1
    }
    BASE_CLI_DISPLAY_COMMAND="basectl gh" "$wrapper" --project base base_github_projects project issue set-fields "$@"
}

base_gh_project_issue_defaults() {
    local wrapper="${BASE_GH_PROJECT_WRAPPER:-$BASE_HOME/bin/base-wrapper}"

    [[ -x "$wrapper" ]] || {
        base_gh_error "Base Python wrapper '$wrapper' is missing or is not executable."
        return 1
    }
    BASE_CLI_DISPLAY_COMMAND="basectl gh" "$wrapper" --project base base_github_projects project issue defaults "$@"
}

base_gh_issue_default_from_config() {
    local path="$1" key="$2"
    local default_key default_value

    while IFS=$'\t' read -r default_key default_value; do
        [[ "$default_key" == "$key" && -n "$default_value" ]] || continue
        printf '%s\n' "$default_value"
        return 0
    done < <(base_gh_project_issue_defaults --config "$path")

    return 1
}

base_gh_issue_default_assignee_from_config() {
    base_gh_issue_default_from_config "$1" assignee
}

base_gh_join_csv() {
    local joined=""
    # shellcheck disable=SC2034 # Passed by name to base_str_join.
    local values=("$@")

    base_str_join joined ", " values
    printf '%s\n' "$joined"
}

base_gh_project_field_summary() {
    local project_title="$1" config_path="$2" project_priority="$3" project_size="$4" project_effort="$5"
    local status="" priority="" size="" effort="" area="" initiative="" field_source=""
    local fields=()

    if [[ -n "$config_path" ]]; then
        field_source="$(base_gh_issue_default_from_config "$config_path" field_source || true)"
        status="$(base_gh_issue_default_from_config "$config_path" status || true)"
        priority="$(base_gh_issue_default_from_config "$config_path" priority || true)"
        size="$(base_gh_issue_default_from_config "$config_path" size || true)"
        effort="$(base_gh_issue_default_from_config "$config_path" effort || true)"
        area="$(base_gh_issue_default_from_config "$config_path" area || true)"
        initiative="$(base_gh_issue_default_from_config "$config_path" initiative || true)"
    else
        status="Backlog"
        priority="P2"
        size="${project_size:-S}"
    fi
    [[ -z "$project_priority" ]] || priority="$project_priority"
    if [[ -n "$project_size" ]]; then
        size="$project_size"
    fi

    [[ -n "$status" ]] && fields+=("Status=$status")
    if [[ "$field_source" == "issue_fields" ]]; then
        case "$priority" in
            P0) priority="Urgent" ;;
            P1) priority="High" ;;
            P2) priority="Medium" ;;
            P3) priority="Low" ;;
        esac
        [[ -z "$priority" ]] || fields+=("Priority=$priority")
        [[ -z "$project_effort" ]] || effort="$project_effort"
        case "$project_size" in
            T) effort="Tiny" ;;
            S) effort="Small" ;;
            M) effort="Medium" ;;
            L) effort="Large" ;;
        esac
        [[ -z "$effort" ]] || fields+=("Effort=$effort")
    else
        [[ -z "$priority" ]] || fields+=("Priority=$priority")
        if [[ -n "$project_effort" ]]; then
            case "$project_effort" in
                Tiny) size="T" ;;
                Small) size="S" ;;
                Medium) size="M" ;;
                Large) size="L" ;;
            esac
        fi
        [[ -z "$size" ]] || fields+=("Size=$size")
    fi
    [[ -n "$area" ]] && fields+=("Area=$area")
    [[ -n "$initiative" ]] && fields+=("Initiative=$initiative")

    if ((${#fields[@]})); then
        printf "Project '%s': %s applied.\n" "$project_title" "$(base_gh_join_csv "${fields[@]}")"
    else
        printf "Project '%s': fields applied.\n" "$project_title"
    fi
}

base_gh_project_issue_set_fields_command() {
    printf 'basectl gh project issue set-fields'
    printf ' %q' "$@"
    printf '\n'
}

base_gh_log_warn_lines() {
    local output="$1" line

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -n "$line" ]] && base_std_log_warn "$line"
    done <<<"$output"
}

base_gh_apply_project_issue_fields() {
    local project_title="$1" config_path="$2" project_priority="$3" project_size="$4"
    local project_effort="$5" issue_number="$6"
    local output status line
    shift 6

    output="$(base_gh_project_issue_set_fields "$@" 2>&1)"
    status=$?
    if ((status == 0)); then
        if [[ -n "$output" ]]; then
            printf '%s\n' "$output"
        fi
        base_gh_project_field_summary \
            "$project_title" "$config_path" "$project_priority" "$project_size" "$project_effort"
        return 0
    fi

    [[ -n "$output" ]] && base_gh_log_warn_lines "$output"
    base_std_log_warn "Issue #$issue_number was created, but Project metadata is incomplete."
    base_std_log_warn "Project field update failed. Set fields manually or resume the metadata update with:"
    base_std_log_warn "$(base_gh_project_issue_set_fields_command "$@")"
    return "$status"
}

base_gh_set_issue_in_progress() {
    local issue_number="$1" github_repo="$2" project_title="${3:-}" project_owner="${4:-}"
    local allow_cross_repo="${5:-0}" output status config_path field_source
    local -a field_args

    [[ -n "$project_title" ]] || project_title="$(base_gh_default_project_title "$github_repo")"
    [[ -n "$project_owner" ]] || project_owner="$(base_gh_project_owner_from_repo "$github_repo")"
    field_args=(
        "$issue_number"
        --project "$project_title"
        --owner "$project_owner"
        --repo "$github_repo"
        --status "In Progress"
        --no-defaults
    )
    config_path="$(base_gh_project_config_path || true)"
    if [[ -n "$config_path" ]]; then
        field_args+=(--config "$config_path")
        field_source="$(base_gh_issue_default_from_config "$config_path" field_source || true)"
        [[ -z "$field_source" ]] || field_args+=(--start-date-today-if-empty)
    fi
    ((allow_cross_repo)) && field_args+=(--allow-cross-repo)
    output="$(base_gh_project_issue_set_fields "${field_args[@]}" 2>&1)"
    status=$?
    if ((status == 0)); then
        printf 'verified\n'
        return 0
    fi

    if [[ "$output" == *" was not found for owner "* || "$output" == *" is not linked to repository "* || "$output" == *"GitHub owner "*" was not found."* ]]; then
        [[ -n "$output" ]] && base_gh_log_warn_lines "$output"
        base_std_log_warn "No linked Project was found for issue #$issue_number; continuing with the worktree handoff."
        base_std_log_warn "Use --project/--project-owner for an alternate Project or --no-project to acknowledge a Project-independent start."
        printf 'unavailable\n'
        return 0
    fi
    [[ -n "$output" ]] && base_gh_log_warn_lines "$output"
    base_std_log_warn "Unable to move issue #$issue_number to Project Status=In Progress."
    base_std_log_warn "Worktree handoff was not printed because the lifecycle transition was not verified."
    base_std_log_warn "Fix: run '$(base_gh_project_issue_set_fields_command "${field_args[@]}")'."
    return "$status"
}

base_gh_pr_policy_body() {
    local issue="$1"
    local github_repo="$2"
    local manifest wrapper label path
    local policy_args=()

    manifest="$(base_gh_manifest_path || true)"
    if [[ -z "$manifest" ]]; then
        printf 'Fixes #%s\n' "$issue"
        return 0
    fi

    wrapper="${BASE_GH_PYTHON_WRAPPER:-${BASE_GH_PROJECT_WRAPPER:-$BASE_HOME/bin/base-wrapper}}"
    [[ -x "$wrapper" ]] || {
        printf 'Fixes #%s\n' "$issue"
        return 0
    }

    policy_args=(--project base base_pr_policy body --manifest "$manifest" --issue "$issue")
    while IFS= read -r label || [[ -n "$label" ]]; do
        [[ -n "$label" ]] && policy_args+=(--label "$label")
    done < <(base_gh_issue_labels "$issue" "$github_repo")
    while IFS= read -r path || [[ -n "$path" ]]; do
        [[ -n "$path" ]] && policy_args+=(--path "$path")
    done < <(base_gh_pr_changed_paths)

    "$wrapper" "${policy_args[@]}"
}

base_gh_validate_project_size() {
    local size="$1"

    case "$size" in
        T|S|M|L)
            return 0
            ;;
    esac
    base_gh_error "Invalid size '$size'. Expected one of: T, S, M, L."
    return 2
}

base_gh_current_issue_from_branch() {
    local branch

    branch="$(git branch --show-current 2>/dev/null)" || return 1
    base_github_issue_from_branch_name "$branch"
}

base_gh_do_project() {
    local wrapper="${BASE_GH_PROJECT_WRAPPER:-$BASE_HOME/bin/base-wrapper}"

    if [[ "${1:-}" == "issue" && "${2:-}" == "set-fields" ]] && base_gh_args_request_help "$@"; then
        base_gh_project_issue_set_fields_usage
        return 0
    fi
    if [[ "${1:-}" == "issue" && "${2:-}" == "copy-fields" ]] && base_gh_args_request_help "$@"; then
        base_gh_project_issue_copy_fields_usage
        return 0
    fi
    if [[ "${1:-}" == doctor || "${1:-}" == configure || "${1:-}" == views ]] && base_gh_args_request_help "$@"; then
        base_gh_project_leaf_usage "$1"
        return $?
    fi
    if base_gh_args_request_help "$@"; then
        base_gh_project_usage
        return 0
    fi

    base_gh_auth_environment_warning github.com || true

    [[ -x "$wrapper" ]] || {
        base_gh_error "Base Python wrapper '$wrapper' is missing or is not executable."
        return 1
    }
    BASE_CLI_DISPLAY_COMMAND="basectl gh" "$wrapper" --project base base_github_projects project "$@"
}

base_gh_subcommand_main() {
    local area="${1:-}"
    shift || true

    case "$area" in
        auth) base_gh_do_auth "$@" ;;
        delegation)
            if base_gh_args_request_help "$@"; then
                cat <<'EOF'
Usage:
  basectl gh delegation format
  basectl gh delegation ready <issue>
  basectl gh delegation pr_merge <pr>

Purpose:
  Format one JSON proposal from stdin or check live delegation evidence.
  Stop without verified permissions and revocation. No writes.

Options:
  -h, --help           Show this help text.
EOF
                return 0
            fi
            BASE_CLI_DISPLAY_COMMAND="basectl gh" "$BASE_HOME/bin/base-wrapper" --project base \
                base_github_projects.delegation "$@"
            ;;
        issue) base_gh_load_issue_module && base_gh_issue_main "$@" ;;
        watch) base_gh_load_module base_gh_watch_main gh_watch.sh "gh watch helper" && base_gh_watch_main "$@" ;;
        pr) base_gh_load_pr_module && base_gh_pr_main "$@" ;;
        project) base_gh_do_project "$@" ;;
        branch) base_gh_do_branch "$@" ;;
        worktree) base_gh_do_worktree "$@" ;;
        review) base_gh_review_main "$@" ;;
        -h|--help|help|"") base_gh_usage ;;
        *)
            base_gh_usage_error base_gh_usage "Unknown gh area '$area'."
            return $?
            ;;
    esac
}

#!/usr/bin/env bash

[[ -n "${_base_gh_pr_sourced:-}" ]] && return 0
_base_gh_pr_sourced=1
readonly _base_gh_pr_sourced

base_gh_pr_usage() {
    cat <<'EOF'
Usage:
  basectl gh pr preflight [--repo OWNER/REPO] [--head BRANCH] [--format text|json]
  basectl gh pr create [--no-fixes] [gh options...]
  basectl gh pr status [gh options...]
  basectl gh pr checks [gh options...]
  basectl gh pr ready [gh options...]
  basectl gh pr merge [gh options...]
  basectl gh pr protected-paths <number>
  basectl gh pr review-evidence <number> --trusted-record [--format <text|json>]

Purpose:
  Create, inspect, ready, and merge pull requests with Base's issue-linked PR workflow.

Notes:
  - PR creation links the current issue automatically when the branch follows
    <category>/<issue>-<YYYYMMDD>-<slug>.
  - base_manifest.yaml may declare github.pr sections for generated PR bodies.
  - --no-fixes or an explicit body disables automatic Fixes #<issue> injection.
  - protected-paths is read-only. It compares a pull request with the list of
    paths that always need the maintainer.
  - Pull request implementation work should happen in a dedicated worktree.
EOF
}

base_gh_pr_leaf_usage() {
    local pr_command="$1"
    local purpose

    case "$pr_command" in
        create) purpose="Create an issue-linked pull request from the current Base branch." ;;
        status) purpose="Show pull-request status through the GitHub CLI." ;;
        checks) purpose="Show pull-request checks through the GitHub CLI." ;;
        ready) purpose="Mark a pull request ready for review through the GitHub CLI." ;;
        merge) purpose="Merge a pull request through the GitHub CLI." ;;
        *) return 1 ;;
    esac

    cat <<EOF
Usage:
  basectl gh pr $pr_command [gh options...]

Purpose:
  $purpose

Options:
EOF
    if [[ "$pr_command" == create ]]; then
        printf '%s\n' '  --no-fixes  Do not add the issue-closing line derived from the branch.'
    fi
    cat <<EOF
  -h, --help  Show this help text.

Additional options are passed through to \`gh pr $pr_command\`.
EOF
}

base_gh_pr_preflight_usage() {
    cat <<'HELP'
Usage:
  basectl gh pr preflight [--repo OWNER/REPO] [--head BRANCH] [--format text|json]

Check the current branch and its issue without creating a PR (experimental).

Options:
  --repo, -R OWNER/REPO   Select the target repository.
  --head, -H BRANCH       Require this head to match the current branch.
  --format text|json      Select text (default) or inspection JSON.
  -h, --help              Show this help.
HELP
}

base_gh_pr_report() {
    local format="$1" code="$2" id="$3" message="$4" branch="$5" repo="$6" issue="$7"
    local state=ok data details='{}' findings='[]'
    if [[ "$format" == json ]]; then
        if [[ "$id" == usage_error || "$code" == 1 ]]; then
            if [[ "$id" == upstream_error ]]; then
                printf -v details '{"finding":"issue_lookup","issue":%s}' "$issue"
            fi
            base_inspection_json_emit_error "gh pr preflight" "$id" "$message" "$details"
        else
            if [[ -n "$id" ]]; then
                state=error
                findings="$(base_inspection_json_string_array "$id")"
            fi
            printf -v data '{"branch":%s,"repository":%s,"issue":%s,"findings":%s,"message":%s}' \
                "$(base_inspection_json_nullable_string "$branch")" \
                "$(base_inspection_json_nullable_string "$repo")" "${issue:-null}" \
                "$findings" "$(base_inspection_json_string "$message")"
            base_inspection_json_envelope "gh pr preflight" "$state" "$data" null
        fi
    elif ((code != 0)); then
        base_gh_error "[$id] $message"
    else
        printf '%s\n' "$message"
    fi
    return "$code"
}

# One read-only gate. The caller owns the verified issue and repository outputs.
base_gh_pr_preflight() {
    local checked_issue="" checked_repo=""
    local format="$3" head="$4" target="$5"
    local branch category actual result id message code=2
    branch="$(git branch --show-current 2>/dev/null)" || {
        base_gh_pr_report "$format" 1 environment_error "Run inside a Git worktree." "" "" ""
        return 1
    }
    if [[ -n "$head" && "$head" != "$branch" ]]; then
        base_gh_pr_report "$format" 2 head_conflict "Check out the requested head first." "$branch" "" ""
        return 2
    fi
    checked_issue="$(base_github_branch_owner "$branch")" || {
        result=$?
        id=branch_name
        ((result == 2)) && id=branch_date
        message="Branch '$branch' does not follow <category>/<issue>-<YYYYMMDD>-<slug>. Use a real calendar date. Categories: bug, enhancement, documentation, ci, security. Fix: run 'basectl gh issue start <number>'."
        base_gh_pr_report "$format" 2 "$id" "$message" "$branch" "" ""
        return 2
    }
    local GH_REPO="${target:-${GH_REPO:-}}"
    checked_repo="$(base_gh_pr_target_repo)" || checked_repo=""
    if [[ ! "$checked_repo" =~ ^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$ ||
          ( "$GH_REPO" == */*/* && "${GH_REPO%%/*}" != "${GH_HOST:-github.com}" ) ]]; then
        base_gh_pr_report "$format" 2 usage_error "Specify --repo OWNER/REPO on the active GitHub host." "" "" ""
        return 2
    fi
    category="${branch%%/*}"
    actual="$(base_github_issue_category "$checked_repo" "$checked_issue" "$category")"
    result=$?
    case "$result" in
        0)
            if [[ "$format" == create ]]; then
                # Assign the caller's locals without Bash 4.3 namerefs.
                printf -v "$1" '%s' "$checked_issue"
                printf -v "$2" '%s' "$checked_repo"
                return 0
            fi
            base_gh_pr_report "$format" 0 "" "Validated $branch against $checked_repo#$checked_issue." "$branch" "$checked_repo" "$checked_issue"
            return 0
            ;;
        2)
            id=issue_category
            message="GitHub issue #$checked_issue in '$checked_repo' must have exactly one category label: bug, enhancement, documentation, ci, or security."
            ;;
        3)
            id=issue_kind
            message="GitHub reference #$checked_issue in '$checked_repo' is a pull request, not an issue."
            ;;
        4)
            id=category_mismatch
            message="Branch category '$category' does not match issue #$checked_issue category '$actual'."
            ;;
        *)
            code=1
            id=upstream_error
            message="[issue_lookup] Unable to determine the category label for GitHub issue #$checked_issue in '$checked_repo'. Confirm that the issue exists and is accessible."
            ;;
    esac
    base_gh_pr_report "$format" "$code" "$id" "$message Fix: check the repository and run 'basectl gh issue start $checked_issue' with the correct issue." "$branch" "$checked_repo" "$checked_issue"
}

base_gh_pr_submit() {
    local format="$1" head="" target="" issue="" github_repo="" body_file status error=""
    local no_fixes=0 option value
    local passthrough=()
    shift
    while (($#)); do
        option="$1"
        shift
        case "$option" in
            --repo|-R|--head|-H|--format)
                value="${1:-}"
                if [[ -z "$value" || "$value" == -* ]]; then
                    error="Missing value for $option."
                    continue
                fi
                shift
                ;;
            --repo=*|-R=*|--head=*|-H=*|--format=*)
                value="${option#*=}"
                option="${option%%=*}"
                ;;
            -R?*|-H?*)
                value="${option:2}"
                option="${option:0:2}"
                ;;
            *)
                if [[ "$format" != create ]]; then
                    error="Unknown preflight option '$option'."
                    continue
                fi
                case "$option" in
                    --no-fixes) no_fixes=1; continue ;;
                    --body|--body-file|-b|-F|--title|-t|--base|-B|--assignee|-a|--label|-l|--milestone|-m|--project|-p|--reviewer|-r|--template|-T)
                        case "$option" in --body|--body-file|-b|-F) no_fixes=1 ;; esac
                        (($#)) || { base_gh_error "Missing value for $option."; return 2; }
                        passthrough+=("$option" "$1")
                        shift
                        continue
                        ;;
                    --body=*|--body-file=*|-b*|-F*) no_fixes=1 ;;
                    -[defw]*[HR]*)
                        base_gh_error "Pass --head and --repo separately from other flags to pr create."
                        return 2
                        ;;
                esac
                passthrough+=("$option")
                continue
                ;;
        esac
        [[ -n "$value" ]] || error="Missing value for $option."
        case "$option" in
            --format)
                if [[ "$format" != create && ( "$value" == json || "$value" == text ) ]]; then
                    format="$value"
                else
                    error="Preflight supports --format text or json."
                fi
                ;;
            --repo|-R)
                [[ -z "$target" ]] || error="Specify one target repository."
                target="$value"
                passthrough+=("$option" "$value")
                ;;
            --head|-H)
                [[ -z "$head" ]] || error="Specify one head."
                head="$value"
                passthrough+=("$option" "$value")
                ;;
        esac
    done
    if [[ -n "$error" ]]; then
        base_gh_pr_report "$format" 2 usage_error "$error" "" "" ""
        return 2
    fi
    base_gh_pr_preflight issue github_repo "$format" "$head" "$target" || return $?
    [[ "$format" == create ]] || return 0
    local -x GH_REPO="$github_repo"
    if [[ -n "$issue" && "$no_fixes" -eq 0 ]]; then
        base_std_make_temp_file body_file basectl-gh-pr || return 1
        base_gh_pr_policy_body "$issue" "$github_repo" > "$body_file" || {
            status=$?
            rm -f "$body_file"
            return "$status"
        }
        printf 'Auto-linking PR to issue #%s from branch name. Pass --no-fixes to suppress.\n' "$issue"
        base_cli_gh_run pr create --fill --body-file "$body_file" "${passthrough[@]}"
        status=$?
        rm -f "$body_file"
        return "$status"
    fi
    base_cli_gh_run pr create --fill "${passthrough[@]}"
}

base_gh_pr_main() {
    local command="${1:-}"
    shift || true

    case "$command" in
        preflight)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_preflight_usage
                return 0
            fi
            base_gh_pr_submit text "$@"
            ;;
        create)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_leaf_usage create
                return 0
            fi
            base_gh_pr_submit create "$@"
            ;;
        status)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_leaf_usage status
                return 0
            fi
            base_cli_gh_run pr status "$@"
            ;;
        checks)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_leaf_usage checks
                return 0
            fi
            base_cli_gh_run pr checks "$@"
            ;;
        ready)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_leaf_usage ready
                return 0
            fi
            base_cli_gh_run pr ready "$@"
            ;;
        merge)
            if base_gh_args_request_help "$@"; then
                base_gh_pr_leaf_usage merge
                return 0
            fi
            base_cli_gh_run pr merge "$@"
            ;;
        review-evidence)
            if base_gh_args_request_help "$@"; then
                cat <<'EOF'
Usage:
  basectl gh pr review-evidence <number> --trusted-record [--format <text|json>]

Purpose:
  Inspect Base review evidence from trusted JSON on stdin. Never approves a PR.

Options:
  --trusted-record     Confirm independently verified provenance, revisions and holds.
  --format <text|json> Select human text or inspection JSON. Defaults to text.
  -h, --help           Show this help text.
EOF
                return 0
            fi
            BASE_CLI_DISPLAY_COMMAND="basectl gh" "$BASE_HOME/bin/base-wrapper" --project base \
                base_github_projects.review_evidence "$@"
            ;;
        protected-paths)
            base_gh_load_module base_gh_protected_paths_main gh_protected_paths.sh "gh protected paths helper" || return 1
            base_gh_protected_paths_main "$@"
            ;;
        -h|--help|help|"")
            base_gh_pr_usage
            ;;
        *)
            base_gh_usage_error base_gh_pr_usage "Unknown gh pr command '$command'."
            return $?
            ;;
    esac
}

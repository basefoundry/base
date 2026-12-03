#!/usr/bin/env bash

[[ -n "${_base_gh_branch_worktree_sourced:-}" ]] && return 0
_base_gh_branch_worktree_sourced=1
readonly _base_gh_branch_worktree_sourced

declare -gA BASE_GH_BRANCH_PR_STATE_CACHE=()
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=0
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0

base_gh_branch_stale() {
    local days=30 now ref name timestamp age
    local output_format="text" requested_format
    local refs_output status scope last_commit_json name_json data_json branches_joined envelope_status="ok"
    local branches_json=()
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "days|value|--days"
        "format|value|--format"
    )
    local -A parsed_options=()

    base_inspection_find_output_format output_format "$@"

    while (($#)); do
        case "$1" in
            --days)
                if (($# >= 2)); then
                    parser_args+=("--days=$2")
                    shift 2
                else
                    parser_args+=("--days=")
                    shift
                fi
                continue
                ;;
            --format)
                [[ -n "${2:-}" ]] || {
                    base_gh_branch_stale_format_error "$output_format" "Option '--format' requires an argument."
                    return $?
                }
                requested_format="${2:-}"
                case "$requested_format" in
                    text|json)
                        ;;
                    *)
                        base_gh_branch_stale_format_error "$output_format" "Unsupported branch stale format '$requested_format'. Expected text or json."
                        return $?
                        ;;
                esac
                parser_args+=("--format=$requested_format")
                if (($# >= 2)); then
                    shift 2
                else
                    shift
                fi
                continue
                ;;
            -h|--help)
                base_gh_branch_leaf_usage stale
                return 0
                ;;
            *)
                base_gh_branch_stale_format_error "$output_format" "Unknown option '$1'."
                return $?
                ;;
        esac
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_branch_stale_format_error "$output_format" "Could not parse branch stale arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_branch_stale_format_error "$output_format" "Unknown option '${positionals[0]}'."
        return $?
    fi

    if [[ -n "${parsed_options[days]+set}" ]]; then
        days="${parsed_options[days]}"
    fi
    if [[ -n "${parsed_options[format]+set}" ]]; then
        output_format="${parsed_options[format]}"
    fi

    [[ "$days" =~ ^[0-9]+$ ]] || {
        base_gh_branch_stale_format_error "$output_format" "--days must be a positive integer."
        return $?
    }
    days="$(base_inspection_json_decimal "$days")"
    base_inspection_json_decimal_fits_bash_integer "$days" || {
        base_gh_branch_stale_format_error "$output_format" "--days exceeds the supported integer range."
        return $?
    }
    if ! base_gh_require_git_repo; then
        if [[ "$output_format" == "json" ]]; then
            base_inspection_json_emit_error \
                "gh branch stale" environment_error \
                "Current directory is not inside a Git worktree." \
                '{"operation":"git_repository_check"}'
        fi
        return 1
    fi

    refs_output="$(git for-each-ref --format='%(committerdate:unix) %(refname)' refs/heads refs/remotes/origin)"
    status=$?
    if ((status != 0)); then
        if [[ "$output_format" == "json" ]]; then
            base_inspection_json_emit_error \
                "gh branch stale" upstream_error \
                "Git reference inspection failed." \
                '{"operation":"git_for_each_ref"}'
        else
            base_gh_error "Git reference inspection failed."
        fi
        return "$status"
    fi

    printf -v now '%(%s)T' -1
    [[ "$output_format" == "json" ]] || printf 'age_days\tlast_commit\tbranch\n'
    while read -r timestamp ref; do
        [[ -n "$timestamp" && -n "$ref" ]] || continue
        [[ "$ref" != refs/remotes/origin/HEAD ]] || continue
        age=$(((now - timestamp) / 86400))
        if ((age >= days)); then
            name="${ref#refs/heads/}"
            name="${name#refs/remotes/}"
            if [[ "$output_format" == "json" ]]; then
                if [[ "$ref" == refs/remotes/* ]]; then
                    scope=remote
                else
                    scope=local
                fi
                name_json="$(base_inspection_json_string "$name")"
                last_commit_json="$(base_inspection_json_string "$(base_gh_format_unix_date "$timestamp")")"
                printf -v ref \
                    '{"name":%s,"scope":"%s","age_days":%d,"last_commit":%s,"last_commit_unix":%d}' \
                    "$name_json" "$scope" "$age" "$last_commit_json" "$timestamp"
                branches_json+=("$ref")
            else
                printf '%s\t%s\t%s\n' "$age" "$(base_gh_format_unix_date "$timestamp")" "$name"
            fi
        fi
    done <<<"$refs_output"

    if [[ "$output_format" == "json" ]]; then
        ((${#branches_json[@]})) && envelope_status=warn
        branches_joined="$(IFS=,; printf '%s' "${branches_json[*]}")"
        printf -v data_json \
            '{"days":%d,"inspected_at_unix":%d,"branches":[%s]}' \
            "$days" "$now" "$branches_joined"
        base_inspection_json_envelope "gh branch stale" "$envelope_status" "$data_json" null
    fi
}

base_gh_branch_stale_format_error() {
    local output_format="$1"
    local message="$2"

    if [[ "$output_format" == "json" ]]; then
        base_inspection_json_emit_error "gh branch stale" usage_error "$message" '{}'
        return 2
    fi
    base_gh_usage_error base_gh_branch_usage "$message"
}

base_gh_validate_prune_mode() {
    local usage_function="$1"
    local dry_run_requested="$2"
    local yes_requested="$3"

    if ((dry_run_requested && yes_requested)); then
        base_gh_usage_error "$usage_function" \
            "Options '--dry-run' and '--yes' cannot be used together; choose either '--dry-run' (preview) or '--yes' (apply)."
        return $?
    fi
    return 0
}

base_gh_format_unix_date() {
    local timestamp="$1"
    local formatted

    if printf -v formatted '%(%Y-%m-%d)T' "$timestamp" 2>/dev/null; then
        printf '%s\n' "$formatted"
        return 0
    fi
    printf 'unknown\n'
}

base_gh_closed_age_days() {
    local closed_unix="$1"
    local now age

    [[ "$closed_unix" =~ ^[0-9]+$ ]] || {
        printf 'unknown\n'
        return 0
    }
    printf -v now '%(%s)T' -1
    age=$(((now - closed_unix) / 86400))
    ((age < 0)) && age=0
    printf '%s\n' "$age"
}

# Prune reports use caller-local arrays. Recording is presentation only: each
# existing decision records one outcome, without moving checks or operations.
base_gh_prune_record() {
    prune_keys+=("$1")
    prune_rows+=("$2")
}

base_gh_prune_attributes() {
    local state="$1" numbers="$2" closed_at="$3" closed_unix="$4" age
    [[ "$state" == open || "$state" == closed_unmerged ]] || return 0
    [[ -z "$numbers" ]] || printf 'PR #%s' "$numbers"
    if [[ "$state" == closed_unmerged && -n "$closed_at" ]]; then
        [[ -z "$numbers" ]] || printf '; '
        printf 'closed %s' "${closed_at%%T*}"
        if [[ "$closed_unix" =~ ^[0-9]+$ && "$closed_unix" != 0 ]]; then
            age="$(base_gh_closed_age_days "$closed_unix")"
            printf '; %s days ago' "$age"
        fi
    fi
}

base_gh_prune_branch_row() {
    local branch="$1" domain="$2" attributes="$3"
    [[ "$domain" != github ]] || attributes="GitHub${attributes:+; $attributes}"
    printf 'refs/heads/%s' "$branch"
    [[ -z "$attributes" ]] || printf ' (%s)' "$attributes"
}

base_gh_prune_render() {
    local domain="$1" dry_run="$2" complete_inventory="${3:-1}" key index count label
    local removed=0 retained=0 partial=0 failed=0 remove_verb retain_verb
    for key in "${prune_keys[@]}"; do
        case "$key" in
            remove|remove_closed|tracking_push|tracking_prune) removed=$((removed + 1)) ;;
            partial) partial=$((partial + 1)) ;;
            verification|metadata|path|delete_failed|remote_failed|worktree_failed) failed=$((failed + 1)) ;;
            *) retained=$((retained + 1)) ;;
        esac
    done
    remove_verb=Deleted
    retain_verb=Retained
    if ((dry_run)); then remove_verb='Would delete'; retain_verb='Would retain'; fi
    if [[ "$domain" == worktree ]]; then
        remove_verb='Removed completely'
        ((dry_run)) && remove_verb='Would remove worktree'
    elif [[ "$domain" == tracking ]]; then
        remove_verb='Removed locally'
        ((dry_run)) && remove_verb='Would remove locally'
    fi
    if ((complete_inventory)); then
        printf 'Inspected: %s | %s: %s | %s: %s | Partial: %s | Failed: %s\n' \
            "${#prune_keys[@]}" "$remove_verb" "$removed" "$retain_verb" "$retained" "$partial" "$failed"
    else
        printf 'Operation failed; item totals unavailable\n'
    fi
    for key in remove remove_closed tracking_push tracking_prune partial current dirty open closed_unmerged no_pr attached upstream tracking_live verification metadata path delete_failed remote_failed worktree_failed; do
        count=0
        for index in "${!prune_keys[@]}"; do
            [[ "${prune_keys[index]}" != "$key" ]] || count=$((count + 1))
        done
        ((count > 0)) || continue
        case "$key" in
            remove|remove_closed)
                label=Deleted
                ((dry_run)) && label='Would delete'
                if [[ "$domain" == worktree ]]; then
                    label='Removed worktree and local branch'
                    ((dry_run)) && label='Would remove worktree; local branch deletion conditional on apply checks'
                fi
                [[ "$key" != remove_closed ]] || label+=' — closed-unmerged selected'
                ;;
            tracking_push)
                label='Removed with GitHub branch deletion'
                ((dry_run)) && label='Would remove with GitHub branch deletion — conditional on successful push'
                ;;
            tracking_prune)
                label='Pruned locally — no longer on origin'
                ((dry_run)) && label='Would prune locally — no longer on origin'
                ;;
            partial) label='Partial — worktree removed, local branch retained' ;;
            current) label="$retain_verb — current/default" ;;
            dirty) label="$retain_verb — dirty" ;;
            open) label="$retain_verb — open PR" ;;
            closed_unmerged) label="$retain_verb — closed-unmerged" ;;
            no_pr) label="$retain_verb — no PR uses this exact source-branch name" ;;
            attached) label="$retain_verb — attached worktree" ;;
            upstream) label="$retain_verb — not fully merged to upstream" ;;
            tracking_live) label="$retain_verb — still on origin" ;;
            verification) label='Failed — verification unavailable; preserved' ;;
            metadata) label='Failed — invalid linked metadata; preserved' ;;
            path) label='Failed — unable to inspect worktree path; preserved' ;;
            delete_failed) label='Failed — local branch deletion failed; preserved' ;;
            remote_failed) label='Failed — git push origin --delete failed; preserved' ;;
            worktree_failed) label='Failed — git worktree remove failed; preserved' ;;
        esac
        printf '%s [%s]:\n' "$label" "$count"
        for index in "${!prune_keys[@]}"; do
            [[ "${prune_keys[index]}" != "$key" ]] || printf '  %s\n' "${prune_rows[index]}"
        done
        if [[ "$key" == metadata ]]; then
            printf '  remediation: inspect the path, then run git worktree prune for stale metadata; path and branch retained\n'
        fi
    done
}

base_gh_prune_phase_start() {
    local phase="$1" clock_var="$2"
    printf -v "$clock_var" '%(%s)T' -1
    printf '%s...\n' "$phase" >&2
}

base_gh_prune_phase_end() {
    local phase="$1" started="$2" status="$3" ended elapsed
    printf -v ended '%(%s)T' -1
    elapsed=$((ended - started))
    ((elapsed >= 0)) || elapsed=0
    if ((status)); then
        printf '%s failed (%ss).\n' "$phase" "$elapsed" >&2
    else
        printf '%s (%ss).\n' "$phase" "$elapsed" >&2
    fi
}

base_gh_prune_result() {
    local dry_run="$1" status="$2" started="$3" reported_failure="${4:-0}" ended elapsed
    ((status == 0)) || reported_failure=1
    if ((reported_failure)); then printf 'Command result: failed (exit %s)\n' "$status"
    else printf 'Command result: success (exit 0)\n'; fi
    if ((dry_run)); then
        if ((reported_failure)); then printf 'Resolve the reported failures and rerun before using --yes.\n'
        else printf 'Run with --yes to apply these changes.\n'; fi
    fi
    printf -v ended '%(%s)T' -1
    elapsed=$((ended - started))
    ((elapsed >= 0)) || elapsed=0
    printf 'Total elapsed wall time: %ss.\n' "$elapsed" >&2
}

base_gh_worktree_path_for_branch() {
    local branch="$1"

    base_git_worktree_path_for_branch "$branch"
}

base_gh_branch_upstream() {
    local branch="$1"

    base_git_branch_upstream . "$branch"
}

base_gh_branch_merged_to_ref() {
    local branch="$1"
    local ref="$2"

    base_git_branch_merged_to_ref . "$branch" "$ref"
}

base_gh_prune_github_ready() {
    local gh_path

    if [[ -z "${_base_gh_prune_github_ready+x}" ]]; then
        if base_std_command_path gh_path gh && [[ -n "$gh_path" ]]; then
            _base_gh_prune_github_ready=1
        else
            _base_gh_prune_github_ready=0
        fi
    fi
    [[ "$_base_gh_prune_github_ready" == 1 ]]
}

base_gh_branch_pr_state_cache_reset() {
    BASE_GH_BRANCH_PR_STATE_CACHE=()
    BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=0
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
}

base_gh_branch_github_pr_state_load() {
    local result status branch pr_state pr_number closed_at closed_unix merged_at
    local current_state current_numbers phase_started
    local -A state_by_branch=() numbers_by_branch=() closed_at_by_branch=() closed_unix_by_branch=()

    if ((BASE_GH_BRANCH_PR_STATE_CACHE_LOADED)); then
        return "$BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS"
    fi
    BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=1

    if ! base_gh_prune_github_ready; then
        base_gh_error "GitHub merge verification requires the GitHub CLI 'gh' on PATH."
        BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=2
        return 2
    fi

    # `gh pr list --json` uses GitHub's GraphQL API and costs one query per
    # branch. Fetch all pull requests through the paginated REST API so a large
    # repository cannot exhaust the GraphQL budget during a prune scan. Keep
    # `--jq` on the paginated request and aggregate pages here because some gh
    # versions reject combining `--slurp` with `--jq`.
    base_gh_prune_phase_start "Loading GitHub PR state" phase_started
    result="$(base_cli_gh_run api 'repos/{owner}/{repo}/pulls' \
        --method GET \
        --paginate \
        --raw-field state=all \
        --raw-field per_page=100 \
        --jq '
            .[]
            | select(.head.ref != null)
            | [
                .head.ref,
                .state,
                (.number | tostring),
                (.closed_at // "-"),
                (if .closed_at == null then 0 else (.closed_at | fromdateiso8601) end),
                (.merged_at // "-")
            ]
            | @tsv')"
    status=$?
    if ((status != 0)); then
        base_gh_prune_phase_end "GitHub PR state load" "$phase_started" "$status"
        BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=2
        return 2
    fi

    while IFS=$'\t' read -r branch pr_state pr_number closed_at closed_unix merged_at; do
        [[ -n "$branch" ]] || continue
        if [[ "$pr_state" != open && "$pr_state" != closed ]]; then
            base_gh_error "GitHub PR state verification returned an invalid state for branch '$branch'."
            base_gh_prune_phase_end "GitHub PR state load" "$phase_started" 2
            BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=2
            return 2
        fi

        current_state="${state_by_branch[$branch]-}"
        current_numbers="${numbers_by_branch[$branch]-}"
        case "$pr_state:$merged_at:$current_state" in
            open:*:*)
                if [[ "$current_state" == open ]]; then
                    current_numbers+="${current_numbers:+,}$pr_number"
                else
                    current_state=open
                    current_numbers="$pr_number"
                fi
                state_by_branch["$branch"]="$current_state"
                numbers_by_branch["$branch"]="$current_numbers"
                ;;
            closed:-:open|closed:-:merged)
                ;;
            closed:-:closed_unmerged)
                current_numbers+="${current_numbers:+,}$pr_number"
                numbers_by_branch["$branch"]="$current_numbers"
                if ((closed_unix > ${closed_unix_by_branch[$branch]:-0})); then
                    closed_at_by_branch["$branch"]="$closed_at"
                    closed_unix_by_branch["$branch"]="$closed_unix"
                fi
                ;;
            closed:-:*)
                current_state=closed_unmerged
                state_by_branch["$branch"]="$current_state"
                numbers_by_branch["$branch"]="$pr_number"
                closed_at_by_branch["$branch"]="$closed_at"
                closed_unix_by_branch["$branch"]="$closed_unix"
                ;;
            closed:*:open)
                ;;
            closed:*:merged)
                current_numbers+="${current_numbers:+,}$pr_number"
                numbers_by_branch["$branch"]="$current_numbers"
                ;;
            closed:*:closed_unmerged)
                current_state=merged
                state_by_branch["$branch"]="$current_state"
                numbers_by_branch["$branch"]="$pr_number"
                closed_at_by_branch["$branch"]=""
                closed_unix_by_branch["$branch"]=0
                ;;
            closed:*:*)
                current_state=merged
                state_by_branch["$branch"]="$current_state"
                numbers_by_branch["$branch"]="$pr_number"
                ;;
        esac
    done <<< "$result"

    for branch in "${!state_by_branch[@]}"; do
        BASE_GH_BRANCH_PR_STATE_CACHE["$branch"]="${state_by_branch[$branch]}"$'\t'"${numbers_by_branch[$branch]}"$'\t'"${closed_at_by_branch[$branch]:--}"$'\t'"${closed_unix_by_branch[$branch]:-0}"
    done

    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
    base_gh_prune_phase_end "GitHub PR state loaded" "$phase_started" 0
    return 0
}

base_gh_branch_github_pr_state() {
    local branch="$1"
    local output_var="${2:-}"
    local state_result

    if [[ ${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]+cached} ]]; then
        state_result="${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]}"
        if [[ -n "$output_var" ]]; then
            printf -v "$output_var" '%s' "$state_result"
        else
            printf '%s\n' "$state_result"
        fi
        return 0
    fi

    base_gh_branch_github_pr_state_load || return $?
    if [[ ${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]+cached} ]]; then
        state_result="${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]}"
        if [[ -n "$output_var" ]]; then
            printf -v "$output_var" '%s' "$state_result"
        else
            printf '%s\n' "$state_result"
        fi
        return 0
    fi

    state_result=$'no_pr\t-\t-\t0'
    BASE_GH_BRANCH_PR_STATE_CACHE["$branch"]="$state_result"
    if [[ -n "$output_var" ]]; then
        printf -v "$output_var" '%s' "$state_result"
    else
        printf '%s\n' "$state_result"
    fi
}

base_gh_branch_github_merged() {
    local branch="$1"
    local result state pr_numbers closed_at closed_unix

    base_gh_branch_github_pr_state "$branch" result || return $?
    IFS=$'\t' read -r state pr_numbers closed_at closed_unix <<< "$result"
    [[ "$state" == merged ]]
}

base_gh_branch_cleanup_state() {
    local branch="$1"
    local default_branch="$2"
    local state_var="$3"
    local merge_source_var="$4"
    local pr_numbers_var="$5"
    local closed_at_var="$6"
    local closed_unix_var="$7"
    local result resolved_state resolved_pr_numbers resolved_closed_at resolved_closed_unix

    if base_gh_branch_merged_to_ref "$branch" "$default_branch"; then
        printf -v "$state_var" '%s' merged
        printf -v "$merge_source_var" '%s' git
        printf -v "$pr_numbers_var" '%s' ''
        printf -v "$closed_at_var" '%s' ''
        printf -v "$closed_unix_var" '%s' 0
        return 0
    fi

    base_gh_branch_github_pr_state "$branch" result || return $?
    IFS=$'\t' read -r resolved_state resolved_pr_numbers resolved_closed_at resolved_closed_unix <<< "$result"
    [[ "$resolved_pr_numbers" == - ]] && resolved_pr_numbers=""
    [[ "$resolved_closed_at" == - ]] && resolved_closed_at=""
    printf -v "$state_var" '%s' "$resolved_state"
    printf -v "$merge_source_var" '%s' "$([[ "$resolved_state" == merged ]] && printf github || printf '')"
    printf -v "$pr_numbers_var" '%s' "$resolved_pr_numbers"
    printf -v "$closed_at_var" '%s' "$resolved_closed_at"
    printf -v "$closed_unix_var" '%s' "$resolved_closed_unix"
    [[ "$resolved_state" == merged ]]
}

base_gh_branch_cleanup_merged() {
    local branch="$1"
    local default_branch="$2"
    local merge_source_var="${3:-}"
    local state resolved_source pr_numbers closed_at closed_unix rc

    if base_gh_branch_cleanup_state "$branch" "$default_branch" state resolved_source pr_numbers closed_at closed_unix; then
        [[ -z "$merge_source_var" ]] || printf -v "$merge_source_var" '%s' "$resolved_source"
        return 0
    fi
    rc=$?
    if ((rc == 2)); then
        [[ -z "$merge_source_var" ]] || printf -v "$merge_source_var" '%s' unknown
        return 2
    fi
    return 1
}

base_gh_branch_delete() {
    local branch="$1"
    local merge_source="$2"

    if [[ "$merge_source" == github || "$merge_source" == closed_unmerged ]]; then
        git branch -D "$branch" >/dev/null 2>&1
    else
        git branch -d "$branch" >/dev/null 2>&1
    fi
}

base_gh_list_remote_branches() {
    base_git_list_remote_branches .
}

base_gh_branch_delete_remote() {
    local branch="$1"

    local phase_started status=0
    base_gh_prune_phase_start "git push origin --delete $branch" phase_started
    git push origin --delete "$branch" >/dev/null || status=$?
    base_gh_prune_phase_end "git push origin --delete $branch" "$phase_started" "$status"
    return "$status"
}

base_gh_branch_prune_local() {
    local dry_run="$1" default_branch="$2" include_closed_unmerged="${3:-0}"
    local branch current_branch merge_source merge_status worktree_path upstream attributes row
    local state pr_numbers closed_at closed_unix key failed=0 skipped_worktree=0 branches inventory_status=0
    local -a prune_keys=() prune_rows=()

    current_branch="$(git branch --show-current)"
    printf 'Local branches — scope: refs/heads/*\n'
    branches="$(git branch --format='%(refname:short)')" || inventory_status=$?
    # Preserve processing of any emitted items and the former process-substitution
    # exit semantics; only the report distinguishes an incomplete inventory.
    ((inventory_status == 0)) || reported_failure=1
    while read -r branch; do
        branch="${branch#\* }"
        branch="${branch## }"
        [[ -n "$branch" ]] || continue
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            base_gh_prune_record current "refs/heads/$branch"
            continue
        fi
        merge_source=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix; then
            merge_status=0
        else
            merge_status=$?
        fi
        if ((merge_status == 1)); then
            if [[ "$state" == closed_unmerged && "$include_closed_unmerged" == 1 ]]; then
                merge_source=closed_unmerged
                merge_status=0
            else
                attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
                base_gh_prune_record "$state" "$(base_gh_prune_branch_row "$branch" local "$attributes")"
                continue
            fi
        fi
        if ((merge_status != 0)); then
            base_gh_prune_record verification "refs/heads/$branch"
            failed=$((failed + 1))
            continue
        fi
        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        worktree_path="$(base_gh_worktree_path_for_branch "$branch" || true)"
        if [[ -n "$worktree_path" ]]; then
            base_gh_prune_record attached "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }worktree: $worktree_path")"
            skipped_worktree=$((skipped_worktree + 1))
            continue
        fi
        upstream="$(base_gh_branch_upstream "$branch")"
        if [[ "$merge_source" != github && "$merge_source" != closed_unmerged && -n "$upstream" ]] && ! base_gh_branch_merged_to_ref "$branch" "$upstream"; then
            base_gh_prune_record upstream "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }upstream: $upstream")"
            continue
        fi
        key=remove
        [[ "$merge_source" != closed_unmerged ]] || key=remove_closed
        row="$(base_gh_prune_branch_row "$branch" local "$attributes")"
        if ((dry_run)); then
            base_gh_prune_record "$key" "$row"
        elif base_gh_branch_delete "$branch" "$merge_source"; then
            base_gh_prune_record "$key" "$row"
        else
            base_gh_prune_record delete_failed "$row"
            failed=$((failed + 1))
        fi
    done <<< "$branches"
    base_gh_prune_render local "$dry_run" "$((inventory_status == 0))"
    printf 'Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.\n'
    if ((skipped_worktree > 0)); then
        # shellcheck disable=SC2016 # Render literal command examples.
        printf 'Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.\n'
    fi
    ((failed == 0))
}

base_gh_branch_prune_github_branches() {
    local dry_run="$1" default_branch="$2" include_closed_unmerged="${3:-0}"
    local branch current_branch merge_source merge_status worktree_path remote_branches result attributes row key phase_started
    local state pr_numbers closed_at closed_unix failed=0
    local -a prune_keys=() prune_rows=()

    printf '\nGitHub branches — scope: live origin refs/heads/*\n'
    if ! base_gh_prune_github_ready; then
        base_gh_error "GitHub merge verification requires the GitHub CLI 'gh' on PATH."
        printf 'Operation failed; item totals unavailable\n'
        return 1
    fi
    current_branch="$(git branch --show-current)"
    base_gh_prune_phase_start 'git ls-remote --heads origin' phase_started
    remote_branches="$(base_gh_list_remote_branches)" || {
        base_gh_prune_phase_end 'git ls-remote --heads origin' "$phase_started" 1
        base_gh_error "Unable to list remote branches from origin."
        printf 'Operation failed; item totals unavailable\n'
        return 1
    }
    base_gh_prune_phase_end 'git ls-remote --heads origin' "$phase_started" 0
    while read -r branch; do
        [[ -n "$branch" ]] || continue
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            base_gh_prune_record current "refs/heads/$branch (GitHub)"
            continue
        fi
        merge_source=""
        if base_gh_branch_github_pr_state "$branch" result; then
            merge_status=0
            IFS=$'\t' read -r state pr_numbers closed_at closed_unix <<< "$result"
            [[ "$pr_numbers" == - ]] && pr_numbers=""
            [[ "$closed_at" == - ]] && closed_at=""
            if [[ "$state" != merged ]]; then
                if [[ "$state" == closed_unmerged && "$include_closed_unmerged" == 1 ]]; then
                    merge_source=closed_unmerged
                else
                    attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
                    base_gh_prune_record "$state" "$(base_gh_prune_branch_row "$branch" github "$attributes")"
                    continue
                fi
            else
                merge_source=github
            fi
        else
            merge_status=$?
        fi
        if ((merge_status != 0)); then
            base_gh_prune_record verification "refs/heads/$branch (GitHub)"
            failed=$((failed + 1))
            continue
        fi
        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        worktree_path="$(base_gh_worktree_path_for_branch "$branch" || true)"
        if [[ -n "$worktree_path" ]]; then
            base_gh_prune_record attached "$(base_gh_prune_branch_row "$branch" github "${attributes:+$attributes; }worktree: $worktree_path")"
            continue
        fi
        key=remove
        [[ "$merge_source" != closed_unmerged ]] || key=remove_closed
        row="$(base_gh_prune_branch_row "$branch" github "$attributes")"
        if ((dry_run)); then
            base_gh_prune_record "$key" "$row"
            tracking_planned_pushes["refs/remotes/origin/$branch"]=1
        elif base_gh_branch_delete_remote "$branch"; then
            base_gh_prune_record "$key" "$row"
        else
            base_gh_prune_record remote_failed "$row"
            failed=$((failed + 1))
        fi
    done <<< "$remote_branches"
    base_gh_prune_render github "$dry_run"
    ((failed == 0))
}

# Freeze direct refs and symbolic aliases before any push. These local reads do
# not influence eligibility or acquire remote metadata.
base_gh_prune_tracking_baseline() {
    local inventory ref target head_seen=0
    inventory="$(git for-each-ref --format='%(refname)%09%(symref)' refs/remotes/origin)" || return 1
    while IFS=$'\t' read -r ref target; do
        [[ -n "$ref" ]] || continue
        [[ "$ref" != refs/remotes/origin/HEAD ]] || head_seen=1
        if [[ -n "$target" ]]; then tracking_aliases+=("$ref -> $target")
        else tracking_refs+=("$ref"); fi
    done <<< "$inventory"
    # for-each-ref omits a dangling symbolic HEAD. It is still a registered
    # alias and must be listed without following or inspecting its target.
    if ((head_seen == 0)) && target="$(git symbolic-ref -q refs/remotes/origin/HEAD)"; then
        tracking_aliases+=("refs/remotes/origin/HEAD -> $target")
    fi
}

base_gh_branch_prune_remote_tracking_refs() {
    local dry_run="$1" output line ref phase_started status=0 key
    local -A would_prune=()
    local -a prune_keys=() prune_rows=()

    printf '\nLocal tracking refs — scope: refs/remotes/origin/*\n'
    base_gh_prune_phase_start "git remote prune origin$([[ "$dry_run" == 1 ]] && printf ' --dry-run')" phase_started
    if ((dry_run)); then
        output="$(git remote prune origin --dry-run 2>&1)" || status=$?
    else
        output="$(git remote prune origin 2>&1)" || status=$?
    fi
    [[ -z "$output" ]] || printf '%s\n' "$output" >&2
    base_gh_prune_phase_end 'git remote prune origin' "$phase_started" "$status"
    if ((status)); then
        base_gh_error "git remote prune origin$([[ "$dry_run" == 1 ]] && printf ' --dry-run') failed."
    fi
    if ((tracking_inventory_status)); then
        printf 'Operation failed; item totals unavailable\n'
        return "$status"
    fi
    while IFS= read -r line; do
        case "$line" in
            *'[would prune]'*) ref="${line##*] }"; would_prune["refs/remotes/$ref"]=1 ;;
        esac
    done <<< "$output"
    printf 'Baseline refs: %s | Inspected direct refs: %s | Excluded symbolic aliases: %s\n' \
        "$((${#tracking_refs[@]} + ${#tracking_aliases[@]}))" "${#tracking_refs[@]}" "${#tracking_aliases[@]}"
    for ref in "${tracking_refs[@]}"; do
        key=tracking_live
        if ((dry_run)); then
            if [[ ${tracking_planned_pushes[$ref]+planned} ]]; then key=tracking_push
            elif [[ ${would_prune[$ref]+stale} ]]; then key=tracking_prune
            elif ((status)); then key=verification; fi
        elif [[ ! ${tracking_after_push[$ref]+present} ]]; then
            key=tracking_push
        elif ! git show-ref --verify --quiet "$ref"; then
            key=tracking_prune
        elif ((status)); then
            key=verification
        fi
        base_gh_prune_record "$key" "$ref"
    done
    base_gh_prune_render tracking "$dry_run"
    if ((${#tracking_aliases[@]})); then
        printf 'Excluded — symbolic alias; not an inspected outcome [%s]:\n' "${#tracking_aliases[@]}"
        printf '  %s\n' "${tracking_aliases[@]}"
    fi
    printf 'Tracking-ref removal does not itself delete a GitHub branch.\n'
    return "$status"
}

base_gh_branch_prune() {
    local dry_run=1 remote=0 include_closed_unmerged=0 default_branch status=0
    local dry_run_requested=0 yes_requested=0 started ref tracking_inventory_status=0 reported_failure=0
    local -a tracking_refs=() tracking_aliases=()
    local -A tracking_after_push=() tracking_planned_pushes=()
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "dry_run|flag|--dry-run"
        "yes|flag|--yes"
        "remote|flag|--remote"
        "closed_unmerged|flag|--closed-unmerged"
    )
    local -A parsed_options=()

    base_gh_branch_pr_state_cache_reset
    while (($#)); do
        case "$1" in
            --dry-run)
                parser_args+=("$1")
                ;;
            --yes)
                parser_args+=("$1")
                ;;
            --remote)
                parser_args+=("$1")
                ;;
            --closed-unmerged)
                parser_args+=("$1")
                ;;
            -h|--help)
                base_gh_branch_leaf_usage prune
                return 0
                ;;
            *)
                base_gh_usage_error base_gh_branch_usage "Unknown option '$1'."
                return $?
                ;;
        esac
        shift
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_usage_error base_gh_branch_usage "Could not parse branch prune arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_usage_error base_gh_branch_usage "Unknown option '${positionals[0]}'."
        return $?
    fi

    dry_run_requested="${parsed_options[dry_run]:-0}"
    yes_requested="${parsed_options[yes]:-0}"
    remote="${parsed_options[remote]:-0}"
    include_closed_unmerged="${parsed_options[closed_unmerged]:-0}"

    base_gh_validate_prune_mode base_gh_branch_usage "$dry_run_requested" "$yes_requested" || return $?
    ((yes_requested)) && dry_run=0

    base_gh_require_git_repo || return 1
    default_branch="$(base_gh_default_branch)"
    printf -v started '%(%s)T' -1
    printf 'Mode: %s\nDefault branch: %s\n\n' "$([[ "$dry_run" == 1 ]] && printf PREVIEW || printf APPLY)" "$default_branch"
    if ((remote)); then
        base_gh_prune_tracking_baseline || { tracking_inventory_status=$?; reported_failure=1; }
    fi
    base_gh_branch_prune_local "$dry_run" "$default_branch" "$include_closed_unmerged" || status=$?
    if ((remote)); then
        base_gh_branch_prune_github_branches "$dry_run" "$default_branch" "$include_closed_unmerged" || status=$?
        for ref in "${tracking_refs[@]}"; do
            if git show-ref --verify --quiet "$ref"; then tracking_after_push["$ref"]=1; fi
        done
        base_gh_branch_prune_remote_tracking_refs "$dry_run" || status=$?
    fi
    base_gh_prune_result "$dry_run" "$status" "$started" "$reported_failure"
    return "$status"
}

base_gh_resolve_physical_path() {
    local path="$1"
    (cd "$path" && pwd -P)
}

base_gh_normalize_absolute_path() {
    local path="$1"
    local component
    local -a components=() normalized=()

    [[ "$path" == /* ]] || return 1
    local IFS='/'
    read -r -a components <<< "$path"
    for component in "${components[@]}"; do
        case "$component" in
            ''|.)
                ;;
            ..)
                if ((${#normalized[@]} > 0)); then
                    normalized=("${normalized[@]:0:${#normalized[@]}-1}")
                fi
                ;;
            *)
                normalized+=("$component")
                ;;
        esac
    done

    if ((${#normalized[@]} == 0)); then
        printf '/\n'
    else
        (IFS=/; printf '/%s\n' "${normalized[*]}")
    fi
}

base_gh_resolve_path_for_creation() {
    local path="$1"
    local candidate suffix physical_candidate

    [[ -n "$path" ]] || return 1
    if [[ "$path" != /* ]]; then
        path="$PWD/$path"
    fi

    candidate="$path"
    suffix=""
    while [[ ! -e "$candidate" ]]; do
        [[ "$candidate" != "/" ]] || return 1
        suffix="/$(basename "$candidate")$suffix"
        candidate="$(dirname "$candidate")"
    done
    [[ -d "$candidate" ]] || return 1

    physical_candidate="$(cd "$candidate" && pwd -P)" || return 1
    base_gh_normalize_absolute_path "$physical_candidate$suffix"
}

base_gh_path_is_within_physical_root() {
    local path="$1"
    local root="$2"
    local candidate

    candidate="$path"
    while [[ ! -e "$candidate" ]]; do
        [[ "$candidate" != "/" ]] || return 1
        candidate="$(dirname "$candidate")" || return 1
    done
    [[ -d "$candidate" ]] || return 1
    candidate="$(cd "$candidate" && pwd -P)" || return 1

    while :; do
        [[ "$candidate" -ef "$root" ]] && return 0
        [[ "$candidate" == "/" ]] && return 1
        candidate="$(cd "$candidate/.." && pwd -P)" || return 1
    done
}

base_gh_validate_worktree_root() {
    local requested="$1"
    local label="${2:-worktree root}"
    local repo_root resolved_root

    repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
        base_gh_error "Unable to resolve the repository root before validating $label."
        return 1
    }
    repo_root="$(base_gh_resolve_physical_path "$repo_root")" || {
        base_gh_error "Unable to resolve the physical repository root before validating $label."
        return 1
    }
    resolved_root="$(base_gh_resolve_path_for_creation "$requested")" || {
        base_gh_error "Unable to resolve $label '$requested'."
        return 1
    }

    if base_gh_path_is_within_physical_root "$resolved_root" "$repo_root"; then
        base_gh_error "Refusing $label '$requested': it resolves inside repository root '$repo_root'. Use a peer directory outside the repository."
        return 1
    fi

    printf '%s\n' "$resolved_root"
}

base_gh_list_worktree_branches() {
    base_git_list_worktree_branches .
}

base_gh_worktree_dirty() {
    local path="$1"
    [[ -n "$(git -C "$path" status --porcelain --ignore-submodules=none)" ]]
}

base_gh_worktree_is_valid() {
    local path="$1"

    [[ -f "$path/.git" ]] || return 1
    git -C "$path" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

base_gh_worktree_prune_delete_branch() {
    local branch="$1"
    local merge_source="$2"
    local upstream

    upstream="$(base_gh_branch_upstream "$branch")"
    if [[ "$merge_source" != github && "$merge_source" != closed_unmerged && -n "$upstream" ]] && ! base_gh_branch_merged_to_ref "$branch" "$upstream"; then
        branch_refusal="not fully merged to upstream"
        return 1
    fi

    if base_gh_branch_delete "$branch" "$merge_source"; then
        return 0
    else
        branch_refusal="git branch -d refused"
        return 1
    fi
}

base_gh_worktree_prune() {
    local dry_run=1 default_branch current_worktree
    local path branch merge_source merge_status physical_path
    local include_closed_unmerged=0 state pr_numbers closed_at closed_unix attributes row key branch_refusal
    local started evaluation_started status=0 worktree_inventory record registered=0 inventory_status=0 detached_status=0
    local -a prune_keys=() prune_rows=() detached_paths=()
    local failed=0
    local dry_run_requested=0 yes_requested=0
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "dry_run|flag|--dry-run"
        "yes|flag|--yes"
        "closed_unmerged|flag|--closed-unmerged"
    )
    local -A parsed_options=()

    base_gh_branch_pr_state_cache_reset
    while (($#)); do
        case "$1" in
            --dry-run)
                parser_args+=("$1")
                ;;
            --yes)
                parser_args+=("$1")
                ;;
            --closed-unmerged)
                parser_args+=("$1")
                ;;
            --remote)
                base_gh_usage_error base_gh_worktree_usage \
                    "Option '--remote' is only supported by 'basectl gh branch prune'. Run 'basectl gh branch prune --remote' for remote branch cleanup."
                return $?
                ;;
            -h|--help)
                base_gh_worktree_usage
                return 0
                ;;
            *)
                base_gh_usage_error base_gh_worktree_usage "Unknown option '$1'."
                return $?
                ;;
        esac
        shift
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_usage_error base_gh_worktree_usage "Could not parse worktree prune arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_usage_error base_gh_worktree_usage "Unknown option '${positionals[0]}'."
        return $?
    fi

    dry_run_requested="${parsed_options[dry_run]:-0}"
    yes_requested="${parsed_options[yes]:-0}"
    include_closed_unmerged="${parsed_options[closed_unmerged]:-0}"

    base_gh_validate_prune_mode base_gh_worktree_usage "$dry_run_requested" "$yes_requested" || return $?
    ((yes_requested)) && dry_run=0

    base_gh_require_git_repo || return 1
    default_branch="$(base_gh_default_branch)"
    current_worktree="$(base_gh_resolve_physical_path "$(git rev-parse --show-toplevel)")" || return 1

    printf -v started '%(%s)T' -1
    printf 'Mode: %s\nDefault branch: %s\n' "$([[ "$dry_run" == 1 ]] && printf PREVIEW || printf APPLY)" "$default_branch"
    printf 'Worktrees — scope: branch-attached registrations\n'
    base_gh_prune_phase_start 'Evaluating worktrees' evaluation_started
    # Retain the existing attached inventory helper. The additional local read
    # lists excluded detached registrations, without evaluating their eligibility.
    worktree_inventory="$(base_gh_list_worktree_branches)" || inventory_status=$?
    path=""
    while IFS= read -r -d '' record; do
        case "$record" in
            'worktree '*) path="${record#worktree }" ;;
            detached) detached_paths+=("$path") ;;
            'prune-inventory-status '*) detached_status="${record#prune-inventory-status }" ;;
        esac
    done < <(
        git worktree list --porcelain -z
        printf '\0prune-inventory-status %s\0' "$?"
    )

    while IFS=$'\t' read -r path branch; do
        [[ -n "$path" && -n "$branch" ]] || continue
        physical_path="$(base_gh_resolve_physical_path "$path")" || {
            base_gh_prune_record path "$path (refs/heads/$branch)"
            failed=$((failed + 1))
            continue
        }

        if [[ "$physical_path" == "$current_worktree" ]]; then
            base_gh_prune_record current "$path (refs/heads/$branch)"
            continue
        fi
        if [[ "$branch" == "$default_branch" ]]; then
            base_gh_prune_record current "$path (refs/heads/$branch)"
            continue
        fi
        if ! base_gh_worktree_is_valid "$path"; then
            base_gh_prune_record metadata "$path (refs/heads/$branch)"
            failed=$((failed + 1))
            continue
        fi
        if base_gh_worktree_dirty "$path"; then
            base_gh_prune_record dirty "$path (refs/heads/$branch)"
            continue
        fi
        merge_source=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix; then
            merge_status=0
        else
            merge_status=$?
        fi
        if ((merge_status == 1)); then
            if [[ "$state" == closed_unmerged && "$include_closed_unmerged" == 1 ]]; then
                merge_source=closed_unmerged
                merge_status=0
            else
                attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
                base_gh_prune_record "$state" "$path (refs/heads/$branch${attributes:+; $attributes})"
                continue
            fi
        fi
        if ((merge_status != 0)); then
            base_gh_prune_record verification "$path (refs/heads/$branch)"
            failed=$((failed + 1))
            continue
        fi

        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        key=remove
        if [[ "$merge_source" == closed_unmerged ]]; then
            key=remove_closed
            attributes+="${attributes:+; }remote branch retained"
        fi
        row="$path (refs/heads/$branch${attributes:+; $attributes})"
        if ((dry_run)); then
            base_gh_prune_record "$key" "$row"
        elif git worktree remove "$path" >/dev/null 2>&1; then
            branch_refusal=""
            if base_gh_worktree_prune_delete_branch "$branch" "$merge_source"; then
                base_gh_prune_record "$key" "$row"
            else
                base_gh_prune_record partial "${row%)}${branch_refusal:+; $branch_refusal})"
                failed=$((failed + 1))
            fi
        else
            base_gh_prune_record worktree_failed "$row"
            failed=$((failed + 1))
        fi
    done <<< "$worktree_inventory"
    registered=$((${#prune_keys[@]} + ${#detached_paths[@]}))
    if ((inventory_status == 0 && detached_status == 0)); then
        printf 'Registered: %s | Inspected: %s | Excluded detached: %s\n' \
            "$registered" "${#prune_keys[@]}" "${#detached_paths[@]}"
    fi
    base_gh_prune_render worktree "$dry_run" "$((inventory_status == 0 && detached_status == 0))"
    if ((${#detached_paths[@]})); then
        printf 'Excluded — detached; not evaluated for removal [%s]:\n' "${#detached_paths[@]}"
        printf '  %s\n' "${detached_paths[@]}"
    fi
    if ((dry_run)); then
        printf 'Local-branch upstream/delete checks also run on apply; preview does not promise branch deletion.\n'
    fi
    ((failed == 0)) || status=1
    base_gh_prune_phase_end "Evaluating worktrees" "$evaluation_started" "$((status || inventory_status || detached_status))"
    # Inventory helpers previously ran in process substitutions. Preserve their
    # zero exit effect while making the failed operation and preview guidance clear.
    base_gh_prune_result "$dry_run" "$status" "$started" "$((inventory_status || detached_status))"
    return "$status"
}

base_gh_do_branch() {
    local command="${1:-}"
    shift || true

    case "$command" in
        stale) base_gh_branch_stale "$@" ;;
        prune) base_gh_branch_prune "$@" ;;
        -h|--help|help|"") base_gh_branch_usage ;;
        *)
            base_gh_usage_error base_gh_branch_usage "Unknown gh branch command '$command'."
            return $?
            ;;
    esac
}

base_gh_do_worktree() {
    local command="${1:-}"
    shift || true

    case "$command" in
        prune) base_gh_worktree_prune "$@" ;;
        -h|--help|help|"") base_gh_worktree_usage ;;
        *)
            base_gh_usage_error base_gh_worktree_usage "Unknown gh worktree command '$command'."
            return $?
            ;;
    esac
}

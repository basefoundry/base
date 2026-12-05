#!/usr/bin/env bash

[[ -n "${_base_gh_branch_worktree_sourced:-}" ]] && return 0
_base_gh_branch_worktree_sourced=1
readonly _base_gh_branch_worktree_sourced

declare -gA BASE_GH_BRANCH_PR_STATE_CACHE=()
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=0
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
declare -g BASE_GH_BRANCH_PR_REPOSITORY=""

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

base_gh_branch_pr_detail() {
    local state="$1"
    local pr_numbers="$2"
    local closed_at="$3"
    local closed_unix="$4"
    local age

    case "$state" in
        open)
            printf 'open GitHub PR #%s; branch retained' "$pr_numbers"
            ;;
        closed_unmerged)
            age="$(base_gh_closed_age_days "$closed_unix")"
            if [[ -n "$closed_at" ]]; then
                printf 'closed GitHub PR #%s without merge (%s days ago, %s); branch retained' \
                    "$pr_numbers" "$age" "${closed_at%%T*}"
            else
                printf 'closed GitHub PR #%s without merge; branch retained' "$pr_numbers"
            fi
            ;;
        no_pr)
            printf 'no GitHub PR found; branch retained'
            ;;
        *)
            printf 'branch retained'
            ;;
    esac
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
    BASE_GH_BRANCH_PR_REPOSITORY=""
    BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=0
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
}

base_gh_branch_github_pr_state_load() {
    local result status branch pr_state pr_number closed_at closed_unix merged_at
    local head_oid head_repo base_ref merge_oid row repository origin_repository
    local -A seen_prs=()

    if ((BASE_GH_BRANCH_PR_STATE_CACHE_LOADED)); then
        return "$BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS"
    fi
    BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=1
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=2
    base_gh_prune_github_ready || return 2
    repository="$(base_gh_pr_target_repo)" || return 2
    base_gh_infer_repo_from_origin . origin_repository --optional || return 2
    if [[ -n "$origin_repository" && "${origin_repository,,}" != "${repository,,}" ]]; then
        base_gh_error 'GitHub repository context does not match origin; prune verification unavailable.'
        return 2
    fi
    BASE_GH_BRANCH_PR_REPOSITORY="$repository"

    # gh applies this projection to each page. Preserve individual PRs: a
    # merged PR for a name is not authority over every tip with that name.
    result="$(base_cli_gh_run api 'repos/{owner}/{repo}/pulls' \
        --method GET --paginate --raw-field state=all --raw-field per_page=100 \
        --jq '
            if type != "array" then error("invalid pulls response") else .[] end
            | select(.head.ref != null)
            | if (.head.ref | type) != "string" or
                 (.state != "open" and .state != "closed") or
                 (.number | type) != "number"
              then error("invalid PR identity/state") else . end
            | [.head.ref, .state, (.number | tostring), (.closed_at // "-"),
               (if .closed_at == null then 0 else (.closed_at | fromdateiso8601) end),
               (.merged_at // "-"), (.head.sha // "-"),
               (.head.repo.full_name // "-"), (.base.ref // "-"),
               (.merge_commit_sha // "-")]
            | @tsv')"
    status=$?
    ((status == 0)) || return 2
    while IFS= read -r row; do
        [[ -n "$row" ]] || continue
        IFS=$'\t' read -r branch pr_state pr_number closed_at closed_unix merged_at head_oid head_repo base_ref merge_oid <<< "$row"
        if [[ ! "$pr_number" =~ ^[1-9][0-9]*$ ||
              ( "$pr_state" != open && "$pr_state" != closed ) || -z "$merge_oid" ]]; then
            return 2
        fi
        if [[ -n "${seen_prs[$pr_number]+seen}" && "${seen_prs[$pr_number]}" != "$row" ]]; then
            return 2
        fi
        seen_prs["$pr_number"]="$row"
        BASE_GH_BRANCH_PR_STATE_CACHE["$branch"]+="$row"$'\n'
    done <<< "$result"
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
}

# 0 = proved, 1 = not covered, 2 = verification unavailable. Never turn a
# missing object (merge-base exit 128) into an ordinary negative ancestry test.
base_gh_branch_commit_available() {
    [[ "$1" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 2
    git cat-file -e "$1^{commit}" 2>/dev/null || return 2
}

base_gh_branch_tip_ancestor() {
    local status
    base_gh_branch_commit_available "$1" || return 2
    base_gh_branch_commit_available "$2" || return 2
    git merge-base --is-ancestor "$1" "$2" >/dev/null 2>&1
    status=$?
    ((status <= 1)) || return 2
    return "$status"
}

base_gh_branch_merged_head_covered() {
    local head_oid="$1" merge_oid="$2" default_oid="$3" result merge_tree status
    local reason_output="${4:-}"
    [[ -z "$reason_output" ]] || printf -v "$reason_output" '%s' 'PR merge result is not in default-branch history; retained'
    base_gh_branch_commit_available "$head_oid" || return 2
    base_gh_branch_tip_ancestor "$merge_oid" "$default_oid"
    status=$?
    ((status == 0)) || return "$status"
    [[ -z "$reason_output" ]] || printf -v "$reason_output" '%s' 'reported PR head is not covered by its merge result; retained'
    merge_tree="$(git rev-parse "$merge_oid^{tree}" 2>/dev/null)" || return 2
    # This invocation also feature-detects --write-tree. Unsupported Git is an
    # unavailable check, not permission to fall back to head equality.
    result="$(git merge-tree --write-tree "$merge_oid" "$head_oid" 2>/dev/null)"
    status=$?
    ((status <= 1)) || return 2
    ((status == 0)) || return 1
    [[ "$result" == "$merge_tree" ]]
}

base_gh_branch_cleanup_state() {
    local branch="$1" default_branch="$2"
    local state_var="$3" source_var="$4" numbers_var="$5" closed_var="$6" unix_var="$7"
    local tip_var="${8:-}" reason_var="${9:-}" remote_tip="${10:-}" include_closed="${11:-0}"
    local resolved_tip default_oid status ancestry_status
    local pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid ignored_branch
    local open_numbers="" older_numbers="" selected_merge=0 selected_closed=0 latest_closed=0
    local selected_date="" selected_unix=0 latest_date="" latest_unix=0
    local unavailable=0 mismatch_reason="" corroboration_reason identity_reason="" resolved_reason="" record_count=0

    printf -v "$state_var" '%s' no_pr
    printf -v "$source_var" '%s' ''
    printf -v "$numbers_var" '%s' ''
    printf -v "$closed_var" '%s' ''
    printf -v "$unix_var" '%s' 0
    [[ -z "$reason_var" ]] || printf -v "$reason_var" '%s' ''
    resolved_tip="$remote_tip"
    if [[ -z "$resolved_tip" ]]; then
        resolved_tip="$(git rev-parse "refs/heads/$branch^{commit}" 2>/dev/null)" || return 2
    fi
    [[ -z "$tip_var" ]] || printf -v "$tip_var" '%s' "$resolved_tip"
    default_oid="$(git rev-parse "refs/heads/$default_branch^{commit}" 2>/dev/null)" || return 2
    base_gh_branch_tip_ancestor "$resolved_tip" "$default_oid"
    ancestry_status=$?
    ((ancestry_status != 2)) || return 2
    if [[ -z "$remote_tip" ]] && ((ancestry_status == 0)); then
        printf -v "$state_var" '%s' merged
        printf -v "$source_var" '%s' git
        return 0
    fi

    base_gh_branch_github_pr_state_load || return 2
    # A relevant open PR always outranks historical closed records.
    while IFS=$'\t' read -r ignored_branch pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid; do
        [[ -n "$ignored_branch" ]] || continue
        if [[ "${head_repo,,}" != "${BASE_GH_BRANCH_PR_REPOSITORY,,}" ]]; then
            if [[ "$head_repo" == - ]]; then
                identity_reason='null head repository; no eligible same-repository PR; retained'
            else
                identity_reason='fork head repository does not match; no eligible same-repository PR; retained'
            fi
            continue
        fi
        if [[ "$pr_state" == open ]]; then
            open_numbers+="${open_numbers:+,}$pr_number"
        fi
    done <<< "${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]-}"
    if [[ -n "$open_numbers" ]]; then
        printf -v "$state_var" '%s' open
        printf -v "$numbers_var" '%s' "$open_numbers"
        return 1
    fi

    while IFS=$'\t' read -r ignored_branch pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid; do
        [[ -n "$ignored_branch" && "${head_repo,,}" == "${BASE_GH_BRANCH_PR_REPOSITORY,,}" ]] || continue
        record_count=$((record_count + 1))
        if [[ "$pr_state" != closed || "$record_closed_at" == - || ! "$record_closed_unix" =~ ^[0-9]+$ || "$base_ref" == - ]]; then
            unavailable=1
            continue
        fi
        if [[ "$merged_at" != - ]]; then
            older_numbers+="${older_numbers:+,}$pr_number"
            base_gh_branch_merged_head_covered "$head_oid" "$merge_oid" "$default_oid" corroboration_reason
            status=$?
            if ((status == 2)); then
                unavailable=1
                continue
            elif ((status == 1)); then
                mismatch_reason="$corroboration_reason"
                continue
            fi
            base_gh_branch_tip_ancestor "$resolved_tip" "$head_oid"
            status=$?
            if ((status == 2)); then
                unavailable=1
            elif ((status == 0 && pr_number > selected_merge)); then
                selected_merge="$pr_number"
            fi
        else
            if ((pr_number > latest_closed)); then
                latest_closed="$pr_number"
                latest_date="$record_closed_at"
                latest_unix="$record_closed_unix"
            fi
            base_gh_branch_tip_ancestor "$resolved_tip" "$head_oid"
            status=$?
            if ((status == 2)); then
                unavailable=1
            elif ((status == 0 && pr_number > selected_closed)); then
                selected_closed="$pr_number"
                selected_date="$record_closed_at"
                selected_unix="$record_closed_unix"
            fi
        fi
    done <<< "${BASE_GH_BRANCH_PR_STATE_CACHE[$branch]-}"
    ((unavailable == 0)) || return 2
    if ((selected_merge > 0)); then
        printf -v "$state_var" '%s' merged
        printf -v "$source_var" '%s' github
        printf -v "$numbers_var" '%s' "$selected_merge"
        return 0
    fi
    if ((latest_closed > 0)); then
        printf -v "$state_var" '%s' closed_unmerged
        if ((selected_closed > 0)); then
            printf -v "$numbers_var" '%s' "$selected_closed"
            printf -v "$closed_var" '%s' "$selected_date"
            printf -v "$unix_var" '%s' "$selected_unix"
            if ((include_closed)); then
                printf -v "$source_var" '%s' closed_unmerged
                return 0
            fi
            if [[ -n "$older_numbers" ]]; then
                resolved_reason="closed GitHub PR #$selected_closed; older merged PR #$older_numbers does not cover current tip; retained"
            fi
        else
            printf -v "$numbers_var" '%s' "$latest_closed"
            printf -v "$closed_var" '%s' "$latest_date"
            printf -v "$unix_var" '%s' "$latest_unix"
            resolved_reason="current tip is not covered by closed PR #$latest_closed head; retained"
        fi
    elif ((record_count > 0)); then
        printf -v "$state_var" '%s' uncovered
        if [[ -n "$mismatch_reason" ]]; then
            resolved_reason="$mismatch_reason"
        else
            resolved_reason='current tip is not covered by merged PR head; retained'
        fi
    else
        resolved_reason="$identity_reason"
    fi
    [[ -z "$reason_var" ]] || printf -v "$reason_var" '%s' "$resolved_reason"
    return 1
}

base_gh_branch_cleanup_merged() {
    local branch="$1" default_branch="$2" output_var="${3:-}"
    local state resolved_source pr_numbers closed_at closed_unix status
    if base_gh_branch_cleanup_state "$branch" "$default_branch" state resolved_source pr_numbers closed_at closed_unix; then
        [[ -z "$output_var" ]] || printf -v "$output_var" '%s' "$resolved_source"
        return 0
    else
        status=$?
    fi
    [[ -z "$output_var" || "$status" != 2 ]] || printf -v "$output_var" '%s' unknown
    return "$status"
}

base_gh_branch_delete() {
    local branch="$1" expected_tip="$2" default_branch="$3" worktrees keys key status current_ref found=0
    [[ -n "$expected_tip" && "$branch" != "$default_branch" ]] || return 1
    current_ref="$(git symbolic-ref -q --short HEAD)"
    status=$?
    ((status <= 1)) || return 1
    [[ "$current_ref" != "$branch" ]] || return 1
    worktrees="$(git worktree list --porcelain)" || return 1
    [[ $'\n'"$worktrees"$'\n' != *$'\n'"branch refs/heads/$branch"$'\n'* ]] || return 1
    git update-ref -d "refs/heads/$branch" "$expected_tip" || return 1

    # update-ref does not perform git branch's configuration cleanup. Inspect
    # exact section names (branch names may themselves contain dots).
    keys="$(git config --local --name-only --get-regexp '^branch\.')"
    status=$?
    if ((status > 1)); then
        base_gh_error "Branch '$branch' was deleted, but its configuration could not be inspected."
        return 3
    fi
    while IFS= read -r key; do
        [[ "${key%.*}" != "branch.$branch" ]] || found=1
    done <<< "$keys"
    if ((found)) && ! git config --local --remove-section "branch.$branch"; then
        base_gh_error "Branch '$branch' was deleted, but its configuration cleanup failed."
        return 3
    fi
    return 0
}

base_gh_list_remote_branches() {
    local output oid ref
    output="$(git ls-remote --heads origin)" || return 1
    while read -r oid ref; do
        [[ -n "$oid" ]] || continue
        [[ "$ref" == refs/heads/* && "$oid" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 1
        printf '%s\t%s\n' "$oid" "${ref#refs/heads/}"
    done <<< "$output"
}

base_gh_branch_delete_remote() {
    local branch="$1" expected_tip="$2"
    git push "--force-with-lease=refs/heads/$branch:$expected_tip" origin --delete "$branch" >/dev/null 2>&1
}


base_gh_branch_prune_local() {
    local dry_run="$1"
    local default_branch="$2"
    local include_closed_unmerged="${3:-0}"
    local branch current_branch merge_source merge_status worktree_path upstream
    local state pr_numbers closed_at closed_unix detail tip_oid branches upstream_oid upstream_status
    local deleted=0 skipped_current=0 skipped_worktree=0 skipped_upstream=0 failed=0 candidates=0
    local closed_review=0 open_review=0 no_pr_review=0

    current_branch="$(git branch --show-current)"
    printf 'Local branches\n'
    branches="$(git branch --format='%(refname)')" || return 1
    while read -r branch; do
        branch="${branch#refs/heads/}"
        branch="${branch#\* }"
        branch="${branch## }"
        [[ -n "$branch" ]] || continue
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            printf 'SKIP   %s  current/default branch protected\n' "$branch"
            skipped_current=$((skipped_current + 1))
            continue
        fi

        merge_source=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid detail "" "$include_closed_unmerged"; then
            merge_status=0
        else
            merge_status=$?
        fi
        if ((merge_status == 1)); then
            [[ -n "$detail" ]] || detail="$(base_gh_branch_pr_detail "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
            printf 'SKIP   %s  %s\n' "$branch" "$detail"
            case "$state" in
                closed_unmerged) closed_review=$((closed_review + 1)) ;;
                open) open_review=$((open_review + 1)) ;;
                no_pr) no_pr_review=$((no_pr_review + 1)) ;;
            esac
            continue
        fi
        if ((merge_status != 0)); then
            printf 'SKIP   %s  GitHub merge verification unavailable; local branch retained\n' "$branch"
            failed=$((failed + 1))
            continue
        fi
        candidates=$((candidates + 1))

        worktree_path="$(base_gh_worktree_path_for_branch "$branch" || true)"
        if [[ -n "$worktree_path" ]]; then
            printf 'SKIP   %s  attached to worktree %s\n' "$branch" "$worktree_path"
            skipped_worktree=$((skipped_worktree + 1))
            continue
        fi

        upstream="$(base_gh_branch_upstream "$branch")"
        if [[ "$merge_source" == git && -n "$upstream" ]]; then
            upstream_oid="$(git rev-parse "$upstream^{commit}" 2>/dev/null)"
            base_gh_branch_tip_ancestor "$tip_oid" "$upstream_oid"
            upstream_status=$?
            if ((upstream_status == 2)); then
                printf 'FAIL   %s  upstream verification unavailable; branch retained\n' "$branch"
                failed=$((failed + 1))
                continue
            elif ((upstream_status == 1)); then
                printf 'SKIP   %s  not fully merged to upstream %s\n' "$branch" "$upstream"
                skipped_upstream=$((skipped_upstream + 1))
                continue
            fi
        fi

        if ((dry_run)); then
            if [[ "$merge_source" == closed_unmerged ]]; then
                printf '[DRY-RUN] DELETE %s  closed unmerged GitHub PR #%s\n' "$branch" "$pr_numbers"
            elif [[ "$merge_source" == github ]]; then
                printf '[DRY-RUN] DELETE %s  merged GitHub PR\n' "$branch"
            else
                printf '[DRY-RUN] DELETE %s\n' "$branch"
            fi
            deleted=$((deleted + 1))
        elif base_gh_branch_delete "$branch" "$tip_oid" "$default_branch"; then
            printf 'DELETE %s\n' "$branch"
            deleted=$((deleted + 1))
        else
            printf 'FAIL   %s  local branch deletion failed\n' "$branch"
            failed=$((failed + 1))
        fi
    done <<< "$branches"

    if ((candidates == 0 && failed == 0)); then
        printf 'No merged local branches found.\n'
    fi
    if ((skipped_worktree > 0)); then
        # shellcheck disable=SC2016 # These are literal commands for the user.
        printf 'Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.\n'
    fi
    printf 'Summary: %s %s, %s skipped current/default, %s skipped worktree, %s skipped upstream, %s failed.\n' \
        "$deleted" "$([[ "$dry_run" -eq 1 ]] && printf 'would delete' || printf 'deleted')" \
        "$skipped_current" "$skipped_worktree" "$skipped_upstream" "$failed"
    printf 'Classification: %s closed-unmerged review, %s open PR, %s no PR.\n' \
        "$closed_review" "$open_review" "$no_pr_review"
    if ((failed > 0)); then
        return 1
    fi
    return 0
}

base_gh_branch_prune_github_branches() {
    local dry_run="$1"
    local default_branch="$2"
    local include_closed_unmerged="${3:-0}"
    local branch current_branch merge_source merge_status worktree_path remote_branches remote_oid
    local state pr_numbers closed_at closed_unix detail tip_oid
    local deleted=0 skipped_current=0 skipped_worktree=0 skipped_unmerged=0 failed=0 candidates=0 found=0
    local closed_review=0 open_review=0 no_pr_review=0

    printf 'GitHub branches\n'
    if ! base_gh_prune_github_ready; then
        base_gh_error "GitHub merge verification requires the GitHub CLI 'gh' on PATH."
        printf 'SKIP   GitHub merge verification unavailable; remote branches retained\n'
        printf 'Summary: 0 %s, 0 skipped current/default, 0 skipped worktree, 0 skipped unmerged, 1 failed.\n' \
            "$([[ "$dry_run" -eq 1 ]] && printf 'would delete remotely' || printf 'deleted remotely')"
        return 1
    fi

    current_branch="$(git branch --show-current)"
    remote_branches="$(base_gh_list_remote_branches)" || {
        base_gh_error "Unable to list remote branches from origin."
        return 1
    }
    while IFS=$'\t' read -r remote_oid branch; do
        [[ -n "$branch" ]] || continue
        found=1
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            printf 'SKIP   origin/%s  current/default branch protected\n' "$branch"
            skipped_current=$((skipped_current + 1))
            continue
        fi

        merge_source=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid detail "$remote_oid" "$include_closed_unmerged"; then
            merge_status=0
        else
            merge_status=$?
        fi
        if ((merge_status == 1)); then
            [[ -n "$detail" ]] || detail="$(base_gh_branch_pr_detail "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
            printf 'SKIP   origin/%s  %s\n' "$branch" "$detail"
            skipped_unmerged=$((skipped_unmerged + 1))
            case "$state" in
            closed_unmerged) closed_review=$((closed_review + 1)) ;;
            open) open_review=$((open_review + 1)) ;;
            no_pr) no_pr_review=$((no_pr_review + 1)) ;;
            esac
            continue
        fi
        if ((merge_status != 0)); then
            printf 'SKIP   origin/%s  GitHub merge verification unavailable; remote branch retained\n' "$branch"
            failed=$((failed + 1))
            continue
        fi
        candidates=$((candidates + 1))

        worktree_path="$(base_gh_worktree_path_for_branch "$branch" || true)"
        if [[ -n "$worktree_path" ]]; then
            printf 'SKIP   origin/%s  attached to worktree %s\n' "$branch" "$worktree_path"
            skipped_worktree=$((skipped_worktree + 1))
            continue
        fi

        if ((dry_run)); then
            if [[ "$merge_source" == closed_unmerged ]]; then
                printf '[DRY-RUN] DELETE-REMOTE origin/%s  closed unmerged GitHub PR #%s\n' "$branch" "$pr_numbers"
            else
                printf '[DRY-RUN] DELETE-REMOTE origin/%s  merged GitHub PR\n' "$branch"
            fi
            deleted=$((deleted + 1))
        elif base_gh_branch_delete_remote "$branch" "$remote_oid"; then
            printf 'DELETE-REMOTE origin/%s\n' "$branch"
            deleted=$((deleted + 1))
        else
            printf 'FAIL   origin/%s  leased remote deletion failed; branch retained\n' "$branch"
            failed=$((failed + 1))
        fi
    done <<< "$remote_branches"

    if ((found == 0)); then
        printf 'No GitHub remote branches found.\n'
    elif ((candidates == 0 && failed == 0)); then
        printf 'No merged GitHub remote branches found.\n'
    fi
    printf 'Summary: %s %s, %s skipped current/default, %s skipped worktree, %s skipped unmerged, %s failed.\n' \
        "$deleted" "$([[ "$dry_run" -eq 1 ]] && printf 'would delete remotely' || printf 'deleted remotely')" \
        "$skipped_current" "$skipped_worktree" "$skipped_unmerged" "$failed"
    printf 'Classification: %s closed-unmerged review, %s open PR, %s no PR.\n' \
        "$closed_review" "$open_review" "$no_pr_review"
    if ((failed > 0)); then
        return 1
    fi
    return 0
}

base_gh_branch_prune_remote_tracking_refs() {
    local dry_run="$1"
    local output line ref found=0

    printf 'Remote tracking refs\n'
    if ((dry_run)); then
        output="$(git remote prune origin --dry-run 2>&1)" || {
            base_gh_error "git remote prune origin --dry-run failed."
            [[ -n "$output" ]] && printf '%s\n' "$output" >&2
            return 1
        }
    else
        output="$(git remote prune origin 2>&1)" || {
            base_gh_error "git remote prune origin failed."
            [[ -n "$output" ]] && printf '%s\n' "$output" >&2
            return 1
        }
    fi

    while IFS= read -r line; do
        case "$line" in
            *"[would prune]"*)
                ref="${line##*] }"
                printf '[DRY-RUN] PRUNE %s\n' "$ref"
                found=1
                ;;
            *"[pruned]"*)
                ref="${line##*] }"
                printf 'PRUNE %s\n' "$ref"
                found=1
                ;;
        esac
    done <<< "$output"

    if ((found == 0)); then
        printf 'No stale remote-tracking refs found.\n'
    fi
    printf 'Note: remote-tracking ref cleanup prunes stale local origin/* refs after GitHub branch cleanup.\n'
}

base_gh_branch_prune() {
    local dry_run=1 remote=0 include_closed_unmerged=0 default_branch status=0
    local dry_run_requested=0 yes_requested=0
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
    if ((dry_run)); then
        printf '[DRY-RUN] Branch prune preview for default branch %s.\n' "$default_branch"
    fi
    base_gh_branch_prune_local "$dry_run" "$default_branch" "$include_closed_unmerged" || status=$?

    if ((remote)); then
        base_gh_branch_prune_github_branches "$dry_run" "$default_branch" "$include_closed_unmerged" || status=$?
        base_gh_branch_prune_remote_tracking_refs "$dry_run" || status=$?
    fi
    if ((dry_run)); then
        if ((status == 0)); then
            printf 'Run with --yes to apply these changes.\n'
        else
            printf 'Resolve the reported failures and rerun before using --yes.\n'
        fi
    fi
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
    local porcelain
    porcelain="$(git -C "$path" status --porcelain --ignore-submodules=none)" || return 2
    [[ -n "$porcelain" ]]
}

base_gh_worktree_is_valid() {
    local path="$1"

    [[ -f "$path/.git" ]] || return 1
    git -C "$path" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

base_gh_worktree_prune_delete_branch() {
    local branch="$1"
    local merge_source="$2" expected_tip="$3" default_branch="$4"
    local upstream delete_status

    upstream="$(base_gh_branch_upstream "$branch")"
    if [[ "$merge_source" != github && "$merge_source" != closed_unmerged && -n "$upstream" ]] && ! base_gh_branch_merged_to_ref "$branch" "$upstream"; then
        printf 'SKIP-BRANCH %s  not fully merged to upstream %s\n' "$branch" "$upstream"
        return 1
    fi

    if base_gh_branch_delete "$branch" "$expected_tip" "$default_branch"; then
        printf 'DELETE %s\n' "$branch"
    else
        delete_status=$?
        if ((delete_status == 3)); then
            printf 'FAIL-BRANCH %s  branch deleted; configuration cleanup failed\n' "$branch"
        else
            printf 'SKIP-BRANCH %s  conditional deletion refused; branch/config retained\n' "$branch"
        fi
        return 1
    fi
}

base_gh_worktree_prune_preflight() {
    local path="$1" branch="$2" expected_tip="$3" default_branch="$4" merge_source="$5"
    local dirty current_tip checkout_tip attached_path upstream

    base_gh_worktree_is_valid "$path" || return 1
    dirty="$(git -C "$path" status --porcelain=v1 --ignore-submodules=none)" || return 1
    [[ -z "$dirty" && "$branch" != "$default_branch" ]] || return 1
    [[ "$(git -C "$path" symbolic-ref -q HEAD)" == "refs/heads/$branch" ]] || return 1
    current_tip="$(git rev-parse "refs/heads/$branch^{commit}" 2>/dev/null)" || return 1
    checkout_tip="$(git -C "$path" rev-parse 'HEAD^{commit}' 2>/dev/null)" || return 1
    [[ "$current_tip" == "$expected_tip" && "$checkout_tip" == "$expected_tip" ]] || return 1
    attached_path="$(base_gh_worktree_path_for_branch "$branch")" || return 1
    [[ "$(base_gh_resolve_physical_path "$attached_path")" == "$(base_gh_resolve_physical_path "$path")" ]] || return 1
    if [[ "$merge_source" == git ]]; then
        upstream="$(base_gh_branch_upstream "$branch")"
        [[ -z "$upstream" ]] || base_gh_branch_tip_ancestor "$expected_tip" "$(git rev-parse "$upstream^{commit}" 2>/dev/null)" || return 1
    fi
}

base_gh_worktree_prune() {
    local dry_run=1 default_branch current_worktree
    local path branch merge_source merge_status physical_path worktree_branches dirty_status
    local include_closed_unmerged=0 state pr_numbers closed_at closed_unix detail tip_oid
    local removed=0 skipped_current=0 skipped_dirty=0 skipped_unmerged=0 failed=0 candidates=0
    local closed_review=0 open_review=0 no_pr_review=0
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

    if ((dry_run)); then
        printf '[DRY-RUN] Worktree prune preview for default branch %s.\n' "$default_branch"
    fi
    printf 'Worktrees\n'

    worktree_branches="$(base_gh_list_worktree_branches)" || {
        base_gh_error 'Worktree listing unavailable; worktrees and branches retained.'
        return 1
    }
    while IFS=$'\t' read -r path branch; do
        [[ -n "$path" && -n "$branch" ]] || continue
        physical_path="$(base_gh_resolve_physical_path "$path")" || {
            printf 'FAIL   %s (%s)  unable to inspect worktree path\n' "$path" "$branch"
            failed=$((failed + 1))
            continue
        }
        candidates=$((candidates + 1))

        if [[ "$physical_path" == "$current_worktree" ]]; then
            printf 'SKIP   %s (%s)  current worktree\n' "$path" "$branch"
            skipped_current=$((skipped_current + 1))
            continue
        fi
        if [[ "$branch" == "$default_branch" ]]; then
            printf 'SKIP   %s (%s)  default branch worktree\n' "$path" "$branch"
            skipped_current=$((skipped_current + 1))
            continue
        fi
        if ! base_gh_worktree_is_valid "$path"; then
            printf 'FAIL   %s (%s)  invalid linked-worktree metadata; path and branch retained; inspect the path, then run git worktree prune for stale metadata\n' \
                "$path" "$branch"
            failed=$((failed + 1))
            continue
        fi
        if base_gh_worktree_dirty "$path"; then
            printf 'SKIP   %s (%s)  dirty worktree\n' "$path" "$branch"
            skipped_dirty=$((skipped_dirty + 1))
            continue
        else
            dirty_status=$?
            if ((dirty_status != 1)); then
                printf 'FAIL   %s (%s)  worktree state verification unavailable; path and branch retained\n' "$path" "$branch"
                failed=$((failed + 1))
                continue
            fi
        fi
        merge_source=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid detail "" "$include_closed_unmerged"; then
            merge_status=0
        else
            merge_status=$?
        fi
        if ((merge_status == 1)); then
            [[ -n "$detail" ]] || detail="$(base_gh_branch_pr_detail "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
            printf 'SKIP   %s (%s)  %s\n' "$path" "$branch" "$detail"
            skipped_unmerged=$((skipped_unmerged + 1))
            case "$state" in
                closed_unmerged) closed_review=$((closed_review + 1)) ;;
                open) open_review=$((open_review + 1)) ;;
                no_pr) no_pr_review=$((no_pr_review + 1)) ;;
            esac
            continue
        fi
        if ((merge_status != 0)); then
            printf 'SKIP   %s (%s)  GitHub merge verification unavailable; worktree retained\n' "$path" "$branch"
            failed=$((failed + 1))
            continue
        fi

        if ((dry_run)); then
            if [[ "$merge_source" == closed_unmerged ]]; then
                printf '[DRY-RUN] REMOVE %s (%s) and delete local branch; closed unmerged GitHub PR #%s; remote branch retained\n' \
                    "$path" "$branch" "$pr_numbers"
            elif [[ "$merge_source" == github ]]; then
                printf '[DRY-RUN] REMOVE %s (%s) and delete local branch; merged GitHub PR\n' "$path" "$branch"
            else
                printf '[DRY-RUN] REMOVE %s (%s) and delete local branch\n' "$path" "$branch"
            fi
            removed=$((removed + 1))
        elif ! base_gh_worktree_prune_preflight "$path" "$branch" "$tip_oid" "$default_branch" "$merge_source"; then
            printf 'FAIL   %s (%s)  tip, attachment or worktree verification changed/unavailable; path and branch retained\n' "$path" "$branch"
            failed=$((failed + 1))
        elif git worktree remove "$path" >/dev/null 2>&1; then
            if [[ "$merge_source" == closed_unmerged ]]; then
                printf 'REMOVE %s (%s); remote branch retained\n' "$path" "$branch"
            else
                printf 'REMOVE %s (%s)\n' "$path" "$branch"
            fi
            removed=$((removed + 1))
            if ! base_gh_worktree_prune_delete_branch "$branch" "$merge_source" "$tip_oid" "$default_branch"; then
                failed=$((failed + 1))
            fi
        else
            printf 'FAIL   %s (%s)  git worktree remove failed\n' "$path" "$branch"
            failed=$((failed + 1))
        fi
    done <<< "$worktree_branches"

    if ((candidates == 0)); then
        printf 'No Git worktrees found.\n'
    fi
    printf 'Summary: %s %s, %s skipped current/default, %s skipped dirty, %s skipped unmerged, %s failed.\n' \
        "$removed" "$([[ "$dry_run" -eq 1 ]] && printf 'would remove' || printf 'removed')" \
        "$skipped_current" "$skipped_dirty" "$skipped_unmerged" "$failed"
    printf 'Classification: %s closed-unmerged review, %s open PR, %s no PR.\n' \
        "$closed_review" "$open_review" "$no_pr_review"
    if ((dry_run)); then
        if ((failed == 0)); then
            printf 'Run with --yes to apply these changes.\n'
        else
            printf 'Resolve the reported failures and rerun before using --yes.\n'
        fi
    fi
    if ((failed > 0)); then
        return 1
    fi
    return 0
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

#!/usr/bin/env bash

[[ -n "${_base_gh_branch_worktree_sourced:-}" ]] && return 0
_base_gh_branch_worktree_sourced=1
readonly _base_gh_branch_worktree_sourced

declare -gA BASE_GH_BRANCH_PR_STATE_CACHE=()
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=0
declare -g BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
declare -g BASE_GH_BRANCH_PR_REPOSITORY=""
declare -g BASE_GH_BRANCH_PR_ERROR=""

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
    [[ "$state" == open || "$state" == closed_unmerged || "$state" == closed_tip_uncovered ]] || return 0
    [[ -z "$numbers" ]] || printf 'PR #%s' "$numbers"
    if [[ ( "$state" == closed_unmerged || "$state" == closed_tip_uncovered ) && -n "$closed_at" ]]; then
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
            current|dirty|open|closed_unmerged|closed_tip_uncovered|head_repository|tip_uncovered|head_uncorroborated|no_pr|attached|upstream|tracking_live)
                retained=$((retained + 1)) ;;
            *) base_gh_error "Unregistered prune outcome: $key"; return 1 ;;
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
    for key in remove remove_closed tracking_push tracking_prune partial current dirty open closed_unmerged closed_tip_uncovered head_repository tip_uncovered head_uncorroborated no_pr attached upstream tracking_live verification metadata path delete_failed remote_failed worktree_failed; do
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
            closed_tip_uncovered) label="$retain_verb — current tip not covered by closed PR head" ;;
            head_repository) label="$retain_verb — PR head repository ineligible" ;;
            tip_uncovered) label="$retain_verb — current tip not covered by merged PR head" ;;
            head_uncorroborated) label="$retain_verb — reported PR head not corroborated" ;;
            no_pr) label="$retain_verb — no PR uses this exact source-branch name" ;;
            attached) label="$retain_verb — attached worktree" ;;
            upstream) label="$retain_verb — not fully merged to upstream" ;;
            tracking_live) label="$retain_verb — still on origin" ;;
            verification) label='Failed — verification unavailable; preserved' ;;
            metadata) label='Failed — invalid linked metadata; preserved' ;;
            path) label='Failed — unable to inspect worktree path; preserved' ;;
            delete_failed) label='Failed — local branch deletion failed' ;;
            remote_failed) label='Failed — git push origin --delete failed' ;;
            worktree_failed) label='Failed — git worktree remove failed' ;;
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

# Read operation metadata with builtins. A successful read stops only at EOF;
# NULs, truncated lines, non-files and unreadable files are inspection failures.
base_gh_prune_attachment_file() {
    local file="$1" value_var="$2" attachment_data='' attachment_fd attachment_rc=0
    [[ -f "$file" && -r "$file" ]] || return 1
    exec {attachment_fd}< "$file" || return $?
    IFS= read -r -d '' attachment_data <&"$attachment_fd" || attachment_rc=$?
    exec {attachment_fd}<&-
    ((attachment_rc == 1)) || return 1
    [[ -z "$attachment_data" || "$attachment_data" == *$'\n' ]] || return 1
    printf -v "$value_var" '%s' "$attachment_data"
}

# Validate ref syntax without spawning git for each worktree/state record.
base_gh_prune_attachment_ref_valid() {
    local ref="$1" component invalid
    local -a components=()
    [[ -n "$ref" && "$ref" != /* && "$ref" != */ && "$ref" != *//* &&
       "$ref" != *..* && "$ref" != *'@{'* && "$ref" != *. &&
       ! "$ref" =~ [[:cntrl:][:space:]] ]] || return 1
    for invalid in '~' '^' ':' '?' '*' '[' "\\"; do
        [[ "$ref" != *"$invalid"* ]] || return 1
    done
    IFS=/ read -r -a components <<< "$ref"
    for component in "${components[@]}"; do
        [[ "$component" != .* && "$component" != *.lock ]] || return 1
    done
}

# Match Git's branch reservations from the common/worktree git dirs, even if
# a checkout is missing. Keep explicit porcelain attachments too. The common
# dir is resolved once by the public command; every scan (including the final
# deletion gate) reads fresh inventory and state, with no git -C per worktree.
base_gh_prune_attached_worktree() {
    local branch="$1" record path='' matched='' main_path='' main_bare=0 inventory_status=1
    local common_dir="${prune_common_dir:-}" common_status="${prune_common_status:-0}"
    local git_dir git_file state_file state_data state_branch before after index record_index hash_length
    local -a git_dirs=() paths=() update_lines=()
    ((common_status == 0)) || return "$common_status"
    if [[ -z "$common_dir" ]]; then
        common_dir="$(git rev-parse --git-common-dir)" || return $?
    fi
    [[ -n "$common_dir" ]] || return 1
    [[ "$common_dir" == /* ]] || common_dir="$PWD/$common_dir"
    [[ -d "$common_dir" && -r "$common_dir" && -x "$common_dir" ]] || return 1
    while IFS= read -r -d '' record; do
        case "$record" in
            'worktree '*) path="${record#worktree }"; [[ -n "$main_path" ]] || main_path="$path" ;;
            "branch refs/heads/$branch") matched="$path" ;;
            bare) [[ "$path" != "$main_path" ]] || main_bare=1 ;;
            'prune-attachment-status '*) inventory_status="${record#prune-attachment-status }" ;;
        esac
    done < <(
        git worktree list --porcelain -z
        printf '\0prune-attachment-status %s\0' "$?"
    )
    ((inventory_status == 0)) || return "$inventory_status"
    [[ -n "$main_path" ]] || return 1
    # A selected checkout may be attached and independently reserved by
    # another worktree's rebase. Inspect reservations separately in that case.
    if [[ "${2:-}" == reservations ]]; then matched=''; fi
    if [[ -n "$matched" ]]; then printf '%s\n' "$matched"; return 0; fi
    if ((main_bare == 0)); then git_dirs+=("$common_dir"); paths+=("$main_path"); fi
    if [[ -e "$common_dir/worktrees" || -L "$common_dir/worktrees" ]]; then
        [[ -d "$common_dir/worktrees" && -r "$common_dir/worktrees" && -x "$common_dir/worktrees" ]] || return 1
        for git_dir in "$common_dir"/worktrees/*; do
            [[ -e "$git_dir" || -L "$git_dir" ]] || continue
            [[ -d "$git_dir" && -r "$git_dir" && -x "$git_dir" ]] || return 1
            base_gh_prune_attachment_file "$git_dir/gitdir" state_data || return $?
            git_file="${state_data%$'\n'}"
            [[ -n "$git_file" && "$git_file" != *$'\n'* && "$git_file" == */.git ]] || return 1
            path="${git_file%/.git}"
            if [[ "$path" != /* ]]; then
                path="$(base_gh_normalize_absolute_path "$git_dir/$path")" || return $?
            fi
            git_dirs+=("$git_dir"); paths+=("$path")
        done
    fi
    for index in "${!git_dirs[@]}"; do
        git_dir="${git_dirs[$index]}"; path="${paths[$index]}"
        for state_file in rebase-merge/head-name rebase-apply/head-name BISECT_START; do
            if [[ "$state_file" == rebase-*/* ]]; then
                # git am uses rebase-apply too, but does not reserve its head.
                [[ "$state_file" != rebase-apply/* || ! -e "$git_dir/rebase-apply/applying" ]] || continue
                if [[ -e "$git_dir/${state_file%/*}" || -L "$git_dir/${state_file%/*}" ]]; then
                    [[ -d "$git_dir/${state_file%/*}" && -r "$git_dir/${state_file%/*}" && -x "$git_dir/${state_file%/*}" ]] || return 1
                fi
            fi
            [[ -e "$git_dir/$state_file" || -L "$git_dir/$state_file" ]] || continue
            base_gh_prune_attachment_file "$git_dir/$state_file" state_data || return $?
            state_branch="${state_data%$'\n'}"
            [[ -n "$state_branch" && "$state_branch" != *$'\n'* ]] || return 1
            if [[ "$state_branch" == 'detached HEAD' || "$state_branch" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
                continue
            fi
            base_gh_prune_attachment_ref_valid "$state_branch" || return 1
            if [[ "$state_branch" == "refs/heads/$branch" || "$state_branch" == "$branch" ]]; then
                printf '%s\n' "$path"; return 0
            fi
        done
        state_file="$git_dir/rebase-merge/update-refs"
        [[ -e "$state_file" || -L "$state_file" ]] || continue
        base_gh_prune_attachment_file "$state_file" state_data || return $?
        [[ -n "$state_data" ]] || continue
        mapfile -t update_lines <<< "${state_data%$'\n'}"
        ((${#update_lines[@]} % 3 == 0)) || return 1
        matched=''; hash_length=0
        for ((record_index=0; record_index<${#update_lines[@]}; record_index+=3)); do
            state_branch="${update_lines[$record_index]}"; before="${update_lines[$((record_index+1))]}"; after="${update_lines[$((record_index+2))]}"
            [[ "$state_branch" == refs/* ]] && base_gh_prune_attachment_ref_valid "$state_branch" || return 1
            [[ "$before" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ && "$after" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 1
            ((hash_length)) || hash_length="${#before}"
            ((${#before} == hash_length && ${#after} == hash_length)) || return 1
            [[ "$state_branch" != "refs/heads/$branch" ]] || matched="$path"
        done
        if [[ -n "$matched" ]]; then printf '%s\n' "$matched"; return 0; fi
    done
    return 0
}

# Distinguish a gone upstream ref (ordinary policy refusal) from an existing
# ref whose object or ancestry cannot be verified (a genuine verification error).
base_gh_prune_upstream_covered() {
    local branch="$1" tip="$2" upstream="$3" cause_var="$4"
    local upstream_ref upstream_oid upstream_rc=0
    upstream_ref="$(git for-each-ref --format='%(upstream)' "refs/heads/$branch")" || {
        upstream_rc=$?
        printf -v "$cause_var" 'git upstream inspection failed (status %s)' "$upstream_rc"
        return 2
    }
    [[ -n "$upstream_ref" ]] || upstream_ref="$upstream"
    upstream_oid="$(git rev-parse --verify --quiet "$upstream_ref")" || upstream_rc=$?
    if ((upstream_rc == 1)); then return 1
    elif ((upstream_rc)); then
        printf -v "$cause_var" 'git rev-parse upstream failed (status %s)' "$upstream_rc"
        return 2
    fi
    base_gh_branch_tip_ancestor "$tip" "$upstream_oid" "$cause_var"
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
    BASE_GH_BRANCH_PR_REPOSITORY=""
    BASE_GH_BRANCH_PR_ERROR=""
}

base_gh_branch_github_pr_state_load() {
    local result status branch pr_state pr_number closed_at closed_unix merged_at
    local head_oid head_repo base_ref merge_oid row repository origin_repository phase_started
    local -A seen_prs=()
    if ((BASE_GH_BRANCH_PR_STATE_CACHE_LOADED)); then
        return "$BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS"
    fi
    BASE_GH_BRANCH_PR_STATE_CACHE_LOADED=1
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=2
    BASE_GH_BRANCH_PR_ERROR='GitHub repository context unavailable'
    if ! base_gh_prune_github_ready; then
        base_gh_error "GitHub merge verification requires the GitHub CLI 'gh' on PATH."
        return 2
    fi
    repository="$(base_gh_pr_target_repo)" || return 2
    base_gh_infer_repo_from_origin . origin_repository --optional || return 2
    if [[ -n "$origin_repository" && "${origin_repository,,}" != "${repository,,}" ]]; then
        base_gh_error 'GitHub repository context does not match origin; prune verification unavailable.'
        return 2
    fi
    BASE_GH_BRANCH_PR_REPOSITORY="$repository"
    # Keep per-PR evidence through the one paginated REST projection. Supplied
    # H/M are snapshots, never resolved again from a reused branch name.
    base_gh_prune_phase_start 'Loading GitHub PR state' phase_started
    result="$(base_cli_gh_run api 'repos/{owner}/{repo}/pulls' \
        --method GET --paginate --raw-field state=all --raw-field per_page=100 \
        --jq '
            if type != "array" then error("invalid pulls response") else .[] end
            | select(.head.ref != null)
            | if (.head.ref | type) != "string" or
                 (.state != "open" and .state != "closed") or
                 (.number | type) != "number"
              then error("invalid PR identity/state") else . end
            | if (.head.sha != null and (.head.sha | type) != "string") or
                 (.head.repo.full_name != null and (.head.repo.full_name | type) != "string") or
                 (.base.ref != null and ((.base.ref | type) != "string" or .base.ref == "")) or
                 (.merge_commit_sha != null and (.merge_commit_sha | type) != "string") or
                 (.merged_at != null and (.merged_at | type) != "string")
              then error("invalid PR evidence field type") else . end
            | [.head.ref, .state, (.number | tostring), (.closed_at // "-"),
               (if .closed_at == null then 0 else (.closed_at | fromdateiso8601) end),
               (.merged_at // "-"), (.head.sha // "-"),
               (.head.repo.full_name // "-"), (.base.ref // "-"),
               (.merge_commit_sha // "-")]
            | @tsv')"
    status=$?
    BASE_GH_BRANCH_PR_ERROR="GitHub PR state read/projection failed (status $status)"
    if ((status == 0)); then
        while IFS= read -r row; do
            [[ -n "$row" ]] || continue
            IFS=$'\t' read -r branch pr_state pr_number closed_at closed_unix merged_at head_oid head_repo base_ref merge_oid <<< "$row"
            if [[ ! "$pr_number" =~ ^[1-9][0-9]*$ ||
                  ( "$pr_state" != open && "$pr_state" != closed ) || -z "$merge_oid" ]]; then
                BASE_GH_BRANCH_PR_ERROR='malformed PR evidence'
                status=2
                break
            fi
            if [[ ${seen_prs[$pr_number]+seen} ]]; then
                if [[ "${seen_prs[$pr_number]}" != "$row" ]]; then
                    BASE_GH_BRANCH_PR_ERROR="inconsistent recorded evidence for PR #$pr_number"
                    status=2
                    break
                fi
                continue
            fi
            seen_prs["$pr_number"]="$row"
            BASE_GH_BRANCH_PR_STATE_CACHE["$branch"]+="$row"$'\n'
        done <<< "$result"
    fi
    if ((status)); then
        base_gh_error "$BASE_GH_BRANCH_PR_ERROR"
        base_gh_prune_phase_end 'GitHub PR state load' "$phase_started" "$status"
        return 2
    fi
    BASE_GH_BRANCH_PR_STATE_CACHE_LOAD_STATUS=0
    BASE_GH_BRANCH_PR_ERROR=""
    base_gh_prune_phase_end 'GitHub PR state loaded' "$phase_started" 0
}

# Return records, not a lossy name-level state. Retain the shared loader seam
# used by the operation-failure fixtures; all paths consume the same cache.
base_gh_branch_github_pr_state() {
    local cached_records
    base_gh_branch_github_pr_state_load || return $?
    cached_records="${BASE_GH_BRANCH_PR_STATE_CACHE[$1]-}"
    if [[ -n "${2:-}" ]]; then printf -v "$2" '%s' "$cached_records"
    else printf '%s' "$cached_records"; fi
}

# 0 = proved; 1 = known noncoverage; 2 = unavailable. Git diagnostics stay on
# stderr. Never treat a missing object or ancestry exit 128 as a negative proof.
base_gh_branch_commit_available() {
    local oid="$1" cause_var="$2" object_status=0
    if [[ ! "$oid" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
        printf -v "$cause_var" 'missing or malformed commit OID: %s' "$oid"
        base_gh_error "Missing or malformed commit OID: $oid"
        return 2
    fi
    git cat-file -e "$oid^{commit}" || object_status=$?
    if ((object_status)); then
        printf -v "$cause_var" 'git cat-file %s failed (status %s)' "$oid" "$object_status"
        return 2
    fi
}

base_gh_branch_tip_ancestor() {
    local ancestor_status=0
    base_gh_branch_commit_available "$1" "$3" || return 2
    base_gh_branch_commit_available "$2" "$3" || return 2
    git merge-base --is-ancestor "$1" "$2" >/dev/null || ancestor_status=$?
    if ((ancestor_status > 1)); then
        printf -v "$3" 'git merge-base --is-ancestor failed (status %s)' "$ancestor_status"
        return 2
    fi
    return "$ancestor_status"
}

base_gh_branch_merged_head_covered() {
    local proof_head="$1" proof_merge="$2" proof_default="$3" cause_var="$4"
    local proof_status=0 result merge_tree
    base_gh_branch_commit_available "$proof_head" "$cause_var" || return 2
    base_gh_branch_tip_ancestor "$proof_merge" "$proof_default" "$cause_var" || proof_status=$?
    if ((proof_status == 1)); then
        printf -v "$cause_var" '%s' 'merge result not in default history'
        return 1
    elif ((proof_status)); then return 2; fi
    merge_tree="$(git rev-parse "$proof_merge^{tree}")" || {
        proof_status=$?
        printf -v "$cause_var" 'git rev-parse merge result tree failed (status %s)' "$proof_status"
        return 2
    }
    # This actual operation feature-detects --write-tree without a global Git floor.
    result="$(git merge-tree --write-tree "$proof_merge" "$proof_head")" || proof_status=$?
    if ((proof_status == 1)); then
        printf -v "$cause_var" '%s' 'merge-tree conflict'
        return 1
    elif ((proof_status)); then
        printf -v "$cause_var" 'git merge-tree --write-tree failed (status %s)' "$proof_status"
        return 2
    fi
    if [[ "$result" != "$merge_tree" ]]; then
        printf -v "$cause_var" '%s' 'merge-tree result differs'
        return 1
    fi
}

base_gh_branch_cleanup_state() {
    local branch="$1" default_branch="$2"
    local state_var="$3" source_var="$4" numbers_var="$5" closed_var="$6" unix_var="$7"
    local tip_var="${8:-}" detail_var="${9:-}" remote_tip="${10:-}" include_closed="${11:-0}"
    local resolved_tip default_oid records proof_status default_ancestry=1 resolution_status cause='' evidence='' failure='' detail=''
    local record_branch pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid
    local open_numbers='' older_numbers='' identity='' negative='' uncovered='' unavailable=''
    local selected_merge=0 selected_closed=0 latest_closed=0 selected_date='' selected_unix=0 latest_date='' latest_unix=0
    local closed_head='' latest_head='' selected_head='' has_records=0
    printf -v "$state_var" '%s' no_pr
    printf -v "$source_var" '%s' ''
    printf -v "$numbers_var" '%s' ''
    printf -v "$closed_var" '%s' ''
    printf -v "$unix_var" '%s' 0
    [[ -z "$tip_var" ]] || printf -v "$tip_var" '%s' ''
    [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' ''
    resolved_tip="$remote_tip"
    if [[ -z "$resolved_tip" ]]; then
        resolved_tip="$(git rev-parse "refs/heads/$branch^{commit}")" || {
            resolution_status=$?; resolved_tip=""
            failure="git rev-parse candidate tip failed (status $resolution_status)"
        }
    fi
    [[ -z "$tip_var" ]] || printf -v "$tip_var" '%s' "$resolved_tip"
    [[ -z "$resolved_tip" ]] || evidence="tip: $resolved_tip"
    default_oid="$(git rev-parse "refs/heads/$default_branch^{commit}")" || {
        resolution_status=$?; default_oid=""
        failure="git rev-parse default branch failed (status $resolution_status)"
    }
    [[ -z "$default_oid" ]] || evidence+="${evidence:+; }default: $default_oid"
    if [[ -z "$failure" ]]; then
        proof_status=0
        base_gh_branch_tip_ancestor "$resolved_tip" "$default_oid" cause || proof_status=$?
        default_ancestry="$proof_status"
        if ((proof_status == 2)); then failure="$cause"
        elif [[ -z "$remote_tip" ]] && ((proof_status == 0)); then
            printf -v "$state_var" '%s' merged
            printf -v "$source_var" '%s' git
            return 0
        fi
    fi
    if [[ -n "$failure" ]]; then
        [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' "${evidence:+$evidence; }cause: $failure"
        return 2
    fi
    if ! base_gh_branch_github_pr_state "$branch" records; then
        [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' "${evidence:+$evidence; }cause: ${BASE_GH_BRANCH_PR_ERROR:-GitHub PR verification unavailable}"
        return 2
    fi
    while IFS=$'\t' read -r record_branch pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid; do
        [[ -n "$record_branch" ]] || continue
        has_records=1
        if [[ "${head_repo,,}" != "${BASE_GH_BRANCH_PR_REPOSITORY,,}" ]]; then
            cause='repository mismatch'
            [[ "$head_repo" != - ]] || { head_repo=null; cause='null head repository'; }
            identity+="${identity:+; }PR #$pr_number; head repository: $head_repo; target repository: $BASE_GH_BRANCH_PR_REPOSITORY; tip: $resolved_tip; cause: $cause"
        elif [[ "$pr_state" == open ]]; then open_numbers+="${open_numbers:+,}$pr_number"; fi
    done <<< "$records"
    if [[ -n "$open_numbers" ]]; then
        printf -v "$state_var" '%s' open
        printf -v "$numbers_var" '%s' "$open_numbers"
        return 1
    fi
    while IFS=$'\t' read -r record_branch pr_state pr_number record_closed_at record_closed_unix merged_at head_oid head_repo base_ref merge_oid; do
        [[ -n "$record_branch" && "${head_repo,,}" == "${BASE_GH_BRANCH_PR_REPOSITORY,,}" ]] || continue
        detail="PR #$pr_number; tip: $resolved_tip"
        [[ "$head_oid" == - ]] || detail+="; recorded head: $head_oid"
        [[ "$merge_oid" == - ]] || detail+="; merge result: $merge_oid"
        detail+="; default: $default_oid"
        if [[ "$pr_state" != closed || "$base_ref" == - ]]; then
            unavailable="$detail; cause: missing required PR state/base evidence"
            continue
        fi
        proof_status=0
        if [[ "$merged_at" != - ]]; then
            older_numbers+="${older_numbers:+,}$pr_number"
            base_gh_branch_merged_head_covered "$head_oid" "$merge_oid" "$default_oid" cause || proof_status=$?
            if ((proof_status == 2)); then unavailable="$detail; cause: $cause"; continue
            elif ((proof_status == 1)); then negative="$detail; cause: $cause"; continue; fi
            base_gh_branch_tip_ancestor "$resolved_tip" "$head_oid" cause || proof_status=$?
            if ((proof_status == 2)); then unavailable="$detail; cause: $cause"
            elif (( (proof_status == 0 || default_ancestry == 0) && pr_number > selected_merge)); then selected_merge="$pr_number"
            else uncovered="$detail"; fi
        else
            if ((pr_number > latest_closed)); then
                latest_closed="$pr_number"; latest_date="$record_closed_at"; latest_unix="$record_closed_unix"; latest_head="$head_oid"
            fi
            base_gh_branch_tip_ancestor "$resolved_tip" "$head_oid" cause || proof_status=$?
            if ((proof_status == 2)); then unavailable="$detail; cause: $cause"
            elif ((proof_status == 0 && pr_number > selected_closed)); then
                selected_closed="$pr_number"; selected_date="$record_closed_at"; selected_unix="$record_closed_unix"; selected_head="$head_oid"
            fi
        fi
    done <<< "$records"
    if ((selected_merge)); then
        printf -v "$state_var" '%s' merged
        printf -v "$source_var" '%s' github
        # Keep unchanged success-row pins; new failure rows carry PR/OID evidence.
        printf -v "$numbers_var" '%s' "$selected_merge"
        return 0
    fi
    if [[ -n "$unavailable" ]]; then
        [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' "$unavailable"
        return 2
    fi
    if ((latest_closed)); then
        printf -v "$state_var" '%s' closed_unmerged
        if ((selected_closed)); then
            printf -v "$numbers_var" '%s' "$selected_closed"
            printf -v "$closed_var" '%s' "${selected_date#-}"
            printf -v "$unix_var" '%s' "$selected_unix"
            closed_head="$selected_head"
            if ((include_closed)); then
                printf -v "$source_var" '%s' closed_unmerged
                return 0
            fi
            if [[ -n "$older_numbers" ]]; then
                detail="older merged PR #$older_numbers; tip: $resolved_tip; recorded head: $closed_head; cause: older merged head does not cover current tip"
            else detail=''; fi
        else
            printf -v "$state_var" '%s' closed_tip_uncovered
            printf -v "$numbers_var" '%s' "$latest_closed"
            printf -v "$closed_var" '%s' "${latest_date#-}"
            printf -v "$unix_var" '%s' "$latest_unix"
            detail="tip: $resolved_tip; recorded head: $latest_head; cause: tip is neither equal to nor an ancestor of recorded head"
        fi
    elif [[ -n "$uncovered" ]]; then
        printf -v "$state_var" '%s' tip_uncovered
        detail="$uncovered"
    elif [[ -n "$negative" ]]; then
        printf -v "$state_var" '%s' head_uncorroborated
        detail="$negative"
    elif [[ -n "$identity" ]]; then
        printf -v "$state_var" '%s' head_repository
        detail="$identity"
    elif ((has_records)); then
        detail="${evidence:+$evidence; }cause: missing eligible PR evidence"
        [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' "$detail"
        return 2
    else detail=''; fi
    [[ -z "$detail_var" ]] || printf -v "$detail_var" '%s' "$detail"
    return 1
}

base_gh_branch_cleanup_merged() {
    local branch="$1" default_branch="$2" output_var="${3:-}"
    local state resolved_source pr_numbers closed_at closed_unix cleanup_status
    if base_gh_branch_cleanup_state "$branch" "$default_branch" state resolved_source pr_numbers closed_at closed_unix; then
        [[ -z "$output_var" ]] || printf -v "$output_var" '%s' "$resolved_source"
        return 0
    else cleanup_status=$?; fi
    [[ -z "$output_var" || "$cleanup_status" != 2 ]] || printf -v "$output_var" '%s' unknown
    return "$cleanup_status"
}

base_gh_branch_delete() {
    local branch="$1" expected_tip="$2" default_branch="$3" refusal_var="$4"
    local attached_path keys key delete_status=0 current_ref found=0 diagnostic
    printf -v "$refusal_var" '%s' 'current/default or attached branch protected'
    [[ -n "$expected_tip" && "$branch" != "$default_branch" ]] || return 1
    current_ref="$(git symbolic-ref -q HEAD)" || delete_status=$?
    if ((delete_status > 1)); then
        printf -v "$refusal_var" 'git symbolic-ref HEAD failed (status %s)' "$delete_status"
        return 1
    fi
    [[ "$current_ref" != "refs/heads/$branch" ]] || return 1
    attached_path="$(base_gh_prune_attached_worktree "$branch")" || {
        delete_status=$?
        printf -v "$refusal_var" 'worktree attachment inspection failed (status %s)' "$delete_status"
        return 1
    }
    [[ -z "$attached_path" ]] || return 1
    local -a delete_args=(-d)
    if [[ "${5:-}" == direct ]]; then delete_args+=(--no-deref); fi
    diagnostic="$(git update-ref "${delete_args[@]}" "refs/heads/$branch" "$expected_tip" 2>&1)"
    delete_status=$?
    if ((delete_status)); then
        [[ -z "$diagnostic" ]] || printf '%s\n' "$diagnostic" >&2
        printf -v "$refusal_var" 'git update-ref compare-and-delete failed (status %s): %s' "$delete_status" "${diagnostic//$'\n'/; }"
        return 1
    fi
    # update-ref has no branch config cleanup. Match exact section names,
    # including branch names containing dots, and distinguish absent config.
    keys="$(git config --local --name-only --get-regexp '^branch\.')"
    delete_status=$?
    if ((delete_status > 1)); then
        printf -v "$refusal_var" 'branch deleted; configuration inspection failed (status %s)' "$delete_status"
        base_gh_error "Branch '$branch' was deleted, but its configuration could not be inspected."
        return 3
    fi
    while IFS= read -r key; do
        [[ "${key%.*}" != "branch.$branch" ]] || found=1
    done <<< "$keys"
    if ((found)); then
        git config --local --remove-section "branch.$branch" || {
            delete_status=$?
            printf -v "$refusal_var" 'branch deleted; configuration cleanup failed (status %s)' "$delete_status"
            base_gh_error "Branch '$branch' was deleted, but its configuration cleanup failed."
            return 3
        }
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
    local branch="$1" expected_tip="$2" refusal_var="$3"
    local phase_started push_status=0 diagnostic
    base_gh_prune_phase_start "git push origin --delete $branch" phase_started
    diagnostic="$(git push "--force-with-lease=refs/heads/$branch:$expected_tip" origin --delete "$branch" 2>&1)" || push_status=$?
    [[ -z "$diagnostic" ]] || printf '%s\n' "$diagnostic" >&2
    printf -v "$refusal_var" 'leased git push failed (status %s): %s' "$push_status" "${diagnostic//$'\n'/; }"
    base_gh_prune_phase_end "git push origin --delete $branch" "$phase_started" "$push_status"
    return "$push_status"
}

base_gh_branch_prune_local() {
    local dry_run="$1" default_branch="$2" include_closed_unmerged="${3:-0}"
    local branch current_branch merge_source merge_status worktree_path upstream attributes row
    local state pr_numbers closed_at closed_unix key failed=0 skipped_worktree=0 branches inventory_status=0
    local tip_oid proof_details deletion_cause observed_tip upstream_status attachment_status
    local -a prune_keys=() prune_rows=()

    current_branch="$(git branch --show-current)"
    printf 'Local branches — scope: refs/heads/*\n'
    branches="$(git branch --format='%(refname)')" || inventory_status=$?
    # Preserve processing of any emitted items and the former process-substitution
    # exit semantics; only the report distinguishes an incomplete inventory.
    ((inventory_status == 0)) || reported_failure=1
    while read -r branch; do
        [[ "$branch" == refs/heads/* ]] || continue
        branch="${branch#refs/heads/}"
        branch="${branch#\* }"
        branch="${branch## }"
        [[ -n "$branch" ]] || continue
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            base_gh_prune_record current "refs/heads/$branch"
            continue
        fi
        merge_source=""; tip_oid=""; proof_details=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid proof_details "" "$include_closed_unmerged"; then
            merge_status=0
        else
            merge_status=$?
        fi
        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        attributes+="${attributes:+${proof_details:+; }}$proof_details"
        if ((merge_status == 1)); then
            base_gh_prune_record "$state" "$(base_gh_prune_branch_row "$branch" local "$attributes")"
            continue
        elif ((merge_status != 0)); then
            base_gh_prune_record verification "$(base_gh_prune_branch_row "$branch" local "$attributes")"
            failed=$((failed + 1))
            continue
        fi
        attachment_status=0
        worktree_path="$(base_gh_prune_attached_worktree "$branch")" || attachment_status=$?
        if ((attachment_status)); then
            base_gh_prune_record verification "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }tip: $tip_oid; cause: worktree attachment inspection failed (status $attachment_status)")"
            failed=$((failed + 1)); continue
        fi
        if [[ -n "$worktree_path" ]]; then
            base_gh_prune_record attached "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }worktree: $worktree_path")"
            skipped_worktree=$((skipped_worktree + 1))
            continue
        fi
        upstream="$(base_gh_branch_upstream "$branch")"
        if [[ "$merge_source" == git && -n "$upstream" ]]; then
            upstream_status=0; deletion_cause=""
            base_gh_prune_upstream_covered "$branch" "$tip_oid" "$upstream" deletion_cause || upstream_status=$?
            if ((upstream_status == 1)); then
                base_gh_prune_record upstream "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }upstream: $upstream")"
                continue
            elif ((upstream_status)); then
                base_gh_prune_record verification "$(base_gh_prune_branch_row "$branch" local "tip: $tip_oid; cause: ${deletion_cause:-upstream resolution failed}")"
                failed=$((failed + 1)); continue
            fi
        fi
        key=remove
        [[ "$merge_source" != closed_unmerged ]] || key=remove_closed
        row="$(base_gh_prune_branch_row "$branch" local "$attributes")"
        if ((dry_run)); then
            base_gh_prune_record "$key" "$row"
        elif base_gh_branch_delete "$branch" "$tip_oid" "$default_branch" deletion_cause; then
            base_gh_prune_record "$key" "$row"
        else
            observed_tip="$(git rev-parse --verify "refs/heads/$branch^{commit}" 2>/dev/null)" || observed_tip=""
            base_gh_prune_record delete_failed "$(base_gh_prune_branch_row "$branch" local "${attributes:+$attributes; }expected tip: $tip_oid${observed_tip:+; tip: $observed_tip}; cause: $deletion_cause")"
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
    local branch current_branch merge_source merge_status worktree_path remote_branches attributes row key phase_started
    local state pr_numbers closed_at closed_unix failed=0 remote_oid tip_oid proof_details deletion_cause attachment_status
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
    while read -r remote_oid branch; do
        [[ -n "$branch" ]] || continue
        if [[ "$branch" == "$default_branch" || "$branch" == "$current_branch" ]]; then
            base_gh_prune_record current "refs/heads/$branch (GitHub)"
            continue
        fi
        merge_source=""; proof_details=""; tip_oid=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid proof_details "$remote_oid" "$include_closed_unmerged"; then
            merge_status=0
        else merge_status=$?; fi
        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        attributes+="${attributes:+${proof_details:+; }}$proof_details"
        if ((merge_status == 1)); then
            base_gh_prune_record "$state" "$(base_gh_prune_branch_row "$branch" github "$attributes")"
            continue
        elif ((merge_status)); then
            base_gh_prune_record verification "$(base_gh_prune_branch_row "$branch" github "$attributes")"
            failed=$((failed + 1)); continue
        fi
        attachment_status=0
        worktree_path="$(base_gh_prune_attached_worktree "$branch")" || attachment_status=$?
        if ((attachment_status)); then
            base_gh_prune_record verification "$(base_gh_prune_branch_row "$branch" github "${attributes:+$attributes; }tip: $tip_oid; cause: worktree attachment inspection failed (status $attachment_status)")"
            failed=$((failed + 1)); continue
        fi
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
        elif base_gh_branch_delete_remote "$branch" "$tip_oid" deletion_cause; then
            base_gh_prune_record "$key" "$row"
        else
            [[ -n "$attributes" || -z "$pr_numbers" ]] || attributes="PR #$pr_numbers"
            base_gh_prune_record remote_failed "$(base_gh_prune_branch_row "$branch" github "${attributes:+$attributes; }expected tip: $tip_oid; cause: $deletion_cause")"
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
    local phase_label='git remote prune origin'
    local -A would_prune=()
    local -a prune_keys=() prune_rows=()

    printf '\nLocal tracking refs — scope: refs/remotes/origin/*\n'
    [[ "$dry_run" != 1 ]] || phase_label+=' --dry-run'
    base_gh_prune_phase_start "$phase_label" phase_started
    if ((dry_run)); then
        output="$(git remote prune origin --dry-run 2>&1)" || status=1
    else
        output="$(git remote prune origin 2>&1)" || status=1
    fi
    [[ -z "$output" ]] || printf '%s\n' "$output" >&2
    base_gh_prune_phase_end "$phase_label" "$phase_started" "$status"
    if ((status)); then
        base_gh_error "$phase_label failed."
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
    local selected_pr="" prune_common_dir prune_common_status=0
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
            --pr)
                if [[ -n "$selected_pr" || ! "${2:-}" =~ ^[1-9][0-9]*$ ]]; then
                    base_gh_usage_error base_gh_branch_usage "Expected one --pr with a positive decimal PR number."
                    return $?
                fi
                selected_pr="$2"
                shift
                ;;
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
    if [[ -n "$selected_pr" ]]; then
        base_gh_prune_selected branch "$selected_pr" "$remote" "$include_closed_unmerged" "$dry_run"
        return $?
    fi
    default_branch="$(base_gh_default_branch)"
    prune_common_dir="$(git rev-parse --git-common-dir)" || prune_common_status=$?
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
    local porcelain inspection_status=0
    porcelain="$(git -C "$1" status --porcelain --ignore-submodules=none)" || inspection_status=$?
    if ((inspection_status)); then
        [[ -z "${2:-}" ]] || printf -v "$2" 'git status failed (status %s)' "$inspection_status"
        return 2
    fi
    [[ -n "$porcelain" ]]
}

base_gh_worktree_is_valid() {
    local path="$1"

    [[ -f "$path/.git" ]] || return 1
    git -C "$path" rev-parse --is-inside-work-tree >/dev/null 2>&1
}

base_gh_worktree_prune_delete_branch() {
    local branch="$1" merge_source="$2" expected_tip="$3" default_branch="$4"
    local upstream upstream_status=0 upstream_cause
    # Keep the upstream policy apply-only and AFTER directory removal. This
    # intentionally retains #2753's upstream-held partial outcome.
    upstream="$(base_gh_branch_upstream "$branch")"
    if [[ "$merge_source" == git && -n "$upstream" ]]; then
        base_gh_prune_upstream_covered "$branch" "$expected_tip" "$upstream" upstream_cause || upstream_status=$?
        if ((upstream_status == 1)); then
            branch_refusal='not fully merged to upstream'
            return 1
        elif ((upstream_status)); then
            branch_refusal="${upstream_cause:-upstream verification failed}"
            return 1
        fi
    fi
    base_gh_branch_delete "$branch" "$expected_tip" "$default_branch" branch_refusal
}

base_gh_worktree_prune_preflight() {
    local path="$1" branch="$2" expected_tip="$3" default_branch="$4" cause_var="$5"
    local dirty current_tip checkout_tip attached_path preflight_ref preflight_status
    printf -v "$cause_var" '%s' 'worktree metadata, attachment or cleanliness changed before removal'
    base_gh_worktree_is_valid "$path" || return 1
    dirty="$(git -C "$path" status --porcelain=v1 --ignore-submodules=none)" || {
        preflight_status=$?
        printf -v "$cause_var" 'git status before removal failed (status %s)' "$preflight_status"
        return 1
    }
    [[ -z "$dirty" && "$branch" != "$default_branch" ]] || return 1
    preflight_ref="$(git -C "$path" symbolic-ref -q HEAD)" || {
        preflight_status=$?
        printf -v "$cause_var" 'git symbolic-ref before removal failed (status %s)' "$preflight_status"
        return 1
    }
    [[ "$preflight_ref" == "refs/heads/$branch" ]] || return 1
    current_tip="$(git rev-parse "refs/heads/$branch^{commit}")" || {
        preflight_status=$?
        printf -v "$cause_var" 'git rev-parse tip before removal failed (status %s)' "$preflight_status"
        return 1
    }
    checkout_tip="$(git -C "$path" rev-parse 'HEAD^{commit}')" || {
        preflight_status=$?
        printf -v "$cause_var" 'git rev-parse worktree HEAD failed (status %s)' "$preflight_status"
        return 1
    }
    if [[ "$current_tip" != "$expected_tip" || "$checkout_tip" != "$expected_tip" ]]; then
        printf -v "$cause_var" '%s' 'tip changed before removal; previous coverage no longer applies'
        return 1
    fi
    attached_path="$(base_gh_worktree_path_for_branch "$branch")" || {
        preflight_status=$?
        printf -v "$cause_var" 'worktree attachment inspection failed (status %s)' "$preflight_status"
        return 1
    }
    [[ "$(base_gh_resolve_physical_path "$attached_path")" == "$(base_gh_resolve_physical_path "$path")" ]] || return 1
}

base_gh_worktree_prune() {
    local selected_pr="" prune_common_dir prune_common_status=0
    local dry_run=1 default_branch current_worktree
    local path branch merge_source merge_status physical_path tip_oid proof_details dirty_status observed_tip delete_status dirty_cause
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
            --pr)
                if [[ -n "$selected_pr" || ! "${2:-}" =~ ^[1-9][0-9]*$ ]]; then
                    base_gh_usage_error base_gh_worktree_usage "Expected one --pr with a positive decimal PR number."
                    return $?
                fi
                selected_pr="$2"
                shift
                ;;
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
    if [[ -n "$selected_pr" ]]; then
        base_gh_prune_selected worktree "$selected_pr" 0 "$include_closed_unmerged" "$dry_run"
        return $?
    fi
    default_branch="$(base_gh_default_branch)"
    prune_common_dir="$(git rev-parse --git-common-dir)" || prune_common_status=$?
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
        dirty_status=0
        base_gh_worktree_dirty "$path" dirty_cause || dirty_status=$?
        if ((dirty_status == 0)); then
            base_gh_prune_record dirty "$path (refs/heads/$branch)"
            continue
        elif ((dirty_status != 1)); then
            base_gh_prune_record verification "$path (refs/heads/$branch; cause: $dirty_cause)"
            failed=$((failed + 1)); continue
        fi
        merge_source=""; tip_oid=""; proof_details=""
        if base_gh_branch_cleanup_state "$branch" "$default_branch" state merge_source pr_numbers closed_at closed_unix tip_oid proof_details "" "$include_closed_unmerged"; then
            merge_status=0
        else
            merge_status=$?
        fi
        attributes="$(base_gh_prune_attributes "$state" "$pr_numbers" "$closed_at" "$closed_unix")"
        attributes+="${attributes:+${proof_details:+; }}$proof_details"
        if ((merge_status == 1)); then
            base_gh_prune_record "$state" "$path (refs/heads/$branch${attributes:+; $attributes})"
            continue
        elif ((merge_status)); then
            base_gh_prune_record verification "$path (refs/heads/$branch${attributes:+; $attributes})"
            failed=$((failed + 1)); continue
        fi

        key=remove
        if [[ "$merge_source" == closed_unmerged ]]; then
            key=remove_closed
            attributes+="${attributes:+; }remote branch retained"
        fi
        row="$path (refs/heads/$branch${attributes:+; $attributes})"
        if ((dry_run)); then
            base_gh_prune_record "$key" "$row"
        elif ! base_gh_worktree_prune_preflight "$path" "$branch" "$tip_oid" "$default_branch" branch_refusal; then
            observed_tip="$(git rev-parse --verify "refs/heads/$branch^{commit}" 2>/dev/null)" || observed_tip=""
            base_gh_prune_record verification "$path (refs/heads/$branch${attributes:+; $attributes}; expected tip: $tip_oid${observed_tip:+; tip: $observed_tip}; cause: $branch_refusal)"
            failed=$((failed + 1))
        elif git worktree remove "$path" >/dev/null; then
            branch_refusal=""
            if base_gh_worktree_prune_delete_branch "$branch" "$merge_source" "$tip_oid" "$default_branch"; then
                base_gh_prune_record "$key" "$row"
            else
                delete_status=$?
                if [[ "$branch_refusal" == 'not fully merged to upstream' || -z "$branch_refusal" ]]; then
                    # Preserve the exact pre-existing upstream refusal pin.
                    base_gh_prune_record partial "${row%)}${branch_refusal:+; $branch_refusal})"
                else
                    observed_tip="$(git rev-parse --verify "refs/heads/$branch^{commit}" 2>/dev/null)" || observed_tip=""
                    key=partial
                    ((delete_status != 3)) || key=delete_failed
                    base_gh_prune_record "$key" "${row%)}; expected tip: $tip_oid${observed_tip:+; tip: $observed_tip}; cause: $branch_refusal)"
                fi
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

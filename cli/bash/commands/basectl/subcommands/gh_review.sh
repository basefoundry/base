#!/usr/bin/env bash

[[ -n "${_base_gh_review_sourced:-}" ]] && return 0
_base_gh_review_sourced=1
readonly _base_gh_review_sourced

BASE_GH_REVIEW_REF_PREFIX="refs/base-review/pr"
BASE_GH_REVIEW_ID_PATTERN='^pr-[1-9][0-9]*-[a-z0-9]+(-[a-z0-9]+)*$'
BASE_GH_REVIEW_SLUG_PATTERN='^[a-z0-9]+(-[a-z0-9]+)*$'
readonly BASE_GH_REVIEW_REF_PREFIX BASE_GH_REVIEW_ID_PATTERN BASE_GH_REVIEW_SLUG_PATTERN

base_gh_review_usage() {
    cat <<'EOF'
Usage:
  basectl gh review fetch <number> --name <slug> [--repo <owner/name>] [--root <path>] [--refresh]
  basectl gh review prune [--dry-run] [--yes] [--closed-unmerged] [--pr <number>] [--root <path>]

Purpose:
  Create detached PR-review worktrees under a namespaced local ref and prune
  only Base-owned review worktrees that are safe to remove.

Notes:
  - Review worktrees never create ordinary refs/heads/pr-* branches.
  - Fetch creates refs/base-review/pr/<number>/<slug> and a worktree named
    pr-<number>-<slug> under <repo>-review-worktrees by default.
  - Prune is dry-run by default and never removes dirty or open-PR worktrees.
  - Legacy local pr-* branches are a separate one-time cleanup and are not
    managed by this command.
EOF
}

base_gh_review_leaf_usage() {
    local command="$1"

    case "$command" in
        fetch)
            cat <<'EOF'
Usage:
  basectl gh review fetch <number> --name <slug> [options]

Purpose:
  Fetch a pull-request head into a namespaced local review ref and create a
  detached review worktree. Warn on stderr when agent configuration changes
  or the comparison cannot be verified.

Options:
  --name <slug>       Required lower-case kebab-case review name.
  --repo <owner/name> Pull request repository. Defaults to origin and must
                      match the checkout's origin repository.
  --root <path>       Review worktree root outside the repository. Defaults to
                      ../<repo>-review-worktrees; nested roots are rejected.
  --refresh           Replace a clean, detached, metadata-owned review checkout.
                      Refuse changed HEAD/ref, ownership or inspection failures.
  -h, --help          Show this help text.
EOF
            ;;
        prune)
            cat <<'EOF'
Usage:
  basectl gh review prune [options]

Purpose:
  Prune Base-owned detached review worktrees and their namespaced local refs.

Options:
  --dry-run           Preview removals (default).
  --yes               Apply the preview.
  --closed-unmerged   Include clean worktrees for closed, unmerged PRs.
  --pr <number>       Restrict the scan to one pull request.
  --root <path>       Review worktree root. Defaults to ../<repo>-review-worktrees.
  -h, --help          Show this help text.
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

base_gh_review_usage_error() {
    local command="$1"
    local message="$2"

    base_gh_error "$message"
    base_gh_review_leaf_usage "$command" >&2
    return 2
}

base_gh_review_validate_number() {
    local number="$1"

    [[ "$number" =~ ^[1-9][0-9]*$ ]]
}

base_gh_review_validate_slug() {
    local slug="$1"

    [[ "$slug" =~ $BASE_GH_REVIEW_SLUG_PATTERN ]]
}

base_gh_review_repo_root() {
    git rev-parse --show-toplevel 2>/dev/null
}

base_gh_review_common_dir() {
    local repo_root common_dir

    repo_root="$(base_gh_review_repo_root)" || return 1
    [[ -n "$repo_root" ]] || return 1
    # Relative Git paths are relative to the directory where Git was run.
    common_dir="$(git -C "$repo_root" rev-parse --git-common-dir 2>/dev/null)" || return 1
    [[ -n "$common_dir" ]] || return 1
    if [[ "$common_dir" != /* ]]; then
        common_dir="$repo_root/$common_dir"
    fi
    (cd "$common_dir" && pwd -P)
}

base_gh_review_metadata_dir() {
    local common_dir

    common_dir="$(base_gh_review_common_dir)" || return 1
    printf '%s/base-review/worktrees\n' "$common_dir"
}

base_gh_review_default_root() {
    local common_dir repo_root repo_name repo_parent

    common_dir="$(base_gh_review_common_dir)" || return 1
    repo_root="$(dirname "$common_dir")"
    repo_name="$(basename "$repo_root")"
    repo_parent="$(dirname "$repo_root")"
    printf '%s/%s-review-worktrees\n' "$repo_parent" "$repo_name"
}

base_gh_review_resolve_root() {
    local requested="${1:-}"
    local validate_root="${2:-0}"
    local root

    if [[ -n "$requested" ]]; then
        root="$requested"
    else
        root="$(base_gh_review_default_root)" || return 1
    fi
    if ((validate_root)); then
        root="$(base_gh_validate_worktree_root "$root" "review worktree root")" || return 1
    fi
    mkdir -p "$root" || return 1
    (cd "$root" && pwd -P)
}

base_gh_review_metadata_path() {
    local id="$1"
    local metadata_dir

    metadata_dir="$(base_gh_review_metadata_dir)" || return 1
    printf '%s/%s.json\n' "$metadata_dir" "$id"
}

base_gh_review_now() {
    printf '%(%Y-%m-%dT%H:%M:%SZ)T\n' -1
}

base_gh_review_ref() {
    local number="$1"
    local slug="$2"

    printf '%s/%s/%s\n' "$BASE_GH_REVIEW_REF_PREFIX" "$number" "$slug"
}

base_gh_review_id() {
    local number="$1"
    local slug="$2"

    printf 'pr-%s-%s\n' "$number" "$slug"
}

base_gh_review_path() {
    local root="$1"
    local number="$2"
    local slug="$3"

    printf '%s/%s\n' "$root" "$(base_gh_review_id "$number" "$slug")"
}

base_gh_review_ref_exists() {
    local ref="$1"

    git show-ref --verify --quiet "$ref"
}

base_gh_review_write_metadata() {
    local metadata_path="$1"
    local repo="$2"
    local number="$3"
    local slug="$4"
    local review_ref="$5"
    local worktree_path="$6"
    local head_sha="$7"
    local created_at="$8"
    local metadata_dir temporary_path

    metadata_dir="$(dirname "$metadata_path")"
    mkdir -p "$metadata_dir" || return 1
    temporary_path="$metadata_dir/.${number}-${slug}.json.tmp.$$"
    jq -n \
        --arg kind base-review-worktree \
        --arg repo "$repo" \
        --arg number "$number" \
        --arg slug "$slug" \
        --arg review_ref "$review_ref" \
        --arg worktree_path "$worktree_path" \
        --arg head_sha "$head_sha" \
        --arg created_at "$created_at" \
        '{kind:$kind,schema:1,repository:$repo,pull_request:($number|tonumber),slug:$slug,review_ref:$review_ref,worktree_path:$worktree_path,head_sha:$head_sha,created_at:$created_at}' \
        > "$temporary_path" || {
        rm -f "$temporary_path"
        return 1
    }
    mv -f "$temporary_path" "$metadata_path" || {
        rm -f "$temporary_path"
        return 1
    }
}

base_gh_review_restore_existing() {
    local worktree_path="$1"
    local review_ref="$2"
    local metadata_path="$3"
    local old_head="$4"
    local old_ref="$5"
    local new_head="$6"
    local recovery_failed=0 current_head current_ref metadata_state

    if [[ -e "$worktree_path" ]]; then
        git worktree remove "$worktree_path" || {
            base_gh_error "Unable to remove replacement review worktree '$worktree_path' during recovery."
            recovery_failed=1
        }
    fi
    if [[ -n "$old_head" && ! -e "$worktree_path" ]]; then
        git worktree add --detach "$worktree_path" "$old_head" || {
            base_gh_error "Unable to restore previous review worktree '$worktree_path' at '$old_head'."
            recovery_failed=1
        }
    fi
    current_ref="$(git rev-parse --verify "$review_ref" 2>/dev/null)" || current_ref=""
    if [[ "$current_ref" != "$old_ref" ]]; then
        if [[ -n "$old_ref" ]]; then
            git update-ref "$review_ref" "$old_ref" "$new_head" || recovery_failed=1
        else
            git update-ref -d "$review_ref" "$new_head" || recovery_failed=1
        fi
    fi
    if ((recovery_failed)); then
        current_head="$(git -C "$worktree_path" rev-parse HEAD 2>/dev/null)" || current_head=missing
        current_ref="$(git rev-parse --verify "$review_ref" 2>/dev/null)" || current_ref=missing
        metadata_state=absent
        [[ ! -e "$metadata_path" ]] || metadata_state=unchanged
        base_gh_error "Review refresh recovery incomplete: worktree '$worktree_path' HEAD=$current_head; $review_ref=$current_ref; metadata '$metadata_path': $metadata_state."
        return 1
    fi
}

base_gh_review_ownership_failure() {
    printf -v "$1" '%s' "$3"
    printf -v "$2" '%s' "$4"
    return 1
}

# Shared prune/refresh ownership predicate. Prune retains its historical SKIP
# categories and inspection handling; refresh requires every inspection to pass.
base_gh_review_owned_checkout() {
    local metadata_path="$1" current_repo="$2" physical_root="$3"
    local reason_var="$4" kind_var="$5" pr_filter="${6:-}" expected_id="${7:-}" strict="${8:-0}"
    local field value id metadata_id physical_path actual_head actual_ref probe_status inspection_details
    local -A record=()

    if [[ ! -e "$metadata_path" ]]; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'metadata is missing' orphan
        return 1
    fi
    if ! base_gh_review_metadata_valid "$metadata_path"; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'invalid metadata' orphan
        return 1
    fi
    for field in pull_request slug repository review_ref worktree_path head_sha; do
        value="$(jq -r ".$field" "$metadata_path")" || {
            base_gh_review_ownership_failure "$reason_var" "$kind_var" 'metadata inspection failed' orphan
            return 1
        }
        record["$field"]="$value"
    done
    metadata_id="$(basename "$metadata_path" .json)"
    id="$(base_gh_review_id "${record[pull_request]}" "${record[slug]}")"
    if [[ "$metadata_id" != "$id" || ( -n "$expected_id" && "$id" != "$expected_id" ) ||
        "${record[repository]}" != "$current_repo" ||
        "${record[review_ref]}" != "$(base_gh_review_ref "${record[pull_request]}" "${record[slug]}")" ||
        "${record[worktree_path]}" != "$(base_gh_review_path "$physical_root" "${record[pull_request]}" "${record[slug]}")" ]]; then
        value='metadata ownership/path mismatch'
        ((strict == 0)) || value+=" (recorded worktree '${record[worktree_path]}')"
        base_gh_review_ownership_failure "$reason_var" "$kind_var" "$value" orphan
        return 1
    fi
    if [[ -n "$pr_filter" && "${record[pull_request]}" != "$pr_filter" ]]; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" '' filtered
        return 1
    fi
    # Refresh uses the validated recorded head in its recovery hint, including
    # when attachment or stale-state checks below refuse the checkout.
    [[ -z "${11:-}" ]] || printf -v "${11}" '%s' "${record[head_sha]}"
    if [[ ! -e "${record[worktree_path]}" ]]; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'worktree missing; metadata and ref retained' orphan
        return 1
    fi
    if ! base_gh_worktree_is_valid "${record[worktree_path]}"; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'invalid worktree' orphan
        return 1
    fi
    physical_path="$(base_gh_resolve_physical_path "${record[worktree_path]}")" || {
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'path could not be resolved' orphan
        return 1
    }
    if [[ "$physical_path" != "$physical_root"/* ]]; then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'worktree is outside the review root' orphan
        return 1
    fi
    probe_status=0
    git -C "${record[worktree_path]}" symbolic-ref -q HEAD >/dev/null 2>&1 || probe_status=$?
    if ((probe_status == 0)); then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'worktree is branch-attached' orphan
        return 1
    elif ((strict && probe_status != 1)); then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'branch attachment inspection failed' orphan
        return 1
    fi
    probe_status=0
    base_gh_worktree_dirty "${record[worktree_path]}" inspection_details || probe_status=$?
    if ((probe_status == 0)); then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" 'dirty worktree' dirty
        return 1
    elif ((strict && probe_status != 1)); then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" "dirty inspection failed ($inspection_details)" orphan
        return 1
    fi
    actual_head="$(git -C "${record[worktree_path]}" rev-parse HEAD 2>/dev/null)" || {
        if ((strict)); then
            base_gh_review_ownership_failure "$reason_var" "$kind_var" 'HEAD inspection failed' stale
            return 1
        fi
        actual_head=''
    }
    actual_ref=''
    # Preserve prune's short circuit and classification of stale HEADs, while
    # strict refresh also inspects the ref for an accurate stale diagnostic.
    probe_status=1
    if ((strict)) || [[ "$actual_head" == "${record[head_sha]}" ]]; then
        probe_status=0
        base_gh_review_ref_exists "${record[review_ref]}" || probe_status=$?
    fi
    if ((strict && probe_status > 1)); then
        base_gh_review_ownership_failure "$reason_var" "$kind_var" "review ref inspection failed (HEAD=$actual_head, ref=<inspection failed>, recorded=${record[head_sha]})" stale
        return 1
    fi
    if ((probe_status == 0)); then
        actual_ref="$(git rev-parse "${record[review_ref]}^{commit}" 2>/dev/null)" || {
            if ((strict)); then
                base_gh_review_ownership_failure "$reason_var" "$kind_var" "review ref inspection failed (HEAD=$actual_head, ref=<inspection failed>, recorded=${record[head_sha]})" stale
                return 1
            fi
            actual_ref=''
        }
    elif ((strict)); then
        actual_ref='<missing>'
    fi
    if [[ "$actual_head" != "${record[head_sha]}" || "$actual_ref" != "${record[head_sha]}" ]]; then
        value='review head/ref is stale or mismatched'
        ((strict == 0)) || value+=" (HEAD=$actual_head, ref=$actual_ref, recorded=${record[head_sha]})"
        base_gh_review_ownership_failure "$reason_var" "$kind_var" "$value" stale
        return 1
    fi
    [[ -z "${9:-}" ]] || printf -v "$9" '%s' "$actual_head"
    [[ -z "${10:-}" ]] || printf -v "${10}" '%s' "$actual_ref"
    return 0
}

base_gh_review_refresh_refusal() {
    local worktree_path="$1" review_ref="$2" metadata_path="$3" reason="$4" recorded_head="${5:-}"
    local hint='Inspect and preserve local work before retrying, or fetch under a new --name.' checkout_arg

    case "$reason" in
        'invalid worktree') reason='path is not a valid Git worktree' ;;
        'dirty worktree') reason='worktree is dirty' ;;
        'worktree is branch-attached'|'review head/ref is stale or mismatched'*)
            if [[ -n "$recorded_head" ]]; then
                printf -v checkout_arg '%q' "$worktree_path"
                hint="Preserve commits with git -C $checkout_arg branch <name>, then git -C $checkout_arg switch --detach $recorded_head before retrying, or fetch under a new --name."
            fi
            ;;
    esac
    base_gh_error "Cannot refresh review worktree '$worktree_path': $reason. Inspect '$worktree_path', ref '$review_ref' and metadata '$metadata_path'. $hint"
}

base_gh_review_refresh_existing() {
    local worktree_path="$1"
    local review_ref="$2"
    local metadata_path="$3"
    local repo="$4"
    local number="$5"
    local slug="$6"
    local head_sha="$7"
    local old_head old_ref actual_sha created_at ownership_reason ownership_kind physical_root
    local verified_head verified_ref recorded_head=''

    physical_root="$(base_gh_resolve_physical_path "$(dirname "$worktree_path")")" || {
        base_gh_error "Cannot refresh review worktree '$worktree_path': review root inspection failed. Inspect the recorded root in '$metadata_path' before retrying."
        return 1
    }
    if ! base_gh_review_owned_checkout "$metadata_path" "$repo" "$physical_root" ownership_reason ownership_kind '' "$(base_gh_review_id "$number" "$slug")" 1 old_head old_ref recorded_head; then
        base_gh_review_refresh_refusal "$worktree_path" "$review_ref" "$metadata_path" "$ownership_reason" "$recorded_head"
        return 1
    fi

    # Ignore configured ref mappings as well as omitting a destination, so
    # fetching cannot update the existing review ref before validation.
    git fetch --refmap= origin "pull/$number/head" || {
        base_gh_error "Unable to fetch pull request #$number into '$review_ref'."
        return 1
    }
    actual_sha="$(git rev-parse --verify 'FETCH_HEAD^{commit}' 2>/dev/null)" || actual_sha=""
    if [[ "$actual_sha" != "$head_sha" ]]; then
        base_gh_error "Fetched review head for #$number did not match the GitHub head SHA."
        return 1
    fi

    # Fetch may take long enough for another terminal to commit or change
    # ownership. Revalidate at the removal boundary against the original OIDs.
    if ! base_gh_review_owned_checkout "$metadata_path" "$repo" "$physical_root" ownership_reason ownership_kind '' "$(base_gh_review_id "$number" "$slug")" 1 verified_head verified_ref; then
        base_gh_review_refresh_refusal "$worktree_path" "$review_ref" "$metadata_path" "$ownership_reason" "$recorded_head"
        return 1
    fi
    if [[ "$verified_head" != "$old_head" || "$verified_ref" != "$old_ref" ]]; then
        base_gh_review_refresh_refusal "$worktree_path" "$review_ref" "$metadata_path" 'review head/ref changed during fetch' "$recorded_head"
        return 1
    fi
    if [[ -n "$old_head" ]]; then
        git worktree remove "$worktree_path" || {
            base_gh_error "Unable to remove existing review worktree '$worktree_path'."
            return 1
        }
    fi

    # Metadata is installed atomically only after the replacement is ready.
    # Until then, keep its exact original bytes for recovery.
    created_at="$(base_gh_review_now)"
    if ! git update-ref "$review_ref" "$head_sha" "${old_ref:-0000000000000000000000000000000000000000}"; then
        base_gh_error "Unable to update review ref '$review_ref'."
    elif ! git worktree add --detach "$worktree_path" "$head_sha"; then
        base_gh_error "Unable to create detached review worktree '$worktree_path'."
    elif ! base_gh_review_write_metadata "$metadata_path" "$repo" "$number" "$slug" "$review_ref" "$worktree_path" "$head_sha" "$created_at"; then
        base_gh_error "Unable to write review metadata '$metadata_path'."
    else
        return 0
    fi

    base_gh_review_restore_existing "$worktree_path" "$review_ref" "$metadata_path" "$old_head" "$old_ref" "$head_sha" || return 1
    return 1
}

base_gh_review_agent_path() {
    [[ "$1" == skills.md ]] && return 0
    case "/$1" in
        */AGENTS.md|*/AGENTS.override.md|*/CLAUDE.md|*/CLAUDE.local.md|*/.mcp.json|\
        */.claude/*|*/.codex/*|*/.github/copilot-instructions.md|\
        */.github/instructions/*|*/.github/prompts/*) return 0 ;;
        *) return 1 ;;
    esac
}

# Parse Git's NUL-delimited records before displaying anything. C locale makes
# printf %q escape even non-ASCII control bytes and invalid UTF-8.
base_gh_review_agent_changes() {
    local LC_ALL=C status path destination count=0 records=0 expected="$1"
    local -a changes=()
    while IFS= read -r -d '' status; do
        IFS= read -r -d '' path && [[ -n "$path" ]] || return 1
        destination=''
        case "$status" in
            R[0-9]*)
                IFS= read -r -d '' destination && [[ -n "$destination" ]] || return 1
                ;;
            A|M|D|T) ;;
            *) return 1 ;;
        esac
        ((++records))
        if ! base_gh_review_agent_path "$path" && ! base_gh_review_agent_path "$destination"; then
            continue
        fi
        ((++count))
        if ((count <= 20)); then
            if [[ -n "$destination" ]]; then
                printf -v 'changes[count-1]' 'R %q -> %q' "$path" "$destination"
            else
                printf -v 'changes[count-1]' '%s %q' "$status" "$path"
            fi
        fi
    done
    [[ -z "$status" && ( -z "$expected" || "$records" == "$expected" ) ]] || return 1
    ((count)) || return 0
    printf 'WARNING: agent configuration changes from the pull request:\n'
    printf '  %s\n' "${changes[@]}"
    if ((count > 20)); then
        printf '  %d more\n' "$((count - 20))"
    fi
}

base_gh_review_agent_warning() {
    local pr_json="$1" head="$2" base ancestor expected changes reason=''
    # Validate before command substitution strips trailing newlines.
    base="$(jq -r '.base.sha |
        if . == null then "missing"
        elif type != "string" then "malformed"
        elif test("\\A[0-9a-fA-F]{40}\\z") then . else "malformed" end' <<< "$pr_json")"
    if [[ "$base" == missing ]]; then
        reason='missing base SHA'
    elif [[ -z "$base" || "$base" == malformed ]]; then
        reason='malformed base SHA'
    elif ! git cat-file -e "$base^{commit}" 2>/dev/null &&
         ! git fetch --no-write-fetch-head --no-tags --no-recurse-submodules --refmap= origin "$base" >/dev/null 2>&1; then
        reason='could not fetch the base commit'
    elif ! ancestor="$(git merge-base "$base" "$head" 2>/dev/null)"; then
        reason='could not compute the merge base'
    else
        expected="$(jq -r '.changed_files // empty' <<< "$pr_json")"
        if ! changes="$(
            git diff --no-relative --no-ext-diff --no-textconv --ignore-submodules=none \
                --name-status -z -M "$ancestor" "$head" -- 2>/dev/null |
                base_gh_review_agent_changes "$expected"
            ((PIPESTATUS[0] == 0 && PIPESTATUS[1] == 0))
        )"; then
            reason='failed or incomplete file comparison'
        fi
    fi

    if [[ -n "$reason" ]]; then
        printf 'WARNING: agent configuration was not checked (%s).\n' "$reason"
    elif [[ -n "$changes" ]]; then
        printf '%s\n' "$changes"
    else
        return 0
    fi
    cat <<'GUIDANCE'
Agent sessions started here or reading checkout files may load PR instructions or settings.
Review rules come from the base branch. Please do not grant workspace trust for the
repository and do not start any agent session inside the checkout. Starting above the checkout
is insufficient. Reading any checkout file, even README.md, can load instructions.
Inspect all review files as Git blobs from a trusted checkout or workspace with
git show <head-oid>:<path> without filters. See docs/github-workflow.md#review-worktrees.
GUIDANCE
}

base_gh_review_fetch() {
    local number="${1:-}"
    local repo="" slug="" root="" review_root="" review_id review_ref worktree_path metadata_path
    local pr_json head_sha base_repo state created_at actual_sha origin_repo
    local refresh=0 review_ref_exists=0 ref_status
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "name|value|--name"
        "repo|value|--repo"
        "root|value|--root"
        "refresh|flag|--refresh"
    )
    local -A parsed_options=()

    if [[ "$number" == -h || "$number" == --help ]]; then
        base_gh_review_leaf_usage fetch
        return 0
    fi
    [[ -n "$number" ]] || {
        base_gh_review_usage_error fetch "Missing pull request number."
        return $?
    }
    shift
    while (($#)); do
        case "$1" in
            --name|--repo|--root)
                (($# > 1)) || {
                    base_gh_review_usage_error fetch "Option '$1' requires an argument."
                    return $?
                }
                parser_args+=("$1" "$2")
                shift 2
                ;;
            --refresh)
                parser_args+=("$1")
                shift
                ;;
            -h|--help)
                base_gh_review_leaf_usage fetch
                return 0
                ;;
            *)
                positionals+=("$1")
                shift
                ;;
        esac
    done
    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_review_usage_error fetch "Could not parse review fetch arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_review_usage_error fetch "Unknown option '${positionals[0]}'."
        return $?
    fi
    base_gh_review_validate_number "$number" || {
        base_gh_review_usage_error fetch "Pull request number must be a positive integer."
        return $?
    }
    slug="${parsed_options[name]:-}"
    [[ -n "$slug" ]] || {
        base_gh_review_usage_error fetch "Missing required --name."
        return $?
    }
    base_gh_review_validate_slug "$slug" || {
        base_gh_review_usage_error fetch "Review name must be lower-case kebab-case."
        return $?
    }
    repo="${parsed_options[repo]:-}"
    if [[ -n "$repo" ]]; then
        repo="$(base_gh_normalize_github_repo "$repo")" || {
            base_gh_error "Invalid GitHub repository '$repo'."
            return 2
        }
    else
        repo="$(base_gh_infer_github_repo)" || {
            base_gh_error "Unable to infer the GitHub repository from origin."
            return 1
        }
    fi
    review_id="$(base_gh_review_id "$number" "$slug")"
    metadata_path="$(base_gh_review_metadata_path "$review_id")" || {
        base_gh_error "Unable to resolve review metadata path."
        return 1
    }
    root="${parsed_options[root]:-}"
    review_root="$(base_gh_review_resolve_root "$root" 1)" || {
        base_gh_error "Unable to prepare the review worktree root."
        return 1
    }
    refresh="${parsed_options[refresh]:-0}"
    review_ref="$(base_gh_review_ref "$number" "$slug")"
    worktree_path="$(base_gh_review_path "$review_root" "$number" "$slug")"

    base_gh_require_command jq || return 1
    pr_json="$(base_cli_gh_run api "repos/$repo/pulls/$number" 2>&1)" || {
        base_gh_error "Unable to read pull request #$number from '$repo'."
        return 1
    }
    base_repo="$(jq -r '.base.repo.full_name // empty' <<< "$pr_json")"
    [[ "$base_repo" == "$repo" ]] || {
        base_gh_error "Pull request #$number is not based on '$repo'."
        return 1
    }
    head_sha="$(jq -r '.head.sha // empty' <<< "$pr_json")"
    [[ "$head_sha" =~ ^[0-9a-fA-F]{40}$ ]] || {
        base_gh_error "Pull request #$number did not provide a valid head SHA."
        return 1
    }
    state="$(jq -r '.state // empty' <<< "$pr_json")"
    [[ "$state" == open || "$state" == closed ]] || {
        base_gh_error "Pull request #$number returned an invalid state."
        return 1
    }

    origin_repo="$(base_gh_infer_github_repo)" || {
        base_gh_error "Unable to infer the GitHub repository from origin."
        return 1
    }
    if [[ "$origin_repo" != "$repo" ]]; then
        base_gh_error "Review fetch requires '$repo' to match the checkout's origin '$origin_repo'."
        return 1
    fi

    if base_gh_review_ref_exists "$review_ref"; then
        review_ref_exists=1
    else
        ref_status=$?
        if ((ref_status != 1)); then
            base_gh_error "Cannot inspect review ref '$review_ref' for '$worktree_path': review ref inspection failed. Inspect metadata '$metadata_path' before retrying."
            return 1
        fi
    fi
    if [[ -e "$metadata_path" || -L "$metadata_path" || -e "$worktree_path" || -L "$worktree_path" ]] || ((review_ref_exists)); then
        if ((refresh == 0)); then
            base_gh_error "Review checkout '$review_id' already exists; pass --refresh only for a clean checkout."
            return 1
        fi
        base_gh_review_refresh_existing "$worktree_path" "$review_ref" "$metadata_path" "$repo" "$number" "$slug" "$head_sha" || return 1
    else
        git fetch origin "pull/$number/head:$review_ref" || {
            base_gh_error "Unable to fetch pull request #$number into '$review_ref'."
            return 1
        }
        git worktree add --detach "$worktree_path" "$review_ref" || {
            git update-ref -d "$review_ref" "$head_sha" >/dev/null 2>&1 || true
            base_gh_error "Unable to create detached review worktree '$worktree_path'."
            return 1
        }
        actual_sha="$(git -C "$worktree_path" rev-parse HEAD 2>/dev/null)" || actual_sha=""
        if [[ "$actual_sha" != "$head_sha" ]]; then
            git worktree remove "$worktree_path" >/dev/null 2>&1 || true
            git update-ref -d "$review_ref" "$actual_sha" >/dev/null 2>&1 || true
            base_gh_error "Fetched review head for #$number did not match the GitHub head SHA."
            return 1
        fi
        created_at="$(base_gh_review_now)"
        base_gh_review_write_metadata "$metadata_path" "$repo" "$number" "$slug" "$review_ref" "$worktree_path" "$head_sha" "$created_at" || {
            git worktree remove "$worktree_path" >/dev/null 2>&1 || true
            git update-ref -d "$review_ref" "$head_sha" >/dev/null 2>&1 || true
            base_gh_error "Unable to write review metadata '$metadata_path'."
            return 1
        }
    fi

    base_gh_review_agent_warning "$pr_json" "$head_sha" >&2
    printf 'CREATED %s\n' "$worktree_path"
    printf '  PR:    #%s (%s)\n' "$number" "$state"
    printf '  Ref:   %s\n' "$review_ref"
    printf '  Head:  %s\n' "$head_sha"
    printf '  State: detached\n'
}

base_gh_review_metadata_valid() {
    local metadata_path="$1"

    jq -e '
        .kind == "base-review-worktree" and
        .schema == 1 and
        (.repository | type == "string" and length > 0) and
        (.pull_request | type == "number" and . >= 1 and floor == .) and
        (.slug | type == "string" and test("^[a-z0-9]+(-[a-z0-9]+)*$")) and
        (.review_ref | type == "string" and test("^refs/base-review/pr/[1-9][0-9]*/[a-z0-9]+(-[a-z0-9]+)*$")) and
        (.worktree_path | type == "string" and startswith("/")) and
        (.head_sha | type == "string" and test("^[0-9a-fA-F]{40}$")) and
        (.created_at | type == "string" and length > 0)
    ' "$metadata_path" >/dev/null 2>&1
}

base_gh_review_pr_state() {
    local repo="$1"
    local number="$2"
    local output_var="$3"
    local sha_var="$4"
    local pr_json pr_state merged_at head_sha

    pr_json="$(base_cli_gh_run api "repos/$repo/pulls/$number" 2>&1)" || {
        if [[ "$pr_json" == *"404"* || "$pr_json" == *"Not Found"* ]]; then
            printf -v "$output_var" '%s' missing
            printf -v "$sha_var" '%s' ''
            return 0
        fi
        return 2
    }
    pr_state="$(jq -r '.state // empty' <<< "$pr_json")"
    merged_at="$(jq -r '.merged_at // empty' <<< "$pr_json")"
    head_sha="$(jq -r '.head.sha // empty' <<< "$pr_json")"
    if [[ -n "$merged_at" ]]; then
        pr_state=merged
    elif [[ "$pr_state" == closed ]]; then
        pr_state=closed_unmerged
    elif [[ "$pr_state" == open ]]; then
        pr_state=open
    else
        return 2
    fi
    printf -v "$output_var" '%s' "$pr_state"
    printf -v "$sha_var" '%s' "$head_sha"
}

base_gh_review_prune() {
    local root="" review_root metadata_dir metadata_path ownership_reason ownership_kind
    local dry_run=1 dry_run_requested=0 yes=0 closed_unmerged=0 pr_filter=""
    local number slug repo current_repo review_ref worktree_path head_sha created_at id
    local state current_sha physical_root physical_path actual_sha
    local removed=0 skipped_open=0 skipped_closed=0 skipped_dirty=0 skipped_stale=0 skipped_orphan=0 failed=0
    local metadata_id
    local -a parser_args=() positionals=()
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "dry_run|flag|--dry-run"
        "yes|flag|--yes"
        "closed_unmerged|flag|--closed-unmerged"
        "pr|value|--pr"
        "root|value|--root"
    )
    local -A parsed_options=() seen_paths=() seen_refs=()

    while (($#)); do
        case "$1" in
            --dry-run|--yes|--closed-unmerged)
                parser_args+=("$1")
                shift
                ;;
            --pr|--root)
                (($# > 1)) || {
                    base_gh_review_usage_error prune "Option '$1' requires an argument."
                    return $?
                }
                parser_args+=("$1" "$2")
                shift 2
                ;;
            -h|--help)
                base_gh_review_leaf_usage prune
                return 0
                ;;
            *)
                positionals+=("$1")
                shift
                ;;
        esac
    done
    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_review_usage_error prune "Could not parse review prune arguments."
        return $?
    fi
    if ((${#positionals[@]} > 0)); then
        base_gh_review_usage_error prune "Unknown option '${positionals[0]}'."
        return $?
    fi
    dry_run_requested="${parsed_options[dry_run]:-0}"
    yes="${parsed_options[yes]:-0}"
    closed_unmerged="${parsed_options[closed_unmerged]:-0}"
    pr_filter="${parsed_options[pr]:-}"
    if [[ -n "$pr_filter" ]]; then
        base_gh_review_validate_number "$pr_filter" || {
            base_gh_review_usage_error prune "--pr must be a positive integer."
            return $?
        }
    fi
    if ((dry_run_requested && yes)); then
        base_gh_review_usage_error prune "Options '--dry-run' and '--yes' cannot be used together."
        return $?
    fi
    ((yes)) && dry_run=0

    base_gh_require_git_repo || return 1
    base_gh_require_command jq || return 1
    current_repo="$(base_gh_infer_github_repo)" || {
        base_gh_error "Unable to infer the GitHub repository from origin."
        return 1
    }
    metadata_dir="$(base_gh_review_metadata_dir)" || {
        base_gh_error "Unable to resolve review metadata directory."
        return 1
    }
    root="${parsed_options[root]:-}"
    review_root="$(base_gh_review_resolve_root "$root")" || {
        base_gh_error "Unable to prepare the review worktree root."
        return 1
    }
    physical_root="$(base_gh_resolve_physical_path "$review_root")" || return 1
    [[ "$dry_run" -eq 1 ]] && printf '[DRY-RUN] Review prune preview.\n'
    printf 'Review worktrees\n'

    if [[ -d "$metadata_dir" ]]; then
        while IFS= read -r metadata_path; do
            [[ -n "$metadata_path" ]] || continue
            metadata_id="$(basename "$metadata_path" .json)"
            if ! base_gh_review_metadata_valid "$metadata_path"; then
                printf 'SKIP   %s  invalid metadata; retained\n' "$metadata_path"
                skipped_orphan=$((skipped_orphan + 1))
                continue
            fi
            number="$(jq -r '.pull_request | tostring' "$metadata_path")"
            slug="$(jq -r '.slug' "$metadata_path")"
            repo="$(jq -r '.repository' "$metadata_path")"
            review_ref="$(jq -r '.review_ref' "$metadata_path")"
            worktree_path="$(jq -r '.worktree_path' "$metadata_path")"
            head_sha="$(jq -r '.head_sha' "$metadata_path")"
            created_at="$(jq -r '.created_at' "$metadata_path")"
            id="$(base_gh_review_id "$number" "$slug")"
            seen_paths["$worktree_path"]=1
            seen_refs["$review_ref"]=1

            if ! base_gh_review_owned_checkout "$metadata_path" "$current_repo" "$physical_root" ownership_reason ownership_kind "$pr_filter"; then
                case "$ownership_kind" in
                    filtered) continue ;;
                    dirty) skipped_dirty=$((skipped_dirty + 1)) ;;
                    stale) skipped_stale=$((skipped_stale + 1)) ;;
                    *) skipped_orphan=$((skipped_orphan + 1)) ;;
                esac
                if [[ "$ownership_reason" == 'metadata ownership/path mismatch' ]]; then
                    printf 'SKIP   %s  %s; retained\n' "$metadata_path" "$ownership_reason"
                elif [[ "$ownership_reason" == 'worktree missing; metadata and ref retained' ]]; then
                    printf 'SKIP   %s (%s)  %s\n' "$worktree_path" "$review_ref" "$ownership_reason"
                else
                    printf 'SKIP   %s (%s)  %s; retained\n' "$worktree_path" "$review_ref" "$ownership_reason"
                fi
                continue
            fi
            if ! base_gh_review_pr_state "$repo" "$number" state current_sha; then
                printf 'FAIL   %s (%s)  GitHub PR verification failed; retained\n' "$worktree_path" "$review_ref"
                failed=$((failed + 1))
                continue
            fi
            if [[ "$state" == missing ]]; then
                printf 'SKIP   %s (%s)  GitHub PR missing; retained\n' "$worktree_path" "$review_ref"
                skipped_orphan=$((skipped_orphan + 1))
                continue
            fi
            if [[ "$current_sha" != "$head_sha" ]]; then
                printf 'SKIP   %s (%s)  PR head changed since review checkout; retained\n' "$worktree_path" "$review_ref"
                skipped_stale=$((skipped_stale + 1))
                continue
            fi
            case "$state" in
                open)
                    printf 'SKIP   %s (%s)  open PR; retained\n' "$worktree_path" "$review_ref"
                    skipped_open=$((skipped_open + 1))
                    continue
                    ;;
                closed_unmerged)
                    if ((closed_unmerged == 0)); then
                        printf 'SKIP   %s (%s)  closed unmerged PR; retained\n' "$worktree_path" "$review_ref"
                        skipped_closed=$((skipped_closed + 1))
                        continue
                    fi
                    ;;
                merged)
                    ;;
                *)
                    printf 'FAIL   %s (%s)  unknown PR state; retained\n' "$worktree_path" "$review_ref"
                    failed=$((failed + 1))
                    continue
                    ;;
            esac

            if ((dry_run)); then
                printf '[DRY-RUN] REMOVE %s (%s); delete review ref and metadata\n' "$worktree_path" "$review_ref"
                removed=$((removed + 1))
                continue
            fi
            if ! git worktree remove "$worktree_path"; then
                printf 'FAIL   %s (%s)  worktree removal failed; retained\n' "$worktree_path" "$review_ref"
                failed=$((failed + 1))
                continue
            fi
            if ! git update-ref -d "$review_ref" "$head_sha"; then
                printf 'FAIL   %s (%s)  review ref removal failed; metadata retained\n' "$worktree_path" "$review_ref"
                failed=$((failed + 1))
                continue
            fi
            if ! rm -f "$metadata_path"; then
                printf 'FAIL   %s (%s)  metadata removal failed\n' "$worktree_path" "$review_ref"
                failed=$((failed + 1))
                continue
            fi
            printf 'REMOVE %s (%s)\n' "$worktree_path" "$review_ref"
            removed=$((removed + 1))
        done < <(find "$metadata_dir" -maxdepth 1 -type f -name '*.json' -print | sort)
    fi

    if [[ -d "$review_root" ]]; then
        for worktree_path in "$review_root"/pr-*; do
            [[ -d "$worktree_path" ]] || continue
            id="$(basename "$worktree_path")"
            [[ "$id" =~ $BASE_GH_REVIEW_ID_PATTERN ]] || continue
            [[ -n "$pr_filter" && "$id" != pr-${pr_filter}-* ]] && continue
            [[ ${seen_paths["$worktree_path"]+seen} ]] && continue
            printf 'SKIP   %s  no review metadata; retained\n' "$worktree_path"
            skipped_orphan=$((skipped_orphan + 1))
        done
    fi
    while IFS= read -r review_ref; do
        [[ -n "$review_ref" ]] || continue
        [[ ${seen_refs["$review_ref"]+seen} ]] && continue
        [[ -n "$pr_filter" && "$review_ref" != "$BASE_GH_REVIEW_REF_PREFIX/$pr_filter/"* ]] && continue
        printf 'SKIP   %s  no review metadata; retained\n' "$review_ref"
        skipped_orphan=$((skipped_orphan + 1))
    done < <(git for-each-ref --format='%(refname)' "$BASE_GH_REVIEW_REF_PREFIX")

    printf 'Summary: %s %s, %s skipped open, %s skipped closed-unmerged, %s skipped dirty, %s skipped stale, %s skipped orphaned/unowned, %s failed.\n' \
        "$removed" "$([[ "$dry_run" -eq 1 ]] && printf 'would remove' || printf 'removed')" \
        "$skipped_open" "$skipped_closed" "$skipped_dirty" "$skipped_stale" "$skipped_orphan" "$failed"
    if ((dry_run)); then
        printf 'Run with --yes to apply these changes.\n'
    fi
    ((failed == 0))
}

base_gh_review_main() {
    local command="${1:-}"
    shift || true

    case "$command" in
        fetch)
            base_gh_review_fetch "$@"
            ;;
        prune)
            base_gh_review_prune "$@"
            ;;
        -h|--help|help|"")
            base_gh_review_usage
            ;;
        *)
            base_gh_usage_error base_gh_review_usage "Unknown gh review command '$command'."
            return $?
            ;;
    esac
}

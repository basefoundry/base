#!/usr/bin/env bash

[[ -n "${_base_gh_protected_paths_sourced:-}" ]] && return 0
_base_gh_protected_paths_sourced=1
readonly _base_gh_protected_paths_sourced

readonly _BASE_GH_PROTECTED_PATHS_LIST='governance/protected-paths.txt'
readonly _BASE_GH_PROTECTED_PATHS_CHECK='Core product validation'
readonly _BASE_GH_PROTECTED_PATHS_STATUS='base/issue-branch-policy'

base_gh_protected_paths_usage() {
    cat <<'EOT'
Usage:
  ./bin/basectl gh pr protected-paths <number>

Purpose:
  Check whether a pull request changes a path that always needs the maintainer.
  Run it from a clean checkout of current main, with that checkout's own basectl.

Options:
  -h, --help  Show this help text.

Result:
  0  No match. This does not prove that the change is safe.
  1  The check could not be completed. Ask the maintainer.
  2  The command was used incorrectly.
  3  A protected path matched. The result says whether only governance paths
     matched.

The command writes nothing to GitHub, and changes no branch, ref or file in the
checkout. It downloads Git objects, and Base records the run in its local log and
history like any other command.
EOT
}

base_gh_protected_paths_stop() {
    base_gh_error "Protected paths check stopped: $1 Do not merge on this result. Ask the maintainer."
    return 1
}

base_gh_protected_paths_running_root() {
    cd "$BASE_HOME" 2>/dev/null && pwd -P
}

# Print main, head and merge as origin has them now, one per line.
base_gh_protected_paths_live_revisions() {
    local number="$1" branch="$2" listing name revision found

    listing="$(git ls-remote origin "refs/heads/$branch" "refs/pull/$number/head" "refs/pull/$number/merge" 2>/dev/null)" || return 1
    for name in "refs/heads/$branch" "refs/pull/$number/head" "refs/pull/$number/merge"; do
        found="$(awk -F '\t' -v name="$name" '$2 == name { print $1 }' <<< "$listing")" || return 1
        [[ "$found" =~ ^[0-9a-f]{40}$ ]] || return 1
        revision+="$found"$'\n'
    done
    printf '%s' "$revision"
}

# Fill the caller's list_areas and list_paths.
base_gh_protected_paths_read_list() {
    local revision="$1" content line area path protects_itself=0 complete=0

    content="$(git show "$revision:$_BASE_GH_PROTECTED_PATHS_LIST" 2>/dev/null)" || return 1
    # The end line proves that the whole list was read, so the list itself cannot hold one.
    [[ $'\n'"$content"$'\n' != *$'\nend of list\n'* ]] || return 1
    while IFS= read -r line; do
        if [[ "$line" == 'end of list' ]]; then
            complete=1
            break
        fi
        [[ -z "$line" || "$line" == '#'* ]] && continue
        [[ "$line" =~ ^(workflows|rulesets|credentials|security|trust|installers|mcp|gates|releases|governance)\ ([^/[:space:]][^[:space:]]*)$ ]] || return 1
        area="${BASH_REMATCH[1]}"
        path="${BASH_REMATCH[2]}"
        case "/$path/" in
            */../*|*/./*) return 1 ;;
        esac
        # Only a leading **/ is a pattern. Reject anything else that looks like one.
        [[ -n "${path#"**/"}" && "${path#"**/"}" != *[*?[]* ]] || return 1
        list_areas+=("$area")
        list_paths+=("$path")
        [[ "$area $path" == "gates $_BASE_GH_PROTECTED_PATHS_LIST" ]] && protects_itself=1
    done <<< "$content"$'\nend of list'
    ((complete && protects_itself))
}

# A file that replaces a protected folder also matches.
base_gh_protected_paths_entry_covers() {
    local entry="$1" name="$2" anywhere=''

    if [[ "$entry" == "**/"* ]]; then
        entry="${entry#"**/"}"
        anywhere='*'
    fi
    # An unquoted * in anywhere matches any leading folders.
    # shellcheck disable=SC2053
    [[ "/$name" == $anywhere"/$entry" || "/$name/" == $anywhere"/$entry" ]] && return 0
    # shellcheck disable=SC2053
    [[ "$entry" == */ && "/$name" == $anywhere"/$entry"* ]]
}

# Called for each changed path. Prints one line for each protected area it is in.
base_gh_protected_paths_match() {
    local status="$1" path="$2" destination="$3" name entry shown index
    local -A printed=()

    base_gh_changed_paths_format shown "$status" "$path" "$destination"
    for index in "${!list_paths[@]}"; do
        entry="${list_paths[index]}"
        for name in "$path" "$destination"; do
            [[ -n "$name" ]] || continue
            [[ -z "${printed[${list_areas[index]}]:-}" ]] || continue
            base_gh_protected_paths_entry_covers "$entry" "$name" || continue
            printed["${list_areas[index]}"]=1
            printf '%s: %s\n' "${list_areas[index]}" "$shown" || return 1
        done
    done
    return 0
}

base_gh_protected_paths_compare() {
    local LC_ALL=C

    base_gh_changed_paths_diff "$1" "$2" | base_gh_changed_paths_read base_gh_protected_paths_match "${3:-}"
    ((PIPESTATUS[0] == 0 && PIPESTATUS[1] == 0))
}

# Print the ID of the newest required check for the head when it passed.
base_gh_protected_paths_check_id() {
    local repo="$1" head="$2"

    gh api "repos/$repo/commits/$head/check-runs?check_name=${_BASE_GH_PROTECTED_PATHS_CHECK// /%20}&filter=latest&per_page=100" 2>/dev/null |
        jq -er --arg name "$_BASE_GH_PROTECTED_PATHS_CHECK" --arg head "$head" '
            select(.total_count == (.check_runs | length))
            | [.check_runs[] | select(.name == $name and .app.slug == "github-actions" and .head_sha == $head)]
            | max_by(.id) | select(.status == "completed" and .conclusion == "success") | .id'
    ((PIPESTATUS[0] == 0 && PIPESTATUS[1] == 0))
}

# The branch policy is a commit status on the head. It never covers a merge revision.
base_gh_protected_paths_branch_policy_passed() {
    local repo="$1" head="$2"

    gh api "repos/$repo/commits/$head/status?per_page=100" 2>/dev/null |
        jq -e --arg name "$_BASE_GH_PROTECTED_PATHS_STATUS" --arg head "$head" '
            .sha == $head and .total_count == (.statuses | length)
            and ([.statuses[] | select(.context == $name) | .state] == ["success"])' >/dev/null
    ((PIPESTATUS[0] == 0 && PIPESTATUS[1] == 0))
}

# The Tests workflow prints the revisions that each job used in its log.
base_gh_protected_paths_tested_revision() {
    local repo="$1" job="$2" log found

    log="$(gh run view --repo "$repo" --job "$job" --log 2>/dev/null)" || return 1
    found="$(LC_ALL=C sed -n 's/^.*Z   CI_REVISION: \([^[:space:]]*\)[[:space:]]*$/\1/p' <<< "$log")" || return 1
    LC_ALL=C sort -u <<< "$found"
}

base_gh_protected_paths_run() {
    local number="$1" repo root running pr_json branch revisions main head merge ancestor expected job tested
    local parents local_head pr_head shallow latest pr_matches merge_matches changes line complete=0 result='no match'
    local -a list_areas=() list_paths=() matches=()
    local -A seen=()
    local -x GIT_NO_REPLACE_OBJECTS=1

    base_gh_require_git_repo || return 1
    base_gh_require_command gh || return 1
    base_gh_require_command jq || return 1
    root="$(git rev-parse --show-toplevel 2>/dev/null)" && root="$(cd "$root" 2>/dev/null && pwd -P)" &&
        running="$(base_gh_protected_paths_running_root)" && [[ -n "$root" && "$running" == "$root" ]] ||
        { base_gh_protected_paths_stop "run this checkout's own command, ./bin/basectl, from its root."; return 1; }
    shallow="$(git rev-parse --is-shallow-repository 2>/dev/null)" && [[ "$shallow" == false ]] ||
        { base_gh_protected_paths_stop 'this checkout does not have the full history.'; return 1; }
    repo="$(base_gh_infer_github_repo)" ||
        { base_gh_protected_paths_stop 'could not identify the GitHub repository from origin.'; return 1; }

    pr_json="$(gh api "repos/$repo/pulls/$number" 2>/dev/null)" || pr_json=''
    if ! branch="$(jq -er --arg repo "$repo" --argjson number "$number" '
            select(.number == $number and .state == "open" and .base.repo.full_name == $repo
                and .base.ref == .base.repo.default_branch) | .base.ref' <<< "$pr_json")" ||
        ! expected="$(jq -er '.changed_files | select(type == "number" and . > 0)' <<< "$pr_json")"; then
        base_gh_protected_paths_stop "could not read #$number as an open pull request into the default branch of $repo."
        return 1
    fi
    revisions="$(base_gh_protected_paths_live_revisions "$number" "$branch")" ||
        { base_gh_protected_paths_stop 'GitHub has no current merge revision. There may be a conflict.'; return 1; }
    { read -r main; read -r head; read -r merge; } <<< "$revisions"
    pr_head="$(jq -er '.head.sha' <<< "$pr_json")" && [[ "$pr_head" == "$head" ]] ||
        { base_gh_protected_paths_stop 'the pull request moved while it was read.'; return 1; }
    local_head="$(git rev-parse HEAD 2>/dev/null)" && [[ "$local_head" == "$main" ]] ||
        { base_gh_protected_paths_stop "this checkout is not at current $branch ($main)."; return 1; }
    changes="$(git status --porcelain 2>/dev/null)" ||
        { base_gh_protected_paths_stop 'could not read the state of this checkout.'; return 1; }
    [[ -z "$changes" ]] ||
        { base_gh_protected_paths_stop 'this checkout has local changes.'; return 1; }
    git fetch --quiet --no-write-fetch-head --no-tags --no-recurse-submodules --refmap= \
        origin "$main" "$head" "$merge" >/dev/null 2>&1 ||
        { base_gh_protected_paths_stop 'could not fetch the pull request revisions.'; return 1; }

    parents="$(git show -s --format=%P "$merge" 2>/dev/null)" && [[ "$parents" == "$main $head" ]] ||
        { base_gh_protected_paths_stop "the merge revision was not made from current $branch and the current head."; return 1; }
    ancestor="$(git merge-base --all "$main" "$head" 2>/dev/null)" && [[ "$ancestor" =~ ^[0-9a-f]{40}$ ]] ||
        { base_gh_protected_paths_stop 'could not find one merge base.'; return 1; }
    base_gh_protected_paths_read_list "$main" ||
        { base_gh_protected_paths_stop "$_BASE_GH_PROTECTED_PATHS_LIST is missing or invalid on $branch."; return 1; }

    pr_matches="$(base_gh_protected_paths_compare "$ancestor" "$head" "$expected")" ||
        { base_gh_protected_paths_stop "the pull request's list of changed files is incomplete."; return 1; }
    merge_matches="$(base_gh_protected_paths_compare "$main" "$merge")" ||
        { base_gh_protected_paths_stop 'could not compare the merge result.'; return 1; }

    job="$(base_gh_protected_paths_check_id "$repo" "$head")" ||
        { base_gh_protected_paths_stop "the required check '$_BASE_GH_PROTECTED_PATHS_CHECK' has not passed on this head."; return 1; }
    tested="$(base_gh_protected_paths_tested_revision "$repo" "$job")" &&
        [[ "$tested" == "$repo:pull_request:$main:$head:$merge" ]] ||
        { base_gh_protected_paths_stop 'the required check ran on a different merge revision.'; return 1; }
    base_gh_protected_paths_branch_policy_passed "$repo" "$head" ||
        { base_gh_protected_paths_stop "the required status '$_BASE_GH_PROTECTED_PATHS_STATUS' has not passed on this head."; return 1; }
    latest="$(base_gh_protected_paths_live_revisions "$number" "$branch")" && [[ "$latest" == "$revisions" ]] ||
        { base_gh_protected_paths_stop "$branch, the head or the merge revision moved during the check."; return 1; }

    # The last line proves that every match was read. Without it there is no result.
    while IFS= read -r line; do
        if [[ "$line" == 'end of matches' ]]; then
            complete=1
            break
        fi
        [[ -n "$line" && -z "${seen[$line]:-}" ]] || continue
        seen["$line"]=1
        matches+=("$line")
        if [[ "$line" != 'governance: '* ]]; then
            result='protected match'
        elif [[ "$result" == 'no match' ]]; then
            result='governance match only'
        fi
    done <<< "$pr_matches"$'\n'"$merge_matches"$'\nend of matches'
    ((complete)) ||
        { base_gh_protected_paths_stop 'could not read every match.'; return 1; }
    printf '%s\n' "Protected paths check for $repo #$number" \
        "Result: $result" \
        "Main and list revision: $main" \
        "Head: $head" \
        "Merge revision: $merge" \
        "$_BASE_GH_PROTECTED_PATHS_CHECK: passed on this merge revision, https://github.com/$repo/runs/$job" \
        "$_BASE_GH_PROTECTED_PATHS_STATUS: passed on this head" || return 1
    if ((${#matches[@]})); then
        printf 'Matches:\n'
        printf '  %s\n' "${matches[@]}" || return 1
        return 3
    fi
}

base_gh_protected_paths_main() {
    if base_gh_args_request_help "$@"; then
        base_gh_protected_paths_usage
        return 0
    fi
    if (($# != 1)) || ! base_gh_review_validate_number "$1"; then
        base_gh_usage_error base_gh_protected_paths_usage 'Give one pull request number.'
        return 2
    fi
    base_gh_protected_paths_run "$1"
}

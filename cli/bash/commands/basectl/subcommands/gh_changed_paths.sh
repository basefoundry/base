#!/usr/bin/env bash

[[ -n "${_base_gh_changed_paths_sourced:-}" ]] && return 0
_base_gh_changed_paths_sourced=1
readonly _base_gh_changed_paths_sourced

# Read the records of base_gh_changed_paths_diff and call the visitor with the
# status, the path and the rename destination. Fail on anything unexpected, when
# the visitor fails, when the end record is missing and when the number of records
# differs from the expected count.
base_gh_changed_paths_read() {
    local visitor="$1" expected="${2:-}" status path destination records=0 complete=0

    while IFS= read -r -d '' status; do
        if [[ "$status" == end ]]; then
            complete=1
            break
        fi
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
        "$visitor" "$status" "$path" "$destination" || return 1
    done
    [[ "$complete" == 1 && ( -z "$expected" || "$records" == "$expected" ) ]]
}

# Write every changed path between two commits as NUL-delimited --name-status
# records, with both names of a rename. The end record follows only a complete list.
base_gh_changed_paths_diff() {
    git diff --no-relative --no-ext-diff --no-textconv --ignore-submodules=none \
        --name-status -z -M "$1" "$2" -- 2>/dev/null &&
        printf 'end\0'
}

# Print one changed path on one line. The caller sets LC_ALL=C, which makes
# printf %q escape even non-ASCII control bytes and invalid UTF-8.
base_gh_changed_paths_format() {
    local result_var="$1" status="$2" path="$3" destination="$4"

    if [[ -n "$destination" ]]; then
        printf -v "$result_var" 'R %q -> %q' "$path" "$destination"
    else
        printf -v "$result_var" '%s %q' "$status" "$path"
    fi
}

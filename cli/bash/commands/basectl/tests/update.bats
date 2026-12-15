#!/usr/bin/env bats

load ./basectl_helpers.bash

assert_status() {
    local expected="$1"

    if [ "$status" -ne "$expected" ]; then
        printf 'expected status %s, got %s\n' "$expected" "$status" >&3
        printf 'output:\n%s\n' "$output" >&3
        return 1
    fi
}

create_release_collision_fixture() {
    local scenario="$1" filename="" repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    git -C "$repo" config core.quotePath true
    printf '1.10.5\n' > "$repo/VERSION"
    case "$scenario" in
        ancestor|symlink-ancestor|dangling-ancestor)
            printf 'cache\n' > "$repo/.gitignore"
            ;;
        descendant-file|descendant-symlink|tracked-directory)
            printf 'data/local.db\n' > "$repo/.gitignore"
            mkdir "$repo/data"
            printf 'old tracked data\n' > "$repo/data/tracked.txt"
            printf 'symlink target\n' > "$repo/release-target"
            ;;
        non-ascii)
            filename='café.txt'
            printf '%s\n' "$filename" > "$repo/.gitignore"
            ;;
        glob)
            filename='a[1].txt'
            printf 'a[[]1].txt\n' > "$repo/.gitignore"
            printf 'tracked glob match\n' > "$repo/a1.txt"
            ;;
        whitespace|controls)
            filename=$'local note\t"quoted"\nname.txt'
            if [[ "$scenario" == controls ]]; then
                filename=$'local \001\002\003\004\005\006\007\010\t\n\013\014\r\016\017\020\021\022\023\024\025\026\027\030\031\032\e\034\035\036\037\177\\café[1].txt'
            fi
            printf 'local*\n' > "$repo/.gitignore"
            ;;
        unrelated-ignored)
            printf 'local-notes.txt\n' > "$repo/.gitignore"
            ;;
        unrelated-untracked)
            printf '# no exclusions\n' > "$repo/.gitignore"
            ;;
        unrelated-ignored-descendant|unrelated-untracked-descendant)
            mkdir "$repo/data"
            printf 'tracked original\n' > "$repo/data/tracked.txt"
            if [[ "$scenario" == unrelated-ignored-descendant ]]; then
                printf 'data/local.db\n' > "$repo/.gitignore"
            fi
            ;;
        tracked-file)
            printf 'tracked original\n' > "$repo/cache"
            ;;
        tracked-symlink)
            mkdir "$TEST_TMPDIR/outside"
            printf 'local content\n' > "$TEST_TMPDIR/outside/new.txt"
            ln -s "$TEST_TMPDIR/outside" "$repo/cache"
            ;;
    esac
    commit_all "$repo" 'Release 1.10.5'
    git -C "$repo" tag v1.10.5
    printf '1.11.0\n' > "$repo/VERSION"
    case "$scenario" in
        ancestor|symlink-ancestor|dangling-ancestor)
            mkdir "$repo/cache"
            printf 'released content\n' > "$repo/cache/new.txt"
            git -C "$repo" --literal-pathspecs add -f -- cache/new.txt
            ;;
        descendant-file|tracked-directory)
            git -C "$repo" rm data/tracked.txt >/dev/null
            printf 'released content\n' > "$repo/data"
            ;;
        descendant-symlink)
            git -C "$repo" rm data/tracked.txt >/dev/null
            ln -s release-target "$repo/data"
            ;;
        non-ascii|glob|whitespace|controls)
            printf 'released content\n' > "$repo/$filename"
            git -C "$repo" --literal-pathspecs add -f -- "$filename"
            ;;
        unrelated-ignored|unrelated-untracked)
            printf 'released content\n' > "$repo/released.txt"
            ;;
        unrelated-ignored-descendant|unrelated-untracked-descendant)
            printf 'released content\n' > "$repo/data/new.txt"
            ;;
        tracked-file|tracked-symlink)
            git -C "$repo" rm cache >/dev/null
            mkdir "$repo/cache"
            printf 'released content\n' > "$repo/cache/new.txt"
            ;;
    esac
    commit_all "$repo" 'Release 1.11.0'
    git -C "$repo" tag v1.11.0
    git init --bare "$TEST_TMPDIR/remote.git" >/dev/null 2>&1
    git -C "$repo" remote add origin "$TEST_TMPDIR/remote.git"
    git -C "$repo" push origin master --tags >/dev/null 2>&1
    git -C "$repo" checkout --detach v1.10.5 >/dev/null 2>&1

    RELEASE_COLLISION_LOCAL_PATH=""
    case "$scenario" in
        ancestor) RELEASE_COLLISION_LOCAL_PATH="$repo/cache" ;;
        descendant-file|descendant-symlink) RELEASE_COLLISION_LOCAL_PATH="$repo/data/local.db" ;;
        non-ascii|glob|whitespace|controls) RELEASE_COLLISION_LOCAL_PATH="$repo/$filename" ;;
        unrelated-ignored|unrelated-untracked) RELEASE_COLLISION_LOCAL_PATH="$repo/local-notes.txt" ;;
        unrelated-ignored-descendant|unrelated-untracked-descendant) RELEASE_COLLISION_LOCAL_PATH="$repo/data/local.db" ;;
        symlink-ancestor)
            mkdir "$TEST_TMPDIR/outside"
            RELEASE_COLLISION_LOCAL_PATH="$TEST_TMPDIR/outside/keep.txt"
            ln -s "$TEST_TMPDIR/outside" "$repo/cache"
            ;;
        dangling-ancestor)
            ln -s "$TEST_TMPDIR/missing" "$repo/cache"
            ;;
        tracked-symlink) RELEASE_COLLISION_LOCAL_PATH="$TEST_TMPDIR/outside/new.txt" ;;
    esac
    if [[ -n "$RELEASE_COLLISION_LOCAL_PATH" ]]; then
        printf 'local content\n' > "$RELEASE_COLLISION_LOCAL_PATH"
    fi
}

run_release_collision_update() {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$TEST_TMPDIR/repo" \
        BASE_TEST_SETUP_LOG="$TEST_TMPDIR/setup.log" \
        BASE_TEST_GIT_PROBE_FAILURE="${BASE_TEST_GIT_PROBE_FAILURE:-}" \
        BASE_TEST_GIT_PATHSPEC_MODE="${BASE_TEST_GIT_PATHSPEC_MODE:-}" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { printf "setup\n" > "$BASE_TEST_SETUP_LOG"; }
            git() {
                case "$BASE_TEST_GIT_PROBE_FAILURE:$*" in
                    diff:*" diff --name-only "*|tracked:*" ls-files -z --error-unmatch "*|descendants:*" ls-files --others -z "*)
                        return 73
                        ;;
                esac
                command git "$@"
            }
            if [[ -n "$BASE_TEST_GIT_PATHSPEC_MODE" ]]; then
                export "$BASE_TEST_GIT_PATHSPEC_MODE=1"
            fi
            update_status=0
            base_update_subcommand_main --release v1.11.0 || update_status=$?
            if [[ -n "$BASE_TEST_GIT_PATHSPEC_MODE" ]]; then
                [[ "${!BASE_TEST_GIT_PATHSPEC_MODE}" == 1 ]] || exit 99
            fi
            exit "$update_status"
        '
}

assert_release_collision_refused() {
    local expected_path="$1"

    assert_status 1 || return 1
    [[ "$output" == *"Untracked or ignored local path '$expected_path' overlaps"* ]] || return 1
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.10.5 ]
    [ ! -e "$TEST_TMPDIR/setup.log" ]
    if [[ -n "$RELEASE_COLLISION_LOCAL_PATH" ]]; then
        [ -f "$RELEASE_COLLISION_LOCAL_PATH" ]
        [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    fi
}

run_release_collision_guard() {
    mkdir -p "$TEST_TMPDIR/guard-tmp"
    run env \
        HOME="$TEST_HOME" \
        TMPDIR="$TEST_TMPDIR/guard-tmp" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$TEST_TMPDIR/repo" \
        BASE_TEST_GIT_PROBE_FAILURE="${BASE_TEST_GIT_PROBE_FAILURE:-}" \
        BASE_TEST_TEMP_FAILURE="${BASE_TEST_TEMP_FAILURE:-}" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            git() {
                case "$BASE_TEST_GIT_PROBE_FAILURE:$*" in
                    diff:*" diff --name-only "*|tracked:*" ls-files -z --error-unmatch "*|descendants:*" ls-files --others -z "*)
                        return 73
                        ;;
                esac
                command git "$@"
            }
            mktemp() {
                if [[ -n "$BASE_TEST_TEMP_FAILURE" && "$*" == *"$BASE_TEST_TEMP_FAILURE."* ]]; then
                    return 73
                fi
                command mktemp "$@"
            }
            guard_status=0
            base_update_release_untracked_files_safe "$BASE_TEST_RELEASE_REPO" v1.10.5 v1.11.0 v1.11.0 || guard_status=$?
            printf "debug_trap=%s\n" "$(trap -p DEBUG)"
            shopt -s nullglob
            remaining=("$TMPDIR"/base-update-release-*)
            printf "remaining_temp_files=%s\n" "${#remaining[@]}"
            exit "$guard_status"
        '
}

assert_release_guard_clean() {
    if [[ "$output" != *$'debug_trap=\n'* || "$output" != *'remaining_temp_files=0'* ]]; then
        printf '%s\n' "$output" >&3
        return 1
    fi
    local -a remaining
    shopt -s nullglob
    remaining=("$TEST_TMPDIR/guard-tmp"/base-update-release-*)
    [ "${#remaining[@]}" -eq 0 ]
}

# Issue #2826: real-Git release identity and refusal fixtures.
create_release_identity_fixture() {
    local kind="${1:-lightweight}"
    IDENTITY_CASE="${2:-$kind}"
    IDENTITY_SEQUENCE=$(("${IDENTITY_SEQUENCE:-0}" + 1))
    IDENTITY_ROOT="$TEST_TMPDIR/identity-$IDENTITY_SEQUENCE"
    IDENTITY_REPO="$IDENTITY_ROOT/repo"
    IDENTITY_ORIGIN="$IDENTITY_ROOT/origin.git"
    mkdir -p "$IDENTITY_ROOT"
    init_git_repo "$IDENTITY_REPO"
    git -C "$IDENTITY_REPO" config commit.gpgsign false
    git -C "$IDENTITY_REPO" config tag.gpgSign false
    printf '1.10.5\n' > "$IDENTITY_REPO/VERSION"
    printf 'ignored.txt\n' > "$IDENTITY_REPO/.gitignore"
    commit_all "$IDENTITY_REPO" old
    IDENTITY_OLD="$(git -C "$IDENTITY_REPO" rev-parse HEAD)"
    git -C "$IDENTITY_REPO" tag v1.10.5
    printf '1.11.0\n' > "$IDENTITY_REPO/VERSION"
    printf 'released\n' > "$IDENTITY_REPO/released.txt"
    commit_all "$IDENTITY_REPO" new
    IDENTITY_TARGET="$(git -C "$IDENTITY_REPO" rev-parse HEAD)"
    if [[ "$kind" == annotated ]]; then
        git -C "$IDENTITY_REPO" tag -a v1.11.0 -m release
    else
        git -C "$IDENTITY_REPO" tag v1.11.0
    fi
    git init --bare "$IDENTITY_ORIGIN" >/dev/null 2>&1
    git -C "$IDENTITY_REPO" remote add origin "$IDENTITY_ORIGIN"
    git -C "$IDENTITY_REPO" push origin master --tags >/dev/null 2>&1
    git -C "$IDENTITY_REPO" checkout --detach v1.10.5 >/dev/null 2>&1
    printf 'ignored bytes\000kept\n' > "$IDENTITY_REPO/ignored.txt"
    printf 'untracked bytes\000kept\n' > "$IDENTITY_REPO/untracked.txt"
}

release_identity_remove_local_target() {
    git -C "$IDENTITY_REPO" tag -d v1.11.0 >/dev/null
    git -C "$IDENTITY_REPO" branch -D master >/dev/null
    git -C "$IDENTITY_REPO" update-ref -d refs/remotes/origin/master
}

release_identity_snapshot() {
    local name="$1" snapshot_status
    git -C "$IDENTITY_REPO" rev-parse HEAD > "$IDENTITY_ROOT/$name.head"
    if git -C "$IDENTITY_REPO" for-each-ref --format='%(refname) %(objectname)' \
        > "$IDENTITY_ROOT/$name.refs" 2> "$IDENTITY_ROOT/$name.refs.stderr"; then
        snapshot_status=0
    else
        snapshot_status=$?
    fi
    printf '%s\n' "$snapshot_status" > "$IDENTITY_ROOT/$name.refs.status"
    cp "$IDENTITY_REPO/ignored.txt" "$IDENTITY_ROOT/$name.ignored"
    cp "$IDENTITY_REPO/untracked.txt" "$IDENTITY_ROOT/$name.untracked"
    if [[ -f "$IDENTITY_REPO/.git/FETCH_HEAD" ]]; then
        cp "$IDENTITY_REPO/.git/FETCH_HEAD" "$IDENTITY_ROOT/$name.fetch-head"
        printf 'present\n' > "$IDENTITY_ROOT/$name.fetch-state"
    else
        : > "$IDENTITY_ROOT/$name.fetch-head"
        printf 'absent\n' > "$IDENTITY_ROOT/$name.fetch-state"
    fi
}

run_release_identity_update() {
    local fault="$1" setup_count=0
    shift
    release_identity_snapshot before
    : > "$IDENTITY_ROOT/git.log"
    rm -f "$IDENTITY_ROOT/setup.log" "$IDENTITY_ROOT/fetch.once"
    run env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" \
        GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
        GIT_TRACE="${IDENTITY_TRACE:-0}" \
        BASE_TEST_IDENTITY_REPO="$IDENTITY_REPO" \
        BASE_TEST_IDENTITY_ORIGIN="$IDENTITY_ORIGIN" \
        BASE_TEST_IDENTITY_ROOT="$IDENTITY_ROOT" \
        BASE_TEST_IDENTITY_OLD="$IDENTITY_OLD" \
        BASE_TEST_IDENTITY_FAULT="$fault" \
        bash -c '
            source "$BASE_HOME/base_init.sh" || exit 90
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh" || exit 91
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_IDENTITY_REPO"
                printf -v "$5" "%s" "$BASE_TEST_IDENTITY_REPO/base_manifest.yaml"
            }
            base_update_run_setup() { printf "setup\n" >> "$BASE_TEST_IDENTITY_ROOT/setup.log"; }
            git() {
                local operation="${3:-}" result
                printf "%q " "$@" >> "$BASE_TEST_IDENTITY_ROOT/git.log"
                printf "\n" >> "$BASE_TEST_IDENTITY_ROOT/git.log"
                case "$BASE_TEST_IDENTITY_FAULT:$operation" in
                    exists:show-ref|type:cat-file) return 73 ;;
                    peel:rev-parse)
                        [[ "$*" != *"^{commit}"* ]] || return 73
                        ;;
                    head:rev-parse)
                        [[ "${4:-}" != HEAD ]] || return 73
                        ;;
                    warning:ls-remote)
                        printf "warning: redirecting to fixture origin\n" >&2
                        ;;
                    malformed:ls-remote)
                        command git "$@" >/dev/null || return $?
                        printf "malformed identity stdout\n"
                        return 0
                        ;;
                esac
                if [[ "$operation" == fetch && ! -f "$BASE_TEST_IDENTITY_ROOT/fetch.once" ]]; then
                    : > "$BASE_TEST_IDENTITY_ROOT/fetch.once"
                    case "$BASE_TEST_IDENTITY_FAULT" in
                        fetch-missing)
                            command git -C "$BASE_TEST_IDENTITY_ORIGIN" update-ref -d refs/tags/v1.11.0
                            ;;
                        fetch-conflict)
                            # Simulate a tag appearing after the absence probe, before real fetch.
                            command git -C "$BASE_TEST_IDENTITY_REPO" update-ref refs/tags/v1.11.0 "$BASE_TEST_IDENTITY_OLD"
                            ;;
                        moved)
                            command git -C "$BASE_TEST_IDENTITY_ORIGIN" update-ref refs/tags/v1.11.0 "$BASE_TEST_IDENTITY_OLD"
                            ;;
                        fallback)
                            command git -C "$BASE_TEST_IDENTITY_ORIGIN" update-ref -d refs/tags/v1.11.0
                            # Create in the bare origin: a push would pre-create the tracking ref.
                            command git -C "$BASE_TEST_IDENTITY_ORIGIN" update-ref refs/heads/refs/tags/v1.11.0 "$BASE_TEST_IDENTITY_OLD"
                            ;;
                    esac
                fi
                command git "$@"
                result=$?
                if [[ "$operation" == fetch && "$result" == 0 &&
                      "$BASE_TEST_IDENTITY_FAULT" == fetched-missing ]]; then
                    # Explicit synthetic post-fetch interference, not natural Git behavior.
                    command git -C "$BASE_TEST_IDENTITY_REPO" update-ref -d refs/tags/v1.11.0
                fi
                return "$result"
            }
            base_update_subcommand_main --release "$@"
        ' bash "$@"
    release_identity_snapshot after
    if [[ -f "$IDENTITY_ROOT/setup.log" ]]; then
        setup_count="$(wc -l < "$IDENTITY_ROOT/setup.log" | tr -d ' ')"
    fi
    printf '# identity case=%s rc=%s fetch=%s checkout=%s setup=%s\n' \
        "$IDENTITY_CASE" "$status" \
        "$(awk '/ fetch / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" \
        "$(awk '/ checkout / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" \
        "$setup_count" >&3
    printf '# FETCH_HEAD before=%s:%s after=%s:%s\n' \
        "$(cat "$IDENTITY_ROOT/before.fetch-state")" "$(cksum < "$IDENTITY_ROOT/before.fetch-head")" \
        "$(cat "$IDENTITY_ROOT/after.fetch-state")" "$(cksum < "$IDENTITY_ROOT/after.fetch-head")" >&3
}

assert_release_identity_result() {
    local expected_status="$1" fetches="$2" checkouts="$3" setups="$4"
    local message="$5" head="$6" added_oid="${7:-}" actual_setups=0
    assert_status "$expected_status" || return 1
    [[ "$output" == *"$message"* ]] || {
        printf 'missing diagnostic: %s\n%s\n' "$message" "$output" >&3
        return 1
    }
    [[ "$(awk '/ fetch / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" == "$fetches" ]] || return 1
    [[ "$(awk '/ checkout / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" == "$checkouts" ]] || return 1
    if [[ -f "$IDENTITY_ROOT/setup.log" ]]; then
        actual_setups="$(wc -l < "$IDENTITY_ROOT/setup.log" | tr -d ' ')"
    fi
    [[ "$actual_setups" == "$setups" ]] || return 1
    [[ "$(cat "$IDENTITY_ROOT/after.head")" == "$head" ]] || return 1
    cmp "$IDENTITY_ROOT/before.ignored" "$IDENTITY_ROOT/after.ignored" || return 1
    cmp "$IDENTITY_ROOT/before.untracked" "$IDENTITY_ROOT/after.untracked" || return 1
    cp "$IDENTITY_ROOT/before.refs" "$IDENTITY_ROOT/expected.refs"
    if [[ -n "$added_oid" ]]; then
        printf 'refs/tags/v1.11.0 %s\n' "$added_oid" >> "$IDENTITY_ROOT/expected.refs"
    fi
    LC_ALL=C sort "$IDENTITY_ROOT/expected.refs" > "$IDENTITY_ROOT/expected.sorted"
    LC_ALL=C sort "$IDENTITY_ROOT/after.refs" > "$IDENTITY_ROOT/after.sorted"
    cmp "$IDENTITY_ROOT/expected.sorted" "$IDENTITY_ROOT/after.sorted" || return 1
    cmp "$IDENTITY_ROOT/before.refs.status" "$IDENTITY_ROOT/after.refs.status" || return 1
    # Production must never delete or explicitly rewrite a tag; fetch owns the absent tag.
    [[ "$(awk '/ update-ref | tag / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" == 0 ]] || return 1
    if [[ "$fetches" == 0 ]]; then
        cmp "$IDENTITY_ROOT/before.fetch-state" "$IDENTITY_ROOT/after.fetch-state" || return 1
        cmp "$IDENTITY_ROOT/before.fetch-head" "$IDENTITY_ROOT/after.fetch-head" || return 1
    fi
}


@test "release update preserves an ignored ancestor file" {
    create_release_collision_fixture ancestor
    run_release_collision_update
    assert_release_collision_refused 'cache'
}

@test "release update preserves ignored descendants when a tracked directory becomes a file" {
    create_release_collision_fixture descendant-file
    run_release_collision_update
    assert_release_collision_refused 'data/local.db'
    [ -d "$TEST_TMPDIR/repo/data" ]
}

@test "release update preserves ignored descendants when a tracked directory becomes a symlink" {
    create_release_collision_fixture descendant-symlink
    run_release_collision_update
    assert_release_collision_refused 'data/local.db'
    [ ! -L "$TEST_TMPDIR/repo/data" ]
}

@test "release update preserves an ignored non-ASCII filename" {
    create_release_collision_fixture non-ascii
    run_release_collision_update
    assert_release_collision_refused 'café.txt'
}

@test "release update preserves an ignored glob-character filename" {
    create_release_collision_fixture glob
    run_release_collision_update
    assert_release_collision_refused 'a[1].txt'
    [ "$(cat "$TEST_TMPDIR/repo/a1.txt")" = 'tracked glob match' ]
}

@test "release update preserves an ignored whitespace filename" {
    create_release_collision_fixture whitespace
    run_release_collision_update
    assert_release_collision_refused 'local note\t"quoted"\nname.txt'
    local refusal_line
    refusal_line="$(printf '%s\n' "$output" | sed -n '/Untracked or ignored local path/p')"
    [[ "$refusal_line" == *"Move or save it before retrying." ]]
    [[ "$refusal_line" != *$'\t'* ]]
}

@test "release update refuses an ignored symlink ancestor" {
    create_release_collision_fixture symlink-ancestor
    run_release_collision_update
    assert_release_collision_refused 'cache'
    [ -L "$TEST_TMPDIR/repo/cache" ]
    [ "$(readlink "$TEST_TMPDIR/repo/cache")" = "$TEST_TMPDIR/outside" ]
}

@test "release update refuses an ignored dangling symlink ancestor" {
    create_release_collision_fixture dangling-ancestor
    run_release_collision_update
    assert_release_collision_refused 'cache'
    [ -L "$TEST_TMPDIR/repo/cache" ]
    [ "$(readlink "$TEST_TMPDIR/repo/cache")" = "$TEST_TMPDIR/missing" ]
}

@test "release update keeps an unrelated ignored file and succeeds" {
    create_release_collision_fixture unrelated-ignored
    run_release_collision_update
    assert_status 0
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
    [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    [ -f "$TEST_TMPDIR/setup.log" ]
}

@test "release update keeps an unrelated untracked file and succeeds" {
    create_release_collision_fixture unrelated-untracked
    run_release_collision_update
    assert_status 0
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
    [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    [ -f "$TEST_TMPDIR/setup.log" ]
}

@test "release update allows tracked path shape changes without local collisions" {
    local scenario
    for scenario in tracked-directory tracked-file tracked-symlink; do
        create_release_collision_fixture "$scenario"
        run_release_collision_update
        assert_status 0
        [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
        if [[ -n "$RELEASE_COLLISION_LOCAL_PATH" ]]; then
            [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
        fi
        rm -rf "$TEST_TMPDIR/repo" "$TEST_TMPDIR/remote.git" "$TEST_TMPDIR/outside"
    done
}

@test "release update keeps unrelated ignored and untracked descendants of an existing directory" {
    local scenario
    for scenario in unrelated-ignored-descendant unrelated-untracked-descendant; do
        create_release_collision_fixture "$scenario"
        run_release_collision_update
        assert_status 0
        [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
        [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
        [ -f "$TEST_TMPDIR/repo/data/new.txt" ]
        rm -rf "$TEST_TMPDIR/repo" "$TEST_TMPDIR/remote.git"
    done
}

@test "release update refuses failed Git collision probes before checkout or setup" {
    local probe
    for probe in diff tracked descendants; do
        create_release_collision_fixture descendant-file
        BASE_TEST_GIT_PROBE_FAILURE="$probe" run_release_collision_update
        assert_status 1
        [[ "$output" == *"Could not inspect"* ]]
        [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.10.5 ]
        [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
        [ ! -e "$TEST_TMPDIR/setup.log" ]
        rm -rf "$TEST_TMPDIR/repo" "$TEST_TMPDIR/remote.git"
    done
}



@test "release collision assertions reject a refusal naming the wrong path" {
    create_release_collision_fixture ancestor
    run_release_collision_update
    local output="${output//\'cache\'/\'wrong-path\'}"
    if (assert_release_collision_refused cache); then
        printf 'collision assertion accepted the wrong path\n' >&3
        return 1
    fi
}

@test "release update escapes every C0 and DEL character while preserving printable filename bytes" {
    create_release_collision_fixture controls
    run_release_collision_update
    assert_release_collision_refused 'local \x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\e\x1c\x1d\x1e\x1f\x7f\café[1].txt'
}

@test "release update keeps unrelated ignored files with GIT_GLOB_PATHSPECS" {
    create_release_collision_fixture unrelated-ignored
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_GLOB_PATHSPECS run_release_collision_update
    assert_status 0
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
    [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    [ -f "$TEST_TMPDIR/setup.log" ]
}

@test "release update refuses literal glob collisions with GIT_GLOB_PATHSPECS" {
    create_release_collision_fixture glob
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_GLOB_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'a[1].txt'
    [ "$(cat "$TEST_TMPDIR/repo/a1.txt")" = 'tracked glob match' ]
}

@test "release update inspects descendants literally with GIT_GLOB_PATHSPECS" {
    create_release_collision_fixture descendant-file
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_GLOB_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'data/local.db'
}

@test "release update keeps unrelated ignored files with GIT_ICASE_PATHSPECS" {
    create_release_collision_fixture unrelated-ignored
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_ICASE_PATHSPECS run_release_collision_update
    assert_status 0
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
    [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    [ -f "$TEST_TMPDIR/setup.log" ]
}

@test "release update refuses literal glob collisions with GIT_ICASE_PATHSPECS" {
    create_release_collision_fixture glob
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_ICASE_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'a[1].txt'
    [ "$(cat "$TEST_TMPDIR/repo/a1.txt")" = 'tracked glob match' ]
}

@test "release update inspects descendants literally with GIT_ICASE_PATHSPECS" {
    create_release_collision_fixture descendant-file
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_ICASE_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'data/local.db'
}

@test "release update keeps unrelated ignored files with GIT_NOGLOB_PATHSPECS" {
    create_release_collision_fixture unrelated-ignored
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_NOGLOB_PATHSPECS run_release_collision_update
    assert_status 0
    [ "$(git -C "$TEST_TMPDIR/repo" describe --tags --exact-match HEAD)" = v1.11.0 ]
    [ "$(cat "$RELEASE_COLLISION_LOCAL_PATH")" = 'local content' ]
    [ -f "$TEST_TMPDIR/setup.log" ]
}

@test "release update refuses literal glob collisions with GIT_NOGLOB_PATHSPECS" {
    create_release_collision_fixture glob
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_NOGLOB_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'a[1].txt'
    [ "$(cat "$TEST_TMPDIR/repo/a1.txt")" = 'tracked glob match' ]
}

@test "release update inspects descendants literally with GIT_NOGLOB_PATHSPECS" {
    create_release_collision_fixture descendant-file
    BASE_TEST_GIT_PATHSPEC_MODE=GIT_NOGLOB_PATHSPECS run_release_collision_update
    assert_release_collision_refused 'data/local.db'
}

@test "release guard leaves no temporary files or DEBUG trap after success" {
    create_release_collision_fixture unrelated-ignored
    run_release_collision_guard
    assert_status 0
    assert_release_guard_clean
}

@test "release guard leaves no temporary files or DEBUG trap after refusal" {
    create_release_collision_fixture ancestor
    run_release_collision_guard
    assert_status 1
    assert_release_guard_clean
}

@test "release guard leaves no temporary files or DEBUG trap after failed Git probes" {
    local probe
    for probe in diff tracked descendants; do
        create_release_collision_fixture descendant-file
        BASE_TEST_GIT_PROBE_FAILURE="$probe" run_release_collision_guard
        assert_status 1
        [[ "$output" == *"Could not inspect"* ]]
        assert_release_guard_clean
        rm -rf "$TEST_TMPDIR/repo" "$TEST_TMPDIR/remote.git"
    done
}

@test "release guard cleans up when either temporary file cannot be created" {
    local prefix
    create_release_collision_fixture unrelated-ignored
    for prefix in base-update-release-paths base-update-release-local-paths; do
        BASE_TEST_TEMP_FAILURE="$prefix" run_release_collision_guard
        assert_status 1
        assert_release_guard_clean
    done
}

@test "release inspection errors escape control characters in tracked paths and directories" {
    run env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" bash -c '
        source "$BASE_HOME/base_init.sh"
        source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
        path=$'"'"'café\\note\t\n\e.txt'"'"'
        git() { return 73; }
        base_update_release_path_is_tracked "$TMPDIR" "$path"
    '
    assert_status 2
    [[ "$output" == *"Could not inspect tracked path 'café\note\t\n\e.txt';"* ]]
    [[ "$output" != *$'\n'* ]]

    mkdir "$TEST_TMPDIR/"$'café\\note\t\n\e.txt'
    run env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" BASE_TEST_RELEASE_REPO="$TEST_TMPDIR" bash -c '
        source "$BASE_HOME/base_init.sh"
        source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
        path=$'"'"'café\\note\t\n\e.txt'"'"'
        git() {
            [[ "$*" == *" ls-files --others "* ]] && return 73
            return 0
        }
        base_update_release_local_path_safe "$BASE_TEST_RELEASE_REPO" "$path" v1.11.0 "$BASE_TEST_RELEASE_REPO/probe"
    '
    assert_status 2
    [[ "$output" == *"Could not inspect local content under 'café\note\t\n\e.txt';"* ]]
    [[ "$output" != *$'\n'* ]]
}

@test "basectl update prints help" {
    run_basectl update --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl update [project] [options]"* ]]
    [[ "$output" == *"Update a Base-managed project from Git, or update Base through Homebrew"* ]]
    [[ "$output" == *"Git updates run setup when the selected project changes;"* ]]
    [[ "$output" == *"Homebrew updates always run setup after the upgrade to reconcile requirements."* ]]
    [[ "$output" == *"When project is omitted, Base updates project 'base'."* ]]
    [[ "$output" == *"Tracked project files must be clean"* ]]
    [[ "$output" == *"brew upgrade basefoundry/base/base"* ]]
    [[ "$output" == *"--release <tag>"* ]]
}

@test "basectl update release mode rejects a mutable source branch" {
    local repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"require a clean detached checkout at an exact vMAJOR.MINOR.PATCH release tag"* ]]
    [[ "$output" != *"setup should not run"* ]]
}

@test "basectl update release mode refuses dirty tagged source checkouts before Git mutation" {
    local repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5
    git -C "$repo" checkout --detach v1.10.5 >/dev/null
    printf 'locally modified\n' >> "$repo/VERSION"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_release_remote_commit() { printf "remote lookup should not run\n"; return 99; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"requires a clean checkout; no Git or environment changes were made"* ]]
    [[ "$output" != *"remote lookup should not run"* ]]
    [ "$(git -C "$repo" rev-parse --short HEAD)" = "$(git -C "$repo" rev-parse --short v1.10.5)" ]
}

@test "basectl update upgrades a clean tagged source checkout to a verified later release" {
    local repo="$TEST_TMPDIR/repo"
    local remote="$TEST_TMPDIR/remote.git"
    local setup_log="$TEST_TMPDIR/setup.log"
    local target_commit

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    printf 'schema_version: 1\n' > "$repo/base_manifest.yaml"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5
    printf '1.11.0\n' > "$repo/VERSION"
    printf 'schema_version: 2\n' > "$repo/base_manifest.yaml"
    commit_all "$repo" "Release 1.11.0"
    git -C "$repo" tag v1.11.0
    git init --bare "$remote" >/dev/null
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push origin master --tags >/dev/null
    git -C "$repo" checkout --detach v1.10.5 >/dev/null
    printf 'local notes\n' > "$repo/local-notes.md"
    target_commit="$(git -C "$repo" rev-parse v1.11.0)"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        BASE_TEST_SETUP_LOG="$setup_log" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { printf "setup project=%s\n" "$2" > "$BASE_TEST_SETUP_LOG"; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 0 ]
    [ "$(git -C "$repo" rev-parse HEAD)" = "$target_commit" ]
    [ -f "$repo/local-notes.md" ]
    [ "$(cat "$setup_log")" = "setup project=base" ]
    [[ "$output" == *"Verified Base release tag 'v1.11.0'"* ]]
    [[ "$output" == *"Release 'v1.11.0' changes Base manifest or declared test requirements"* ]]
    [[ "$output" == *"Base source checkout moved from 'v1.10.5' to 'v1.11.0'"* ]]
    [[ "$output" == *"Base source upgrade completed from 'v1.10.5' to 'v1.11.0'"* ]]
}

@test "basectl update release mode reports recovery when setup fails after the ref change" {
    local repo="$TEST_TMPDIR/repo"
    local remote="$TEST_TMPDIR/remote.git"

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5
    printf '1.11.0\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.11.0"
    git -C "$repo" tag v1.11.0
    git init --bare "$remote" >/dev/null
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push origin master --tags >/dev/null
    git -C "$repo" checkout --detach v1.10.5 >/dev/null

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { return 23; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 23 ]
    [ "$(git -C "$repo" describe --tags --exact-match HEAD)" = "v1.11.0" ]
    [[ "$output" == *"checkout remains at 'v1.11.0'"* ]]
    [[ "$output" == *"rerun 'basectl setup'"* ]]
    [[ "$output" != *"basectl update --release v1.10.5"* ]]
}

@test "basectl update release mode refuses ignored files that collide with the target release" {
    local repo="$TEST_TMPDIR/repo"
    local remote="$TEST_TMPDIR/remote.git"

    init_git_repo "$repo"
    printf 'ignored-local.txt\n' > "$repo/.gitignore"
    printf '1.10.5\n' > "$repo/VERSION"
    git -C "$repo" add .gitignore VERSION
    git -C "$repo" commit -m "Release 1.10.5" >/dev/null
    git -C "$repo" tag v1.10.5
    printf '1.11.0\n' > "$repo/VERSION"
    printf 'published content\n' > "$repo/ignored-local.txt"
    git -C "$repo" add VERSION
    git -C "$repo" add -f ignored-local.txt
    git -C "$repo" commit -m "Release 1.11.0" >/dev/null
    git -C "$repo" tag v1.11.0
    git init --bare "$remote" >/dev/null
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push origin master --tags >/dev/null
    git -C "$repo" checkout --detach v1.10.5 >/dev/null
    printf 'local ignored content\n' > "$repo/ignored-local.txt"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Untracked or ignored local path 'ignored-local.txt' overlaps files changed by target release 'v1.11.0'"* ]]
    [ "$(git -C "$repo" describe --tags --exact-match HEAD)" = "v1.10.5" ]
    [ "$(cat "$repo/ignored-local.txt")" = "local ignored content" ]
}

@test "basectl update release mode refuses an unavailable published target" {
    local repo="$TEST_TMPDIR/repo"
    local remote="$TEST_TMPDIR/remote.git"

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5
    git init --bare "$remote" >/dev/null
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push origin master --tags >/dev/null
    git -C "$repo" checkout --detach v1.10.5 >/dev/null

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main --release v1.11.0
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Published Base release tag 'v1.11.0' was not found"* ]]
    [[ "$output" != *"setup should not run"* ]]
    [ "$(git -C "$repo" describe --tags --exact-match HEAD)" = "v1.10.5" ]
}

@test "basectl update release mode runs setup for an already-current stable release" {
    local repo="$TEST_TMPDIR/repo"
    local remote="$TEST_TMPDIR/remote.git"
    local setup_log="$TEST_TMPDIR/setup.log"

    init_git_repo "$repo"
    printf '1.10.5\n' > "$repo/VERSION"
    commit_all "$repo" "Release 1.10.5"
    git -C "$repo" tag v1.10.5
    git init --bare "$remote" >/dev/null
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push origin master --tags >/dev/null
    git -C "$repo" checkout --detach v1.10.5 >/dev/null

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_RELEASE_REPO="$repo" \
        BASE_TEST_SETUP_LOG="$setup_log" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_RELEASE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_RELEASE_REPO/base_manifest.yaml"
            }
            base_update_source_git_library() { :; }
            base_update_run_setup() { printf "setup project=%s\n" "$2" > "$BASE_TEST_SETUP_LOG"; }
            base_update_subcommand_main --release v1.10.5
        '

    [ "$status" -eq 0 ]
    [ "$(cat "$setup_log")" = "setup project=base" ]
    [[ "$output" == *"already at stable release 'v1.10.5'"* ]]
    [ "$(git -C "$repo" describe --tags --exact-match HEAD)" = "v1.10.5" ]
}

@test "basectl update dry-run reports planned update and setup" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_current_branch() { printf "%s\n" master; }
            base_update_default_branch() { printf "%s\n" master; }
            base_update_worktree_clean() { return 0; }
            base_update_has_untracked_files() { return 1; }
            base_update_subcommand_main --dry-run
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Would update project 'base' repository at '$BASE_REPO_ROOT'."* ]]
    [[ "$output" == *"[DRY-RUN] Would run 'basectl setup base' if the Git update changes the repository."* ]]
}

@test "basectl update dry-run resolves a named project" {
    local project_root="$TEST_TMPDIR/demo"

    mkdir -p "$project_root"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_PROJECT_ROOT="$project_root" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" demo
                printf -v "$4" "%s" "$BASE_TEST_PROJECT_ROOT"
                printf -v "$5" "%s" "$BASE_TEST_PROJECT_ROOT/base_manifest.yaml"
            }
            base_update_current_branch() { printf "%s\n" main; }
            base_update_default_branch() { printf "%s\n" main; }
            base_update_worktree_clean() { return 0; }
            base_update_has_untracked_files() { return 1; }
            base_update_subcommand_main --dry-run demo
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Would update project 'demo' repository at '$project_root'."* ]]
    [[ "$output" == *"[DRY-RUN] Would run 'basectl setup demo' if the Git update changes the repository."* ]]
}

@test "basectl update rejects multiple project arguments" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main demo other
        '

    assert_status 2
    [[ "$output" == *"The 'update' command accepts at most one project name."* ]]
}

@test "basectl update ignores inherited source guard state" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        _base_update_subcommand_sourced=1 \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main demo other
        '

    assert_status 2
    [[ "$output" == *"The 'update' command accepts at most one project name."* ]]
}

@test "basectl update rejects unknown options as usage errors" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main --mystery
        '

    assert_status 2
    [[ "$output" == *"Unknown option '--mystery'."* ]]
    [[ "$output" == *"Usage:"* ]]
}

@test "basectl update dry-run reports Homebrew handoff without running brew" {
    local fake_base="$TEST_TMPDIR/homebrew/opt/base/libexec"

    mkdir -p "$fake_base/bin"
    touch "$fake_base/bin/basectl"
    chmod +x "$fake_base/bin/basectl"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$fake_base" \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_run_homebrew_upgrade() { printf "brew should not run\n"; return 99; }
            base_update_run_homebrew_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main --dry-run
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Detected Homebrew-managed Base install at '$fake_base'."* ]]
    [[ "$output" == *"[DRY-RUN] Would run: brew upgrade basefoundry/base/base"* ]]
    [[ "$output" == *"[DRY-RUN] Would run 'basectl setup' after the Homebrew upgrade, with inherited Base environment cleared."* ]]
    [[ "$output" != *"brew should not run"* ]]
    [[ "$output" != *"setup should not run"* ]]
}

@test "basectl update reports Homebrew tap trust recovery before upgrade" {
    local fake_bin="$TEST_TMPDIR/bin"
    local fake_base="$TEST_TMPDIR/homebrew/opt/base/libexec"
    local brew_log="$TEST_TMPDIR/brew.log"

    mkdir -p "$fake_bin" "$fake_base/bin"
    cat > "$fake_bin/brew" <<EOF
#!/usr/bin/env bash
case "\$1" in
    config)
        printf '%s\n' 'HOMEBREW_REQUIRE_TAP_TRUST: set'
        exit 0
        ;;
    trust)
        if [[ "\$2" == "--json" && "\$3" == "v1" ]]; then
            printf '%s\n' '{"taps":[],"formulae":["basefoundry/base/base"],"casks":[],"commands":[]}'
            exit 0
        fi
        ;;
esac
printf '%s\n' "\$*" >> "$brew_log"
exit 0
EOF
    chmod +x "$fake_bin/brew"
    touch "$fake_base/bin/basectl"
    chmod +x "$fake_base/bin/basectl"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$fake_base" \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_command_path() {
                local result_name="$1"
                local command_name="$2"
                local command_path
                command_path="$(type -P "$command_name" 2>/dev/null || true)"
                printf -v "$result_name" '%s' "$command_path"
                [[ -n "$command_path" ]]
            }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Homebrew requires trust for 'basefoundry/base' before upgrading Base's tap-owned Bash library dependency."* ]]
    [[ "$output" == *"Run 'brew trust basefoundry/base', then rerun 'basectl update'."* ]]
    [[ "$output" == *"brew trust --formula basefoundry/base/base-bash-libs"* ]]
    [[ ! -e "$brew_log" ]]
}

@test "basectl update only accepts structured Homebrew trust entries" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"

            base_update_homebrew_trust_contains "{\"taps\":[\"basefoundry/base\"],\"formulae\":[],\"casks\":[],\"commands\":[]}" "basefoundry/base" || exit 10
            base_update_homebrew_trust_contains "{\"taps\":[],\"formulae\":[\"basefoundry/base/base-bash-libs\"],\"casks\":[],\"commands\":[]}" "basefoundry/base/base-bash-libs" || exit 11
            if base_update_homebrew_trust_contains "{\"taps\":[],\"formulae\":[],\"metadata\":[\"basefoundry/base\"]}" "basefoundry/base"; then
                exit 12
            fi
            if base_update_homebrew_trust_contains "{not json" "basefoundry/base"; then
                exit 13
            fi
        '

    [ "$status" -eq 0 ]
}

@test "base_update_homebrew_installed_version_from_json reads structured Homebrew versions" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"

            linked_json="{\"formulae\":[{\"name\":\"base\",\"full_name\":\"basefoundry/base/base\",\"linked_keg\":\"1.8.0\",\"installed\":[{\"version\":\"1.7.0\"}]},{\"name\":\"base-bash-libs\",\"full_name\":\"basefoundry/base/base-bash-libs\",\"linked_keg\":\"1.3.0\",\"installed\":[{\"version\":\"1.3.0\"}]}],\"casks\":[]}"
            fallback_json="{\"formulae\":[{\"name\":\"base\",\"full_name\":\"basefoundry/base/base\",\"linked_keg\":null,\"installed\":[{\"version\":\"1.7.0\"},{\"version\":\"1.8.0\"}]}],\"casks\":[]}"

            [ "$(base_update_homebrew_installed_version_from_json "$linked_json" "basefoundry/base/base")" = "1.8.0" ]
            [ "$(base_update_homebrew_installed_version_from_json "$fallback_json" "basefoundry/base/base")" = "1.8.0" ]
            if base_update_homebrew_installed_version_from_json "{\"formulae\":[]}" "basefoundry/base/base"; then
                exit 10
            fi
        '

    [ "$status" -eq 0 ]
}

@test "base_update_homebrew_prefix does not repeat identical base prefix probes" {
    local fake_bin="$TEST_TMPDIR/bin"
    local brew_log="$TEST_TMPDIR/brew.log"

    mkdir -p "$fake_bin"
    cat > "$fake_bin/brew" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$brew_log"
exit 1
EOF
    chmod +x "$fake_bin/brew"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_command_path() {
                local result_name="$1"
                local command_name="$2"
                local command_path
                command_path="$(type -P "$command_name" 2>/dev/null || true)"
                printf -v "$result_name" '%s' "$command_path"
                [[ -n "$command_path" ]]
            }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_homebrew_prefix base
        '

    [ "$status" -eq 1 ]
    [ "$(cat "$brew_log")" = "--prefix base" ]
}

@test "basectl update runs Homebrew setup when Base version changes" {
    local fake_bin="$TEST_TMPDIR/bin"
    local fake_base="$TEST_TMPDIR/homebrew/opt/base/libexec"
    local brew_log="$TEST_TMPDIR/brew.log"
    local brew_state="$TEST_TMPDIR/brew-state"
    local setup_log="$TEST_TMPDIR/setup.log"

    mkdir -p "$fake_bin" "$fake_base/bin"
    cat > "$fake_bin/brew" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "config" ]]; then
    exit 0
fi
if [[ "\$1" == "info" && "\$2" == "--json=v2" && "\$3" == "--installed" ]]; then
    printf '%s\n' "\$*" >> "$brew_log"
    if [[ -f "$brew_state" ]]; then
        printf '%s\n' '{"formulae":[{"name":"base","full_name":"basefoundry/base/base","linked_keg":"1.8.0","installed":[{"version":"1.8.0"}]}],"casks":[]}'
    else
        printf '%s\n' '{"formulae":[{"name":"base","full_name":"basefoundry/base/base","linked_keg":"1.7.0","installed":[{"version":"1.7.0"}]}],"casks":[]}'
    fi
    exit 0
fi
if [[ "\$1" == "upgrade" ]]; then
    touch "$brew_state"
fi
printf '%s\n' "\$*" >> "$brew_log"
exit 0
EOF
    chmod +x "$fake_bin/brew"
    cat > "$fake_base/bin/basectl" <<EOF
#!/usr/bin/env bash
printf 'args=%s\n' "\$*" >> "$setup_log"
printf 'BASE_HOME=%s\n' "\${BASE_HOME-unset}" >> "$setup_log"
printf 'BASE_PROJECT=%s\n' "\${BASE_PROJECT-unset}" >> "$setup_log"
EOF
    chmod +x "$fake_base/bin/basectl"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$fake_base" \
        BASE_PROJECT=stale-project \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_command_path() {
                local result_name="$1"
                local command_name="$2"
                local command_path
                command_path="$(type -P "$command_name" 2>/dev/null || true)"
                printf -v "$result_name" '%s' "$command_path"
                [[ -n "$command_path" ]]
            }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [ "$(cat "$brew_log")" = $'info --json=v2 --installed basefoundry/base/base\nupgrade basefoundry/base/base\ninfo --json=v2 --installed basefoundry/base/base' ]
    [[ "$(cat "$setup_log")" == *"args=setup"* ]]
    [[ "$(cat "$setup_log")" == *"BASE_HOME=unset"* ]]
    [[ "$(cat "$setup_log")" == *"BASE_PROJECT=unset"* ]]
    [[ "$output" == *"Detected Homebrew-managed Base install at '$fake_base'."* ]]
    [[ "$output" == *"Running Homebrew upgrade for basefoundry/base/base."* ]]
    [[ "$output" == *"Homebrew Base version changed from '1.7.0' to '1.8.0'."* ]]
    [[ "$output" == *"Running basectl setup after Homebrew upgrade to reconcile the installed Base requirements."* ]]
    [[ "$output" == *"Base update is complete."* ]]
}

@test "basectl update runs Homebrew setup when Base version is unchanged" {
    local fake_bin="$TEST_TMPDIR/bin"
    local fake_base="$TEST_TMPDIR/homebrew/opt/base/libexec"
    local brew_log="$TEST_TMPDIR/brew.log"
    local setup_log="$TEST_TMPDIR/setup.log"

    mkdir -p "$fake_bin" "$fake_base/bin"
    cat > "$fake_bin/brew" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "config" ]]; then
    exit 0
fi
if [[ "\$1" == "info" && "\$2" == "--json=v2" && "\$3" == "--installed" ]]; then
    printf '%s\n' "\$*" >> "$brew_log"
    printf '%s\n' '{"formulae":[{"name":"base","full_name":"basefoundry/base/base","linked_keg":"1.7.0","installed":[{"version":"1.7.0"}]}],"casks":[]}'
    exit 0
fi
printf '%s\n' "\$*" >> "$brew_log"
exit 0
EOF
    chmod +x "$fake_bin/brew"
    cat > "$fake_base/bin/basectl" <<EOF
#!/usr/bin/env bash
printf 'args=%s\n' "\$*" >> "$setup_log"
printf 'BASE_HOME=%s\n' "\${BASE_HOME-unset}" >> "$setup_log"
EOF
    chmod +x "$fake_base/bin/basectl"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$fake_base" \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_command_path() {
                local result_name="$1"
                local command_name="$2"
                local command_path
                command_path="$(type -P "$command_name" 2>/dev/null || true)"
                printf -v "$result_name" '%s' "$command_path"
                [[ -n "$command_path" ]]
            }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [ "$(cat "$brew_log")" = $'info --json=v2 --installed basefoundry/base/base\nupgrade basefoundry/base/base\ninfo --json=v2 --installed basefoundry/base/base' ]
    [[ "$output" == *"Homebrew Base version is unchanged at '1.7.0' after upgrade."* ]]
    [[ "$(cat "$setup_log")" == *"args=setup"* ]]
    [[ "$(cat "$setup_log")" == *"BASE_HOME=unset"* ]]
    [[ "$output" == *"Running basectl setup after Homebrew upgrade to reconcile the installed Base requirements."* ]]
    [[ "$output" == *"Base update is complete."* ]]
}

@test "basectl update uses current Homebrew opt basectl after Cellar-launched upgrades" {
    local fake_bin="$TEST_TMPDIR/bin"
    local homebrew="$TEST_TMPDIR/homebrew"
    local cellar_base="$homebrew/Cellar/base/0.4.0/libexec"
    local opt_prefix="$homebrew/opt/base"
    local opt_base="$opt_prefix/libexec"
    local brew_state="$TEST_TMPDIR/brew-state"
    local setup_log="$TEST_TMPDIR/setup.log"

    mkdir -p "$fake_bin" "$cellar_base/bin" "$opt_base/bin"
    touch "$cellar_base/bin/basectl"
    chmod +x "$cellar_base/bin/basectl"
    cat > "$fake_bin/brew" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "config" ]]; then
    exit 0
fi
if [[ "\$1" == "info" && "\$2" == "--json=v2" && "\$3" == "--installed" ]]; then
    if [[ -f "$brew_state" ]]; then
        printf '%s\n' '{"formulae":[{"name":"base","full_name":"basefoundry/base/base","linked_keg":"0.5.0","installed":[{"version":"0.5.0"}]}],"casks":[]}'
    else
        printf '%s\n' '{"formulae":[{"name":"base","full_name":"basefoundry/base/base","linked_keg":"0.4.0","installed":[{"version":"0.4.0"}]}],"casks":[]}'
    fi
    exit 0
fi
if [[ "\$1" == "upgrade" ]]; then
    touch "$brew_state"
    exit 0
fi
if [[ "\$1" == "--prefix" ]]; then
    printf '%s\n' "$opt_prefix"
    exit 0
fi
exit 0
EOF
    chmod +x "$fake_bin/brew"
    cat > "$opt_base/bin/basectl" <<EOF
#!/usr/bin/env bash
printf 'opt-basectl args=%s\n' "\$*" >> "$setup_log"
printf 'BASE_HOME=%s\n' "\${BASE_HOME-unset}" >> "$setup_log"
EOF
    chmod +x "$opt_base/bin/basectl"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$cellar_base" \
        BASE_REPO_ROOT="$BASE_REPO_ROOT" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            base_std_log_debug() { :; }
            base_std_command_path() {
                local result_name="$1"
                local command_name="$2"
                local command_path
                command_path="$(type -P "$command_name" 2>/dev/null || true)"
                printf -v "$result_name" '%s' "$command_path"
                [[ -n "$command_path" ]]
            }
            base_std_log_error() { printf "ERROR: %s\n" "$*"; }
            base_std_log_info() { printf "INFO: %s\n" "$*"; }
            base_std_log_warn() { printf "WARN: %s\n" "$*"; }
            base_std_print_error() { printf "ERROR: %s\n" "$*"; }
            source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [[ "$(cat "$setup_log")" == *"opt-basectl args=setup"* ]]
    [[ "$(cat "$setup_log")" == *"BASE_HOME=unset"* ]]
}

@test "basectl update refuses dirty worktrees before pulling" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_current_branch() { printf "%s\n" master; }
            base_update_default_branch() { printf "%s\n" master; }
            base_update_worktree_clean() { return 1; }
            base_git_update_repo() { printf "git update should not run\n"; return 99; }
            base_update_run_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project 'base' repository has tracked local changes."* ]]
    [[ "$output" != *"git update should not run"* ]]
    [[ "$output" != *"setup should not run"* ]]
}

@test "basectl update allows untracked files before pulling" {
    local repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    repo="$(cd "$repo" && pwd -P)"
    printf 'base\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    cp "$BASE_REPO_ROOT/base_init.sh" "$repo/base_init.sh"
    cp -R "$BASE_REPO_ROOT/cli" "$repo/cli"
    cp -R "$BASE_REPO_ROOT/lib" "$repo/lib"
    copy_base_bash_libs_fixture "$TEST_TMPDIR/base-bash-libs/lib/bash"
    mkdir -p "$repo/bin"
    printf 'notes\n' > "$repo/local-notes.md"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$repo" \
        BASE_BASH_LIBS_DIR="$TEST_TMPDIR/base-bash-libs/lib/bash" \
        BASE_TEST_AFTER_UPDATE="$TEST_TMPDIR/after-update" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            import_base_lib git/lib_git.sh
            base_update_source_git_library() { :; }
            base_git_update_repo() { printf "git update repo=%s branch=%s\n" "$1" "$3"; }
            base_update_head_revision() {
                if [[ -f "$BASE_TEST_AFTER_UPDATE" ]]; then
                    printf "%s\n" new5678
                else
                    touch "$BASE_TEST_AFTER_UPDATE"
                    printf "%s\n" old1234
                fi
            }
            base_update_run_setup() { printf "setup ran\n"; }
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Project 'base' repository has untracked files. Continuing because tracked files are clean."* ]]
    [[ "$output" == *"git update repo=$repo branch=master"* ]]
    [[ "$output" == *"setup ran"* ]]
    [[ "$output" == *"Project 'base' update is complete."* ]]
}

@test "basectl update refuses non-default branches" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_current_branch() { printf "%s\n" feature/example; }
            base_update_default_branch() { printf "%s\n" main; }
            base_update_worktree_clean() { printf "clean should not run\n"; return 99; }
            base_update_run_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project 'base' update only runs on default branch 'main'; current branch is 'feature/example'."* ]]
    [[ "$output" != *"clean should not run"* ]]
    [[ "$output" != *"setup should not run"* ]]
}

@test "basectl update uses a remote-only default branch" {
    local repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    printf 'base\n' > "$repo/data.txt"
    commit_all "$repo" "Initial commit"
    git -C "$repo" update-ref refs/remotes/origin/main HEAD

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_UPDATE_REPO="$repo" \
        BASE_BASH_LIBS_DIR="$(base_bash_libs_fixture_dir)" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" base
                printf -v "$4" "%s" "$BASE_TEST_UPDATE_REPO"
                printf -v "$5" "%s" "$BASE_TEST_UPDATE_REPO/base_manifest.yaml"
            }
            base_update_subcommand_main --dry-run
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project 'base' update only runs on default branch 'main'; current branch is 'master'."* ]]
}

@test "basectl update skips setup for already up-to-date repositories" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_current_branch() { printf "%s\n" master; }
            base_update_default_branch() { printf "%s\n" master; }
            base_update_worktree_clean() { return 0; }
            base_update_has_untracked_files() { return 1; }
            base_update_source_git_library() { :; }
            base_git_update_repo() { printf "git update repo=%s branch=%s\n" "$1" "$3"; }
            base_update_head_revision() { printf "%s\n" abc1234; }
            base_update_run_setup() { printf "setup should not run\n"; return 99; }
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Updating project 'base' repository at '$BASE_REPO_ROOT'."* ]]
    [[ "$output" == *"Project 'base' repository is already up to date on 'master' at 'abc1234'."* ]]
    [[ "$output" == *"Skipping basectl setup base because the repository did not change."* ]]
    [[ "$output" != *"setup should not run"* ]]
    [[ "$output" == *"Project 'base' update is complete."* ]]
}

@test "basectl update reports changed revisions" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_AFTER_UPDATE="$TEST_TMPDIR/after-update" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_current_branch() { printf "%s\n" main; }
            base_update_default_branch() { printf "%s\n" main; }
            base_update_worktree_clean() { return 0; }
            base_update_has_untracked_files() { return 1; }
            base_update_source_git_library() { :; }
            base_git_update_repo() { printf "git update repo=%s branch=%s\n" "$1" "$3"; }
            base_update_head_revision() {
                if [[ -f "$BASE_TEST_AFTER_UPDATE" ]]; then
                    printf "%s\n" new5678
                else
                    touch "$BASE_TEST_AFTER_UPDATE"
                    printf "%s\n" old1234
                fi
            }
            base_update_run_setup() { printf "setup ran\n"; }
            base_update_subcommand_main
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"git update repo=$BASE_REPO_ROOT branch=main"* ]]
    [[ "$output" == *"Project 'base' repository updated from 'old1234' to 'new5678' on 'main'."* ]]
    [[ "$output" == *"setup ran"* ]]
    [[ "$output" == *"Project 'base' update is complete."* ]]
}

@test "basectl update runs Git update and setup for a named project" {
    local project_root="$TEST_TMPDIR/demo"

    mkdir -p "$project_root"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_TEST_PROJECT_ROOT="$project_root" \
        BASE_TEST_AFTER_UPDATE="$TEST_TMPDIR/after-update" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/update.sh"
            base_update_resolve_project() {
                printf -v "$3" "%s" demo
                printf -v "$4" "%s" "$BASE_TEST_PROJECT_ROOT"
                printf -v "$5" "%s" "$BASE_TEST_PROJECT_ROOT/base_manifest.yaml"
            }
            base_update_current_branch() { printf "%s\n" main; }
            base_update_default_branch() { printf "%s\n" main; }
            base_update_worktree_clean() { return 0; }
            base_update_has_untracked_files() { return 1; }
            base_update_source_git_library() { :; }
            base_git_update_repo() { printf "git update repo=%s branch=%s\n" "$1" "$3"; }
            base_update_head_revision() {
                if [[ -f "$BASE_TEST_AFTER_UPDATE" ]]; then
                    printf "%s\n" new5678
                else
                    touch "$BASE_TEST_AFTER_UPDATE"
                    printf "%s\n" old1234
                fi
            }
            base_update_run_setup() { printf "setup project=%s\n" "$2"; }
            base_update_subcommand_main demo
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Updating project 'demo' repository at '$project_root'."* ]]
    [[ "$output" == *"git update repo=$project_root branch=main"* ]]
    [[ "$output" == *"Project 'demo' repository updated from 'old1234' to 'new5678' on 'main'."* ]]
    [[ "$output" == *"Running basectl setup demo after update."* ]]
    [[ "$output" == *"setup project=demo"* ]]
    [[ "$output" == *"Project 'demo' update is complete."* ]]
}

@test "release update fetches a target tag present only on origin" {
    local kind trace oid failures=0
    for kind in lightweight annotated; do
        for trace in 0 1; do
            create_release_identity_fixture "$kind" "origin-only/$kind/trace=$trace"
            oid="$(git -C "$IDENTITY_REPO" show-ref --hash refs/tags/v1.11.0)"
            release_identity_remove_local_target
            IDENTITY_TRACE="$trace" run_release_identity_update normal v1.11.0
            assert_release_identity_result 0 1 1 1 "Base source upgrade completed" "$IDENTITY_TARGET" "$oid" || failures=$((failures+1))
        done
    done
    [[ "$failures" == 0 ]]
}

@test "release update does not mistake a local branch for the exact target tag" {
    create_release_identity_fixture lightweight local-branch
    release_identity_remove_local_target
    git -C "$IDENTITY_REPO" update-ref refs/heads/refs/tags/v1.11.0 "$IDENTITY_TARGET"
    run_release_identity_update normal v1.11.0
    assert_release_identity_result 0 1 1 1 "Base source upgrade completed" "$IDENTITY_TARGET" "$IDENTITY_TARGET"
}

@test "release update reuses a matching exact local target tag without fetching" {
    local kind failures=0
    for kind in lightweight annotated; do
        create_release_identity_fixture "$kind" "matching/$kind"
        run_release_identity_update normal v1.11.0
        assert_release_identity_result 0 0 1 1 "Base source upgrade completed" "$IDENTITY_TARGET" || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

@test "release update refuses a genuinely conflicting exact local tag before fetching" {
    create_release_identity_fixture lightweight conflict
    git -C "$IDENTITY_REPO" update-ref refs/tags/v1.11.0 "$IDENTITY_OLD"
    run_release_identity_update normal v1.11.0
    assert_release_identity_result 1 0 0 0 "Refusing to replace a conflicting local tag" "$IDENTITY_OLD"
}

@test "release update refuses a pre-existing non-commit tag before fetching" {
    local kind object_type oid failures=0
    for kind in lightweight annotated; do
        for object_type in tree blob; do
            create_release_identity_fixture "$kind" "local-$kind/$object_type"
            if [[ "$object_type" == tree ]]; then
                oid="$(git -C "$IDENTITY_REPO" rev-parse 'HEAD^{tree}')"
            else
                oid="$(git -C "$IDENTITY_REPO" hash-object -w VERSION)"
            fi
            git -C "$IDENTITY_REPO" tag -d v1.11.0 >/dev/null
            if [[ "$kind" == annotated ]]; then
                git -C "$IDENTITY_REPO" tag -a v1.11.0 "$oid" -m noncommit
            else
                git -C "$IDENTITY_REPO" tag v1.11.0 "$oid"
            fi
            run_release_identity_update normal v1.11.0
            assert_release_identity_result 1 0 0 0 "not a commit" "$IDENTITY_OLD" &&
                [[ "$output" == *"$object_type"* ]] || failures=$((failures+1))
        done
    done
    [[ "$failures" == 0 ]]
}

@test "release update refuses local tag lookup command failures before fetching" {
    local fault failures=0
    for fault in exists type peel dangling; do
        create_release_identity_fixture lightweight "lookup/$fault"
        if [[ "$fault" == dangling ]]; then
            printf '%040d\n' 1 > "$IDENTITY_REPO/.git/refs/tags/v1.11.0"
            fault=normal
        fi
        run_release_identity_update "$fault" v1.11.0
        assert_release_identity_result 1 0 0 0 "Unable to inspect local tag" "$IDENTITY_OLD" &&
            [[ "$output" == *"retry"* ]] || failures=$((failures+1))
        if [[ "$fault" != normal ]]; then
            [[ "$output" == *"(status 73). Check"* ]] || failures=$((failures+1))
        fi
    done
    create_release_identity_fixture lightweight broken-ref
    printf 'garbage\n' > "$IDENTITY_REPO/.git/refs/tags/v1.11.0"
    cp "$IDENTITY_REPO/.git/refs/tags/v1.11.0" "$IDENTITY_ROOT/broken-ref.before"
    run_release_identity_update normal v1.11.0
    assert_release_identity_result 1 1 0 0 "Unable to fetch published tag" "$IDENTITY_OLD" &&
        cmp "$IDENTITY_ROOT/broken-ref.before" "$IDENTITY_REPO/.git/refs/tags/v1.11.0" || failures=$((failures+1))
    [[ "$failures" == 0 ]]
}

@test "release update reports a real fetch failure without checkout or setup" {
    local fault expected_oid failures=0
    for fault in fetch-missing fetch-conflict; do
        create_release_identity_fixture lightweight "fetch-failure/$fault"
        release_identity_remove_local_target
        expected_oid=""
        if [[ "$fault" == fetch-conflict ]]; then
            expected_oid="$IDENTITY_OLD"
        fi
        run_release_identity_update "$fault" v1.11.0
        # The injected conflicting tag is the only permitted refs/* delta.
        assert_release_identity_result 1 1 0 0 "Unable to fetch published tag" "$IDENTITY_OLD" "$expected_oid" &&
            [[ "$output" == *"show-ref --verify refs/tags/v1.11.0"* && "$output" == *"retry"* ]] || failures=$((failures+1))
        if [[ "$fault" == fetch-conflict ]]; then
            [[ "$(git -C "$IDENTITY_REPO" show-ref --verify --hash refs/tags/v1.11.0)" == "$IDENTITY_OLD" ]] || failures=$((failures+1))
        fi
    done
    [[ "$failures" == 0 ]]
}

@test "release update reports an absent or non-commit fetched tag with recovery guidance" {
    local object_type kind oid failures=0
    for object_type in tree blob missing; do
        create_release_identity_fixture annotated "fetched/$object_type"
        release_identity_remove_local_target
        if [[ "$object_type" == missing ]]; then
            run_release_identity_update fetched-missing v1.11.0
            assert_release_identity_result 1 1 0 0 "no resolvable exact ref" "$IDENTITY_OLD" || failures=$((failures+1))
            [[ "$output" == *"after a successful fetch"* ]] || failures=$((failures+1))
        else
            if [[ "$object_type" == tree ]]; then
                oid="$(git -C "$IDENTITY_ORIGIN" rev-parse 'refs/heads/master^{tree}')"
                kind=tag
            else
                oid="$(git -C "$IDENTITY_REPO" hash-object -w VERSION)"
                kind=blob
            fi
            git -C "$IDENTITY_ORIGIN" update-ref -d refs/tags/v1.11.0
            if [[ "$kind" == tag ]]; then
                # Real annotated tag object pointing at the existing remote tree.
                printf 'object %s\ntype tree\ntag v1.11.0\ntagger Bats <bats@example.com> 0 +0000\n\ntree release\n' "$oid" > "$IDENTITY_ROOT/tag-object"
                oid="$(git -C "$IDENTITY_ORIGIN" hash-object -t tag -w --stdin < "$IDENTITY_ROOT/tag-object")"
            fi
            git -C "$IDENTITY_ORIGIN" update-ref refs/tags/v1.11.0 "$oid"
            run_release_identity_update normal v1.11.0
            assert_release_identity_result 1 1 0 0 "not a commit" "$IDENTITY_OLD" "$oid" &&
                [[ "$output" == *"$object_type"* && "$output" == *"cat-file -t $oid"* ]] || failures=$((failures+1))
        fi
        [[ "$output" == *"show-ref --verify refs/tags/v1.11.0"* && "$output" == *"retry"* ]] || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

@test "release update retains and reports a fetched commit mismatch" {
    local fault failures=0
    for fault in moved fallback; do
        create_release_identity_fixture annotated "mismatch/$fault"
        release_identity_remove_local_target
        # Neither fixture pushes nor pre-creates the branch-fallback tracking ref.
        if git -C "$IDENTITY_REPO" show-ref --verify --quiet refs/remotes/origin/refs/tags/v1.11.0; then
            printf '# unexpected tracking ref in fixture case=%s\n' "$IDENTITY_CASE" >&3
            return 1
        fi
        run_release_identity_update "$fault" v1.11.0
        assert_release_identity_result 1 1 0 0 "does not match advertised target" "$IDENTITY_OLD" "$IDENTITY_OLD" &&
            [[ "$output" == *"cat-file -t $IDENTITY_OLD"* && "$output" == *"retry"* ]] || failures=$((failures+1))
        if [[ "$fault" == moved ]]; then
            run_release_identity_update normal v1.11.0
            assert_release_identity_result 0 0 1 1 "Base source upgrade completed" "$IDENTITY_OLD" || failures=$((failures+1))
        fi
    done
    [[ "$failures" == 0 ]]
}

@test "release update rejects a branch-only origin target in apply and dry-run" {
    local mode failures=0
    for mode in apply dry-run; do
        create_release_identity_fixture lightweight "branch-only/$mode"
        git -C "$IDENTITY_ORIGIN" update-ref -d refs/tags/v1.11.0
        git -C "$IDENTITY_ORIGIN" update-ref refs/heads/refs/tags/v1.11.0 "$IDENTITY_TARGET"
        release_identity_remove_local_target
        if [[ "$mode" == dry-run ]]; then
            run_release_identity_update normal v1.11.0 --dry-run
        else
            run_release_identity_update normal v1.11.0
        fi
        assert_release_identity_result 1 0 0 0 "was not found" "$IDENTITY_OLD" &&
            [[ "$output" != *"conflicting local tag"* ]] || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

@test "release update selects the exact origin tag ahead of look-alike tags" {
    local exact decoy mode presence oid failures=0
    for exact in annotated lightweight; do
        for decoy in annotated lightweight; do
            for mode in apply dry-run; do
                for presence in matching absent; do
                    create_release_identity_fixture "$exact" "lookalike/$exact/$decoy/$mode/$presence"
                    oid="$(git -C "$IDENTITY_REPO" show-ref --hash refs/tags/v1.11.0)"
                    if [[ "$decoy" == annotated ]]; then
                        git -C "$IDENTITY_REPO" tag -a a/refs/tags/v1.11.0 "$IDENTITY_OLD" -m decoy
                    else
                        git -C "$IDENTITY_REPO" tag a/refs/tags/v1.11.0 "$IDENTITY_OLD"
                    fi
                    git -C "$IDENTITY_REPO" push origin refs/tags/a/refs/tags/v1.11.0 >/dev/null 2>&1
                    if [[ "$presence" == absent ]]; then
                        release_identity_remove_local_target
                    fi
                    if [[ "$mode" == dry-run ]]; then
                        run_release_identity_update normal v1.11.0 --dry-run
                        assert_release_identity_result 0 0 0 0 "$IDENTITY_TARGET" "$IDENTITY_OLD" || failures=$((failures+1))
                        [[ "$output" == *"advertises target object '$IDENTITY_TARGET'"* && "${output,,}" != *verified* ]] || {
                            printf '# inaccurate dry-run wording case=%s\n' "$IDENTITY_CASE" >&3
                            failures=$((failures+1))
                        }
                    elif [[ "$presence" == absent ]]; then
                        run_release_identity_update normal v1.11.0
                        assert_release_identity_result 0 1 1 1 "$IDENTITY_TARGET" "$IDENTITY_TARGET" "$oid" || failures=$((failures+1))
                    else
                        run_release_identity_update normal v1.11.0
                        assert_release_identity_result 0 0 1 1 "$IDENTITY_TARGET" "$IDENTITY_TARGET" || failures=$((failures+1))
                    fi
                done
            done
        done
    done
    create_release_identity_fixture annotated matching-stderr
    run_release_identity_update warning v1.11.0
    assert_release_identity_result 0 0 1 1 "$IDENTITY_TARGET" "$IDENTITY_TARGET" || failures=$((failures+1))
    [[ "$failures" == 0 ]]
}

@test "release update dry-run reports an exact advertised target without mutation" {
    local fault failures=0
    for fault in normal warning malformed unreachable missing; do
        create_release_identity_fixture annotated "dry-run/$fault"
        case "$fault" in
            unreachable) git -C "$IDENTITY_REPO" remote set-url origin "$IDENTITY_ROOT/missing.git" ;;
            missing) git -C "$IDENTITY_ORIGIN" update-ref -d refs/tags/v1.11.0 ;;
        esac
        if [[ "$fault" == normal || "$fault" == warning || "$fault" == malformed ]]; then
            run_release_identity_update "$fault" v1.11.0 --dry-run
        else
            run_release_identity_update normal v1.11.0 --dry-run
        fi
        case "$fault" in
            normal|warning)
                assert_release_identity_result 0 0 0 0 "$IDENTITY_TARGET" "$IDENTITY_OLD" || failures=$((failures+1))
                [[ "$output" == *"advertises target object '$IDENTITY_TARGET'"* && "${output,,}" != *verified* ]] || {
                    printf '# inaccurate dry-run wording case=%s\n' "$IDENTITY_CASE" >&3
                    failures=$((failures+1))
                }
                ;;
            malformed) assert_release_identity_result 1 0 0 0 "Malformed tag identity" "$IDENTITY_OLD" || failures=$((failures+1)) ;;
            unreachable) assert_release_identity_result 1 0 0 0 "Unable to query 'origin'" "$IDENTITY_OLD" || failures=$((failures+1)) ;;
            missing) assert_release_identity_result 1 0 0 0 "was not found" "$IDENTITY_OLD" || failures=$((failures+1)) ;;
        esac
    done
    [[ "$failures" == 0 ]]
}

@test "release update same-tag dry-run previews local reconciliation without origin" {
    local scenario failures=0
    for scenario in match moved absent branch-only head-error; do
        create_release_identity_fixture lightweight "same-tag/$scenario"
        case "$scenario" in
            moved) git -C "$IDENTITY_ORIGIN" update-ref refs/tags/v1.10.5 "$IDENTITY_TARGET" ;;
            absent|branch-only)
                git -C "$IDENTITY_ORIGIN" update-ref -d refs/tags/v1.10.5
                if [[ "$scenario" == branch-only ]]; then
                    git -C "$IDENTITY_ORIGIN" update-ref refs/heads/refs/tags/v1.10.5 "$IDENTITY_TARGET"
                fi
                ;;
        esac
        if [[ "$scenario" == head-error ]]; then
            run_release_identity_update head v1.10.5 --dry-run
            assert_release_identity_result 1 0 0 0 "Unable to read the current Base release revision" "$IDENTITY_OLD" || failures=$((failures+1))
        else
            run_release_identity_update normal v1.10.5 --dry-run
            assert_release_identity_result 0 0 0 0 "$IDENTITY_OLD" "$IDENTITY_OLD" &&
                [[ "$output" == *"v1.10.5"* && "$output" == *"setup"* && "${output,,}" != *verified* ]] || failures=$((failures+1))
        fi
        [[ "$(awk '/ ls-remote / {n++} END {print n+0}' "$IDENTITY_ROOT/git.log")" == 0 ]] || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

@test "release update refuses a target older than the current stable release" {
    local mode failures=0
    for mode in apply dry-run; do
        create_release_identity_fixture lightweight "ordering/$mode"
        git -C "$IDENTITY_REPO" tag v1.9.0 "$IDENTITY_OLD"
        if [[ "$mode" == dry-run ]]; then
            run_release_identity_update normal v1.9.0 --dry-run
        else
            run_release_identity_update normal v1.9.0
        fi
        assert_release_identity_result 1 0 0 0 "must be later" "$IDENTITY_OLD" || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

@test "release update rejects non-stable release tags as usage errors" {
    local tag failures=0
    for tag in v1.11.0-rc.1 latest; do
        create_release_identity_fixture lightweight "usage/$tag"
        run_release_identity_update normal "$tag"
        assert_release_identity_result 2 0 0 0 "requires a stable vMAJOR.MINOR.PATCH tag" "$IDENTITY_OLD" || failures=$((failures+1))
    done
    [[ "$failures" == 0 ]]
}

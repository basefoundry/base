#!/usr/bin/env bats

load ./basectl_helpers.bash

create_review_repo() {
    local repo="$TEST_TMPDIR/review-repo"
    local remote="$TEST_TMPDIR/review-remote.git"

    init_git_repo "$repo"
    printf 'base\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$repo" rev-parse HEAD)"
    export BASE_REVIEW_TEST_BASE_SHA
    git init --bare "$remote" >/dev/null 2>&1
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push -u origin master >/dev/null 2>&1

    git -C "$repo" switch -c review-source >/dev/null 2>&1
    printf 'review\n' >> "$repo/README.md"
    if [[ "${revision_fixture:-}" == true ]]; then
        printf 'project:\n  name: demo\nartifacts: []\ntest:\n  command: sh test.sh\n' > "$repo/base_manifest.yaml"
        printf 'echo first\n' > "$repo/test.sh"
    fi
    commit_all "$repo" "Review commit"
    BASE_REVIEW_TEST_HEAD_SHA="$(git -C "$repo" rev-parse HEAD)"
    export BASE_REVIEW_TEST_HEAD_SHA
    git -C "$repo" push origin HEAD:refs/pull/2621/head >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null 2>&1
    BASE_REVIEW_TEST_REPO="$repo"
    export BASE_REVIEW_TEST_REPO
}

write_review_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == api && "$2" == repos/basefoundry/base/pulls/2621 ]]; then
    state="${BASE_REVIEW_TEST_STATE:-open}"
    case "$state" in
        fail)
            printf 'gh: Not Found (HTTP 404)\n' >&2
            exit 1
            ;;
        merged)
            printf '{"base":{"repo":{"full_name":"basefoundry/base"}},"head":{"sha":"%s"},"state":"closed","merged_at":"2026-10-20T00:00:00Z"}\n' "$BASE_REVIEW_TEST_HEAD_SHA"
            ;;
        closed_unmerged)
            printf '{"base":{"repo":{"full_name":"basefoundry/base"}},"head":{"sha":"%s"},"state":"closed","merged_at":null}\n' "$BASE_REVIEW_TEST_HEAD_SHA"
            ;;
        mismatch)
            printf '{"base":{"repo":{"full_name":"basefoundry/base"}},"head":{"sha":"0000000000000000000000000000000000000001"},"state":"open","merged_at":null}\n'
            ;;
        *)
            jq -n --arg head "$BASE_REVIEW_TEST_HEAD_SHA" --arg base "${BASE_REVIEW_TEST_BASE_SHA-}" '
                {base:{repo:{full_name:"basefoundry/base"}},head:{sha:$head},state:"open",merged_at:null}
                | if $base == "" then . else .base.sha = $base end'
            ;;
    esac
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

run_review() {
    local repo="$1"
    shift
    local bash_libs_dir

    bash_libs_dir="$(base_bash_libs_fixture_dir)"
    local -a options=()
    if [[ "${BASE_REVIEW_TEST_SPLIT:-}" == yes ]]; then
        options=(--separate-stderr --keep-empty-lines)
    fi
    run "${options[@]}" env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        BASE_REVIEW_TEST_HEAD_SHA="$BASE_REVIEW_TEST_HEAD_SHA" \
        BASE_REVIEW_TEST_STATE="${BASE_REVIEW_TEST_STATE:-open}" \
        BASE_GH_TEST_CWD="$repo" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$BASE_GH_TEST_CWD"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_infer_github_repo() { printf "basefoundry/base\\n"; }
            base_gh_subcommand_main review "$@"
        ' bash "$@"
}

review_metadata_path() {
    local repo="$1"
    local common_dir

    common_dir="$(git -C "$repo" rev-parse --git-common-dir)"
    if [[ "$common_dir" != /* ]]; then
        common_dir="$repo/$common_dir"
    fi
    printf '%s/base-review/worktrees/pr-2621-stale-worktree.json\n' "$common_dir"
}

prepare_review_refresh() {
    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 0 ]
    worktree="$review_root/pr-2621-stale-worktree"
    metadata="$(review_metadata_path "$repo")"
    old_head="$BASE_REVIEW_TEST_HEAD_SHA"
    # Preserve unusual but valid whitespace to prove recovery copies exact bytes.
    printf '\n \n' >> "$metadata"
    cp "$metadata" "$TEST_TMPDIR/original-metadata.json"
    git -C "$repo" worktree list --porcelain > "$TEST_TMPDIR/original-worktrees"
}

assert_review_refresh_artifacts() {
    local expected_head="$1"
    local refs metadata_files review_paths

    refs="$(git -C "$repo" for-each-ref --format='%(refname) %(objectname)' refs/base-review)"
    [ "$refs" = "refs/base-review/pr/2621/stale-worktree $expected_head" ]
    git -C "$repo" worktree list --porcelain > "$TEST_TMPDIR/current-worktrees"
    sed "s/$old_head/$expected_head/" "$TEST_TMPDIR/original-worktrees" > "$TEST_TMPDIR/expected-worktrees"
    cmp "$TEST_TMPDIR/expected-worktrees" "$TEST_TMPDIR/current-worktrees"
    metadata_files="$(find "$(dirname "$metadata")" -mindepth 1 -maxdepth 1)"
    [ "$metadata_files" = "$metadata" ]
    review_paths="$(find "$review_root" -mindepth 1 -maxdepth 1)"
    [ "$review_paths" = "$worktree" ]
}

advance_review_head() {
    git -C "$repo" switch review-source >/dev/null 2>&1
    if [[ "${revision_fixture:-}" == true ]]; then
        printf 'echo second\n' > "$repo/test.sh"
    else
        printf 'updated review\n' >> "$repo/README.md"
    fi
    commit_all "$repo" "Updated review commit"
    BASE_REVIEW_TEST_HEAD_SHA="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" push origin HEAD:refs/pull/2621/head >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null 2>&1
}

assert_review_refresh_unchanged() {
    [ -d "$worktree" ]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$old_head" ]
    run git -C "$worktree" symbolic-ref --quiet HEAD
    [ "$status" -eq 1 ]
    run git -C "$repo" show-ref --verify --hash refs/base-review/pr/2621/stale-worktree
    [ "$status" -eq 0 ]
    [ "$output" = "$old_head" ]
    cmp "$TEST_TMPDIR/original-metadata.json" "$metadata"
    assert_review_refresh_artifacts "$old_head"
}

write_review_git_failure_mock() {
    export BASE_REVIEW_TEST_REAL_GIT="$(command -v git)"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
if [[ "$1 $2" == 'worktree add' ]]; then
    if [[ "${BASE_REVIEW_TEST_ADD_FAILURE:-once}" == always || ! -e "$BASE_GH_TEST_STATE_DIR/add-failed" ]]; then
        touch "$BASE_GH_TEST_STATE_DIR/add-failed"
        printf 'injected worktree add failure\n' >&2
        exit 1
    fi
fi
exec "$BASE_REVIEW_TEST_REAL_GIT" "$@"
EOF
    chmod +x "$TEST_MOCKBIN/git"
}

@test "review fetch creates a detached namespaced worktree without a pr branch" {
    local repo review_root worktree metadata

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"

    [ "$status" -eq 0 ]
    [[ "$output" == *"CREATED $review_root/pr-2621-stale-worktree"* ]]
    [[ "$output" == *"Ref:   refs/base-review/pr/2621/stale-worktree"* ]]
    worktree="$review_root/pr-2621-stale-worktree"
    metadata="$(review_metadata_path "$repo")"
    [ -d "$worktree" ]
    ! git -C "$worktree" symbolic-ref --quiet HEAD
    git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/stale-worktree
    ! git -C "$repo" show-ref --verify --quiet refs/heads/pr-2621-stale-worktree
    jq -e '.pull_request == 2621 and .slug == "stale-worktree" and .head_sha == env.BASE_REVIEW_TEST_HEAD_SHA' "$metadata" >/dev/null
}

review_locations() (
    cd "$1" || return 1
    source "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/gh_review.sh"
    base_gh_review_common_dir || return 1
    base_gh_review_metadata_dir || return 1
    base_gh_review_default_root
)

@test "review fetch works from a repository subdirectory" {
    local repo nested review_root expected_locations mode metadata_dir
    local -a root_args=()

    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    nested="$repo/src/nested"
    mkdir -p "$nested"
    write_review_gh_mock
    expected_locations="$(review_locations "$repo")"
    [ "$expected_locations" = "$(printf '%s\n' "$repo/.git" "$repo/.git/base-review/worktrees" "$(dirname "$repo")/review-repo-review-worktrees")" ]

    for mode in explicit default; do
        root_args=()
        review_root="$(dirname "$repo")/review-repo-review-worktrees"
        if [[ "$mode" == explicit ]]; then
            review_root="$(dirname "$repo")/custom-review-worktrees"
            root_args=(--root "$review_root")
        fi
        run_review "$repo" fetch 2621 --name "$mode-root" "${root_args[@]}"
        [ "$status" -eq 0 ]
        run_review "$nested" fetch 2621 --name "$mode-nested" "${root_args[@]}"
        [ "$status" -eq 0 ]
        [ "$(review_locations "$nested")" = "$expected_locations" ]
        metadata_dir="$repo/.git/base-review/worktrees"
        jq -e --arg path "$review_root/pr-2621-$mode-nested" \
            '.worktree_path == $path and .head_sha == env.BASE_REVIEW_TEST_HEAD_SHA' \
            "$metadata_dir/pr-2621-$mode-nested.json" >/dev/null
        [ -d "$review_root/pr-2621-$mode-root" ]
        [ "$(git -C "$review_root/pr-2621-$mode-nested" rev-parse HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    done
    [ -z "$(find "$nested" -mindepth 1 -print)" ]
}

@test "review fetch resolves metadata from a linked worktree" {
    local repo linked review_root

    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    linked="$TEST_TMPDIR/linked-checkout"
    git -C "$repo" worktree add -b linked-checkout "$linked" master >/dev/null 2>&1
    mkdir -p "$linked/src/nested"
    write_review_gh_mock

    run_review "$linked/src/nested" fetch 2621 --name stale-worktree
    [ "$status" -eq 0 ]
    [ "$(review_locations "$linked/src/nested")" = "$(review_locations "$repo")" ]
    review_root="$(dirname "$repo")/review-repo-review-worktrees"
    jq -e --arg path "$review_root/pr-2621-stale-worktree" '.worktree_path == $path' \
        "$(review_metadata_path "$repo")" >/dev/null
    [ -d "$review_root/pr-2621-stale-worktree" ]
    [ ! -e "$TEST_TMPDIR/linked-checkout-review-worktrees" ]
}

@test "review fetch resolves metadata from an existing review worktree" {
    local repo review_root worktree

    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name first-review
    [ "$status" -eq 0 ]
    review_root="$(dirname "$repo")/review-repo-review-worktrees"
    worktree="$review_root/pr-2621-first-review"
    mkdir -p "$worktree/src/nested"

    run_review "$worktree/src/nested" fetch 2621 --name stale-worktree
    [ "$status" -eq 0 ]
    [ "$(review_locations "$worktree/src/nested")" = "$(review_locations "$repo")" ]
    jq -e --arg path "$review_root/pr-2621-stale-worktree" '.worktree_path == $path' \
        "$(review_metadata_path "$repo")" >/dev/null
    [ -d "$review_root/pr-2621-stale-worktree" ]
    [ ! -e "$review_root/pr-2621-first-review-review-worktrees" ]
    [ "$(find "$repo/.git/base-review/worktrees" -type f | wc -l | tr -d ' ')" -eq 2 ]
}

write_review_common_dir_failure_mock() {
    export BASE_REVIEW_TEST_REAL_GIT="$(command -v git)"
    export BASE_REVIEW_TEST_OPERATION_LOG="$TEST_TMPDIR/path-operations.log"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
args=("$@")
if [[ "$1" == -C ]]; then
    shift 2
fi
if [[ "$1 $2" == 'rev-parse --git-common-dir' ]]; then
    case "$BASE_REVIEW_TEST_COMMON_DIR_FAILURE" in
        error) exit 73 ;;
        missing) printf '%s\n' "$BASE_GH_TEST_STATE_DIR/missing-common-dir" ;;
        empty) printf '\n' ;;
    esac
    exit 0
fi
case "$1 $2" in
    fetch\ *|update-ref\ *|worktree\ add|worktree\ remove)
        printf '%s\n' "${args[*]}" >> "$BASE_REVIEW_TEST_OPERATION_LOG"
        ;;
esac
exec "$BASE_REVIEW_TEST_REAL_GIT" "${args[@]}"
EOF
    chmod +x "$TEST_MOCKBIN/git"
}

@test "review refuses an unresolvable common directory before mutation" {
    local repo nested review_root metadata old_head worktree failure command mode
    local -a root_args=() command_args=()

    prepare_review_refresh
    nested="$repo/src/nested"
    mkdir -p "$nested"
    snapshot_review_refusal before-path-failure
    write_review_common_dir_failure_mock

    for failure in error missing empty; do
        export BASE_REVIEW_TEST_COMMON_DIR_FAILURE="$failure"
        for mode in explicit default; do
            root_args=()
            if [[ "$mode" == explicit ]]; then
                root_args=(--root "$review_root")
            fi
            for command in fetch refresh prune; do
                command_args=(fetch 2621 --name new-review)
                case "$command" in
                    refresh) command_args=(fetch 2621 --name stale-worktree --refresh) ;;
                    prune) command_args=(prune --yes) ;;
                esac
                run_review "$nested" "${command_args[@]}" "${root_args[@]}"
                [ "$status" -eq 1 ]
                [[ "$output" == *"Unable to resolve review metadata"* ]]
                [ ! -e "$BASE_REVIEW_TEST_OPERATION_LOG" ]
                [ -z "$(find "$nested" -mindepth 1 -print)" ]
                snapshot_review_refusal after-path-failure
                cmp "$TEST_TMPDIR/before-path-failure.json" "$TEST_TMPDIR/after-path-failure.json"
                [ ! -e "$(dirname "$repo")/review-repo-review-worktrees" ]
            done
        done
    done
}

@test "review path resolution failure does not create a requested root" {
    local repo nested review_root command

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    nested="$repo/src/nested"
    mkdir -p "$nested"
    write_review_common_dir_failure_mock
    export BASE_REVIEW_TEST_COMMON_DIR_FAILURE=error
    review_root="$TEST_TMPDIR/not-created"

    for command in fetch prune; do
        if [[ "$command" == fetch ]]; then
            run_review "$nested" fetch 2621 --name new-review --root "$review_root"
        else
            run_review "$nested" prune --yes --root "$review_root"
        fi
        [ "$status" -eq 1 ]
        [ ! -e "$review_root" ]
        [ ! -e "$BASE_REVIEW_TEST_OPERATION_LOG" ]
        [ ! -e "$repo/.git/base-review" ]
        [ -z "$(find "$nested" -mindepth 1 -print)" ]
    done
}

@test "review refresh works from a repository subdirectory" {
    local repo nested review_root worktree metadata mode old_head
    local -a root_args=()

    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    nested="$repo/src/nested"
    mkdir -p "$nested"
    write_review_gh_mock
    for mode in explicit default; do
        root_args=()
        review_root="$(dirname "$repo")/review-repo-review-worktrees"
        if [[ "$mode" == explicit ]]; then
            review_root="$(dirname "$repo")/custom-review-worktrees"
            root_args=(--root "$review_root")
        fi
        run_review "$repo" fetch 2621 --name stale-worktree "${root_args[@]}"
        [ "$status" -eq 0 ]
        old_head="$BASE_REVIEW_TEST_HEAD_SHA"
        advance_review_head
        run_review "$nested" fetch 2621 --name stale-worktree --refresh "${root_args[@]}"
        [ "$status" -eq 0 ]
        worktree="$review_root/pr-2621-stale-worktree"
        metadata="$(review_metadata_path "$repo")"
        [ "$(git -C "$worktree" rev-parse HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
        [ "$BASE_REVIEW_TEST_HEAD_SHA" != "$old_head" ]
        jq -e '.head_sha == env.BASE_REVIEW_TEST_HEAD_SHA' "$metadata" >/dev/null
        [ -z "$(find "$nested" -mindepth 1 -print)" ]
        BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes "${root_args[@]}"
        [ "$status" -eq 0 ]
    done
}

@test "review prune works from a repository subdirectory" {
    local repo nested review_root worktree metadata mode
    local -a root_args=()

    create_review_repo
    repo="$(cd "$BASE_REVIEW_TEST_REPO" && pwd -P)"
    nested="$repo/src/nested"
    mkdir -p "$nested"
    write_review_gh_mock
    for mode in explicit default; do
        root_args=()
        review_root="$(dirname "$repo")/review-repo-review-worktrees"
        if [[ "$mode" == explicit ]]; then
            review_root="$(dirname "$repo")/custom-review-worktrees"
            root_args=(--root "$review_root")
        fi
        run_review "$repo" fetch 2621 --name stale-worktree "${root_args[@]}"
        [ "$status" -eq 0 ]
        worktree="$review_root/pr-2621-stale-worktree"
        metadata="$(review_metadata_path "$repo")"
        BASE_REVIEW_TEST_STATE=merged run_review "$nested" prune --dry-run "${root_args[@]}"
        [ "$status" -eq 0 ]
        [[ "$output" == *"[DRY-RUN] REMOVE $worktree"* ]]
        [ -f "$metadata" ]
        [ -d "$worktree" ]
        BASE_REVIEW_TEST_STATE=merged run_review "$nested" prune --yes "${root_args[@]}"
        [ "$status" -eq 0 ]
        [ ! -e "$worktree" ]
        [ ! -e "$metadata" ]
        ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/stale-worktree
        [ -z "$(find "$nested" -mindepth 1 -print)" ]
    done
}

@test "review fetch rejects a nested worktree root before GitHub or Git mutation" {
    local repo nested_root

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    nested_root="$repo/review-worktrees"

    run_review "$repo" fetch 2621 --name nested-root --root "$nested_root"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Refusing review worktree root"* ]]
    [[ "$output" == *"inside repository root"* ]]
    [ ! -e "$nested_root" ]
    ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/nested-root
}

@test "review fetch rejects a symlinked nested worktree root" {
    local repo nested_link

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    nested_link="$TEST_TMPDIR/review-worktrees-link"
    ln -s "$repo" "$nested_link"

    run_review "$repo" fetch 2621 --name symlinked-root --root "$nested_link/children"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Refusing review worktree root"* ]]
    [[ "$output" == *"inside repository root"* ]]
    ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/symlinked-root
}

@test "review fetch rejects a missing-sibling traversal into the repository" {
    local repo nested_root

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    nested_root="$TEST_TMPDIR/review-repo-shadow/../review-repo/review-worktrees"

    run_review "$repo" fetch 2621 --name traversal-root --root "$nested_root"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Refusing review worktree root"* ]]
    [[ "$output" == *"inside repository root"* ]]
    [ ! -e "$TEST_TMPDIR/review-repo/review-worktrees" ]
    ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/traversal-root
}

@test "review fetch treats glob characters in a peer root literally" {
    local repo review_root worktree

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    review_root="$TEST_TMPDIR/review[*?]-worktrees"
    mkdir -p "$review_root"
    review_root="$(cd "$review_root" && pwd -P)"
    worktree="$review_root/pr-2621-literal-glob"
    write_review_gh_mock

    run_review "$repo" fetch 2621 --name literal-glob --repo basefoundry/base --root "$review_root"

    [ "$status" -eq 0 ]
    [[ "$output" == *"CREATED $worktree"* ]]
    [ -d "$worktree" ]
}

@test "review prune removes only a verified merged review checkout" {
    local repo review_root worktree metadata

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 0 ]
    worktree="$review_root/pr-2621-stale-worktree"
    metadata="$(review_metadata_path "$repo")"

    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] REMOVE $worktree"* ]]
    [ -d "$worktree" ]

    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"REMOVE $worktree"* ]]
    [ ! -e "$worktree" ]
    ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/stale-worktree
    [ ! -e "$metadata" ]

    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Summary: 0 removed"* ]]
}

@test "review prune retains dirty, open, and closed-unmerged checkouts unless explicitly selected" {
    local repo review_root worktree

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 0 ]
    worktree="$review_root/pr-2621-stale-worktree"

    printf 'local changes\n' > "$worktree/local.txt"
    BASE_REVIEW_TEST_STATE=open run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"dirty worktree; retained"* ]]
    [ -d "$worktree" ]

    rm "$worktree/local.txt"
    BASE_REVIEW_TEST_STATE=closed_unmerged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"closed unmerged PR; retained"* ]]
    [ -d "$worktree" ]

    BASE_REVIEW_TEST_STATE=closed_unmerged run_review "$repo" prune --closed-unmerged --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [ ! -e "$worktree" ]
}

@test "review prune retains stale heads and orphaned metadata or refs" {
    local repo review_root worktree metadata

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 0 ]
    worktree="$review_root/pr-2621-stale-worktree"
    metadata="$(review_metadata_path "$repo")"

    git -C "$worktree" reset --hard HEAD^ >/dev/null 2>&1
    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"review head/ref is stale or mismatched; retained"* ]]
    [ -d "$worktree" ]
    [ -e "$metadata" ]

    rm -rf "$worktree"
    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"worktree missing; metadata and ref retained"* ]]
    [ -e "$metadata" ]

    git -C "$repo" update-ref refs/base-review/pr/2622/orphan "$BASE_REVIEW_TEST_HEAD_SHA"
    BASE_REVIEW_TEST_STATE=merged run_review "$repo" prune --yes --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"refs/base-review/pr/2622/orphan  no review metadata; retained"* ]]
    git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2622/orphan
}

@test "review refresh does not discard an existing checkout when GitHub lookup fails" {
    local repo review_root worktree

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 0 ]
    worktree="$review_root/pr-2621-stale-worktree"

    BASE_REVIEW_TEST_STATE=fail run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to read pull request #2621"* ]]
    [ -d "$worktree" ]
    run git -C "$worktree" symbolic-ref --quiet HEAD
    [ "$status" -eq 1 ]
    git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/stale-worktree
}

@test "review refresh preserves the existing checkout when git fetch fails" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    git -C "$repo" remote set-url origin "$TEST_TMPDIR/unreachable.git"

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to fetch pull request #2621"* ]]
    assert_review_refresh_unchanged
}

@test "review refresh preserves the existing checkout when the API head SHA is stale" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    advance_review_head
    git -C "$repo" config --add remote.origin.fetch '+refs/pull/2621/head:refs/base-review/pr/2621/stale-worktree'

    BASE_REVIEW_TEST_STATE=mismatch run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 1 ]
    [[ "$output" == *"did not match the GitHub head SHA"* ]]
    assert_review_refresh_unchanged
}

@test "review refresh restores the existing checkout when replacement worktree add fails" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    advance_review_head
    write_review_git_failure_mock

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to create detached review worktree"* ]]
    assert_review_refresh_unchanged
}

@test "review refresh reports retained state when worktree restoration also fails" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    advance_review_head
    write_review_git_failure_mock

    BASE_REVIEW_TEST_ADD_FAILURE=always run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to restore previous review worktree '$worktree' at '$old_head'"* ]]
    [[ "$output" == *"refs/base-review/pr/2621/stale-worktree=$old_head"* ]]
    [[ "$output" == *"metadata '$metadata': unchanged"* ]]
    [ ! -e "$worktree" ]
    run git -C "$repo" show-ref --verify --hash refs/base-review/pr/2621/stale-worktree
    [ "$status" -eq 0 ]
    [ "$output" = "$old_head" ]
    cmp "$TEST_TMPDIR/original-metadata.json" "$metadata"
    [ "$(find "$(dirname "$metadata")" -mindepth 1 -maxdepth 1)" = "$metadata" ]
}

@test "review refresh restores the existing checkout when metadata installation fails" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    advance_review_head
    export BASE_REVIEW_TEST_REAL_MV="$(command -v mv)"
    cat > "$TEST_MOCKBIN/mv" <<'EOF'
#!/usr/bin/env bash
if [[ "$2" == */.2621-stale-worktree.json.tmp.* && ! -e "$BASE_GH_TEST_STATE_DIR/metadata-failed" ]]; then
    touch "$BASE_GH_TEST_STATE_DIR/metadata-failed"
    printf 'injected metadata installation failure\n' >&2
    exit 1
fi
exec "$BASE_REVIEW_TEST_REAL_MV" "$@"
EOF
    chmod +x "$TEST_MOCKBIN/mv"

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to write review metadata"* ]]
    assert_review_refresh_unchanged
}

snapshot_review_refusal() {
    python3 - "$repo" "$review_root" "$metadata" "$TEST_TMPDIR/$1.json" <<'PY_SNAPSHOT'
import base64, json, os, pathlib, subprocess, sys
repo, root, metadata, output = sys.argv[1:]
def tree(path):
    path = pathlib.Path(path)
    result = {}
    if not path.exists():
        return result
    for entry in sorted(path.rglob('*')):
        name = str(entry.relative_to(path))
        if entry.is_symlink():
            result[name] = ['link', os.readlink(entry)]
        elif entry.is_file():
            result[name] = ['file', base64.b64encode(entry.read_bytes()).decode()]
        else:
            result[name] = ['directory']
    return result
result = {
    'paths': tree(root),
    'metadata': tree(pathlib.Path(metadata).parent),
    'refs': subprocess.check_output(['git', '-C', repo, 'show-ref']).decode(),
    'worktrees': subprocess.check_output(['git', '-C', repo, 'worktree', 'list', '--porcelain']).decode(),
}
pathlib.Path(output).write_text(json.dumps(result, sort_keys=True))
PY_SNAPSHOT
}

watch_review_refresh_git() {
    export BASE_REVIEW_TEST_REAL_GIT="${BASE_REVIEW_TEST_REAL_GIT:-$(command -v git)}"
    export BASE_REVIEW_TEST_OPERATION_LOG="$TEST_TMPDIR/refresh-operations.log"
    export BASE_REVIEW_TEST_PROBE_FAILURE="${1:-}"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    fetch\ *|worktree\ remove\ *) printf '%s\n' "$*" >> "$BASE_REVIEW_TEST_OPERATION_LOG" ;;
esac
case "$BASE_REVIEW_TEST_PROBE_FAILURE:$*" in
    dirty:*" status --porcelain "*|head:*" rev-parse HEAD"|branch:*" symbolic-ref -q HEAD"|ref:"rev-parse refs/base-review/"*|ref-exists:"show-ref --verify --quiet refs/base-review/"*) exit 73 ;;
    predicate-ref-exists:"show-ref --verify --quiet refs/base-review/"*)
        counter="$BASE_GH_TEST_STATE_DIR/ref-exists-count"
        count=0
        [[ ! -f "$counter" ]] || read -r count < "$counter"
        printf '%s\n' "$((count + 1))" > "$counter"
        ((count != 1)) || exit 73
        ;;
esac
exec "$BASE_REVIEW_TEST_REAL_GIT" "$@"
EOF
    chmod +x "$TEST_MOCKBIN/git"
}

assert_owned_refresh_refused() {
    local message="$1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Cannot refresh review worktree"* ]]
    [[ "$output" == *"$message"* ]]
    [[ "$output" == *"Inspect"* ]]
    [[ "$output" == *"$worktree"* ]]
    [ ! -e "$BASE_REVIEW_TEST_OPERATION_LOG" ]
    snapshot_review_refusal after-refusal
    cmp "$TEST_TMPDIR/before-refusal.json" "$TEST_TMPDIR/after-refusal.json"
}

@test "review refresh retains clean locally committed work" {
    local repo review_root worktree metadata old_head local_head
    prepare_review_refresh
    printf 'local fix\n' > "$worktree/fix.txt"
    commit_all "$worktree" 'Local review fix'
    local_head="$(git -C "$worktree" rev-parse HEAD)"
    [ -z "$(git -C "$worktree" status --porcelain)" ]
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    if [[ "$status" == 0 ]]; then
        printf 'Unexpected success; local commit %s reachability:\n' "$local_head" >&3
        git -C "$repo" fsck --unreachable --no-reflogs >&3
    fi
    assert_owned_refresh_refused 'review head/ref is stale or mismatched'
    [[ "$output" == *"ref=$old_head,"* ]]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$local_head" ]
}

@test "review refresh retains a commit made during fetch before removal" {
    local repo review_root worktree metadata old_head concurrent_head refresh_status refresh_output
    prepare_review_refresh
    advance_review_head
    watch_review_refresh_git
    export BASE_REVIEW_TEST_CONCURRENT_WORKTREE="$worktree"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    fetch\ *|worktree\ remove\ *) printf '%s\n' "$*" >> "$BASE_REVIEW_TEST_OPERATION_LOG" ;;
esac
if [[ "$1 $2" == 'fetch --refmap=' ]]; then
    "$BASE_REVIEW_TEST_REAL_GIT" "$@" || exit $?
    printf 'concurrent review fix\n' > "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE/concurrent.txt"
    "$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" add concurrent.txt || exit $?
    "$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" commit -m 'Concurrent review fix' >/dev/null || exit $?
    "$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" rev-parse HEAD > "$BASE_GH_TEST_STATE_DIR/concurrent-head"
    exit $?
fi
exec "$BASE_REVIEW_TEST_REAL_GIT" "$@"
EOF
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    refresh_status="$status"
    refresh_output="$output"
    concurrent_head="$(cat "$TEST_STATE_DIR/concurrent-head")"
    if [[ "$refresh_status" == 0 ]]; then
        printf 'Unexpected success; concurrent commit %s reachability:\n' "$concurrent_head" >&3
        git -C "$repo" fsck --unreachable --no-reflogs >&3
    fi
    [ "$refresh_status" -eq 1 ]
    [[ "$refresh_output" == *'Cannot refresh review worktree'* ]]
    [[ "$refresh_output" == *'review head/ref is stale or mismatched'* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" == 'fetch --refmap= '* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" != *'worktree remove '* ]]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$concurrent_head" ]
    run git -C "$repo" fsck --unreachable --no-reflogs
    [ "$status" -eq 0 ]
    [[ "$output" != *"unreachable commit $concurrent_head"* ]]
    [ "$(git -C "$repo" rev-parse refs/base-review/pr/2621/stale-worktree)" = "$old_head" ]
    cmp "$TEST_TMPDIR/original-metadata.json" "$metadata"
}

@test "review refresh refuses a consistent ownership change made during fetch" {
    local repo review_root worktree metadata old_head concurrent_head refresh_status refresh_output
    prepare_review_refresh
    advance_review_head
    watch_review_refresh_git
    export BASE_REVIEW_TEST_CONCURRENT_WORKTREE="$worktree"
    export BASE_REVIEW_TEST_CONCURRENT_METADATA="$metadata"
    export BASE_REVIEW_TEST_CONCURRENT_OLD_HEAD="$old_head"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
case "$*" in
    fetch\ *|worktree\ remove\ *|worktree\ add\ *|update-ref\ *) printf '%s\n' "$*" >> "$BASE_REVIEW_TEST_OPERATION_LOG" ;;
esac
if [[ "$1 $2" == 'fetch --refmap=' ]]; then
    "$BASE_REVIEW_TEST_REAL_GIT" "$@" || exit $?
    "$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" commit --allow-empty -m 'Concurrent ownership change' >/dev/null || exit $?
    concurrent_head="$("$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" rev-parse HEAD)" || exit $?
    printf '%s\n' "$concurrent_head" > "$BASE_GH_TEST_STATE_DIR/concurrent-head" || exit $?
    "$BASE_REVIEW_TEST_REAL_GIT" -C "$BASE_REVIEW_TEST_CONCURRENT_WORKTREE" update-ref refs/base-review/pr/2621/stale-worktree "$concurrent_head" "$BASE_REVIEW_TEST_CONCURRENT_OLD_HEAD" || exit $?
    jq --arg head "$concurrent_head" '.head_sha = $head' "$BASE_REVIEW_TEST_CONCURRENT_METADATA" > "$BASE_GH_TEST_STATE_DIR/concurrent-metadata.json" || exit $?
    cp "$BASE_GH_TEST_STATE_DIR/concurrent-metadata.json" "$BASE_REVIEW_TEST_CONCURRENT_METADATA"
    exit $?
fi
exec "$BASE_REVIEW_TEST_REAL_GIT" "$@"
EOF
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    refresh_status="$status"
    refresh_output="$output"
    concurrent_head="$(cat "$TEST_STATE_DIR/concurrent-head")"
    [ "$concurrent_head" != "$old_head" ]
    [ "$refresh_status" -eq 1 ]
    [[ "$refresh_output" == *'Cannot refresh review worktree'* ]]
    [[ "$refresh_output" == *'review head/ref changed during fetch'* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" == 'fetch --refmap= '* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" != *'worktree remove '* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" != *'worktree add '* ]]
    [[ "$(cat "$BASE_REVIEW_TEST_OPERATION_LOG")" != *'update-ref '* ]]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$concurrent_head" ]
    [ "$(git -C "$repo" rev-parse refs/base-review/pr/2621/stale-worktree)" = "$concurrent_head" ]
    [ "$(jq -r '.head_sha' "$metadata")" = "$concurrent_head" ]
    cmp "$TEST_STATE_DIR/concurrent-metadata.json" "$metadata"
    run git -C "$repo" fsck --unreachable --no-reflogs
    [ "$status" -eq 0 ]
    [[ "$output" != *"unreachable commit $concurrent_head"* ]]
}

@test "review refresh retry guidance preserves local commits and returns to recorded head" {
    local repo review_root worktree metadata old_head local_head refusal attached_refusal checkout_arg
    prepare_review_refresh
    printf 'local fix\n' > "$worktree/fix.txt"
    commit_all "$worktree" 'Local review fix'
    local_head="$(git -C "$worktree" rev-parse HEAD)"
    advance_review_head
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    refusal="$output"
    git -C "$worktree" branch saved-review
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    git -C "$worktree" switch saved-review >/dev/null 2>&1
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    attached_refusal="$output"
    git -C "$worktree" switch --detach "$old_head" >/dev/null 2>&1
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 0 ]
    [ "$(git -C "$repo" rev-parse saved-review)" = "$local_head" ]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    [ "$(git -C "$repo" rev-parse refs/base-review/pr/2621/stale-worktree)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    jq -e '.head_sha == env.BASE_REVIEW_TEST_HEAD_SHA' "$metadata" >/dev/null
    printf -v checkout_arg '%q' "$worktree"
    [[ "$refusal" == *"git -C $checkout_arg branch <name>"* ]]
    [[ "$refusal" == *"git -C $checkout_arg switch --detach $old_head"* ]]
    [[ "$attached_refusal" == *"git -C $checkout_arg switch --detach $old_head"* ]]
    [[ "$refusal" == *'new --name'* ]]
}

@test "review refresh refuses a review ref moved away from recorded head_sha" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$repo" update-ref refs/base-review/pr/2621/stale-worktree "$(git -C "$repo" rev-parse master)"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'review head/ref is stale or mismatched'
}

@test "review refresh refuses missing metadata" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    rm "$metadata"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'metadata is missing'
}

@test "review refresh refuses invalid metadata" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    printf '{invalid json\n' > "$metadata"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'invalid metadata'
}

@test "review refresh refuses metadata for another repository or path" {
    local repo review_root worktree metadata old_head field
    prepare_review_refresh
    for field in repository worktree_path review_ref pull_request slug; do
        case "$field" in
            repository) jq '.repository = "other/repo"' "$TEST_TMPDIR/original-metadata.json" > "$metadata" ;;
            worktree_path) jq '.worktree_path += "-other"' "$TEST_TMPDIR/original-metadata.json" > "$metadata" ;;
            review_ref) jq '.review_ref += "-other"' "$TEST_TMPDIR/original-metadata.json" > "$metadata" ;;
            pull_request) jq '.pull_request = 2622' "$TEST_TMPDIR/original-metadata.json" > "$metadata" ;;
            slug) jq '.slug = "other"' "$TEST_TMPDIR/original-metadata.json" > "$metadata" ;;
        esac
        snapshot_review_refusal before-refusal
        watch_review_refresh_git
        run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
        assert_owned_refresh_refused 'metadata ownership/path mismatch'
    done
}

@test "review refresh refuses a root different from recorded ownership" {
    local repo review_root worktree metadata old_head other_root
    prepare_review_refresh
    other_root="$TEST_TMPDIR/other-review-root"
    mkdir "$other_root"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$other_root" --refresh
    assert_owned_refresh_refused 'metadata ownership/path mismatch'
    [ -z "$(find "$other_root" -mindepth 1)" ]
}

@test "review refresh refuses a branch-attached checkout" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$worktree" switch -c local-review >/dev/null 2>&1
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'worktree is branch-attached'
}

@test "review refresh retains changed and mismatched checkout artifacts" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$worktree" checkout --detach master >/dev/null 2>&1
    printf 'keep changed file\n' > "$worktree/local.txt"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'worktree is dirty'
}

@test "review refresh refuses when dirty inspection fails" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    snapshot_review_refusal before-refusal
    watch_review_refresh_git dirty
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'dirty inspection failed'
}

@test "review refresh refuses failed Git and metadata inspections" {
    local repo review_root worktree metadata old_head probe reason real_jq
    prepare_review_refresh
    for probe in head branch ref predicate-ref-exists; do
        case "$probe" in
            head) reason='HEAD inspection failed' ;;
            branch) reason='branch attachment inspection failed' ;;
            ref|predicate-ref-exists) reason='review ref inspection failed' ;;
        esac
        snapshot_review_refusal before-refusal
        watch_review_refresh_git "$probe"
        run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
        assert_owned_refresh_refused "$reason"
        if [[ "$probe" == predicate-ref-exists ]]; then
            [ "$(cat "$TEST_STATE_DIR/ref-exists-count")" = 2 ]
        fi
    done
    real_jq="$(command -v jq)"
    printf '#!/usr/bin/env bash\nif [[ "$1" == -r && "$3" == */base-review/worktrees/*.json ]]; then exit 74; fi\nexec %q "$@"\n' "$real_jq" > "$TEST_MOCKBIN/jq"
    chmod +x "$TEST_MOCKBIN/jq"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'metadata inspection failed'
}

@test "review refresh refuses a missing recorded ref" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$repo" update-ref -d refs/base-review/pr/2621/stale-worktree "$old_head"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'review head/ref is stale or mismatched'
    [[ "$output" == *'ref=<missing>,'* ]]
}

@test "review refresh stale diagnostics identify failed ref inspections" {
    local repo review_root worktree metadata old_head probe
    prepare_review_refresh
    printf 'local fix\n' > "$worktree/fix.txt"
    commit_all "$worktree" 'Local review fix'
    for probe in ref predicate-ref-exists; do
        snapshot_review_refusal before-refusal
        watch_review_refresh_git "$probe"
        run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
        assert_owned_refresh_refused 'review ref inspection failed'
        [[ "$output" == *'ref=<inspection failed>,'* ]]
    done
}

@test "review fetch reports ref inspection failure without claiming a refresh" {
    local repo review_root review_ref
    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    review_ref='refs/base-review/pr/2621/stale-worktree'
    write_review_gh_mock
    watch_review_refresh_git ref-exists
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Cannot inspect review ref '$review_ref' for '$review_root/pr-2621-stale-worktree'"* ]]
    [[ "$output" != *'Cannot refresh'* ]]
    [ ! -e "$BASE_REVIEW_TEST_OPERATION_LOG" ]
    ! git -C "$repo" show-ref --verify --quiet "$review_ref"
    [ -z "$(find "$review_root" -mindepth 1)" ]
}

@test "review refresh refuses a missing recorded checkout" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$repo" worktree remove "$worktree"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'worktree missing'
}

@test "review refresh refuses missing metadata with only a ref or checkout remaining" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    rm "$metadata"
    git -C "$repo" worktree remove "$worktree"
    snapshot_review_refusal before-refusal
    watch_review_refresh_git
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'metadata is missing'

    "$BASE_REVIEW_TEST_REAL_GIT" -C "$repo" worktree add --detach "$worktree" "$old_head" >/dev/null 2>&1
    git -C "$repo" update-ref -d refs/base-review/pr/2621/stale-worktree "$old_head"
    snapshot_review_refusal before-refusal
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    assert_owned_refresh_refused 'metadata is missing'
}

@test "review prune preserves ownership refusal messages and counters" {
    local repo review_root worktree metadata old_head
    prepare_review_refresh
    git -C "$worktree" switch -c local-review >/dev/null 2>&1
    run_review "$repo" prune --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   $worktree (refs/base-review/pr/2621/stale-worktree)  worktree is branch-attached; retained"* ]]
    [[ "$output" == *'0 skipped dirty, 0 skipped stale, 1 skipped orphaned/unowned, 0 failed.'* ]]
    git -C "$worktree" checkout --detach master >/dev/null 2>&1
    printf 'local work\n' > "$worktree/local.txt"
    run_review "$repo" prune --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   $worktree (refs/base-review/pr/2621/stale-worktree)  dirty worktree; retained"* ]]
    [[ "$output" == *'1 skipped dirty, 0 skipped stale, 0 skipped orphaned/unowned, 0 failed.'* ]]
    rm "$worktree/local.txt"
    run_review "$repo" prune --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   $worktree (refs/base-review/pr/2621/stale-worktree)  review head/ref is stale or mismatched; retained"* ]]
    [[ "$output" == *'0 skipped dirty, 1 skipped stale, 0 skipped orphaned/unowned, 0 failed.'* ]]
    git -C "$worktree" checkout --detach "$old_head" >/dev/null 2>&1
    jq '.repository = "other/repo"' "$TEST_TMPDIR/original-metadata.json" > "$metadata"
    run_review "$repo" prune --root "$review_root"
    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   $metadata  metadata ownership/path mismatch; retained"* ]]
    [[ "$output" == *'0 skipped dirty, 0 skipped stale, 1 skipped orphaned/unowned, 0 failed.'* ]]
}

@test "review refresh replaces the checkout with a moved PR head without extra artifacts" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    advance_review_head

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh

    [ "$status" -eq 0 ]
    [[ "$output" == *"CREATED $worktree"* ]]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    run git -C "$worktree" symbolic-ref --quiet HEAD
    [ "$status" -eq 1 ]
    jq -e --arg path "$worktree" '.head_sha == env.BASE_REVIEW_TEST_HEAD_SHA and .worktree_path == $path and .review_ref == "refs/base-review/pr/2621/stale-worktree" and .schema == 1' "$metadata" >/dev/null
    assert_review_refresh_artifacts "$BASE_REVIEW_TEST_HEAD_SHA"
}

@test "review refresh refuses dirty and invalid existing checkouts" {
    local repo review_root worktree metadata old_head

    prepare_review_refresh
    printf 'local change\n' > "$worktree/local.txt"

    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    [[ "$output" == *"worktree is dirty"* ]]
    [ "$(cat "$worktree/local.txt")" = 'local change' ]
    assert_review_refresh_unchanged

    rm "$worktree/.git"
    run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root" --refresh
    [ "$status" -eq 1 ]
    [[ "$output" == *"path is not a valid Git worktree"* ]]
    [ -d "$worktree" ]
    [ ! -e "$worktree/.git" ]
    cmp "$TEST_TMPDIR/original-metadata.json" "$metadata"
    run git -C "$repo" show-ref --verify --hash refs/base-review/pr/2621/stale-worktree
    [ "$status" -eq 0 ]
    [ "$output" = "$old_head" ]
}

@test "review fetch removes the fetched ref when the API head SHA is stale" {
    local repo review_root

    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    mkdir -p "$TEST_TMPDIR/review-worktrees"
    review_root="$(cd "$TEST_TMPDIR/review-worktrees" && pwd -P)"
    write_review_gh_mock

    BASE_REVIEW_TEST_STATE=mismatch run_review "$repo" fetch 2621 --name stale-worktree --repo basefoundry/base --root "$review_root"
    [ "$status" -eq 1 ]
    [[ "$output" == *"did not match the GitHub head SHA"* ]]
    [ ! -e "$review_root/pr-2621-stale-worktree" ]
    ! git -C "$repo" show-ref --verify --quiet refs/base-review/pr/2621/stale-worktree
}

@test "review fetch validates names and exposes command-scoped help" {
    run_basectl gh review fetch --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh review fetch <number> --name <slug> [options]"* ]]

    run_basectl gh review fetch 2621 --name Bad_Name
    [ "$status" -eq 2 ]
    [[ "$output" == *"Review name must be lower-case kebab-case."* ]]

    run_basectl gh review fetch 2621 --name ../escape
    [ "$status" -eq 2 ]
    [[ "$output" == *"Review name must be lower-case kebab-case."* ]]
}

@test "review prune rejects conflicting execution flags" {
    run_basectl gh review prune --dry-run --yes

    [ "$status" -eq 2 ]
    [[ "$output" == *"Options '--dry-run' and '--yes' cannot be used together"* ]]
}

prepare_config_change() {
    create_review_repo
    repo="$BASE_REVIEW_TEST_REPO"
    write_review_gh_mock
    git -C "$repo" switch review-source
}

publish_config_change() {
    commit_all "$repo" "Change review files"
    BASE_REVIEW_TEST_HEAD_SHA="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" push origin HEAD:refs/pull/2621/head
    git -C "$repo" switch master
}

fetch_config_change() {
    BASE_REVIEW_TEST_SPLIT=yes run_review "$repo" fetch 2621 --name agent-check "$@"
    [ "$status" -eq 0 ]
    [ "$output" = "HEAD is now at $(git -C "$repo" log -1 --format='%h %s' "$BASE_REVIEW_TEST_HEAD_SHA")
CREATED $(cd "$TEST_TMPDIR" && pwd -P)/review-repo-review-worktrees/pr-2621-agent-check
  PR:    #2621 (open)
  Ref:   refs/base-review/pr/2621/agent-check
  Head:  $BASE_REVIEW_TEST_HEAD_SHA
  State: detached
" ]
}

assert_review_precautions() {
    [[ "$stderr" == *"do not grant workspace trust"* ]]
    [[ "$stderr" == *"do not start any agent session"* ]]
    [[ "$stderr" == *"above the checkout"*README.md* ]]
    [[ "$stderr" == *"all review files"*'git show <head-oid>:<path>'*"without filters"* ]]
    [[ "$stderr" == *"base branch"*'docs/github-workflow.md#review-worktrees'* ]]
}

@test "agent configuration warnings on create and refresh use verified PR-side changes" {
    prepare_config_change
    mkdir -p "$repo/sub/.claude"
    touch "$repo/AGENTS.md" "$repo/sub/CLAUDE.md" "$repo/sub/.claude/settings.json" "$repo/.mcp.json"
    publish_config_change
    touch "$repo/CLAUDE.local.md"
    commit_all "$repo" "Base only"
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$repo" rev-parse HEAD)"
    for option in '' --refresh; do
        fetch_config_change ${option:+"$option"}
        assert_review_precautions
        [[ "$stderr" == *"pull request"* ]]
        [[ "$stderr" == *"A AGENTS.md"* && "$stderr" == *"A sub/CLAUDE.md"* ]]
        [[ "$stderr" == *"A sub/.claude/settings.json"* && "$stderr" == *"A .mcp.json"* ]]
        [[ "$stderr" != *CLAUDE.local.md* ]]
    done
}

@test "agent configuration shows both rename paths, deletions and escaped controls" {
    prepare_config_change
    mkdir "$repo/.claude"
    echo inside > "$repo/.claude/out"
    echo outside > "$repo/in"
    echo old > "$repo/AGENTS.override.md"
    echo edit > "$repo/CLAUDE.local.md"
    commit_all "$repo" "Before"
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" mv .claude/out ordinary
    git -C "$repo" mv in .claude/in
    git -C "$repo" rm AGENTS.override.md
    echo after >> "$repo/CLAUDE.local.md"
    touch "$repo/.claude/"$'spaces and\ncontrol\033'
    publish_config_change
    fetch_config_change
    [[ "$stderr" == *"R .claude/out -> ordinary"* && "$stderr" == *"R in -> .claude/in"* ]]
    [[ "$stderr" == *"D AGENTS.override.md"* && "$stderr" == *"M CLAUDE.local.md"* ]]
    [[ "$stderr" == *'spaces and\ncontrol\E'* || "$stderr" == *'spaces and\ncontrol\033'* ]]
    [[ "$stderr" != *$'\033'* ]]
}

@test "agent configuration excludes nested skills and unrelated files with unchanged stdout" {
    prepare_config_change
    mkdir "$repo/sub"
    touch "$repo/sub/skills.md" "$repo/not-AGENTS.md"
    publish_config_change
    fetch_config_change
    [[ "$stderr" != *"agent configuration"* ]]
    git -C "$repo" switch review-source
    mkdir -p "$repo/sub/.github/"{instructions,prompts} "$repo/.codex"
    touch "$repo/skills.md" "$repo/sub/.github/copilot-instructions.md" "$repo/.codex/config.toml" \
        "$repo/sub/.github/instructions/file" "$repo/sub/.github/prompts/file"
    publish_config_change
    fetch_config_change --refresh
    [[ "$stderr" == *"A skills.md"* && "$stderr" != *"sub/skills.md"* ]]
    [[ "$stderr" == *"A sub/.github/copilot-instructions.md"* && "$stderr" == *"A .codex/config.toml"* ]]
    [[ "$stderr" == *"A sub/.github/instructions/file"* && "$stderr" == *"A sub/.github/prompts/file"* ]]
}

@test "agent configuration caps matches and reports exact remaining count" {
    prepare_config_change
    mkdir "$repo/.codex"
    touch "$repo/.codex/"{01..23}
    publish_config_change
    fetch_config_change
    [[ "$stderr" == *"A .codex/01"*'A .codex/20'*'3 more'* ]]
    [[ "$stderr" != *".codex/21"* ]]
}

@test "agent configuration gives precautions for missing, malformed and unavailable bases" {
    prepare_config_change
    git -C "$repo" switch master
    unset BASE_REVIEW_TEST_BASE_SHA
    fetch_config_change
    [[ "$stderr" == *"agent configuration was not checked"*missing* ]]
    assert_review_precautions
    export BASE_REVIEW_TEST_BASE_SHA=bad
    fetch_config_change --refresh
    [[ "$stderr" == *"agent configuration was not checked"*malformed* ]]
    assert_review_precautions
    BASE_REVIEW_TEST_BASE_SHA=1111111111111111111111111111111111111111
    fetch_config_change --refresh
    [[ "$stderr" == *"agent configuration was not checked"*fetch* ]]
    assert_review_precautions
}

@test "agent configuration warns when histories are unrelated or file data is truncated" {
    prepare_config_change
    git -C "$repo" switch master
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$repo" commit-tree -m unrelated HEAD^{tree})"
    fetch_config_change
    [[ "$stderr" == *"agent configuration was not checked"*"merge base"* ]]
    assert_review_precautions
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$repo" rev-parse HEAD)"
    export BASE_REVIEW_TEST_REAL_GIT="$(command -v git)"
    cat > "$TEST_MOCKBIN/git" <<'GIT'
#!/usr/bin/env bash
if [[ "$1" == diff && "$*" == *--name-status* ]]; then
    printf 'R100\0AGENTS.md\0'
    exit 0
fi
exec "$BASE_REVIEW_TEST_REAL_GIT" "$@"
GIT
    chmod +x "$TEST_MOCKBIN/git"
    fetch_config_change --refresh
    [[ "$stderr" == *"agent configuration was not checked"*"incomplete"* ]]
    assert_review_precautions
}

@test "agent configuration fetches a missing base without replacing FETCH_HEAD and rejects a trailing newline" {
    local remote tree
    prepare_config_change
    touch "$repo/AGENTS.md"
    publish_config_change
    remote="$TEST_TMPDIR/review-remote.git"
    tree="$(git -C "$remote" rev-parse master^{tree})"
    BASE_REVIEW_TEST_BASE_SHA="$(git -C "$remote" -c user.name=test -c user.email=test@example.org \
        commit-tree -m base-only -p master "$tree")"
    git -C "$remote" update-ref refs/heads/master "$BASE_REVIEW_TEST_BASE_SHA"
    fetch_config_change
    [[ "$stderr" == *"A AGENTS.md"* ]]
    [ "$(git -C "$repo" rev-parse FETCH_HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    BASE_REVIEW_TEST_BASE_SHA+=$'\n'
    fetch_config_change --refresh
    [[ "$stderr" == *"agent configuration was not checked"*malformed* ]]
}

@test "test_refresh_invalidates_revision_approval after gh review fetch --refresh" {
    local repo review_root="" worktree="" metadata old_head revision_fixture=true pythonpath
    local python="${BASE_INTEGRATION_PYTHON:-$HOME/.base.d/base/.venv/bin/python}"
    [[ -x "$python" ]] || python="$(command -v python3)"
    pythonpath="$(base_cli_test_pythonpath)"
    prepare_review_refresh
    local check='
import sys
from pathlib import Path
from base_setup.manifest_trust import ManifestCommandTrustStore, compute_trust_identity_for_manifest
identity = compute_trust_identity_for_manifest(Path(sys.argv[1]) / "base_manifest.yaml")
store = ManifestCommandTrustStore(home=Path(sys.argv[2]))
if sys.argv[3] == "allowed":
    store.allow(identity, base_version="fixture")
assert store.status(identity).reason == sys.argv[3], store.status(identity).reason
'
    PYTHONPATH="$pythonpath" "$python" -c "$check" "$worktree" "$TEST_HOME" allowed
    advance_review_head
    run_review "$repo" fetch 2621 --name stale-worktree --refresh --root "$review_root"
    [ "$status" -eq 0 ]
    [ "$(git -C "$worktree" rev-parse HEAD)" = "$BASE_REVIEW_TEST_HEAD_SHA" ]
    PYTHONPATH="$pythonpath" "$python" -c "$check" "$worktree" "$TEST_HOME" head_changed
}

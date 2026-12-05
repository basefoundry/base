#!/usr/bin/env bats

load ./basectl_helpers.bash

# Disposable origins use filesystem URLs; gh's repository context is explicit.
export GH_REPO=basefoundry/base

prune_mock_pr() {
    local repo="$1" branch="$2" number="$3" state="$4"
    local head_repo="${5-basefoundry/base}" head_oid merge_oid="" fixture
    fixture="$TEST_STATE_DIR/prs.json"
    head_oid="$(git -C "$repo" rev-parse --verify "refs/heads/$branch" 2>/dev/null ||
        git -C "$repo" rev-parse --verify "refs/remotes/origin/$branch")"
    if [[ "$state" == merged ]]; then
        git -C "$repo" merge --squash "$head_oid" >/dev/null
        git -C "$repo" commit -qm "Squash fixture PR #$number"
        merge_oid="$(git -C "$repo" rev-parse HEAD)"
    fi
    [[ -f "$fixture" ]] || printf '[]\n' > "$fixture"
    jq --arg branch "$branch" --arg head "$head_oid" --arg repo "$head_repo" \
        --arg merge "$merge_oid" --arg state "$state" --argjson number "$number" '
        . + [{number: $number, state: (if $state == "open" then "open" else "closed" end),
            closed_at: (if $state == "open" then null else "2026-08-08T20:44:31Z" end),
            merged_at: (if $state == "merged" then "2026-08-09T20:44:31Z" else null end),
            head: {ref: $branch, sha: $head, repo: {full_name: $repo}},
            base: {ref: "master"}, merge_commit_sha: (if $merge == "" then null else $merge end)}]
    ' "$fixture" > "$fixture.new"
    mv "$fixture.new" "$fixture"
    export BASE_TEST_PRUNE_PRS="$fixture"
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == api && "$2" == 'repos/{owner}/{repo}/pulls' ]]; then
    [[ -z "${MOCK_GH_CALLS:-}" ]] || printf x >> "$MOCK_GH_CALLS"
    [[ -z "${BASE_TEST_PRUNE_CALLS:-}" ]] || printf x >> "$BASE_TEST_PRUNE_CALLS"
    while (($#)); do
        if [[ "$1" == --jq ]]; then
            exec jq -r "$2" "${BASE_TEST_PRUNE_PRS:?}"
        fi
        shift
    done
fi
printf 'unexpected gh args\n' >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

prune_safety_repo() {
    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    wt_path="$TEST_TMPDIR/feature-worktree"
    create_tracked_repo_with_upstream "$repo" "$remote" base.txt base
    git -C "$repo" switch -qc feature
    printf 'first\n' > "$repo/first.txt"
    commit_all "$repo" first
    behind_oid="$(git -C "$repo" rev-parse HEAD)"
    printf 'second\n' > "$repo/second.txt"
    commit_all "$repo" second
    head_oid="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" push -qu origin feature
    git -C "$repo" switch -q master
    prune_mock_pr "$repo" feature 1 "${1:-merged}"
    merge_oid="$(git -C "$repo" rev-parse HEAD)"
}

prune_run() {
    run env -u GH_TOKEN -u GITHUB_TOKEN HOME="$TEST_HOME" \
        GH_CONFIG_DIR="$TEST_STATE_DIR/ghcfg" BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_STATE_DIR/cache" PATH="$TEST_MOCKBIN:$PATH" \
        bash -c 'cd "$1"; shift; exec "$BASE_HOME/bin/basectl" gh "$@"' bash "$repo" "$@"
}

prune_add_extra() {
    git -C "$repo" switch -q feature
    printf 'later\n' > "$repo/later.txt"
    commit_all "$repo" later
    extra_oid="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q master
}

prune_install_git_barrier() {
    BASE_TEST_REAL_GIT="$(command -v git)" || return 1
    export BASE_TEST_REAL_GIT
    export BASE_TEST_PRUNE_BARRIER_STATE="$TEST_STATE_DIR/barrier"
    export BASE_TEST_PRUNE_REPO="$repo" BASE_TEST_PRUNE_WORKTREE="$wt_path"
    export BASE_TEST_PRUNE_NEW_TIP
    BASE_TEST_PRUNE_NEW_TIP="$(printf 'race commit\n' |
        git -C "$repo" commit-tree "$(git -C "$repo" rev-parse "$head_oid^{tree}")" -p "$head_oid")"
    cat > "$TEST_MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
args=("$@")
[[ "$1" != -C ]] || shift 2
case "${BASE_TEST_PRUNE_BARRIER:-}:$1:$2" in
    ancestry-error:merge-base:--is-ancestor) exit 128 ;;
    unsupported:merge-tree:--write-tree) exit 129 ;;
    missing-default:rev-parse:refs/heads/master\^\{commit\}) exit 128 ;;
    missing-tip:rev-parse:refs/heads/feature\^\{commit\}) exit 128 ;;
    local:update-ref:-d)
        if [[ "$3" == refs/heads/feature ]]; then
            "$BASE_TEST_REAL_GIT" update-ref "$3" "$BASE_TEST_PRUNE_NEW_TIP"
        fi
        ;;
    before-remove:status:--porcelain=v1)
        "$BASE_TEST_REAL_GIT" -C "$BASE_TEST_PRUNE_REPO" update-ref refs/heads/feature "$BASE_TEST_PRUNE_NEW_TIP"
        ;;
    after-remove:worktree:remove)
        "$BASE_TEST_REAL_GIT" "${args[@]}" || exit $?
        "$BASE_TEST_REAL_GIT" update-ref refs/heads/feature "$BASE_TEST_PRUNE_NEW_TIP"
        exit $?
        ;;
    remote:push:--force-with-lease=*)
        "$BASE_TEST_REAL_GIT" -C "$BASE_TEST_PRUNE_OTHER" push -q origin "$BASE_TEST_PRUNE_NEW_TIP:refs/heads/feature" || exit $?
        ;;
    attach:worktree:list)
        if [[ -f "$BASE_TEST_PRUNE_BARRIER_STATE" ]]; then
            "$BASE_TEST_REAL_GIT" worktree add -q "$BASE_TEST_PRUNE_WORKTREE" feature || exit $?
        fi
        touch "$BASE_TEST_PRUNE_BARRIER_STATE"
        ;;
esac
exec "$BASE_TEST_REAL_GIT" "${args[@]}"
EOF
    chmod +x "$TEST_MOCKBIN/git"
}

@test "prune retains post-merge worktree commits before removing the worktree" {
    prune_safety_repo
    prune_add_extra
    git -C "$repo" worktree add -q "$wt_path" feature
    for mode in --dry-run --yes; do
        prune_run worktree prune "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"current tip is not covered"* ]]
        [ -d "$wt_path" ]
        [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
    done
}

@test "prune retains post-merge standalone local commits" {
    prune_safety_repo
    prune_add_extra
    for mode in --dry-run --yes; do
        prune_run branch prune "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"current tip is not covered"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
    done
}

@test "prune retains the live remote tip when origin tracking is stale" {
    prune_safety_repo
    git clone -q "$remote" "$TEST_TMPDIR/other"
    git -C "$TEST_TMPDIR/other" config user.name Fixture
    git -C "$TEST_TMPDIR/other" config user.email fixture@example.invalid
    git -C "$TEST_TMPDIR/other" switch -q feature
    printf 'remote later\n' > "$TEST_TMPDIR/other/later.txt"
    commit_all "$TEST_TMPDIR/other" later
    extra_oid="$(git -C "$TEST_TMPDIR/other" rev-parse HEAD)"
    git -C "$TEST_TMPDIR/other" push -q origin feature
    git -C "$repo" branch -qD feature
    [ "$(git -C "$repo" rev-parse origin/feature)" = "$head_oid" ]
    for mode in --dry-run --yes; do
        prune_run branch prune --remote "$mode"
        [ "$status" -eq 1 ]
        [[ "$output" == *"verification unavailable"* ]]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$extra_oid"* ]]
    done
    git -C "$repo" fetch -q --no-write-fetch-head origin "$extra_oid"
    prune_run branch prune --remote --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"current tip is not covered"* ]]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$extra_oid"* ]]
}

@test "prune classifies reused names by covering PR evidence" {
    prune_safety_repo
    git -C "$repo" branch -qD feature
    git -C "$repo" switch -qc feature master
    printf 'reused\n' > "$repo/reused.txt"
    commit_all "$repo" reused
    extra_oid="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q master
    prune_mock_pr "$repo" feature 2 closed
    for order in original reversed; do
        if [[ "$order" == reversed ]]; then
            jq 'reverse' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
            mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
        fi
        for mode in --dry-run --yes; do
            prune_run branch prune "$mode"
            [ "$status" -eq 0 ]
            [[ "$output" == *"closed GitHub PR #2"* ]]
            [[ "$output" == *"older merged PR #1 does not cover current tip"* ]]
            [[ "$output" == *"Classification: 1 closed-unmerged review"* ]]
            [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
        done
    done
    prune_run branch prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    run ! git -C "$repo" show-ref --verify --quiet refs/heads/feature
}

@test "prune rejects fork and null head repository authority" {
    prune_safety_repo
    for identity in fork null; do
        jq --arg identity "$identity" '.[] |= (.head.repo =
            (if $identity == "fork" then {full_name:"someone-else/base"} else null end))' \
            "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
        mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
        for mode in --dry-run --yes; do
            prune_run branch prune --remote "$mode"
            [ "$status" -eq 0 ]
            [[ "$output" == *"head repository"*"no eligible same-repository PR"* ]]
            git -C "$repo" show-ref --verify --quiet refs/heads/feature
            git -C "$repo" ls-remote --exit-code origin refs/heads/feature
        done
        git -C "$repo" worktree add -q "$wt_path" feature
        prune_run worktree prune --yes
        [ "$status" -eq 0 ]
        [ -d "$wt_path" ]
        git -C "$repo" worktree remove "$wt_path"
    done
}

@test "prune retains commits beyond the closed PR head with closed-unmerged" {
    prune_safety_repo closed
    prune_add_extra
    git -C "$repo" push -q origin feature
    for mode in --dry-run --yes; do
        prune_run branch prune --remote --closed-unmerged "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"current tip is not covered by closed PR #1 head"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$extra_oid"* ]]
    done
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ -d "$wt_path" ]
}

@test "prune corroborates a reported merged head against the merge result" {
    prune_safety_repo
    prune_add_extra
    jq --arg sha "$extra_oid" '.[0].head.sha = $sha' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"reported PR head is not covered by its merge result"* ]]
    [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
}

@test "prune deletes exact and behind corroborated squash heads" {
    prune_safety_repo
    for tip in "$head_oid" "$behind_oid"; do
        git -C "$repo" update-ref refs/heads/feature "$tip"
        prune_run branch prune --yes
        [ "$status" -eq 0 ]
        [[ "$output" == *"DELETE feature"* ]]
        run ! git -C "$repo" show-ref --verify --quiet refs/heads/feature
    done
}

@test "prune distinguishes missing objects and verification errors from noncoverage" {
    prune_safety_repo
    cp "$BASE_TEST_PRUNE_PRS" "$TEST_STATE_DIR/original.json"
    for field in head merge; do
        jq --arg field "$field" '
            if $field == "head" then .[0].head.sha = "1111111111111111111111111111111111111111"
            else .[0].merge_commit_sha = "1111111111111111111111111111111111111111" end' \
            "$TEST_STATE_DIR/original.json" > "$BASE_TEST_PRUNE_PRS"
        prune_run branch prune --yes
        [ "$status" -eq 1 ]
        [[ "$output" == *"verification unavailable"*"1 failed."* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
    done
    cp "$TEST_STATE_DIR/original.json" "$BASE_TEST_PRUNE_PRS"
    prune_install_git_barrier
    for barrier in ancestry-error unsupported missing-default missing-tip; do
        export BASE_TEST_PRUNE_BARRIER="$barrier"
        prune_run branch prune --yes
        [ "$status" -eq 1 ]
        [[ "$output" == *"verification unavailable"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
    done
}

@test "prune conditionally deletes local refs and cleans branch configuration" {
    prune_safety_repo
    git -C "$repo" config branch.feature.description fixture
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    run ! git -C "$repo" show-ref --verify --quiet refs/heads/feature
    run ! git -C "$repo" config --get-regexp '^branch\.feature\.'
}

@test "prune retains a local ref changed at compare-and-delete" {
    prune_safety_repo
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=local
    prune_run branch prune --yes
    [ "$status" -eq 1 ]
    [ "$(git -C "$repo" rev-parse feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
    [ "$(git -C "$repo" config branch.feature.remote)" = origin ]
}

@test "prune rejects a remote tip changed before leased deletion" {
    prune_safety_repo
    prune_install_git_barrier
    export BASE_TEST_PRUNE_OTHER="$TEST_TMPDIR/other"
    git clone -q "$remote" "$BASE_TEST_PRUNE_OTHER"
    git -C "$BASE_TEST_PRUNE_OTHER" fetch -q "$repo" "$BASE_TEST_PRUNE_NEW_TIP"
    export BASE_TEST_PRUNE_BARRIER=remote
    prune_run branch prune --remote --yes
    [ "$status" -eq 1 ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$BASE_TEST_PRUNE_NEW_TIP"* ]]
}

@test "prune rechecks coverage before worktree removal" {
    prune_safety_repo
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=before-remove
    prune_run worktree prune --yes
    [ "$status" -eq 1 ]
    [ -d "$wt_path" ]
    [ "$(git -C "$repo" rev-parse feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
}

@test "prune reports a retained changed branch after worktree removal" {
    prune_safety_repo
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=after-remove
    prune_run worktree prune --yes
    [ "$status" -eq 1 ]
    [ ! -d "$wt_path" ]
    [ "$(git -C "$repo" rev-parse feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
    [[ "$output" == *"SKIP-BRANCH feature"* ]]
}

@test "prune preserves branches attached to other worktrees" {
    prune_safety_repo
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=attach
    prune_run branch prune --yes
    [ "$status" -eq 1 ]
    [ -d "$wt_path" ]
    [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
}

@test "prune shares one paginated REST projection across candidate paths" {
    prune_safety_repo
    export BASE_TEST_PRUNE_CALLS="$TEST_STATE_DIR/calls"
    prune_run branch prune --remote
    [ "$status" -eq 0 ]
    [ "$(wc -c < "$BASE_TEST_PRUNE_CALLS")" -eq 1 ]
    [[ "$output" == *"[DRY-RUN] DELETE feature  merged GitHub PR"* ]]
    [[ "$output" == *"[DRY-RUN] DELETE-REMOTE origin/feature  merged GitHub PR"* ]]
}

@test "prune preserves ordinary default ancestry cleanup without merge-tree" {
    prune_safety_repo
    git -C "$repo" branch -qD feature
    git -C "$repo" branch ancestry master
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=unsupported
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"DELETE ancestry"* ]]
    run ! git -C "$repo" show-ref --verify --quiet refs/heads/ancestry
}

@test "prune rejects malformed and missing REST evidence" {
    prune_safety_repo
    cp "$BASE_TEST_PRUNE_PRS" "$TEST_STATE_DIR/prs-original.json"
    for defect in head state json; do
        case "$defect" in
            head) jq '.[0] |= del(.head.sha)' "$TEST_STATE_DIR/prs-original.json" > "$BASE_TEST_PRUNE_PRS" ;;
            state) jq '.[0].state = "unknown"' "$TEST_STATE_DIR/prs-original.json" > "$BASE_TEST_PRUNE_PRS" ;;
            json) printf '{' > "$BASE_TEST_PRUNE_PRS" ;;
        esac
        prune_run branch prune --remote --yes
        [ "$status" -eq 1 ]
        [[ "$output" == *"verification unavailable"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    done
}

@test "prune requires a merged result in default history and retains conflicts" {
    prune_safety_repo
    local unrelated
    unrelated="$(printf 'unrelated\n' | git -C "$repo" commit-tree "$(git -C "$repo" rev-parse "$head_oid^{tree}")")"
    jq --arg sha "$unrelated" '.[0].merge_commit_sha = $sha' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"merge result is not in default-branch history"* ]]
    git -C "$repo" switch -q feature
    printf 'rewritten\n' > "$repo/first.txt"
    commit_all "$repo" rewrite
    extra_oid="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q master
    jq --arg head "$extra_oid" --arg merge "$merge_oid" \
        '.[0] |= (.head.sha = $head | .merge_commit_sha = $merge)' \
        "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"reported PR head is not covered by its merge result"* ]]
    [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
}

@test "prune closed-unmerged accepts equal and behind heads for each candidate path" {
    prune_safety_repo closed
    for tip in "$head_oid" "$behind_oid"; do
        git -C "$repo" update-ref refs/heads/feature "$tip"
        prune_run branch prune --closed-unmerged --yes
        [ "$status" -eq 0 ]
        run ! git -C "$repo" show-ref --verify --quiet refs/heads/feature
    done
    git -C "$repo" branch feature "$head_oid"
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ ! -d "$wt_path" ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    prune_run branch prune --remote --closed-unmerged --yes
    [ "$status" -eq 0 ]
    run ! git -C "$repo" ls-remote --exit-code origin refs/heads/feature
}

@test "prune retains relevant open PRs across candidate paths and closed opt-in" {
    prune_safety_repo
    prune_mock_pr "$repo" feature 2 open
    for mode in --dry-run --yes; do
        prune_run branch prune --remote --closed-unmerged "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"open GitHub PR #2"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    done
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"open GitHub PR #2"* ]]
    [ -d "$wt_path" ]
}

@test "prune refuses inconsistent closed-head observations" {
    prune_safety_repo closed
    jq --arg head "$behind_oid" '. + [.[0] | .head.sha = $head]' \
        "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    prune_run branch prune --remote --closed-unmerged --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"verification unavailable"* ]]
    [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
}

@test "prune resolves default and candidate branches independently of same-named tags" {
    prune_safety_repo
    prune_add_extra
    git -C "$repo" push -q origin feature
    git -C "$repo" tag master "$extra_oid"
    for mode in --dry-run --yes; do
        prune_run branch prune --remote "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"SKIP   master  current/default branch protected"* ]]
        [[ "$output" == *"current tip is not covered"* ]]
        [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$extra_oid" ]
        [ "$(git -C "$repo" rev-parse refs/heads/master)" = "$merge_oid" ]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$extra_oid"* ]]
    done
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --yes
    [ "$status" -eq 0 ]
    [ -d "$wt_path" ]
    [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$extra_oid" ]
}

@test "basectl gh branch and worktree primitives delegate to reusable gh helpers" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_git_worktree_path_for_branch() {
                printf "%s\n" "/tmp/shared-worktree"
            }
            base_git_branch_upstream() {
                printf "%s\n" "origin/feature"
            }
            base_git_branch_merged_to_ref() {
                [[ "$2" == "feature" && "$3" == "main" ]]
            }
            git() {
                if [[ "$*" == "ls-remote --heads origin" ]]; then
                    printf "%s\\t%s\\n" 1111111111111111111111111111111111111111 refs/heads/main
                    printf "%s\\t%s\\n" 2222222222222222222222222222222222222222 refs/heads/feature
                else
                    return 99
                fi
            }
            base_git_list_worktree_branches() {
                printf "%s\t%s\n" "/tmp/shared-worktree" "feature"
            }
            remote_branches="$(base_gh_list_remote_branches)"
            printf "worktree=%s\n" "$(base_gh_worktree_path_for_branch feature)"
            printf "upstream=%s\n" "$(base_gh_branch_upstream feature)"
            base_gh_branch_merged_to_ref feature main
            printf "merged=$?\n"
            printf "remote=%s\n" "${remote_branches//$'\''\n'\''/,}"
            printf "worktrees=%s\n" "$(base_gh_list_worktree_branches)"
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"worktree=/tmp/shared-worktree"* ]]
    [[ "$output" == *"upstream=origin/feature"* ]]
    [[ "$output" == *"merged=0"* ]]
    [[ "$output" == *$'remote=1111111111111111111111111111111111111111\tmain,2222222222222222222222222222222222222222\tfeature'* ]]
    [[ "$output" == *$'worktrees=/tmp/shared-worktree\tfeature'* ]]
}

@test "basectl gh branch prints area help" {
    run_basectl gh branch --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh branch stale [--days <days>]"* ]]
    [[ "$output" == *"basectl gh branch prune [--dry-run] [--yes] [--remote]"* ]]
    [[ "$output" == *"Runs in dry-run mode by default. Pass --yes to apply changes."* ]]
    [[ "$output" == *"stale: --days <days>, --format <text|json>"* ]]
    [[ "$output" == *"prune: --dry-run, --yes, --remote"* ]]
    [[ "$output" == *"-h, --help     Show this help text."* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
    [[ "$output" != *"basectl gh worktree prune"* ]]
}

@test "basectl gh worktree prints area help" {
    run_basectl gh worktree --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh worktree prune [--dry-run] [--yes]"* ]]
    [[ "$output" == *"Prune safe merged worktrees and explicitly selected closed-unmerged worktrees."* ]]
    [[ "$output" == *"Runs in dry-run mode by default. Pass --yes to apply changes."* ]]
    [[ "$output" == *"--dry-run          Preview worktrees that would be removed (default)."* ]]
    [[ "$output" == *"-h, --help         Show this help text."* ]]
    [[ "$output" != *"basectl gh branch prune"* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
}

@test "basectl gh worktree prune explains that remote cleanup belongs to branch prune" {
    run_basectl gh worktree prune --remote

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--remote' is only supported by 'basectl gh branch prune'."* ]]
    [[ "$output" == *"Run 'basectl gh branch prune --remote' for remote branch cleanup."* ]]
}

@test "basectl gh branch usage errors return status 2" {
    run_basectl gh branch stale --days never

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: --days must be a positive integer."* ]]
}

@test "basectl gh branch stale preserves duplicate values through the shared parser" {
    local repo="$TEST_TMPDIR/repo"

    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"

    cd "$repo"
    run_basectl gh branch stale \
        --days 999999 --days 000 --format text --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"status":"warn"'* ]]
    [[ "$output" == *'"days":0'* ]]
}

@test "basectl gh branch stale preserves rejection of equals-form options" {
    run_basectl gh branch stale --days=0

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--days' uses unsupported equals syntax."* ]]

    run_basectl gh branch stale --format=json

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--format' uses unsupported equals syntax."* ]]
}

@test "basectl gh prune rejects conflicting execution flags in either order" {
    local args command_args

    for args in \
        "branch prune --dry-run --yes" \
        "branch prune --yes --dry-run" \
        "worktree prune --dry-run --yes" \
        "worktree prune --yes --dry-run"; do
        read -r -a command_args <<<"$args"
        run_basectl gh "${command_args[@]}"

        [ "$status" -eq 2 ]
        [[ "$output" == *"Options '--dry-run' and '--yes' cannot be used together"* ]]
    done
}

@test "basectl gh branch cleanup returns merge source without module global" {
    local repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'base\n' > "$repo/base.txt"
    commit_all "$repo" base
    git -C "$repo" branch feature
    cd "$repo"
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            BASE_GH_BRANCH_MERGE_SOURCE=preexisting
            merge_source=unset
            base_gh_branch_cleanup_merged feature master merge_source || exit $?
            printf "merge_source=%s\n" "$merge_source"
            printf "global=%s\n" "${BASE_GH_BRANCH_MERGE_SOURCE:-unset}"
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"merge_source=git"* ]]
    [[ "$output" == *"global=preexisting"* ]]
}

@test "basectl gh branch prune keeps failure status when 256 verifications fail" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            git() {
                local index
                case "$1 $2" in
                    "branch --show-current")
                        printf "master\n"
                        ;;
                    "branch --format=%(refname)")
                        for ((index = 1; index <= 256; index++)); do
                            printf "unverified-%s\n" "$index"
                        done
                        ;;
                    *)
                        return 99
                        ;;
                esac
            }
            base_gh_branch_cleanup_merged() { return 2; }
            base_gh_branch_prune_local 1 master >/dev/null
        '

    [ "$status" -eq 1 ]
}

@test "basectl gh branch prune falls back to main when default branch is unknown" {
    local repo

    repo="$TEST_TMPDIR/repo"
    git init "$repo" >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Branch prune preview for default branch main."* ]]
}

@test "basectl gh branch prune defaults to dry-run" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Branch prune preview for default branch master."* ]]
    [[ "$output" == *"Local branches"* ]]
    [[ "$output" == *"[DRY-RUN] DELETE merged-work"* ]]
    [[ "$output" == *"SKIP   master  current/default branch protected"* ]]
    [[ "$output" == *"Summary: 1 would delete, 1 skipped current/default, 0 skipped worktree, 0 skipped upstream, 0 failed."* ]]
    [[ "$output" == *"Run with --yes to apply these changes."* ]]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh branch prune applies only with yes" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"DELETE merged-work"* ]]
    [[ "$output" == *"Summary: 1 deleted, 1 skipped current/default, 0 skipped worktree, 0 skipped upstream, 0 failed."* ]]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh branch prune reports worktree-attached branches as skipped" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/merged-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work
    git -C "$repo" worktree add "$worktree" merged-work >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   merged-work  attached to worktree "*"/merged-worktree"* ]]
    [[ "$output" == *'Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.'* ]]
    [[ "$output" == *"Summary: 0 deleted, 1 skipped current/default, 1 skipped worktree, 0 skipped upstream, 0 failed."* ]]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh branch prune reports branches not fully merged to upstream as skipped" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c merged-work >/dev/null
    git -C "$repo" push -u origin merged-work >/dev/null 2>&1
    printf 'topic change\n' >> "$repo/README.md"
    commit_all "$repo" "Topic change"
    git -C "$repo" switch master >/dev/null
    git -C "$repo" merge --ff-only merged-work >/dev/null

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   merged-work  not fully merged to upstream origin/merged-work"* ]]
    [[ "$output" == *"Summary: 0 deleted, 1 skipped current/default, 0 skipped worktree, 1 skipped upstream, 0 failed."* ]]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh branch prune reports ordinary unmerged local branches" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c unmerged-work >/dev/null
    printf 'topic change\n' >> "$repo/README.md"
    commit_all "$repo" "Topic change"
    git -C "$repo" push -u origin unmerged-work >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    while (($#)); do
        if [[ "$1" == --jq ]]; then
            printf '[]\n' | jq -r "$2"
            exit $?
        fi
        shift
    done
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   unmerged-work  no GitHub PR found; branch retained"* ]]
    [[ "$output" == *"SKIP   origin/unmerged-work  no GitHub PR found; branch retained"* ]]
    [[ "$output" == *"Summary: 0 deleted remotely, 1 skipped current/default, 0 skipped worktree, 1 skipped unmerged, 0 failed."* ]]
    [[ "$output" == *"Classification: 0 closed-unmerged review, 0 open PR, 1 no PR."* ]]
    git -C "$repo" show-ref --verify --quiet refs/heads/unmerged-work
    git -C "$repo" ls-remote --exit-code --heads origin unmerged-work >/dev/null
}

@test "basectl gh branch prune batches GitHub pull-request state across branches" {
    local repo calls

    repo="$TEST_TMPDIR/repo"
    calls="$TEST_TMPDIR/gh-calls"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    for branch in merged-one closed-two; do
        git -C "$repo" switch -c "$branch" >/dev/null
        printf '%s\n' "$branch" > "$repo/$branch.txt"
        commit_all "$repo" "$branch"
        git -C "$repo" switch master >/dev/null
    done

    prune_mock_pr "$repo" merged-one 1 merged
    prune_mock_pr "$repo" closed-two 2 closed

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        MOCK_GH_CALLS="$calls" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --closed-unmerged
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] DELETE merged-one  merged GitHub PR"* ]]
    [[ "$output" == *"[DRY-RUN] DELETE closed-two  closed unmerged GitHub PR #2"* ]]
    [ "$(wc -c < "$calls")" -eq 1 ]
}

@test "basectl gh branch prune --remote prints remote tracking refs separately" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" update-ref refs/remotes/origin/stale-branch HEAD
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    printf 'unexpected auth status preflight\n' >&2
    exit 99
fi
if [[ "$*" == "pr list --head stale-branch --state merged --json number --jq length" ]]; then
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Local branches"* ]]
    [[ "$output" == *"GitHub branches"* ]]
    [[ "$output" == *"No merged GitHub remote branches found."* ]]
    [[ "$output" == *"Remote tracking refs"* ]]
    [[ "$output" == *"PRUNE origin/stale-branch"* ]]
    [[ "$output" == *"Note: remote-tracking ref cleanup prunes stale local origin/* refs after GitHub branch cleanup."* ]]
    [[ "$output" != *"unexpected auth status preflight"* ]]
    [[ "$output" != *"GitHub branch cleanup requires authenticated gh"* ]]
    [[ "$output" != *"Pruning origin"* ]]
    [[ "$output" != *"URL:"* ]]
    ! git -C "$repo" show-ref --verify --quiet refs/remotes/origin/stale-branch
}

@test "basectl gh branch stale gets current time without date command" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"

    cat > "$TEST_MOCKBIN/date" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/date"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch stale --days 0
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" != *$'\tunknown\tmaster'* ]]
    [[ "$output" == *$'\tmaster'* ]]
}

@test "base_gh_format_unix_date formats timestamps without date command" {
    cat > "$TEST_MOCKBIN/date" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/date"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASH" -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_format_unix_date 1704110400
        '

    [ "$status" -eq 0 ]
    [ "$output" = "2024-01-01" ]
}

@test "basectl gh branch prune --remote previews safe GitHub branch deletion" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c squash-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" push -u origin squash-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D squash-remote >/dev/null 2>&1

    prune_mock_pr "$repo" squash-remote 1 merged

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Branch prune preview for default branch master."* ]]
    [[ "$output" == *"GitHub branches"* ]]
    [[ "$output" == *"[DRY-RUN] DELETE-REMOTE origin/squash-remote  merged GitHub PR"* ]]
    [[ "$output" == *"Summary: 1 would delete remotely, 1 skipped current/default, 0 skipped worktree, 0 skipped unmerged, 0 failed."* ]]
    [[ "$output" == *"Run with --yes to apply these changes."* ]]
    git -C "$repo" ls-remote --exit-code --heads origin squash-remote >/dev/null
}

@test "basectl gh branch prune --remote --yes deletes safe GitHub branches" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c squash-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" push -u origin squash-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D squash-remote >/dev/null 2>&1

    prune_mock_pr "$repo" squash-remote 1 merged

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"GitHub branches"* ]]
    [[ "$output" == *"DELETE-REMOTE origin/squash-remote"* ]]
    [[ "$output" == *"Summary: 1 deleted remotely, 1 skipped current/default, 0 skipped worktree, 0 skipped unmerged, 0 failed."* ]]
    ! git -C "$repo" ls-remote --exit-code --heads origin squash-remote >/dev/null
}

@test "basectl gh branch prune --remote reports GitHub merge verification failures" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c lookup-failure >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" push -u origin lookup-failure >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D lookup-failure >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    printf 'failed to connect to api.github.com\n' >&2
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"SKIP   origin/lookup-failure  GitHub merge verification unavailable; remote branch retained"* ]]
    [[ "$output" == *"Summary: 0 would delete remotely, 1 skipped current/default, 0 skipped worktree, 0 skipped unmerged, 1 failed."* ]]
    [[ "$output" == *"Resolve the reported failures and rerun before using --yes."* ]]
    git -C "$repo" ls-remote --exit-code --heads origin lookup-failure >/dev/null
}

@test "basectl gh branch prune --remote fails closed when gh is unavailable" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c unverified-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" push -u origin unverified-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D unverified-remote >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        "$BASH" -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_prune_github_ready() { return 1; }
            base_gh_subcommand_main branch prune --remote
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"ERROR: GitHub merge verification requires the GitHub CLI 'gh' on PATH."* ]]
    [[ "$output" == *"SKIP   GitHub merge verification unavailable; remote branches retained"* ]]
    [[ "$output" == *"Summary: 0 would delete remotely, 0 skipped current/default, 0 skipped worktree, 0 skipped unmerged, 1 failed."* ]]
    [[ "$output" == *"Resolve the reported failures and rerun before using --yes."* ]]
    git -C "$repo" ls-remote --exit-code --heads origin unverified-remote >/dev/null
}

@test "basectl gh branch prune --remote skips branches attached to worktrees" {
    local repo remote worktree

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    worktree="$TEST_TMPDIR/squash-worktree"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c squash-work >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" push -u origin squash-work >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" worktree add "$worktree" squash-work >/dev/null 2>&1

    prune_mock_pr "$repo" squash-work 1 merged

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   squash-work  attached to worktree "*"/squash-worktree"* ]]
    [[ "$output" == *"SKIP   origin/squash-work  attached to worktree "*"/squash-worktree"* ]]
    [[ "$output" == *"Summary: 0 deleted remotely, 1 skipped current/default, 1 skipped worktree, 0 skipped unmerged, 0 failed."* ]]
    git -C "$repo" ls-remote --exit-code --heads origin squash-work >/dev/null
}

@test "basectl gh branch prune deletes squash-merged branches confirmed by GitHub" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c squash-work >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" switch master >/dev/null

    prune_mock_pr "$repo" squash-work 1 merged

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"DELETE squash-work"* ]]
    [[ "$output" == *"Summary: 1 deleted, 1 skipped current/default, 0 skipped worktree, 0 skipped upstream, 0 failed."* ]]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/squash-work
}

@test "basectl gh branch prune reports GitHub merge verification failures" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c lookup-failure >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" switch master >/dev/null

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    printf 'failed to connect to api.github.com\n' >&2
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"SKIP   lookup-failure  GitHub merge verification unavailable; local branch retained"* ]]
    [[ "$output" == *"Summary: 0 would delete, 1 skipped current/default, 0 skipped worktree, 0 skipped upstream, 1 failed."* ]]
    [[ "$output" == *"Resolve the reported failures and rerun before using --yes."* ]]
    git -C "$repo" show-ref --verify --quiet refs/heads/lookup-failure
}

@test "basectl gh worktree prune defaults to dry-run" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/merged-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work
    git -C "$repo" worktree add "$worktree" merged-work >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Worktree prune preview for default branch master."* ]]
    [[ "$output" == *"[DRY-RUN] REMOVE "*"/merged-worktree (merged-work) and delete local branch"* ]]
    [[ "$output" == *"SKIP   "*"/repo (master)  current worktree"* ]]
    [[ "$output" == *"Summary: 1 would remove, 1 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 0 failed."* ]]
    [[ "$output" == *"Run with --yes to apply these changes."* ]]
    [ -d "$worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh worktree prune removes safe merged worktrees and branch" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/merged-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work
    git -C "$repo" worktree add "$worktree" merged-work >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"REMOVE "*"/merged-worktree (merged-work)"* ]]
    [[ "$output" == *"DELETE merged-work"* ]]
    [[ "$output" == *"Summary: 1 removed, 1 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 0 failed."* ]]
    [ ! -e "$worktree" ]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh worktree prune retains invalid linked worktree metadata without raw git fatal" {
    local repo invalid_worktree

    repo="$TEST_TMPDIR/repo"
    invalid_worktree="$TEST_TMPDIR/invalid-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work
    mkdir -p "$invalid_worktree"
    printf 'orphaned checkout\n' > "$invalid_worktree/README.md"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        INVALID_WORKTREE="$invalid_worktree" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_list_worktree_branches() {
                printf "%s\\t%s\\n" "$INVALID_WORKTREE" "merged-work"
            }
            base_gh_branch_cleanup_state() {
                printf -v "$3" "%s" merged
                printf -v "$4" "%s" github
                printf -v "$5" "%s" ""
                printf -v "$6" "%s" ""
                printf -v "$7" "%s" 0
                return 0
            }
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"invalid linked-worktree metadata; path and branch retained"* ]]
    [[ "$output" != *"fatal: not a git repository"* ]]
    [[ "$output" == *"Summary: 0 removed, 0 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 1 failed."* ]]
    [ -d "$invalid_worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh worktree prune reports retained branches after deletion failure" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/merged-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work
    git -C "$repo" worktree add "$worktree" merged-work >/dev/null 2>&1

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_worktree_prune_delete_branch() {
                printf "SKIP-BRANCH %s  simulated branch delete failure\n" "$1"
                return 1
            }
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"REMOVE "*"/merged-worktree (merged-work)"* ]]
    [[ "$output" == *"SKIP-BRANCH merged-work  simulated branch delete failure"* ]]
    [[ "$output" == *"Summary: 1 removed, 1 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 1 failed."* ]]
    [ ! -e "$worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/merged-work
}

@test "basectl gh worktree prune skips dirty worktrees" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/dirty-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch dirty-work
    git -C "$repo" worktree add "$worktree" dirty-work >/dev/null 2>&1
    printf 'notes\n' > "$worktree/local-notes.md"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   "*"/dirty-worktree (dirty-work)  dirty worktree"* ]]
    [[ "$output" == *"Summary: 0 removed, 1 skipped current/default, 1 skipped dirty, 0 skipped unmerged, 0 failed."* ]]
    [ -d "$worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/dirty-work
}

@test "basectl gh worktree prune skips unmerged branches" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/unmerged-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c unmerged-work >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" switch master >/dev/null
    git -C "$repo" worktree add "$worktree" unmerged-work >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    while (($#)); do
        if [[ "$1" == --jq ]]; then
            printf '[]\n' | jq -r "$2"
            exit $?
        fi
        shift
    done
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   "*"/unmerged-worktree (unmerged-work)  no GitHub PR found; branch retained"* ]]
    [[ "$output" == *"Summary: 0 removed, 1 skipped current/default, 0 skipped dirty, 1 skipped unmerged, 0 failed."* ]]
    [[ "$output" == *"Classification: 0 closed-unmerged review, 0 open PR, 1 no PR."* ]]
    [ -d "$worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/unmerged-work
}

@test "basectl gh worktree prune reports GitHub merge verification failures" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/lookup-failure-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c lookup-failure >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" switch master >/dev/null
    git -C "$repo" worktree add "$worktree" lookup-failure >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    printf 'failed to connect to api.github.com\n' >&2
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 1 ]
    [[ "$output" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"SKIP   "*"/lookup-failure-worktree (lookup-failure)  GitHub merge verification unavailable; worktree retained"* ]]
    [[ "$output" == *"Summary: 0 removed, 1 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 1 failed."* ]]
    [ -d "$worktree" ]
    git -C "$repo" show-ref --verify --quiet refs/heads/lookup-failure
}

@test "basectl gh worktree prune removes squash-merged worktrees confirmed by GitHub" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/squash-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c squash-work >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Topic commit"
    git -C "$repo" switch master >/dev/null
    git -C "$repo" worktree add "$worktree" squash-work >/dev/null 2>&1

    prune_mock_pr "$repo" squash-work 1 merged

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"REMOVE "*"/squash-worktree (squash-work)"* ]]
    [[ "$output" == *"DELETE squash-work"* ]]
    [[ "$output" == *"Summary: 1 removed, 1 skipped current/default, 0 skipped dirty, 0 skipped unmerged, 0 failed."* ]]
    [ ! -e "$worktree" ]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/squash-work
}

@test "basectl gh branch prune retains closed-unmerged branches by default" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c closed-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Closed topic"
    git -C "$repo" push -u origin closed-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D closed-remote >/dev/null

    prune_mock_pr "$repo" closed-remote 1939 closed

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   origin/closed-remote  closed GitHub PR #1939 without merge ("*" days ago, 2026-08-08); branch retained"* ]]
    [[ "$output" == *"Classification: 1 closed-unmerged review, 0 open PR, 0 no PR."* ]]
    git -C "$repo" ls-remote --exit-code --heads origin closed-remote >/dev/null
}

@test "basectl gh branch prune --remote --closed-unmerged deletes opted-in branches" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c closed-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Closed topic"
    git -C "$repo" push -u origin closed-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D closed-remote >/dev/null

    prune_mock_pr "$repo" closed-remote 1939 closed

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --closed-unmerged --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"DELETE-REMOTE origin/closed-remote"* ]]
    [[ "$output" == *"Summary: 1 deleted remotely,"* ]]
    ! git -C "$repo" ls-remote --exit-code --heads origin closed-remote >/dev/null
}

@test "basectl gh branch prune --closed-unmerged never deletes open PR branches" {
    local repo remote

    repo="$TEST_TMPDIR/repo"
    remote="$TEST_TMPDIR/remote.git"
    create_tracked_repo_with_upstream "$repo" "$remote" "README.md" "hello"
    git -C "$repo" switch -c open-remote >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Open topic"
    git -C "$repo" push -u origin open-remote >/dev/null 2>&1
    git -C "$repo" switch master >/dev/null
    git -C "$repo" branch -D open-remote >/dev/null

    prune_mock_pr "$repo" open-remote 2020 open

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --closed-unmerged --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP   origin/open-remote  open GitHub PR #2020; branch retained"* ]]
    [[ "$output" != *"DELETE-REMOTE origin/open-remote"* ]]
    git -C "$repo" ls-remote --exit-code --heads origin open-remote >/dev/null
}

@test "basectl gh branch prune --closed-unmerged deletes opted-in local branches" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c closed-local >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Closed topic"
    git -C "$repo" switch master >/dev/null

    prune_mock_pr "$repo" closed-local 1939 closed

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --closed-unmerged --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"DELETE closed-local"* ]]
    [[ "$output" == *"Summary: 1 deleted,"* ]]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/closed-local
}

@test "basectl gh worktree prune --closed-unmerged removes only local state" {
    local repo worktree

    repo="$TEST_TMPDIR/repo"
    worktree="$TEST_TMPDIR/closed-worktree"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c closed-work >/dev/null
    printf 'topic\n' > "$repo/topic.txt"
    commit_all "$repo" "Closed topic"
    git -C "$repo" switch master >/dev/null
    git -C "$repo" worktree add "$worktree" closed-work >/dev/null 2>&1

    prune_mock_pr "$repo" closed-work 1939 closed

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --closed-unmerged --yes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"REMOVE "*"/closed-worktree (closed-work); remote branch retained"* ]]
    [[ "$output" == *"DELETE closed-work"* ]]
    [ ! -e "$worktree" ]
    ! git -C "$repo" show-ref --verify --quiet refs/heads/closed-work
}

#!/usr/bin/env bats

load ./basectl_helpers.bash

# Capture actual operations in the child, including helpers called in subshells.
# Setup and post-run inspections use real Git outside that instrumented child.
run_prune() {
    local fixture_repo="${!#}" before="" after=""
    : > "$TEST_TMPDIR/prune-operations"
    cat > "$TEST_TMPDIR/prune-env" <<'ENV'
source "$PRUNE_ORIGINAL_ENV"
git() {
    local -a args=("$@")
    [[ "${args[0]}" != -C ]] || args=("${args[@]:2}")
    case "${args[0]} ${args[1]:-}" in
        'ls-remote --heads')
            echo ls-remote >> "$PRUNE_OPERATIONS"
            [[ "${PRUNE_FAIL_LIST:-0}" != 1 ]] || { echo 'fixture inventory failure' >&2; return 1; } ;;
        'remote prune')
            echo remote-prune >> "$PRUNE_OPERATIONS"
            [[ "${PRUNE_FAIL_PRUNE:-0}" == 0 ]] || { echo 'fixture prune failure' >&2; return "$PRUNE_FAIL_PRUNE"; }
            # The push-side-effect snapshot must precede the explicit prune.
            if [[ -n "${PRUNE_AFTER_PUSH:-}" ]]; then
                "$PRUNE_REAL_GIT" for-each-ref --format='%(refname)' refs/remotes/origin > "$PRUNE_AFTER_PUSH"
            fi ;;
        'push origin'|'push --force-with-lease='*)
            echo push >> "$PRUNE_OPERATIONS"
            [[ "${PRUNE_FAIL_PUSH:-0}" == 0 ]] || { echo 'fixture push refusal' >&2; return "$PRUNE_FAIL_PUSH"; } ;;
        'branch -d'|'branch -D') echo branch-delete >> "$PRUNE_OPERATIONS" ;;
        'update-ref -d')
            [[ "${args[2]}" != refs/heads/* ]] || echo branch-delete >> "$PRUNE_OPERATIONS" ;;
        'worktree remove') echo worktree-remove >> "$PRUNE_OPERATIONS" ;;
    esac
    "$PRUNE_REAL_GIT" "$@"
}
gh() {
    echo "gh ${1:-}" >> "$PRUNE_OPERATIONS"
    command gh "$@"
}
prune_rest_response() {
    local json="$1" projection='' branch oid merged_oid
    shift
    [[ " $* " == *' --paginate '* ]] || return 96
    while (($#)); do
        if [[ "$1" == --jq ]]; then projection="$2"; shift; fi
        shift
    done
    [[ -n "$projection" ]] || return 98
    merged_oid="$("$PRUNE_REAL_GIT" rev-parse HEAD)"
    while IFS= read -r branch; do
        oid=""
        if jq -e --arg branch "$branch" 'any(.[]; .head.ref == $branch and (.head | has("sha") | not))' <<< "$json" >/dev/null; then
            oid="$("$PRUNE_REAL_GIT" rev-parse --verify "refs/heads/$branch" 2>/dev/null ||
                "$PRUNE_REAL_GIT" rev-parse --verify "refs/remotes/origin/$branch" 2>/dev/null)" || return 97
        fi
        json="$(jq --arg branch "$branch" --arg oid "$oid" --arg merged_oid "$merged_oid" \
            'map(if .head.ref == $branch then .head.sha=(if (.head | has("sha")) then .head.sha else $oid end) |
                .head.repo=(if (.head | has("repo")) then .head.repo else {full_name:"fixture/base"} end) |
                .base.ref=(if (.base | has("ref")) then .base.ref else "master" end) |
                .merge_commit_sha=(if has("merge_commit_sha") then .merge_commit_sha else (if .merged_at == null then null else $merged_oid end) end) else . end)' <<< "$json")"
    done < <(jq -r '.[].head.ref' <<< "$json")
    jq -r "$projection" <<< "$json"
}

printf() {
    if [[ "${1:-}" == -v && "${3:-}" == '%(%s)T' ]]; then
        builtin printf -v "$2" '%s' 1796256000
    else
        builtin printf "$@"
    fi
}
ENV
    if [[ -d "$fixture_repo/.git" ]] && git -C "$fixture_repo" rev-parse --git-dir >/dev/null 2>&1; then
        before="$(prune_snapshot "$fixture_repo")"
    fi
    run --separate-stderr env GH_REPO=fixture/base \
        PRUNE_ORIGINAL_ENV="$BASH_ENV" BASH_ENV="$TEST_TMPDIR/prune-env" \
        PRUNE_REAL_GIT="$(command -v git)" PRUNE_OPERATIONS="$TEST_TMPDIR/prune-operations" \
        "$@"
    if [[ -n "$before" ]]; then
        after="$(prune_snapshot "$fixture_repo")"
        if [[ "$*" != *--yes* ]]; then
            [ "$before" = "$after" ]
        else
            if [[ "${PRUNE_SKIP_ATTACHED_POSTCONDITION:-0}" != 1 ]]; then
                git -C "$fixture_repo" show-ref --verify --quiet "refs/heads/$(git -C "$fixture_repo" branch --show-current)"
            fi
            [ -d "$fixture_repo" ]
        fi
    fi
}

prune_snapshot() {
    git -C "$1" for-each-ref --format='%(refname) %(objectname) %(symref)'
    git -C "$1" worktree list --porcelain
    git -C "$1" status --porcelain
}

# Preserve run_prune's output/status while rejecting Git errors as absence.
assert_ref_absent() {
    local repo="$1" ref="$2" ref_status=0
    git -C "$repo" show-ref --verify --quiet "$ref" || ref_status=$?
    if ((ref_status != 1)); then
        printf 'Expected absent ref %s; git show-ref exited %s\n' "$ref" "$ref_status" >&2
    fi
    [ "$ref_status" -eq 1 ]
}

assert_remote_branch_absent() {
    local repo="$1" branch="$2" remote_status=0
    git -C "$repo" ls-remote --exit-code --heads origin "$branch" >/dev/null || remote_status=$?
    [ "$remote_status" -eq 2 ]
}

assert_prune_counts() {
    local expected="$1" auth_expected="${2:-0}" actual kind
    actual=""
    for kind in 'gh api' ls-remote push remote-prune branch-delete worktree-remove; do
        actual+="${actual:+,}$(awk -v kind="$kind" '$0 == kind {n++} END {print n+0}' "$TEST_TMPDIR/prune-operations")"
    done
    [ "$actual" = "$expected" ]
    # No auth preflight, per-alias query or other GitHub request is hidden by the API count.
    [ "$(awk '/^gh / && $0 != "gh auth" {n++} END {print n+0}' "$TEST_TMPDIR/prune-operations")" -eq "${expected%%,*}" ]
    [ "$(awk '$0 == "gh auth" {n++} END {print n+0}' "$TEST_TMPDIR/prune-operations")" -eq "$auth_expected" ]
}

prune_json_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == api && "$2" == 'repos/{owner}/{repo}/pulls' ]] || exit 99
[[ " $* " == *' --paginate '* ]] || exit 96
projection=''
while (($#)); do
    if [[ "$1" == --jq ]]; then projection="$2"; shift; fi
    shift
done
[[ -n "$projection" ]] || exit 98
# One logical --paginate invocation, two REST pages, both projected by production --jq.
for page in "$PRUNE_JSON" "$PRUNE_JSON_PAGE2"; do
    [[ -n "$page" ]] || continue
    echo page >> "$PRUNE_PAGES"
    jq -r "$projection" "$page" || exit $?
done
MOCK
    chmod +x "$TEST_MOCKBIN/gh"
}

prune_branch_fixture() {
    local root="$1" branch oid
    repo="$root/base"
    remote="$root/origin.git"
    create_tracked_repo_with_upstream "$repo" "$remote" README.md hello
    git -C "$repo" branch -m main
    git -C "$repo" push origin main >/dev/null 2>&1
    git --git-dir="$remote" symbolic-ref HEAD refs/heads/main
    git --git-dir="$remote" update-ref -d refs/heads/master
    git -C "$repo" update-ref -d refs/remotes/origin/master
    git -C "$repo" branch --set-upstream-to=origin/main main >/dev/null
    git -C "$repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
    for branch in merged-local attached; do git -C "$repo" branch "$branch"; done
    git -C "$repo" worktree add "$root/attached" attached >/dev/null 2>&1
    for branch in open-local closed-local review-alias; do
        git -C "$repo" switch -c "$branch" main >/dev/null 2>&1
        echo "$branch" > "$repo/$branch"
        commit_all "$repo" "$branch"
    done
    git -C "$repo" switch main >/dev/null 2>&1
    oid="$(git -C "$repo" rev-parse HEAD)"
    for branch in merged-remote open-remote closed-remote attached; do
        git --git-dir="$remote" update-ref "refs/heads/$branch" "$oid"
    done
    git -C "$repo" update-ref refs/remotes/origin/open-remote "$oid"
    git -C "$repo" update-ref refs/remotes/origin/gone-a "$oid"
    git -C "$repo" update-ref refs/remotes/origin/gone-b "$oid"
    jq -n --arg oid "$oid" '[
        {number:101,state:"open",head:{ref:"open-local",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:null,merged_at:null},
        {number:102,state:"closed",head:{ref:"closed-local",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:"2026-10-14T00:00:00Z",merged_at:null},
        {number:201,state:"open",head:{ref:"open-remote",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:null,merged_at:null}
    ]' > "$root/page1.json"
    jq -n --arg oid "$oid" '[
        {number:202,state:"closed",head:{ref:"closed-remote",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:"2026-10-14T00:00:00Z",merged_at:null},
        {number:203,state:"closed",head:{ref:"merged-remote",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:"2026-10-14T00:00:00Z",merged_at:"2026-10-14T00:00:00Z"},
        {number:204,state:"closed",head:{ref:"attached",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:"2026-10-14T00:00:00Z",merged_at:"2026-10-14T00:00:00Z"}
    ]' > "$root/page2.json"
    jq --arg open_oid "$(git -C "$repo" rev-parse open-local)" \
        --arg closed_oid "$(git -C "$repo" rev-parse closed-local)" \
        'map(.base={ref:"main",repo:{full_name:"fixture/base"}} | .merge_commit_sha=null |
            if .head.ref == "open-local" then .head.sha=$open_oid
            elif .head.ref == "closed-local" then .head.sha=$closed_oid else . end)' \
        "$root/page1.json" > "$root/enriched.json"
    mv "$root/enriched.json" "$root/page1.json"
    jq 'map(.base={ref:"main",repo:{full_name:"fixture/base"}} |
        .merge_commit_sha=(if .merged_at == null then null else .head.sha end))' \
        "$root/page2.json" > "$root/enriched.json"
    mv "$root/enriched.json" "$root/page2.json"
    : > "$root/pages"
    prune_json_mock
}

# Disposable origins use filesystem URLs; gh's repository context is explicit.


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
    run_prune env -u GH_TOKEN -u GITHUB_TOKEN HOME="$TEST_HOME" GH_REPO=basefoundry/base \
        PRUNE_REAL_GIT="${BASE_TEST_PRUNE_GIT:-$(command -v git)}" \
        GH_CONFIG_DIR="$TEST_STATE_DIR/ghcfg" BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_STATE_DIR/cache" PATH="$TEST_MOCKBIN:$PATH" \
        bash -c 'repo="${!#}"; set -- "${@:1:$#-1}"; cd "$repo" || exit; exec "$BASE_HOME/bin/basectl" gh "$@"' bash "$@" "$repo"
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
    export BASE_TEST_PRUNE_CAS_STATUS="$TEST_STATE_DIR/cas-status"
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
    status-error:status:--porcelain|preflight-error:status:--porcelain=v1)
        echo 'fixture status inspection error' >&2
        exit 128 ;;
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
    rebase-attach:worktree:list|rebase-attach:branch:-d|rebase-attach:branch:-D)
        if [[ -f "$BASE_TEST_PRUNE_BARRIER_STATE" && ! -f "$BASE_TEST_PRUNE_BARRIER_STATE.started" ]] || [[ "$1" == branch ]]; then
            "$BASE_TEST_REAL_GIT" worktree add -q "$BASE_TEST_PRUNE_WORKTREE" feature || exit $?
            GIT_SEQUENCE_EDITOR="$BASE_TEST_R1_EDITOR" "$BASE_TEST_REAL_GIT" -C "$BASE_TEST_PRUNE_WORKTREE" rebase -q -i HEAD~1 || exit $?
            touch "$BASE_TEST_PRUNE_BARRIER_STATE.started"
        fi
        touch "$BASE_TEST_PRUNE_BARRIER_STATE"
        ;;
    attach:worktree:list)
        if [[ -f "$BASE_TEST_PRUNE_BARRIER_STATE" ]]; then
            "$BASE_TEST_REAL_GIT" worktree add -q "$BASE_TEST_PRUNE_WORKTREE" feature || exit $?
        fi
        touch "$BASE_TEST_PRUNE_BARRIER_STATE"
        ;;
esac
if [[ "$1 $2 ${3:-}" == 'update-ref -d refs/heads/feature' ]]; then
    "$BASE_TEST_REAL_GIT" "${args[@]}"
    actual_status=$?
    printf '%s\n' "$actual_status" > "$BASE_TEST_PRUNE_CAS_STATUS"
    exit "$actual_status"
fi
exec "$BASE_TEST_REAL_GIT" "${args[@]}"
EOF
    chmod +x "$TEST_MOCKBIN/git"
    export BASE_TEST_PRUNE_GIT="$TEST_MOCKBIN/git"
}

@test "prune retains post-merge worktree commits before removing the worktree" {
    prune_safety_repo
    prune_add_extra
    git -C "$repo" worktree add -q "$wt_path" feature
    for mode in --dry-run --yes; do
        prune_run worktree prune "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"current tip not covered"* ]]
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
        [[ "$output" == *"current tip not covered"* ]]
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
    [[ "$output" == *"current tip not covered"* ]]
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
            [[ "$output" == *"— closed-unmerged [1]:"*"PR #2"* ]]
            [[ "$output" == *"older merged PR #1"*"cause: older merged head does not cover current tip"* ]]
            [[ "$output" == *"Partial: 0 | Failed: 0"* ]]
            [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
        done
    done
    prune_run branch prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    assert_ref_absent "$repo" refs/heads/feature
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
            [[ "$output" == *"— PR head repository ineligible"*"head repository:"*"target repository: basefoundry/base"* ]]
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
        [[ "$output" == *"current tip not covered by closed PR head"* ]]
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
    [[ "$output" == *"reported PR head not corroborated"* ]]
    [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
}

@test "prune deletes exact and behind corroborated squash heads" {
    prune_safety_repo
    git -C "$repo" tag feature "$head_oid"
    for tip in "$head_oid" "$behind_oid"; do
        git -C "$repo" update-ref refs/heads/feature "$tip"
        prune_run branch prune --yes
        [ "$status" -eq 0 ]
        [[ "$output" == *"Deleted [1]:"*$'\n  refs/heads/feature'* ]]
        assert_ref_absent "$repo" refs/heads/feature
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
        [[ "$output" == *"Failed — verification unavailable; preserved [1]:"* ]]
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

@test "prune preserves worktrees on status inspection errors with the actual cause" {
    prune_safety_repo
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_install_git_barrier
    for barrier in status-error preflight-error; do
        export BASE_TEST_PRUNE_BARRIER="$barrier"
        prune_run worktree prune --yes
        [ "$status" -eq 1 ]
        [[ "$output" == *'Failed — verification unavailable; preserved [1]:'*'cause: git status'*'failed (status 128)'* ]]
        [[ "$stderr" == *'fixture status inspection error'* ]]
        [[ "$output" == *'Removed completely: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
        [ -d "$wt_path" ]
        [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$head_oid" ]
        assert_prune_counts "$([[ "$barrier" == status-error ]] && echo '0,0,0,0,0,0' || echo '1,0,0,0,0,0')"
    done
}

@test "prune conditionally deletes local refs and cleans branch configuration" {
    prune_safety_repo
    git -C "$repo" config branch.feature.description fixture
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=local
    prune_run branch prune --yes
    [ "$status" -eq 1 ]
    [ "$(git -C "$repo" config branch.feature.description)" = fixture ]
    [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
    unset BASE_TEST_PRUNE_BARRIER
    git -C "$repo" update-ref refs/heads/feature "$head_oid"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    assert_ref_absent "$repo" refs/heads/feature
    local config_status=0
    git -C "$repo" config --get-regexp '^branch\.feature\.' || config_status=$?
    [ "$config_status" -eq 1 ]
}

@test "prune retains a local ref changed at compare-and-delete" {
    prune_safety_repo
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=local
    prune_run branch prune --yes
    [ "$status" -eq 1 ]
    local cas_status
    cas_status="$(cat "$BASE_TEST_PRUNE_CAS_STATUS")"
    [ "$cas_status" -gt 0 ]
    [ "$(git -C "$repo" rev-parse feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
    [ "$(git -C "$repo" config branch.feature.remote)" = origin ]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [[ "$output" == *'Failed — local branch deletion failed [1]:'*"expected tip: $head_oid; tip: $BASE_TEST_PRUNE_NEW_TIP; cause: git update-ref compare-and-delete failed (status $cas_status)"* ]]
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
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [[ "$output" == *'Failed — git push origin --delete failed [1]:'*"PR #1; expected tip: $head_oid; cause: leased git push failed (status 1):"*'stale info'* ]]
    [[ "$output" == *'Inspected: 2 | Removed locally: 0 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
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
    [[ "$output" == *'Inspected: 2 | Removed completely: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [[ "$output" == *'Failed — verification unavailable; preserved [1]:'*"expected tip: $head_oid; tip: $BASE_TEST_PRUNE_NEW_TIP; cause: tip changed before removal; previous coverage no longer applies"* ]]
}

@test "prune reports a retained changed branch after worktree removal" {
    prune_safety_repo
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=after-remove
    prune_run worktree prune --yes
    [ "$status" -eq 1 ]
    local cas_status
    cas_status="$(cat "$BASE_TEST_PRUNE_CAS_STATUS")"
    [ "$cas_status" -gt 0 ]
    [ ! -e "$wt_path" ]
    [ "$(git -C "$repo" rev-parse feature)" = "$BASE_TEST_PRUNE_NEW_TIP" ]
    [[ "$output" == *"Partial — worktree removed, local branch retained [1]:"*"expected tip: $head_oid"*"tip: $BASE_TEST_PRUNE_NEW_TIP"* ]]
    [[ "$output" == *'Inspected: 2 | Removed completely: 0 | Retained: 1 | Partial: 1 | Failed: 0'* ]]
    [[ "$output" == *"cause: git update-ref compare-and-delete failed (status $cas_status)"* ]]
    [ "$(git -C "$repo" config branch.feature.remote)" = origin ]
}

@test "prune preserves branches attached to other worktrees" {
    prune_safety_repo
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=attach
    prune_run branch prune --yes
    [ "$status" -eq 1 ]
    [ -d "$wt_path" ]
    [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [[ "$output" == *'Failed — local branch deletion failed [1]:'*"expected tip: $head_oid; tip: $head_oid; cause: current/default or attached branch protected"* ]]
}

@test "prune shares one paginated REST projection across candidate paths" {
    prune_safety_repo
    export BASE_TEST_PRUNE_CALLS="$TEST_STATE_DIR/calls"
    prune_run branch prune --remote
    [ "$status" -eq 0 ]
    [ "$(wc -c < "$BASE_TEST_PRUNE_CALLS")" -eq 1 ]
    [[ "$output" == *"Would delete [1]:"*$'\n  refs/heads/feature'* ]]
    [[ "$output" == *"Would delete [1]:"*$'\n  refs/heads/feature (GitHub)'* ]]
    jq 'map(.head.repo={full_name:"someone-else/base"})' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    : > "$BASE_TEST_PRUNE_CALLS"
    prune_run branch prune --remote
    [ "$status" -eq 0 ]
    [ "$(wc -c < "$BASE_TEST_PRUNE_CALLS")" -eq 1 ]
    [ "$(awk '/^Would retain — PR head repository ineligible \[1\]:/ {n++} END {print n+0}' <<< "$output")" -eq 2 ]
    [[ "$output" == *"head repository: someone-else/base; target repository: basefoundry/base; tip: $head_oid"* ]]
}

@test "prune preserves ordinary default ancestry cleanup" {
    prune_safety_repo
    prune_add_extra
    git -C "$repo" push -q origin feature
    git -C "$repo" merge --no-ff -qm "Include later work" refs/heads/feature
    git -C "$repo" tag feature "$head_oid"
    prune_run branch prune --remote --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *'Deleted [1]:'*$'\n  refs/heads/feature'* ]]
    [ "$(git -C "$repo" rev-parse refs/tags/feature)" = "$head_oid" ]
    assert_ref_absent "$repo" refs/heads/feature
    assert_remote_branch_absent "$repo" feature
    assert_prune_counts '1,1,1,1,1,0'
}

@test "prune preserves ordinary default ancestry cleanup without merge-tree" {
    prune_safety_repo
    git -C "$repo" branch -qD feature
    git -C "$repo" branch ancestry master
    git -C "$repo" tag ancestry "$head_oid"
    prune_install_git_barrier
    export BASE_TEST_PRUNE_BARRIER=unsupported
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"Deleted [1]:"*$'\n  refs/heads/ancestry'* ]]
    assert_ref_absent "$repo" refs/heads/ancestry
}

@test "prune rejects malformed and missing REST evidence" {
    prune_safety_repo
    cp "$BASE_TEST_PRUNE_PRS" "$TEST_STATE_DIR/prs-original.json"
    for defect in base head state json; do
        case "$defect" in
            base) jq '.[0].base.ref = 42' "$TEST_STATE_DIR/prs-original.json" > "$BASE_TEST_PRUNE_PRS" ;;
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
    [[ "$output" == *"cause: merge result not in default history"* ]]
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
    [[ "$output" == *"reported PR head not corroborated"* ]]
    [ "$(git -C "$repo" rev-parse feature)" = "$extra_oid" ]
}

@test "prune closed-unmerged accepts equal and behind heads for each candidate path" {
    prune_safety_repo closed
    git -C "$repo" tag feature "$head_oid"
    for tip in "$head_oid" "$behind_oid"; do
        git -C "$repo" update-ref refs/heads/feature "$tip"
        prune_run branch prune --closed-unmerged --yes
        [ "$status" -eq 0 ]
        assert_ref_absent "$repo" refs/heads/feature
    done
    git -C "$repo" branch feature "$head_oid"
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ ! -e "$wt_path" ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    prune_run branch prune --remote --closed-unmerged --yes
    [ "$status" -eq 0 ]
    assert_remote_branch_absent "$repo" feature
}

@test "prune retains relevant open PRs across candidate paths and closed opt-in" {
    prune_safety_repo
    prune_mock_pr "$repo" feature 2 open
    for mode in --dry-run --yes; do
        prune_run branch prune --remote --closed-unmerged "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *"— open PR [1]:"*"PR #2"* ]]
        [ "$(git -C "$repo" rev-parse feature)" = "$head_oid" ]
        [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    done
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"— open PR [1]:"*"PR #2"* ]]
    [ -d "$wt_path" ]
    git -C "$repo" switch -qc unrelated master
    echo unrelated > "$repo/unrelated.txt"
    commit_all "$repo" unrelated
    local fork_tip
    fork_tip="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q master
    prune_mock_pr "$repo" unrelated 9 open someone-else/base
    prune_run branch prune --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — open PR [1]:'*'PR #2'* ]]
    [[ "$output" == *'Retained — PR head repository ineligible [1]:'*"refs/heads/unrelated (PR #9; head repository: someone-else/base; target repository: basefoundry/base; tip: $fork_tip; cause: repository mismatch)"* ]]
    [ "$(git -C "$repo" rev-parse refs/heads/unrelated)" = "$fork_tip" ]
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
        [[ "$output" == *"— current/default [1]:"*$'\n  refs/heads/master'* ]]
        [[ "$output" == *"current tip not covered"* ]]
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
    run_prune env \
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
                [[ "$1 $2 $3" == "ls-remote --heads origin" ]] || return 99
                printf "%s\trefs/heads/%s\n" 1111111111111111111111111111111111111111 main 2222222222222222222222222222222222222222 feature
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
    local repo="$TEST_TMPDIR/branch-help" before
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    cd "$repo"
    before="$(prune_snapshot "$repo")"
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
    [ "$(prune_snapshot "$repo")" = "$before" ]
}

@test "basectl gh worktree prints area help" {
    local repo="$TEST_TMPDIR/worktree-help" before
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    cd "$repo"
    before="$(prune_snapshot "$repo")"
    run_basectl gh worktree --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh worktree prune [--dry-run] [--yes]"* ]]
    [[ "$output" == *"Prune safe merged worktrees and explicitly selected closed-unmerged worktrees."* ]]
    [[ "$output" == *"Runs in dry-run mode by default. Pass --yes to apply changes."* ]]
    [[ "$output" == *"--dry-run          Preview worktrees that would be removed (default)."* ]]
    [[ "$output" == *"-h, --help         Show this help text."* ]]
    [[ "$output" != *"basectl gh branch prune"* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
    [ "$(prune_snapshot "$repo")" = "$before" ]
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
    local args command_args repo="$TEST_TMPDIR/usage-repo" before

    init_git_repo "$repo"
    cd "$repo"
    before="$(prune_snapshot "$repo")"

    for args in \
        "branch prune --dry-run --yes" \
        "branch prune --yes --dry-run" \
        "worktree prune --dry-run --yes" \
        "worktree prune --yes --dry-run"; do
        read -r -a command_args <<<"$args"
        run_prune env HOME="$TEST_HOME" "$BASE_REPO_ROOT/bin/basectl" gh "${command_args[@]}"

        [ "$status" -eq 2 ]
        [ "$(prune_snapshot "$repo")" = "$before" ]
        assert_prune_counts '0,0,0,0,0,0'
        [[ "$stderr" == *"Options '--dry-run' and '--yes' cannot be used together"* ]]
    done
}

@test "basectl gh branch cleanup returns merge source without module global" {
    local repo="$TEST_TMPDIR/cleanup-source"
    init_git_repo "$repo"
    echo hello > "$repo/README.md"
    commit_all "$repo" initial
    git -C "$repo" branch main
    git -C "$repo" branch feature
    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_branch_merged_to_ref() { return 0; }
            base_gh_branch_github_merged() { return 1; }
            BASE_GH_BRANCH_MERGE_SOURCE=preexisting
            merge_source=unset
            base_gh_branch_cleanup_merged feature main merge_source || exit $?
            printf "merge_source=%s\n" "$merge_source"
            printf "global=%s\n" "${BASE_GH_BRANCH_MERGE_SOURCE:-unset}"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"merge_source=git"* ]]
    [[ "$output" == *"global=preexisting"* ]]
}

@test "basectl gh branch prune keeps failure status when 256 verifications fail" {
    run_prune env \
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
                            printf "refs/heads/unverified-%s\n" "$index"
                        done
                        ;;
                    *)
                        return 99
                        ;;
                esac
            }
            base_gh_branch_cleanup_state() { return 2; }
            base_gh_branch_prune_local 1 master >/dev/null
        '

    [ "$status" -eq 1 ]
}

@test "basectl gh branch prune falls back to main when default branch is unknown" {
    local repo

    repo="$TEST_TMPDIR/repo"
    git init "$repo" >/dev/null 2>&1

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Default branch: main"* ]]
}

@test "basectl gh branch prune defaults to dry-run" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" branch merged-work

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Default branch: master"* ]]
    [[ "$output" == *"Local branches — scope: refs/heads/*"* ]]
    [[ "$output" == *"Would delete [1]:"*$'\n  refs/heads/merged-work'* ]]
    [[ "$output" == *"Would retain — current/default [1]:"*$'\n  refs/heads/master'* ]]
    [[ "$output" == *"Inspected: 2 | Would delete: 1 | Would retain: 1 | Partial: 0 | Failed: 0"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,1,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Deleted [1]:"*$'\n  refs/heads/merged-work'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    assert_ref_absent "$repo" refs/heads/merged-work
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — attached worktree [1]:"*$'\n  refs/heads/merged-work (worktree: '*"/merged-worktree"* ]]
    [[ "$output" == *'Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — not fully merged to upstream [1]:"*$'\n  refs/heads/merged-work (upstream: origin/merged-work)'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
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
    prune_rest_response '[]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — no PR uses this exact source-branch name [1]:"*$'\n  refs/heads/unmerged-work'* ]]
    [[ "$output" == *"Retained — no PR uses this exact source-branch name [1]:"*$'\n  refs/heads/unmerged-work (GitHub)'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
    [[ "$output" == *"Retained — no PR uses this exact source-branch name [1]:"* ]]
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

    git -C "$repo" merge --squash merged-one >/dev/null
    git -C "$repo" commit -qm "Squash fixture"

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    printf x >> "$MOCK_GH_CALLS"
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"merged-one","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"},{"number":2,"state":"closed","head":{"ref":"closed-two","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":"2026-08-08T20:44:31Z","merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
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

    assert_prune_counts '1,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Would delete [1]:"*$'\n  refs/heads/merged-one'* ]]
    [[ "$output" == *"Would delete — closed-unmerged selected [1]:"*$'\n  refs/heads/closed-two (PR #2'* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    assert_prune_counts '0,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Local branches — scope: refs/heads/*"* ]]
    [[ "$output" == *"GitHub branches — scope: live origin refs/heads/*"* ]]
    [[ "$output" == *"Retained — current/default [1]:"* ]]
    [[ "$output" == *"Local tracking refs — scope: refs/remotes/origin/*"* ]]
    [[ "$output" == *"Pruned locally — no longer on origin [1]:"*$'\n  refs/remotes/origin/stale-branch'* ]]
    [[ "$output" == *"Tracking-ref removal does not itself delete a GitHub branch."* ]]
    [[ "$stderr" != *"unexpected auth status preflight"* ]]
    [[ "$stderr" != *"GitHub merge verification requires the GitHub CLI 'gh' on PATH."* ]]
    [[ "$output" != *"Pruning origin"* ]]
    [[ "$output" != *"URL:"* ]]
    assert_ref_absent "$repo" refs/remotes/origin/stale-branch
}

@test "basectl gh branch stale gets current time without date command" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    # Match run_prune's builtin clock so --days 0 never sees a future commit.
    GIT_AUTHOR_DATE='2026-12-03T00:00:00Z' GIT_COMMITTER_DATE='2026-12-03T00:00:00Z' \
        commit_all "$repo" "Initial commit"

    cat > "$TEST_MOCKBIN/date" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/date"

    run_prune env \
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

    run_prune env \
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
    git -C "$repo" merge --squash "squash-remote" >/dev/null
    git -C "$repo" commit -qm "Squash fixture"
    git -C "$repo" branch -D squash-remote >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"squash-remote","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Default branch: master"* ]]
    [[ "$output" == *"GitHub branches — scope: live origin refs/heads/*"* ]]
    [[ "$output" == *"Would delete [1]:"*$'\n  refs/heads/squash-remote (GitHub)'* ]]
    [[ "$output" == *"Inspected: 2 | Would delete: 1 | Would retain: 1 | Partial: 0 | Failed: 0"* ]]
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
    git -C "$repo" merge --squash "squash-remote" >/dev/null
    git -C "$repo" commit -qm "Squash fixture"
    git -C "$repo" branch -D squash-remote >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"squash-remote","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    assert_prune_counts '1,1,1,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"GitHub branches — scope: live origin refs/heads/*"* ]]
    [[ "$output" == *"Deleted [1]:"*$'\n  refs/heads/squash-remote (GitHub)'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    assert_remote_branch_absent "$repo" squash-remote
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0' 1
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"Failed — verification unavailable; preserved [1]:"*$'\n  refs/heads/lookup-failure (GitHub; tip: '"$(git -C "$repo" rev-parse origin/lookup-failure)""; default: ""$(git -C "$repo" rev-parse refs/heads/master)""; cause: GitHub PR state read/projection failed (status 1))"* ]]
    [[ "$output" == *"Inspected: 2 | Would delete: 0 | Would retain: 1 | Partial: 0 | Failed: 1"* ]]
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

    run_prune env \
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

    assert_prune_counts '0,0,0,1,0,0'
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"ERROR: GitHub merge verification requires the GitHub CLI 'gh' on PATH."* ]]
    [[ "$output" == *"Operation failed; item totals unavailable"* ]]
    local github_report="${output#*GitHub branches — scope: live origin refs/heads/*}"
    github_report="${github_report%%Local tracking refs*}"
    [[ "$github_report" != *'Inspected:'* ]]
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
    git -C "$repo" merge --squash "squash-work" >/dev/null
    git -C "$repo" commit -qm "Squash fixture"
    git -C "$repo" worktree add "$worktree" squash-work >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"squash-work","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — attached worktree [1]:"*$'\n  refs/heads/squash-work (worktree: '*"/squash-worktree"* ]]
    [[ "$output" == *"Retained — attached worktree [1]:"*$'\n  refs/heads/squash-work (GitHub; worktree: '*"/squash-worktree"* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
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
    git -C "$repo" merge --squash "squash-work" >/dev/null
    git -C "$repo" commit -qm "Squash fixture"

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"squash-work","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,1,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Deleted [1]:"*$'\n  refs/heads/squash-work'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    assert_ref_absent "$repo" refs/heads/squash-work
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,0,0' 1
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"Failed — verification unavailable; preserved [1]:"*$'\n  refs/heads/lookup-failure'* ]]
    [[ "$output" == *"Inspected: 2 | Would delete: 0 | Would retain: 1 | Partial: 0 | Failed: 1"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Default branch: master"* ]]
    [[ "$output" == *"Would remove worktree; local branch deletion conditional on apply checks [1]:"*"/merged-worktree (refs/heads/merged-work)"* ]]
    [[ "$output" == *"Would retain — current/default [1]:"*"/repo (refs/heads/master)"* ]]
    [[ "$output" == *"Inspected: 2 | Would remove worktree: 1 | Would retain: 1 | Partial: 0 | Failed: 0"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,1,1'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Removed worktree and local branch [1]:"*"/merged-worktree (refs/heads/merged-work)"* ]]
    [[ "$output" == *"Removed completely: 1"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    [ ! -e "$worktree" ]
    assert_ref_absent "$repo" refs/heads/merged-work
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

    run_prune env \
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

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 1 ]
    [[ "$output" == *"Failed — invalid linked metadata; preserved [1]:"* ]]
    [[ "$stderr" != *"fatal: not a git repository"* ]]
    [[ "$output" == *"Inspected: 1 | Removed completely: 0 | Retained: 0 | Partial: 0 | Failed: 1"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_worktree_prune_delete_branch() {
                printf -v branch_refusal "%s" "simulated branch delete failure"
                return 1
            }
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,1'
    [ "$status" -eq 1 ]
    [[ "$output" == *"Partial — worktree removed, local branch retained [1]:"*"/merged-worktree (refs/heads/merged-work;"* ]]
    [[ "$output" == *"refs/heads/merged-work; expected tip: $(git -C "$repo" rev-parse refs/heads/merged-work); tip: $(git -C "$repo" rev-parse refs/heads/merged-work); cause: simulated branch delete failure)"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 0 | Retained: 1 | Partial: 1 | Failed: 0"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '0,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — dirty [1]:"*"/dirty-worktree (refs/heads/dirty-work)"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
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
    prune_rest_response '[]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — no PR uses this exact source-branch name [1]:"*"/unmerged-worktree (refs/heads/unmerged-work)"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 0 | Retained: 2 | Partial: 0 | Failed: 0"* ]]
    [[ "$output" == *"Retained — no PR uses this exact source-branch name [1]:"* ]]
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

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -e -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,0,0' 1
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"failed to connect to api.github.com"* ]]
    [[ "$output" == *"Failed — verification unavailable; preserved [1]:"*"/lookup-failure-worktree (refs/heads/lookup-failure; tip: $(git -C "$repo" rev-parse refs/heads/lookup-failure); default: $(git -C "$repo" rev-parse refs/heads/master); cause: GitHub PR state read/projection failed (status 1))"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 0 | Retained: 1 | Partial: 0 | Failed: 1"* ]]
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
    git -C "$repo" merge --squash "squash-work" >/dev/null
    git -C "$repo" commit -qm "Squash fixture"
    git -C "$repo" worktree add "$worktree" squash-work >/dev/null 2>&1

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1,"state":"closed","head":{"ref":"squash-work","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":"2026-08-09T20:44:31Z"}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,1,1'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Removed worktree and local branch [1]:"*"/squash-worktree (refs/heads/squash-work)"* ]]
    [[ "$output" == *"Removed completely: 1"* ]]
    [[ "$output" == *"Inspected: 2 | Removed completely: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    [ ! -e "$worktree" ]
    assert_ref_absent "$repo" refs/heads/squash-work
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

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1939,"state":"closed","head":{"ref":"closed-remote","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":"2026-08-08T20:44:31Z","merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --yes
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — closed-unmerged [1]:"*$'\n  refs/heads/closed-remote (GitHub; PR #1939; closed 2026-08-08; '*" days ago)"* ]]
    [[ "$output" == *"Retained — closed-unmerged [1]:"* ]]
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

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1939,"state":"closed","head":{"ref":"closed-remote","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":"2026-08-08T20:44:31Z","merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --closed-unmerged --yes
        ' bash "$repo"

    assert_prune_counts '1,1,1,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Deleted — closed-unmerged selected [1]:"*$'\n  refs/heads/closed-remote (GitHub; PR #1939'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    assert_remote_branch_absent "$repo" closed-remote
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

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":2020,"state":"open","head":{"ref":"open-remote","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":null,"merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --remote --closed-unmerged --yes
        ' bash "$repo"

    assert_prune_counts '1,1,0,1,0,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Retained — open PR [1]:"*$'\n  refs/heads/open-remote (GitHub; PR #2020)'* ]]
    [[ "$output" != *"Deleted [1]:"*$'\n  refs/heads/open-remote (GitHub'* ]]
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

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1939,"state":"closed","head":{"ref":"closed-local","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":"2026-08-08T20:44:31Z","merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main branch prune --closed-unmerged --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,1,0'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Deleted — closed-unmerged selected [1]:"*$'\n  refs/heads/closed-local'* ]]
    [[ "$output" == *"Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0"* ]]
    assert_ref_absent "$repo" refs/heads/closed-local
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

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "api" && "$2" == "repos/{owner}/{repo}/pulls" ]]; then
    prune_rest_response '[{"number":1939,"state":"closed","head":{"ref":"closed-work","repo":{"full_name":"fixture/base"}},"base":{"repo":{"full_name":"fixture/base"}},"closed_at":"2026-08-08T20:44:31Z","merged_at":null}]' "$@"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run_prune env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main worktree prune --closed-unmerged --yes
        ' bash "$repo"

    assert_prune_counts '1,0,0,0,1,1'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Removed worktree and local branch — closed-unmerged selected [1]:"*"/closed-worktree (refs/heads/closed-work;"* ]]
    [[ "$output" == *"remote branch retained)"* ]]
    [ ! -e "$worktree" ]
    assert_ref_absent "$repo" refs/heads/closed-work
}

prune_expected_branch() {
    case "$1" in
        base-preview) cat <<'EXPECTED'
Mode: PREVIEW
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Would delete: 1 | Would retain: 5 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-local
Would retain — current/default [1]:
  refs/heads/main
Would retain — open PR [1]:
  refs/heads/open-local (PR #101)
Would retain — closed-unmerged [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Would retain — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Would retain — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Would delete: 1 | Would retain: 4 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-remote (GitHub)
Would retain — current/default [1]:
  refs/heads/main (GitHub)
Would retain — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Would retain — closed-unmerged [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Would retain — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 5 | Inspected direct refs: 4 | Excluded symbolic aliases: 1
Inspected: 4 | Would remove locally: 2 | Would retain: 2 | Partial: 0 | Failed: 0
Would prune locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Would retain — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
Run with --yes to apply these changes.
EXPECTED
            ;;
        base-apply) cat <<'EXPECTED'
Mode: APPLY
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Deleted: 1 | Retained: 5 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-local
Retained — current/default [1]:
  refs/heads/main
Retained — open PR [1]:
  refs/heads/open-local (PR #101)
Retained — closed-unmerged [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Retained — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Retained — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Deleted: 1 | Retained: 4 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-remote (GitHub)
Retained — current/default [1]:
  refs/heads/main (GitHub)
Retained — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Retained — closed-unmerged [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Retained — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 5 | Inspected direct refs: 4 | Excluded symbolic aliases: 1
Inspected: 4 | Removed locally: 2 | Retained: 2 | Partial: 0 | Failed: 0
Pruned locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Retained — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
EXPECTED
            ;;
        tracking-preview) cat <<'EXPECTED'
Mode: PREVIEW
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Would delete: 1 | Would retain: 5 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-local
Would retain — current/default [1]:
  refs/heads/main
Would retain — open PR [1]:
  refs/heads/open-local (PR #101)
Would retain — closed-unmerged [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Would retain — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Would retain — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Would delete: 1 | Would retain: 4 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-remote (GitHub)
Would retain — current/default [1]:
  refs/heads/main (GitHub)
Would retain — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Would retain — closed-unmerged [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Would retain — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 6 | Inspected direct refs: 5 | Excluded symbolic aliases: 1
Inspected: 5 | Would remove locally: 3 | Would retain: 2 | Partial: 0 | Failed: 0
Would remove with GitHub branch deletion — conditional on successful push [1]:
  refs/remotes/origin/merged-remote
Would prune locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Would retain — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
Run with --yes to apply these changes.
EXPECTED
            ;;
        tracking-apply) cat <<'EXPECTED'
Mode: APPLY
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Deleted: 1 | Retained: 5 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-local
Retained — current/default [1]:
  refs/heads/main
Retained — open PR [1]:
  refs/heads/open-local (PR #101)
Retained — closed-unmerged [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Retained — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Retained — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Deleted: 1 | Retained: 4 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-remote (GitHub)
Retained — current/default [1]:
  refs/heads/main (GitHub)
Retained — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Retained — closed-unmerged [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Retained — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 6 | Inspected direct refs: 5 | Excluded symbolic aliases: 1
Inspected: 5 | Removed locally: 3 | Retained: 2 | Partial: 0 | Failed: 0
Removed with GitHub branch deletion [1]:
  refs/remotes/origin/merged-remote
Pruned locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Retained — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
EXPECTED
            ;;
        closed-preview) cat <<'EXPECTED'
Mode: PREVIEW
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Would delete: 2 | Would retain: 4 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-local
Would delete — closed-unmerged selected [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Would retain — current/default [1]:
  refs/heads/main
Would retain — open PR [1]:
  refs/heads/open-local (PR #101)
Would retain — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Would retain — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Would delete: 2 | Would retain: 3 | Partial: 0 | Failed: 0
Would delete [1]:
  refs/heads/merged-remote (GitHub)
Would delete — closed-unmerged selected [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Would retain — current/default [1]:
  refs/heads/main (GitHub)
Would retain — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Would retain — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 5 | Inspected direct refs: 4 | Excluded symbolic aliases: 1
Inspected: 4 | Would remove locally: 2 | Would retain: 2 | Partial: 0 | Failed: 0
Would prune locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Would retain — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
Run with --yes to apply these changes.
EXPECTED
            ;;
        closed-apply) cat <<'EXPECTED'
Mode: APPLY
Default branch: main

Local branches — scope: refs/heads/*
Inspected: 6 | Deleted: 2 | Retained: 4 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-local
Deleted — closed-unmerged selected [1]:
  refs/heads/closed-local (PR #102; closed 2026-10-14; 50 days ago)
Retained — current/default [1]:
  refs/heads/main
Retained — open PR [1]:
  refs/heads/open-local (PR #101)
Retained — no PR uses this exact source-branch name [1]:
  refs/heads/review-alias
Retained — attached worktree [1]:
  refs/heads/attached (worktree: <peer>/attached)
Attachment is a secondary attribute; earlier PR-state retention may not evaluate it.
Hint: run `basectl gh worktree prune` to preview these worktrees, then `basectl gh worktree prune --yes` and rerun this command.

GitHub branches — scope: live origin refs/heads/*
Inspected: 5 | Deleted: 2 | Retained: 3 | Partial: 0 | Failed: 0
Deleted [1]:
  refs/heads/merged-remote (GitHub)
Deleted — closed-unmerged selected [1]:
  refs/heads/closed-remote (GitHub; PR #202; closed 2026-10-14; 50 days ago)
Retained — current/default [1]:
  refs/heads/main (GitHub)
Retained — open PR [1]:
  refs/heads/open-remote (GitHub; PR #201)
Retained — attached worktree [1]:
  refs/heads/attached (GitHub; worktree: <peer>/attached)

Local tracking refs — scope: refs/remotes/origin/*
Baseline refs: 5 | Inspected direct refs: 4 | Excluded symbolic aliases: 1
Inspected: 4 | Removed locally: 2 | Retained: 2 | Partial: 0 | Failed: 0
Pruned locally — no longer on origin [2]:
  refs/remotes/origin/gone-a
  refs/remotes/origin/gone-b
Retained — still on origin [2]:
  refs/remotes/origin/main
  refs/remotes/origin/open-remote
Excluded — symbolic alias; not an inspected outcome [1]:
  refs/remotes/origin/HEAD -> refs/remotes/origin/main
Tracking-ref removal does not itself delete a GitHub branch.
Command result: success (exit 0)
EXPECTED
            ;;
    esac
}

@test "S1 fixture B pins both modes, tracking baseline and closed selection" {
    local variant mode root repo remote before normalized branch absence_status
    local -a flags=()
    for variant in base tracking closed; do
        for mode in preview apply; do
            root="$TEST_TMPDIR/$variant-$mode"
            mkdir -p "$root"
            root="$(cd "$root" && pwd -P)"
            prune_branch_fixture "$root"
            flags=(--remote)
            [[ "$variant" != tracking ]] || git -C "$repo" update-ref refs/remotes/origin/merged-remote HEAD
            [[ "$variant" != closed ]] || flags+=(--closed-unmerged)
            [[ "$mode" != apply ]] || flags+=(--yes)
            before="$(prune_snapshot "$repo")"
            cd "$repo"
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$root/cache" \
                PATH="$TEST_MOCKBIN:$PATH" TZ=UTC \
                PRUNE_JSON="$root/page1.json" PRUNE_JSON_PAGE2="$root/page2.json" PRUNE_PAGES="$root/pages" \
                PRUNE_AFTER_PUSH="$root/after-push" \
                "$BASE_REPO_ROOT/bin/basectl" gh branch prune "${flags[@]}"
            [ "$status" -eq 0 ]
            normalized="${output//$root/<peer>}"
            [ "$normalized" = "$(prune_expected_branch "$variant-$mode")" ]
            [ "$(wc -l < "$root/pages")" -eq 2 ]
            [[ "$stderr" == *'Loading GitHub PR state...'*'GitHub PR state loaded (0s).'* ]]
            [[ "$stderr" == *'git ls-remote --heads origin'*'git remote prune origin'* ]]
            if [[ "$mode" == preview ]]; then
                [[ "$stderr" == *'git remote prune origin --dry-run...'*'git remote prune origin --dry-run (0s).'* ]]
                assert_prune_counts '1,1,0,1,0,0'
                [ "$(prune_snapshot "$repo")" = "$before" ]
            else
                [[ "$stderr" == *'git remote prune origin...'*'git remote prune origin (0s).'* ]]
                if [[ "$variant" == closed ]]; then assert_prune_counts '1,1,2,1,2,0'
                else assert_prune_counts '1,1,1,1,1,0'; fi
                assert_ref_absent "$repo" refs/heads/merged-local
                assert_ref_absent "$remote" refs/heads/merged-remote
                assert_ref_absent "$repo" refs/remotes/origin/merged-remote
                assert_ref_absent "$repo" refs/remotes/origin/gone-a
                assert_ref_absent "$repo" refs/remotes/origin/gone-b
                if [[ "$variant" == tracking ]]; then
                    absence_status=0
                    grep -qx 'refs/remotes/origin/merged-remote' "$root/after-push" || absence_status=$?
                    [ "$absence_status" -eq 1 ]
                    grep -qx 'refs/remotes/origin/gone-a' "$root/after-push"
                    grep -qx 'refs/remotes/origin/gone-b' "$root/after-push"
                fi
                for branch in main open-local review-alias attached; do git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; done
                for branch in main open-remote attached; do git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$branch"; done
                if [[ "$variant" == closed ]]; then
                    assert_ref_absent "$repo" refs/heads/closed-local
                    assert_ref_absent "$remote" refs/heads/closed-remote
                else
                    git -C "$repo" show-ref --verify --quiet refs/heads/closed-local
                    git --git-dir="$remote" show-ref --verify --quiet refs/heads/closed-remote
                fi
                [ -d "$root/attached" ]
                [ "$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD)" = refs/remotes/origin/main ]
                git -C "$repo" show-ref --verify --quiet refs/remotes/origin/open-remote
                [[ "$stderr" == *'git push origin --delete merged-remote'* ]]
            fi
            cd "$BASE_REPO_ROOT"
        done
    done
}

prune_expected_worktrees() {
    case "$1" in
        preview) cat <<'EXPECTED'
Mode: PREVIEW
Default branch: main
Worktrees — scope: branch-attached registrations
Registered: 9 | Inspected: 6 | Excluded detached: 3
Inspected: 6 | Would remove worktree: 2 | Would retain: 2 | Partial: 0 | Failed: 2
Would remove worktree; local branch deletion conditional on apply checks [2]:
  <peer>/merged-clean (refs/heads/merged-clean)
  <peer>/upstream-held (refs/heads/upstream-held)
Would retain — current/default [1]:
  <peer>/base (refs/heads/main)
Would retain — dirty [1]:
  <peer>/dirty (refs/heads/dirty)
Failed — verification unavailable; preserved [1]:
  <peer>/unverified (refs/heads/unverified; tip: <unverified-tip>; default: <default>; cause: GitHub PR state read/projection failed (status 1))
Failed — invalid linked metadata; preserved [1]:
  <peer>/invalid (refs/heads/invalid)
  remediation: inspect the path, then run git worktree prune for stale metadata; path and branch retained
Excluded — detached; not evaluated for removal [3]:
  <scratch>/detached-a
  <peer>/detached-b
  <scratch>/detached-c
Local-branch upstream/delete checks also run on apply; preview does not promise branch deletion.
Command result: failed (exit 1)
Resolve the reported failures and rerun before using --yes.
EXPECTED
            ;;
        apply) cat <<'EXPECTED'
Mode: APPLY
Default branch: main
Worktrees — scope: branch-attached registrations
Registered: 9 | Inspected: 6 | Excluded detached: 3
Inspected: 6 | Removed completely: 1 | Retained: 2 | Partial: 1 | Failed: 2
Removed worktree and local branch [1]:
  <peer>/merged-clean (refs/heads/merged-clean)
Partial — worktree removed, local branch retained [1]:
  <peer>/upstream-held (refs/heads/upstream-held; not fully merged to upstream)
Retained — current/default [1]:
  <peer>/base (refs/heads/main)
Retained — dirty [1]:
  <peer>/dirty (refs/heads/dirty)
Failed — verification unavailable; preserved [1]:
  <peer>/unverified (refs/heads/unverified; tip: <unverified-tip>; default: <default>; cause: GitHub PR state read/projection failed (status 1))
Failed — invalid linked metadata; preserved [1]:
  <peer>/invalid (refs/heads/invalid)
  remediation: inspect the path, then run git worktree prune for stale metadata; path and branch retained
Excluded — detached; not evaluated for removal [3]:
  <scratch>/detached-a
  <peer>/detached-b
  <scratch>/detached-c
Command result: failed (exit 1)
EXPECTED
            ;;
    esac
}

prune_worktree_fixture() {
    local root="$1" detail="$2" branch
    repo="$root/base"
    remote="$root/origin.git"
    create_tracked_repo_with_upstream "$repo" "$remote" README.md hello
    git -C "$repo" branch -m main
    git -C "$repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
    git -C "$repo" update-ref refs/remotes/origin/main HEAD
    git -C "$repo" branch upstream-held
    git -C "$repo" update-ref refs/remotes/origin/upstream-held HEAD
    git -C "$repo" branch --set-upstream-to=origin/upstream-held upstream-held >/dev/null
    echo newer >> "$repo/README.md"
    commit_all "$repo" newer
    git -C "$repo" branch -f upstream-held main
    for branch in merged-clean dirty invalid; do git -C "$repo" branch "$branch"; done
    for branch in unverified open-pr closed-pr; do
        git -C "$repo" switch -c "$branch" main >/dev/null 2>&1
        echo "$branch" > "$repo/$branch"
        commit_all "$repo" "$branch"
        git -C "$repo" switch main >/dev/null 2>&1
    done
    for branch in merged-clean upstream-held dirty invalid unverified; do
        git -C "$repo" worktree add "$root/$branch" "$branch" >/dev/null 2>&1
    done
    echo dirty > "$root/dirty/untracked"
    rm "$root/invalid/.git"
    for branch in detached-a detached-b detached-c; do
        git -C "$repo" worktree add --detach "$root/$branch" main >/dev/null 2>&1
    done
    if [[ "$detail" != base ]]; then
        for branch in open-pr closed-pr; do git -C "$repo" worktree add "$root/$branch" "$branch" >/dev/null 2>&1; done
    fi
    jq -n --arg oid "$(git -C "$repo" rev-parse HEAD)" '[
        {number:301,state:"open",head:{ref:"open-pr",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:null,merged_at:null},
        {number:302,state:"closed",head:{ref:"closed-pr",sha:$oid,repo:{full_name:"fixture/base"}},closed_at:"2026-10-14T00:00:00Z",merged_at:null}
    ]' > "$root/page1.json"
    echo '[]' > "$root/page2.json"
    jq --arg open_oid "$(git -C "$repo" rev-parse open-pr)" \
        --arg closed_oid "$(git -C "$repo" rev-parse closed-pr)" \
        'map(.base={ref:"main",repo:{full_name:"fixture/base"}} | .merge_commit_sha=null |
            if .head.ref == "open-pr" then .head.sha=$open_oid else .head.sha=$closed_oid end)' \
        "$root/page1.json" > "$root/enriched.json"
    mv "$root/enriched.json" "$root/page1.json"
    : > "$root/pages"
    prune_json_mock
}

@test "S1 fixture W pins compound outcomes, detached exclusions and PR attributes" {
    local variant mode root repo remote before normalized branch auth_requests
    local -a flags=()
    for variant in base details closed; do
        for mode in preview apply; do
            root="$TEST_TMPDIR/W-$variant-$mode"
            mkdir -p "$root"
            root="$(cd "$root" && pwd -P)"
            prune_worktree_fixture "$root" "$variant"
            auth_requests=0
            [[ "$variant" != base ]] || auth_requests=1
            flags=()
            [[ "$mode" != apply ]] || flags+=(--yes)
            [[ "$variant" != closed ]] || flags+=(--closed-unmerged)
            before="$(prune_snapshot "$repo")"
            run_prune env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" PATH="$TEST_MOCKBIN:$PATH" TZ=UTC \
                PRUNE_JSON="$root/page1.json" PRUNE_JSON_PAGE2="$root/page2.json" PRUNE_PAGES="$root/pages" \
                PRUNE_VARIANT="$variant" \
                bash -c '
                    cd "$1"
                    shift
                    source "$BASE_HOME/base_init.sh"
                    source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
                    # Failure injection only: preserve production decisions and REST projection for every other item.
                    eval "$(declare -f base_gh_branch_github_pr_state | sed "1s/base_gh_branch_github_pr_state/prune_original_pr_state/")"
                    base_gh_branch_github_pr_state() {
                        if [[ "$PRUNE_VARIANT" != base && "$1" == unverified ]]; then
                            echo "fixture verification unavailable" >&2
                            return 2
                        fi
                        prune_original_pr_state "$@"
                    }
                    if [[ "$PRUNE_VARIANT" == base ]]; then
                        gh() { echo "gh $1" >> "$PRUNE_OPERATIONS"; echo "fixture verification unavailable" >&2; return 1; }
                    fi
                    base_gh_subcommand_main worktree prune "$@"
                ' bash "$repo" "${flags[@]}"
            [ "$status" -eq 1 ]
            normalized="${output//$root/<peer>}"
            normalized="${normalized//<peer>\/detached-a/<scratch>\/detached-a}"
            normalized="${normalized//<peer>\/detached-c/<scratch>\/detached-c}"
            if [[ "$variant" == base ]]; then
                normalized="${normalized//$(git -C "$repo" rev-parse refs/heads/unverified)/<unverified-tip>}"
                normalized="${normalized//$(git -C "$repo" rev-parse refs/heads/main)/<default>}"
                [ "$normalized" = "$(prune_expected_worktrees "$mode")" ]
            else
                [ "$(wc -l < "$root/pages")" -eq 2 ]
                [[ "$output" == *'Registered: 11 | Inspected: 8 | Excluded detached: 3'* ]]
                local retain_verb=Retained
                [[ "$mode" != preview ]] || retain_verb='Would retain'
                [[ "$output" == *"$retain_verb — open PR [1]:"*"$root/open-pr (refs/heads/open-pr; PR #301)"* ]]
                if [[ "$variant" != closed ]]; then
                    [[ "$output" == *"$retain_verb — closed-unmerged [1]:"*"$root/closed-pr (refs/heads/closed-pr; PR #302; closed 2026-10-14; 50 days ago)"* ]]
                fi
                [[ "$output" == *'PR #302; closed 2026-10-14; 50 days ago'* ]]
                if [[ "$variant" == closed ]]; then
                    if [[ "$mode" == preview ]]; then
                        [[ "$output" == *'Inspected: 8 | Would remove worktree: 3 | Would retain: 3 | Partial: 0 | Failed: 2'* ]]
                        [[ "$output" == *'Would remove worktree; local branch deletion conditional on apply checks — closed-unmerged selected [1]:'* ]]
                    else
                        [[ "$output" == *'Inspected: 8 | Removed completely: 2 | Retained: 3 | Partial: 1 | Failed: 2'* ]]
                        [[ "$output" == *'Removed worktree and local branch — closed-unmerged selected [1]:'* ]]
                    fi
                    [[ "$output" == *'PR #302; closed 2026-10-14; 50 days ago; remote branch retained)'* ]]
                elif [[ "$mode" == preview ]]; then
                    [[ "$output" == *'Inspected: 8 | Would remove worktree: 2 | Would retain: 4 | Partial: 0 | Failed: 2'* ]]
                else
                    [[ "$output" == *'Inspected: 8 | Removed completely: 1 | Retained: 4 | Partial: 1 | Failed: 2'* ]]
                fi
            fi
            if [[ "$mode" == preview ]]; then
                assert_prune_counts '1,0,0,0,0,0' "$auth_requests"
                [ "$(prune_snapshot "$repo")" = "$before" ]
            else
                if [[ "$variant" == closed ]]; then assert_prune_counts '1,0,0,0,2,3' "$auth_requests"
                else assert_prune_counts '1,0,0,0,1,2' "$auth_requests"; fi
                [ ! -e "$root/merged-clean" ]
                [ ! -e "$root/upstream-held" ]
                assert_ref_absent "$repo" refs/heads/merged-clean
                git -C "$repo" show-ref --verify --quiet refs/heads/upstream-held
                if [[ "$variant" == closed ]]; then
                    [ ! -e "$root/closed-pr" ]
                    assert_ref_absent "$repo" refs/heads/closed-pr
                elif [[ "$variant" == details ]]; then
                    [ -d "$root/closed-pr" ]
                    git -C "$repo" show-ref --verify --quiet refs/heads/closed-pr
                fi
                for branch in dirty invalid unverified detached-a detached-b detached-c; do [ -d "$root/$branch" ]; done
                for branch in main dirty invalid unverified; do git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; done
                git -C "$repo" show-ref --verify --quiet refs/heads/open-pr
                [[ "$variant" == base ]] || [ -d "$root/open-pr" ]
                [ "$(cat "$root/dirty/untracked")" = dirty ]
            fi
        done
    done
}

@test "S1 upstream refusal alone remains a partial outcome and exit 1" {
    local repo="$TEST_TMPDIR/base" remote="$TEST_TMPDIR/origin.git" worktree="$TEST_TMPDIR/held"
    create_tracked_repo_with_upstream "$repo" "$remote" README.md hello
    git -C "$repo" branch held
    git -C "$repo" update-ref refs/remotes/origin/held HEAD
    git -C "$repo" branch --set-upstream-to=origin/held held >/dev/null
    echo newer >> "$repo/README.md"
    commit_all "$repo" newer
    git -C "$repo" branch -f held HEAD
    git -C "$repo" worktree add "$worktree" held >/dev/null 2>&1
    cd "$repo"
    run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$TEST_TMPDIR/cache" "$BASE_REPO_ROOT/bin/basectl" gh worktree prune --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *'Inspected: 2 | Removed completely: 0 | Retained: 1 | Partial: 1 | Failed: 0'* ]]
    [ ! -e "$worktree" ]
    git show-ref --verify --quiet refs/heads/held
    assert_prune_counts '0,0,0,0,0,1'
}

@test "S1 public launcher zero-request runs emit no invented network phases" {
    local repo="$TEST_TMPDIR/base" before mode command
    init_git_repo "$repo"
    echo hello > "$repo/README.md"
    commit_all "$repo" initial
    cd "$repo"
    before="$(prune_snapshot "$repo")"
    for mode in preview apply; do
        for command in branch worktree; do
            local -a flags=()
            [[ "$mode" != apply ]] || flags+=(--yes)
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$TEST_TMPDIR/cache" "$BASE_REPO_ROOT/bin/basectl" gh "$command" prune "${flags[@]}"
            [ "$status" -eq 0 ]
            [[ "$stderr" != *'Loading GitHub PR state'* ]]
            [[ "$stderr" != *'git push origin --delete'* ]]
            [[ "$stderr" != *'git ls-remote'* ]]
            [ "$(prune_snapshot "$repo")" = "$before" ]
            assert_prune_counts '0,0,0,0,0,0'
        done
    done
}

@test "S1 unavailable verification preserves the known item in both modes" {
    local repo="$TEST_TMPDIR/base" before mode
    local -a flags=()
    init_git_repo "$repo"
    echo hello > "$repo/README.md"
    commit_all "$repo" initial
    git -C "$repo" switch -c unverified >/dev/null 2>&1
    echo ahead > "$repo/ahead"
    commit_all "$repo" ahead
    git -C "$repo" switch master >/dev/null 2>&1
    cat > "$TEST_MOCKBIN/gh" <<'MOCK'
#!/usr/bin/env bash
printf 'fixture API unavailable\n' >&2
exit 1
MOCK
    chmod +x "$TEST_MOCKBIN/gh"
    cd "$repo"
    before="$(prune_snapshot "$repo")"
    for mode in preview apply; do
        flags=()
        [[ "$mode" != apply ]] || flags+=(--yes)
        run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$TEST_TMPDIR/cache" PATH="$TEST_MOCKBIN:$PATH" \
            "$BASE_REPO_ROOT/bin/basectl" gh branch prune "${flags[@]}"
        [ "$status" -eq 1 ]
        [[ "$output" == *'Failed — verification unavailable; preserved [1]:'*$'\n  refs/heads/unverified'* ]]
        [[ "$output" == *'Partial: 0 | Failed: 1'* ]]
        [[ "$stderr" == *'fixture API unavailable'*'GitHub PR state load failed (0s).'* ]]
        [[ "$output" != *'Would retain — no PR uses this exact source-branch name'* ]]
        [[ "$output" != *'Retained — no PR uses this exact source-branch name'* ]]
        [ "$(prune_snapshot "$repo")" = "$before" ]
        assert_prune_counts '1,0,0,0,0,0' 1
    done
}

@test "S1 whole-operation failures keep causes, real status and unavailable totals" {
    local root="$TEST_TMPDIR/whole" repo remote before mode failure domain
    local -a flags=()
    prune_branch_fixture "$root"
    # Keep every branch retained, so only the selected inventory/prune operation fails.
    jq 'map(if .head.ref == "merged-remote" then .state="open" | .merged_at=null | .closed_at=null else . end)' \
        "$root/page2.json" > "$root/retained.json"
    cd "$repo"
    before="$(prune_snapshot "$repo")"
    for failure in list prune prune128; do
        for mode in preview apply; do
            flags=(--remote)
            [[ "$mode" != apply ]] || flags+=(--yes)
            # Remove local deletion candidate before the invocation; snapshot that exact baseline.
            git update-ref -d refs/heads/merged-local
            before="$(prune_snapshot "$repo")"
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$root/cache" PATH="$TEST_MOCKBIN:$PATH" \
                PRUNE_JSON="$root/page1.json" PRUNE_JSON_PAGE2="$root/retained.json" PRUNE_PAGES="$root/pages" \
                PRUNE_FAIL_LIST="$([[ "$failure" == list ]] && echo 1 || echo 0)" \
                PRUNE_FAIL_PRUNE="$(case "$failure" in prune) echo 1;; prune128) echo 128;; *) echo 0;; esac)" \
                "$BASE_REPO_ROOT/bin/basectl" gh branch prune "${flags[@]}"
            [ "$status" -eq 1 ]
            [[ "$stderr" == *"fixture $([[ "$failure" == list ]] && echo inventory || echo prune) failure"* ]]
            if [[ "$failure" == list ]]; then
                domain="${output#*GitHub branches —}"
                domain="${domain%%Local tracking refs*}"
                [[ "$domain" == *'Operation failed; item totals unavailable'* ]]
                [[ "$domain" != *'Inspected:'* ]]
                # Existing remote prune still runs even after remote inventory failure.
                if [[ "$mode" == apply ]]; then
                    assert_ref_absent "$repo" refs/remotes/origin/gone-a
                    assert_ref_absent "$repo" refs/remotes/origin/gone-b
                else
                    [ "$(prune_snapshot "$repo")" = "$before" ]
                fi
            else
                [[ "$output" == *'Failed — verification unavailable; preserved'* ]]
                [ "$(prune_snapshot "$repo")" = "$before" ]
            fi
            git show-ref --verify --quiet refs/heads/attached
            [ -d "$root/attached" ]
            git --git-dir="$remote" show-ref --verify --quiet refs/heads/merged-remote
            assert_prune_counts '1,1,0,1,0,0'
        done
    done
}

@test "S1 failed push reports actual tracking presence rather than predicted removal" {
    local root="$TEST_TMPDIR/refused-push" repo remote
    prune_branch_fixture "$root"
    git -C "$repo" update-ref refs/remotes/origin/merged-remote HEAD
    cd "$repo"
    run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$root/cache" PATH="$TEST_MOCKBIN:$PATH" \
        PRUNE_JSON="$root/page1.json" PRUNE_JSON_PAGE2="$root/page2.json" PRUNE_PAGES="$root/pages" PRUNE_FAIL_PUSH=128 \
        "$BASE_REPO_ROOT/bin/basectl" gh branch prune --remote --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *'Failed — git push origin --delete failed [1]:'* ]]
    [[ "$stderr" == *'fixture push refusal'*'git push origin --delete merged-remote failed (0s).'* ]]
    [[ "$output" == *'Inspected: 5 | Removed locally: 2 | Retained: 3 | Partial: 0 | Failed: 0'* ]]
    [[ "$output" != *'Removed with GitHub branch deletion [1]:'* ]]
    git show-ref --verify --quiet refs/remotes/origin/merged-remote
    git --git-dir="$remote" show-ref --verify --quiet refs/heads/merged-remote
    assert_ref_absent "$repo" refs/remotes/origin/gone-a
    assert_ref_absent "$repo" refs/remotes/origin/gone-b
    assert_ref_absent "$repo" refs/heads/merged-local
    for branch in main closed-local open-local review-alias attached; do git show-ref --verify --quiet "refs/heads/$branch"; done
    for branch in main closed-remote open-remote attached; do git --git-dir="$remote" show-ref --verify --quiet "refs/heads/$branch"; done
    [ -d "$root/attached" ]
    assert_prune_counts '1,1,1,1,1,0'
}

@test "S1 tracking HEAD is inspected when direct and absent aliases stay zero" {
    local repo="$TEST_TMPDIR/base" remote="$TEST_TMPDIR/origin.git" before mode alias
    local -a flags=()
    create_tracked_repo_with_upstream "$repo" "$remote" README.md hello
    cd "$repo"
    for alias in absent direct; do
        if [[ "$alias" == direct ]]; then
            git update-ref refs/remotes/origin/HEAD HEAD
            git --git-dir="$remote" update-ref refs/heads/HEAD HEAD
        fi
        for mode in preview apply; do
            flags=(--remote)
            [[ "$mode" != apply ]] || flags+=(--yes)
            before="$(prune_snapshot "$repo")"
            # The direct HEAD has no PR and must be retained, using the real JSON projection.
            echo '[]' > "$TEST_TMPDIR/page.json"
            : > "$TEST_TMPDIR/pages"
            prune_json_mock
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$TEST_TMPDIR/cache" PATH="$TEST_MOCKBIN:$PATH" \
                PRUNE_JSON="$TEST_TMPDIR/page.json" PRUNE_PAGES="$TEST_TMPDIR/pages" \
                "$BASE_REPO_ROOT/bin/basectl" gh branch prune "${flags[@]}"
            [ "$status" -eq 0 ]
            [[ "$output" == *'Excluded symbolic aliases: 0'* ]]
            [[ "$output" != *'Excluded — symbolic alias;'* ]]
            [ "$(prune_snapshot "$repo")" = "$before" ]
            if [[ "$alias" == direct ]]; then
                [[ "$output" == *'Baseline refs: 2 | Inspected direct refs: 2'* ]]
                git show-ref --verify --quiet refs/remotes/origin/HEAD
                assert_prune_counts '1,1,0,1,0,0'
            else
                assert_prune_counts '0,1,0,1,0,0'
            fi
        done
    done
}

@test "S1 elapsed diagnostics clamp a backward clock without external date" {
    run_prune env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" bash -c '
        source "$BASE_HOME/base_init.sh"
        source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
        base_gh_prune_phase_end "fixture phase" 1796256005 0
    '
    [ "$status" -eq 0 ]
    [ "$output" = '' ]
    [ "$stderr" = 'fixture phase (0s).' ]
    assert_prune_counts '0,0,0,0,0,0'
}

@test "S1 local inventory failures report unavailable totals and preserve legacy zero exit" {
    local repo="$TEST_TMPDIR/base" before command
    init_git_repo "$repo"
    echo hello > "$repo/README.md"
    commit_all "$repo" initial
    before="$(prune_snapshot "$repo")"
    for command in branch worktree; do
        run_prune env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" \
            bash -c '
                cd "$1"
                source "$BASE_HOME/base_init.sh"
                source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
                if [[ "$2" == branch ]]; then
                    git() {
                        if [[ "$1" == branch && "$2" == "--format=%(refname)" ]]; then
                            echo "fixture local inventory failure" >&2
                            return 1
                        fi
                        "$PRUNE_REAL_GIT" "$@"
                    }
                else
                    base_gh_list_worktree_branches() { echo "fixture local inventory failure" >&2; return 1; }
                fi
                base_gh_subcommand_main "$2" prune
            ' bash "$repo" "$command"
        [ "$status" -eq 0 ]
        [[ "$output" == *'Operation failed; item totals unavailable'* ]]
        [[ "$output" == *'Command result: failed (exit 0)'* ]]
        [[ "$output" == *'Resolve the reported failures and rerun before using --yes.'* ]]
        [[ "$output" != *'Inspected:'* ]]
        [[ "$stderr" == *'fixture local inventory failure'* ]]
        [ "$(prune_snapshot "$repo")" = "$before" ]
        assert_prune_counts '0,0,0,0,0,0'
    done
}

@test "S1 grouped rows preserve PR lists and omit unavailable dates without extra requests" {
    local root="$TEST_TMPDIR/lists" repo remote before
    prune_branch_fixture "$root"
    jq '. + [.[0] | .number=105] | map(if .head.ref == "closed-local" then .closed_at=null else . end)' \
        "$root/page1.json" > "$root/lists.json"
    cd "$repo"
    before="$(prune_snapshot "$repo")"
    run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$root/cache" PATH="$TEST_MOCKBIN:$PATH" \
        PRUNE_JSON="$root/lists.json" PRUNE_JSON_PAGE2="$root/page2.json" PRUNE_PAGES="$root/pages" \
        "$BASE_REPO_ROOT/bin/basectl" gh branch prune --remote
    [ "$status" -eq 0 ]
    [[ "$output" == *'refs/heads/open-local (PR #101,105)'* ]]
    [[ "$output" == *'refs/heads/closed-local (PR #102)'* ]]
    [[ "$output" != *'refs/heads/closed-local (PR #102; closed'* ]]
    [ "$(prune_snapshot "$repo")" = "$before" ]
    [ "$(wc -l < "$root/pages")" -eq 2 ]
    [ "$(awk '/^Loading GitHub PR state/ {n++} END {print n+0}' <<< "$stderr")" -eq 1 ]
    assert_prune_counts '1,1,0,1,0,0'
}

@test "S1 an incomplete local inventory still processes emitted items as before" {
    local command repo worktree before
    for command in branch worktree; do
        repo="$TEST_TMPDIR/$command/base"
        worktree="$TEST_TMPDIR/$command/merged"
        init_git_repo "$repo"
        echo hello > "$repo/README.md"
        commit_all "$repo" initial
        git -C "$repo" branch merged
        if [[ "$command" == worktree ]]; then git -C "$repo" worktree add "$worktree" merged >/dev/null 2>&1; fi
        run_prune env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" \
            PRUNE_EMITTED_REPO="$repo" PRUNE_EMITTED_WORKTREE="$worktree" \
            bash -c '
                cd "$1"
                source "$BASE_HOME/base_init.sh"
                source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
                if [[ "$2" == branch ]]; then
                    git() {
                        if [[ "$1" == branch && "$2" == "--format=%(refname)" ]]; then
                            printf "refs/heads/master\nrefs/heads/merged\n"
                            echo "fixture incomplete inventory" >&2
                            return 1
                        fi
                        # Keep counting the actual delete through the same instrumentation.
                        if [[ "$1" == update-ref && "$2" == -d && "$3" == refs/heads/* ]]; then echo branch-delete >> "$PRUNE_OPERATIONS"; fi
                        "$PRUNE_REAL_GIT" "$@"
                    }
                else
                    base_gh_list_worktree_branches() {
                        printf "%s\tmaster\n%s\tmerged\n" "$PRUNE_EMITTED_REPO" "$PRUNE_EMITTED_WORKTREE"
                        echo "fixture incomplete inventory" >&2
                        return 1
                    }
                fi
                base_gh_subcommand_main "$2" prune --yes
            ' bash "$repo" "$command" "$worktree"
        [ "$status" -eq 0 ]
        [[ "$output" == *'Operation failed; item totals unavailable'* ]]
        [[ "$output" != *'Inspected:'* ]]
        assert_ref_absent "$repo" refs/heads/merged
        git -C "$repo" show-ref --verify --quiet refs/heads/master
        [ -d "$repo" ]
        if [[ "$command" == worktree ]]; then
            [ ! -e "$worktree" ]
            assert_prune_counts '0,0,0,0,1,1'
        else
            assert_prune_counts '0,0,0,0,1,0'
        fi
    done
}

@test "S1 remote zero-candidate runs reconcile an empty tracking inventory and a dangling HEAD" {
    local repo="$TEST_TMPDIR/base" remote="$TEST_TMPDIR/origin.git" before mode alias
    local -a flags=()
    init_git_repo "$repo"
    echo hello > "$repo/README.md"
    commit_all "$repo" initial
    git init --bare "$remote" >/dev/null 2>&1
    git --git-dir="$remote" fetch "$repo" refs/heads/master:refs/heads/master >/dev/null 2>&1
    git -C "$repo" remote add origin "$remote"
    cd "$repo"
    for alias in absent dangling; do
        if [[ "$alias" == dangling ]]; then git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/missing; fi
        for mode in preview apply; do
            flags=(--remote)
            [[ "$mode" != apply ]] || flags+=(--yes)
            before="$(prune_snapshot "$repo")"
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
                "$BASE_REPO_ROOT/bin/basectl" gh branch prune "${flags[@]}"
            [ "$status" -eq 0 ]
            [[ "$output" == *'Inspected: 0 | '*': 0 | '*': 0 | Partial: 0 | Failed: 0'* ]]
            if [[ "$alias" == dangling ]]; then
                [[ "$output" == *'Baseline refs: 1 | Inspected direct refs: 0 | Excluded symbolic aliases: 1'* ]]
                [[ "$output" == *'refs/remotes/origin/HEAD -> refs/remotes/origin/missing'* ]]
                [ "$(git symbolic-ref refs/remotes/origin/HEAD)" = refs/remotes/origin/missing ]
            else
                [[ "$output" == *'Baseline refs: 0 | Inspected direct refs: 0 | Excluded symbolic aliases: 0'* ]]
            fi
            [[ "$stderr" != *'Loading GitHub PR state'* ]]
            [ "$(prune_snapshot "$repo")" = "$before" ]
            assert_prune_counts '0,1,0,1,0,0'
        done
    done
}

# Extend the pinned B/W fixtures with fixed PR evidence. These arrays are
# fixture observations, independent of the production classifier and live refs.
prune_matrix_pr() {
    local number="$1" branch="$2" kind="$3" head="$4" merge="${5:-}" identity="${6-fixture/base}"
    jq --argjson number "$number" --arg branch "$branch" --arg kind "$kind" \
        --arg head "$head" --arg merge "$merge" --arg identity "$identity" '
        . + [{number:$number,state:"closed",closed_at:"2026-10-14T00:00:00Z",
          merged_at:(if $kind == "merged" then "2026-10-14T00:00:00Z" else null end),
          head:{ref:$branch,sha:$head,repo:(if $identity == "null" then null else {full_name:$identity} end)},
          base:{ref:"main"},merge_commit_sha:(if $merge == "" then null else $merge end)}]' \
        "$root/page2.json" > "$root/added.json"
    mv "$root/added.json" "$root/page2.json"
}

prune_matrix_commit() {
    local branch="$1" suffix="$2"
    git -C "$repo" switch -q "$branch"
    echo "$suffix" > "$repo/$branch-$suffix"
    commit_all "$repo" "$branch $suffix"
    matrix_tips["$branch"]="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q main
}

prune_matrix_fixture() {
    local domain="$1" branch number
    for branch in safety-d safety-e-fork safety-e-null safety-f safety-a safety-u safety-bad; do
        git -C "$repo" branch "$branch" main
        prune_matrix_commit "$branch" original
        matrix_heads["$branch"]="${matrix_tips[$branch]}"
        case "$branch" in
            safety-d|safety-a|safety-u)
                git -C "$repo" merge --squash "$branch" >/dev/null
                git -C "$repo" commit -qm "Squash $branch"
                matrix_merges["$branch"]="$(git -C "$repo" rev-parse HEAD)"
                prune_matrix_commit "$branch" later
                case "$branch" in
                    safety-d)
                        prune_matrix_pr 31 "$branch" merged "${matrix_heads[$branch]}" "${matrix_merges[$branch]}"
                        prune_matrix_pr 32 "$branch" closed "${matrix_tips[$branch]}" ;;
                    safety-a) prune_matrix_pr 71 "$branch" merged "${matrix_heads[$branch]}" "${matrix_merges[$branch]}" ;;
                    safety-u) prune_matrix_pr 72 "$branch" merged "${matrix_tips[$branch]}" "${matrix_merges[$branch]}" ;;
                esac ;;
            safety-e-fork) prune_matrix_pr 61 "$branch" merged "${matrix_heads[$branch]}" "$(git -C "$repo" rev-parse HEAD)" someone-else/base ;;
            safety-e-null) prune_matrix_pr 62 "$branch" merged "${matrix_heads[$branch]}" "$(git -C "$repo" rev-parse HEAD)" null ;;
            safety-f)
                prune_matrix_pr 51 "$branch" closed "${matrix_heads[$branch]}"
                prune_matrix_commit "$branch" later ;;
            safety-bad)
                matrix_merges["$branch"]="$(git -C "$repo" rev-parse HEAD)"
                prune_matrix_pr 73 "$branch" merged 1111111111111111111111111111111111111111 "${matrix_merges[$branch]}" ;;
        esac
        git -C "$repo" push -q origin "$branch"
        if [[ "$domain" == W ]]; then git -C "$repo" worktree add -q "$root/$branch" "$branch"; fi
    done
    if [[ "$domain" == W ]]; then
        # Preserve W's known unverified item using missing API evidence, without
        # replacing production functions in this public-launcher safety variant.
        prune_matrix_pr 74 unverified merged - "$(git -C "$repo" rev-parse HEAD)"
    fi
    matrix_default="$(git -C "$repo" rev-parse refs/heads/main)"
}

prune_group() {
    awk -v header="$2" '$0 == header {found=1; print; next} found && /^  / {print; next} found {exit}' <<< "$1"
}

prune_matrix_row() {
    local domain="$1" branch="$2" attrs="$3"
    case "$domain" in
        local) printf '  refs/heads/%s (%s)\n' "$branch" "$attrs" ;;
        github) printf '  refs/heads/%s (GitHub; %s)\n' "$branch" "$attrs" ;;
        worktree) printf '  %s/%s (refs/heads/%s; %s)\n' "$root" "$branch" "$branch" "$attrs" ;;
    esac
}

prune_matrix_expected() {
    local domain="$1" verb="$2" key="$3" branch
    case "$key" in
        closed_unmerged)
            if [[ "$domain" == worktree ]]; then printf '%s — closed-unmerged [1]:\n' "$verb"
            else
                printf '%s — closed-unmerged [2]:\n' "$verb"
                if [[ "$domain" == local ]]; then prune_matrix_row "$domain" closed-local 'PR #102; closed 2026-10-14; 50 days ago'
                else prune_matrix_row "$domain" closed-remote 'PR #202; closed 2026-10-14; 50 days ago'; fi
            fi
            prune_matrix_row "$domain" safety-d "PR #32; closed 2026-10-14; 50 days ago; older merged PR #31; tip: ${matrix_tips[safety-d]}; recorded head: ${matrix_tips[safety-d]}; cause: older merged head does not cover current tip" ;;
        closed_tip_uncovered)
            printf '%s — current tip not covered by closed PR head [1]:\n' "$verb"
            prune_matrix_row "$domain" safety-f "PR #51; closed 2026-10-14; 50 days ago; tip: ${matrix_tips[safety-f]}; recorded head: ${matrix_heads[safety-f]}; cause: tip is neither equal to nor an ancestor of recorded head" ;;
        head_repository)
            printf '%s — PR head repository ineligible [2]:\n' "$verb"
            prune_matrix_row "$domain" safety-e-fork "PR #61; head repository: someone-else/base; target repository: fixture/base; tip: ${matrix_tips[safety-e-fork]}; cause: repository mismatch"
            prune_matrix_row "$domain" safety-e-null "PR #62; head repository: null; target repository: fixture/base; tip: ${matrix_tips[safety-e-null]}; cause: null head repository" ;;
        tip_uncovered)
            printf '%s — current tip not covered by merged PR head [1]:\n' "$verb"
            prune_matrix_row "$domain" safety-a "PR #71; tip: ${matrix_tips[safety-a]}; recorded head: ${matrix_heads[safety-a]}; merge result: ${matrix_merges[safety-a]}; default: $matrix_default" ;;
        head_uncorroborated)
            printf '%s — reported PR head not corroborated [1]:\n' "$verb"
            prune_matrix_row "$domain" safety-u "PR #72; tip: ${matrix_tips[safety-u]}; recorded head: ${matrix_tips[safety-u]}; merge result: ${matrix_merges[safety-u]}; default: $matrix_default; cause: merge-tree result differs" ;;
    esac
}

@test "S1 combined B/W safety variant pins coverage groups and disjoint outcomes" {
    local fixture mode root repo remote matrix_default verb domain report header key branch
    local -A matrix_tips=() matrix_heads=() matrix_merges=()
    local -a flags=()
    for fixture in B W; do
        for mode in preview apply; do
            root="$TEST_TMPDIR/safety-$fixture-$mode"
            mkdir -p "$root"
            root="$(cd "$root" && pwd -P)"
            if [[ "$fixture" == B ]]; then
                prune_branch_fixture "$root"
                git -C "$repo" update-ref refs/remotes/origin/merged-remote HEAD
                flags=(branch prune --remote)
            else
                prune_worktree_fixture "$root" base
                flags=(worktree prune)
            fi
            prune_matrix_fixture "$fixture"
            [[ "$mode" != apply ]] || flags+=(--yes)
            cd "$repo"
            run_prune env HOME="$TEST_HOME" BASE_CACHE_DIR="$root/cache" PATH="$TEST_MOCKBIN:$PATH" TZ=UTC \
                PRUNE_JSON="$root/page1.json" PRUNE_JSON_PAGE2="$root/page2.json" PRUNE_PAGES="$root/pages" \
                "$BASE_REPO_ROOT/bin/basectl" gh "${flags[@]}"
            [ "$status" -eq 1 ]
            [ "$(wc -l < "$root/pages")" -eq 2 ]
            verb=Retained
            [[ "$mode" != preview ]] || verb='Would retain'
            for domain in local github worktree; do
                if [[ "$fixture" == B ]]; then
                    [[ "$domain" != worktree ]] || continue
                    if [[ "$domain" == local ]]; then report="${output%%GitHub branches —*}"
                    else report="${output#*GitHub branches —}"; report="${report%%Local tracking refs —*}"; fi
                else
                    [[ "$domain" == worktree ]] || continue
                    report="$output"
                fi
                for key in closed_unmerged closed_tip_uncovered head_repository tip_uncovered head_uncorroborated; do
                    header="$(prune_matrix_expected "$domain" "$verb" "$key")"
                    [ "$(prune_group "$report" "${header%%$'\n'*}")" = "$header" ]
                done
                if [[ "$domain" == worktree ]]; then
                    [[ "$report" == *'Registered: 16 | Inspected: 13 | Excluded detached: 3'* ]]
                    if [[ "$mode" == preview ]]; then
                        [[ "$report" == *'Inspected: 13 | Would remove worktree: 2 | Would retain: 8 | Partial: 0 | Failed: 3'* ]]
                    else
                        [[ "$report" == *'Inspected: 13 | Removed completely: 1 | Retained: 8 | Partial: 1 | Failed: 3'* ]]
                        [ "$(prune_group "$report" 'Partial — worktree removed, local branch retained [1]:')" = "$(printf 'Partial — worktree removed, local branch retained [1]:\n  %s/upstream-held (refs/heads/upstream-held; not fully merged to upstream)' "$root")" ]
                    fi
                    [[ "$report" == *'Failed — verification unavailable; preserved [2]:'* ]]
                else
                    if [[ "$domain" == local ]]; then header='Inspected: 13 |'; key=11
                    else header='Inspected: 12 |'; key=10; fi
                    if [[ "$mode" == preview ]]; then
                        [[ "$report" == *"$header Would delete: 1 | Would retain: $key | Partial: 0 | Failed: 1"* ]]
                    else
                        [[ "$report" == *"$header Deleted: 1 | Retained: $key | Partial: 0 | Failed: 1"* ]]
                    fi
                    [[ "$report" == *'Failed — verification unavailable; preserved [1]:'* ]]
                fi
                [[ "$report" == *"PR #73; tip: ${matrix_tips[safety-bad]}; recorded head: 1111111111111111111111111111111111111111; merge result: ${matrix_merges[safety-bad]}; default: $matrix_default; cause: git cat-file 1111111111111111111111111111111111111111 failed (status 128)"* ]]
            done
            if [[ "$mode" == preview ]]; then
                if [[ "$fixture" == B ]]; then assert_prune_counts '1,1,0,1,0,0'
                else assert_prune_counts '1,0,0,0,0,0'; fi
            elif [[ "$fixture" == B ]]; then
                assert_prune_counts '1,1,1,1,1,0'
                assert_ref_absent "$repo" refs/heads/merged-local
                assert_remote_branch_absent "$repo" merged-remote
                [[ "$output" == *'Inspected: 12 | Removed locally: 3 | Retained: 9 | Partial: 0 | Failed: 0'* ]]
            else
                assert_prune_counts '1,0,0,0,1,2'
                [ ! -e "$root/merged-clean" ]
                [ ! -e "$root/upstream-held" ]
                assert_ref_absent "$repo" refs/heads/merged-clean
                git -C "$repo" show-ref --verify --quiet refs/heads/upstream-held
            fi
            for branch in "${!matrix_tips[@]}"; do
                [ "$(git -C "$repo" rev-parse "refs/heads/$branch")" = "${matrix_tips[$branch]}" ]
                [ "$(git --git-dir="$remote" rev-parse "refs/heads/$branch")" = "${matrix_tips[$branch]}" ]
                [[ "$fixture" != W ]] || [ -d "$root/$branch" ]
            done
            cd "$TEST_TMPDIR"
        done
    done
}

@test "S1 rejected lease retains observed tracking refs and reports the actual push cause" {
    prune_safety_repo
    # Keep the local candidate out of scope, but retain its tracking baseline.
    git -C "$repo" branch -qD feature
    prune_install_git_barrier
    export BASE_TEST_PRUNE_OTHER="$TEST_TMPDIR/other"
    git clone -q "$remote" "$BASE_TEST_PRUNE_OTHER"
    git -C "$BASE_TEST_PRUNE_OTHER" fetch -q "$repo" "$BASE_TEST_PRUNE_NEW_TIP"
    export BASE_TEST_PRUNE_BARRIER=remote
    prune_run branch prune --remote --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [[ "$output" == *"Failed — git push origin --delete failed [1]:"*"refs/heads/feature (GitHub; PR #1; expected tip: $head_oid; cause: leased git push failed (status 1):"*'stale info'* ]]
    [[ "$output" == *'Inspected: 2 | Removed locally: 0 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
    [ "$(prune_group "$output" 'Retained — still on origin [2]:')" = $'Retained — still on origin [2]:\n  refs/remotes/origin/feature\n  refs/remotes/origin/master' ]
    [ "$(git -C "$repo" rev-parse refs/remotes/origin/feature)" = "$head_oid" ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$BASE_TEST_PRUNE_NEW_TIP"* ]]
    [[ "$stderr" == *'stale info'*'git push origin --delete feature failed (0s).'* ]]
    assert_prune_counts '1,1,1,1,0,0'
}

@test "prune REST fixture defaults preserve recorded heads and merge results" {
    prune_safety_repo
    prune_add_extra
    echo default-later > "$repo/default-later"
    commit_all "$repo" default-later
    local default_oid mode
    default_oid="$(git -C "$repo" rev-parse refs/heads/master)"
    cat > "$TEST_MOCKBIN/gh" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == api && "$2" == 'repos/{owner}/{repo}/pulls' ]] || exit 99
prune_rest_response "$(cat "$BASE_TEST_PRUNE_PRS")" "$@"
MOCK
    chmod +x "$TEST_MOCKBIN/gh"
    for mode in --dry-run --yes; do
        prune_run branch prune "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *'— current tip not covered by merged PR head [1]:'*"refs/heads/feature (PR #1; tip: $extra_oid; recorded head: $head_oid; merge result: $merge_oid; default: $default_oid)"* ]]
        [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$extra_oid" ]
        assert_prune_counts '1,0,0,0,0,0'
    done
    jq '.[0].head.repo=null' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — PR head repository ineligible [1]:'*'head repository: null;'* ]]
    [ "$(git -C "$repo" rev-parse refs/heads/feature)" = "$extra_oid" ]
}

prune_r1_fixture() {
    prune_safety_repo "$@"
    repo="$(cd "$repo" && pwd -P)"
    wt_path="$(dirname "$repo")/feature-worktree"
}

# Round-one attachment probes use actual Git operation state, not simulated
# porcelain. This helper alone bypasses run_prune's branch-attached postcondition.
prune_run_detached() {
    local PRUNE_SKIP_ATTACHED_POSTCONDITION=1
    prune_run "$@"
}

prune_pause_rebase() {
    cat > "$TEST_STATE_DIR/break-editor" <<'EDITOR'
#!/usr/bin/env bash
{ printf 'break\n'; cat "$1"; } > "$1.new"
mv "$1.new" "$1"
EDITOR
    chmod +x "$TEST_STATE_DIR/break-editor"
    GIT_SEQUENCE_EDITOR="$TEST_STATE_DIR/break-editor" git -C "$1" rebase -q -i HEAD~1
}

@test "R1 preserves a covered branch another worktree is rebasing" {
    prune_r1_fixture
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_pause_rebase "$wt_path"
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (worktree: $wt_path)"* ]]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
    GIT_EDITOR=true git -C "$wt_path" rebase --continue >/dev/null
}

@test "R1 preserves a covered branch the invoking worktree is rebasing" {
    prune_r1_fixture
    git -C "$repo" switch -q feature
    prune_pause_rebase "$repo"
    for mode in --yes --dry-run; do
        prune_run_detached branch prune "$mode"
        [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
        [ "$status" -eq 0 ]
        [[ "$output" == *'— attached worktree [1]:'*"refs/heads/feature (worktree: $repo)"* ]]
        [[ "$output" == *'Inspected: 2 | '*': 0 | '*': 2 | Partial: 0 | Failed: 0'* ]]
    done
    GIT_EDITOR=true git -C "$repo" rebase --continue >/dev/null
}

@test "R1 preserves a covered branch during bisect" {
    prune_r1_fixture
    git -C "$repo" worktree add -q "$wt_path" feature
    git -C "$wt_path" bisect start feature master~1 >/dev/null
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (worktree: $wt_path)"* ]]
}

@test "R1 detached HEAD inventory inspects only explicit local refs" {
    prune_r1_fixture
    git -C "$repo" branch -qD feature
    git -C "$repo" switch -q --detach master
    prune_run_detached branch prune --dry-run
    [ "$status" -eq 0 ]
    [ "$(prune_group "$output" 'Would retain — current/default [1]:')" = $'Would retain — current/default [1]:\n  refs/heads/master' ]
    [[ "$output" == *'Inspected: 1 | Would delete: 0 | Would retain: 1 | Partial: 0 | Failed: 0'* ]]
    prune_run_detached branch prune --yes
    [ "$status" -eq 0 ]
    [ "$(prune_group "$output" 'Retained — current/default [1]:')" = $'Retained — current/default [1]:\n  refs/heads/master' ]
    [[ "$output" == *'Inspected: 1 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 0'* ]]
}

@test "R1 gone upstream keeps standalone upstream retention" {
    prune_r1_fixture
    git -C "$repo" merge -q --no-ff -m 'merge feature' feature
    git -C "$repo" push -q origin --delete feature
    [ "$(git -C "$repo" for-each-ref --format='%(upstream:track)' refs/heads/feature)" = '[gone]' ]
    for mode in --dry-run --yes; do
        prune_run branch prune "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == *'— not fully merged to upstream [1]:'*$'\n  refs/heads/feature (upstream: origin/feature)'* ]]
        [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    done
}

@test "R1 gone upstream keeps the worktree partial reason" {
    prune_r1_fixture
    git -C "$repo" merge -q --no-ff -m 'merge feature' feature
    git -C "$repo" push -q origin --delete feature
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_run worktree prune --yes
    [ "$status" -eq 1 ]
    [ "$(prune_group "$output" 'Partial — worktree removed, local branch retained [1]:')" = "$(printf 'Partial — worktree removed, local branch retained [1]:\n  %s (refs/heads/feature; not fully merged to upstream)' "$wt_path")" ]
    [ ! -e "$wt_path" ]
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
}

@test "R1 covering merged proof wins over an unavailable older closed head" {
    prune_r1_fixture
    jq '.[0].number=9 | . + [.[0] | .number=3 | .merged_at=null | .merge_commit_sha=null | .head.sha="1111111111111111111111111111111111111111"]' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
    mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
    for order in original reversed; do
        [[ "$order" != reversed ]] || {
            jq 'reverse' "$BASE_TEST_PRUNE_PRS" > "$BASE_TEST_PRUNE_PRS.new"
            mv "$BASE_TEST_PRUNE_PRS.new" "$BASE_TEST_PRUNE_PRS"
        }
        prune_run branch prune --remote --dry-run
        [ "$status" -eq 0 ]
        [[ "$output" == *'Inspected: 2 | Would delete: 1 | Would retain: 1 | Partial: 0 | Failed: 0'* ]]
        git -C "$repo" worktree add -q "$wt_path" feature
        prune_run worktree prune --dry-run
        [ "$status" -eq 0 ]
        [[ "$output" == *'Would remove worktree; local branch deletion conditional on apply checks [1]:'* ]]
        git -C "$repo" worktree remove "$wt_path"
    done
    prune_run branch prune --remote --yes
    [ "$status" -eq 0 ]
    assert_ref_absent "$repo" refs/heads/feature
    assert_remote_branch_absent "$repo" feature
    [[ "$output" == *'Inspected: 2 | Deleted: 1 | Retained: 1 | Partial: 0 | Failed: 0'* ]]
}

@test "R1 refused closed lease shows its PR identity once" {
    prune_r1_fixture closed
    git -C "$repo" branch -qD feature
    prune_install_git_barrier
    export BASE_TEST_PRUNE_OTHER="$TEST_TMPDIR/other"
    git clone -q "$remote" "$BASE_TEST_PRUNE_OTHER"
    git -C "$BASE_TEST_PRUNE_OTHER" fetch -q "$repo" "$BASE_TEST_PRUNE_NEW_TIP"
    export BASE_TEST_PRUNE_BARRIER=remote
    prune_run branch prune --remote --closed-unmerged --yes
    [ "$status" -eq 1 ]
    local failed_row
    failed_row="$(prune_group "$output" 'Failed — git push origin --delete failed [1]:')"
    [[ "$failed_row" == *"refs/heads/feature (GitHub; PR #1; closed 2026-08-08; 116 days ago; expected tip: $head_oid; cause: leased git push failed (status 1):"*'stale info'* ]]
    [ "$(awk -F 'PR #1' '{n+=NF-1} END {print n}' <<< "$failed_row")" -eq 1 ]
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$BASE_TEST_PRUNE_NEW_TIP"* ]]
}

@test "R1 preserves a covered branch during apply-backend rebase" {
    prune_r1_fixture
    git -C "$repo" switch -qc rebase-target master~1
    echo conflict > "$repo/first.txt"
    commit_all "$repo" conflicting-target
    local target rebase_status=0 state_path
    target="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch -q master
    git -C "$repo" worktree add -q "$wt_path" feature
    git -C "$wt_path" rebase --apply --onto "$target" master~1 >/dev/null 2>&1 || rebase_status=$?
    [ "$rebase_status" -eq 1 ]
    state_path="$(git -C "$wt_path" rev-parse --git-path rebase-apply/head-name)"
    [ "$(cat "$state_path")" = refs/heads/feature ]
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (worktree: $wt_path)"* ]]
}

@test "R1 remote prune retains a branch reserved by a rebase" {
    prune_r1_fixture
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_pause_rebase "$wt_path"
    prune_run branch prune --remote --yes
    [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (GitHub; worktree: $wt_path)"* ]]
    assert_prune_counts '1,1,0,1,0,0'
}

@test "R1 deletion gate rechecks an in-progress operation attachment" {
    prune_r1_fixture
    # Populate the real editor, then abort the preparatory rebase. The barrier
    # starts it anew at the final guard (or baseline branch -D) only.
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_pause_rebase "$wt_path"
    git -C "$wt_path" rebase --abort
    git -C "$repo" worktree remove "$wt_path"
    prune_install_git_barrier
    export BASE_TEST_R1_EDITOR="$TEST_STATE_DIR/break-editor"
    export BASE_TEST_PRUNE_BARRIER=rebase-attach
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 1 ]
    [[ "$output" == *'Failed — local branch deletion failed [1]:'*'cause: current/default or attached branch protected)'* ]]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 1 | Partial: 0 | Failed: 1'* ]]
    [ -d "$wt_path" ]
}

@test "R2 preserves a covered branch reserved by another worktree's rebase --update-refs" {
    prune_r1_fixture
    git -C "$repo" branch stack feature
    git -C "$repo" worktree add -q "$wt_path" stack
    echo stacked > "$wt_path/stacked.txt"
    commit_all "$wt_path" stacked
    printf '#!/usr/bin/env bash\n{ printf "break\\n"; cat "$1"; } > "$1.new" && mv "$1.new" "$1"\n' > "$TEST_STATE_DIR/break-editor"
    chmod +x "$TEST_STATE_DIR/break-editor"
    GIT_SEQUENCE_EDITOR="$TEST_STATE_DIR/break-editor" git -C "$wt_path" rebase -q -i --update-refs HEAD~2
    grep -qx 'refs/heads/feature' "$(git -C "$wt_path" rev-parse --git-path rebase-merge/update-refs)"
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (worktree: $wt_path)"* ]]
    [[ "$output" == *'Inspected: 3 | Deleted: 0 | Retained: 3 | Partial: 0 | Failed: 0'* ]]
    GIT_EDITOR=true git -C "$wt_path" rebase --continue >/dev/null
}

@test "R2 preserves a covered branch whose rebasing worktree checkout is missing" {
    prune_r1_fixture
    git -C "$repo" worktree add -q "$wt_path" feature
    prune_pause_rebase "$wt_path"
    mv "$wt_path" "$wt_path.moved"
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *'Retained — attached worktree [1]:'*"refs/heads/feature (worktree: $wt_path)"* ]]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
}

@test "R2 attachment inspection fails closed on invalid or unreadable reservation metadata" {
    prune_r1_fixture
    git -C "$repo" branch stack feature
    git -C "$repo" worktree add -q "$wt_path" stack
    prune_pause_rebase "$wt_path"
    local update_file variant mode
    update_file="$(git -C "$wt_path" rev-parse --git-path rebase-merge/update-refs)"
    for variant in truncated invalid-oid invalid-ref nul unreadable; do
        case "$variant" in
            truncated) printf 'refs/heads/feature\n%s\n' "$head_oid" > "$update_file" ;;
            invalid-oid) printf 'refs/heads/feature\ninvalid\n%s\n' "$head_oid" > "$update_file" ;;
            invalid-ref) printf 'refs/heads/bad name\n%s\n%s\n' "$head_oid" "$head_oid" > "$update_file" ;;
            nul) printf 'refs/heads/feature\0\n%s\n%s\n' "$head_oid" "$head_oid" > "$update_file" ;;
            unreadable) printf 'refs/heads/feature\n%s\n%s\n' "$head_oid" "$head_oid" > "$update_file"; chmod 000 "$update_file" ;;
        esac
        for mode in --yes --dry-run; do
            prune_run branch prune --remote "$mode"
            [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
            [[ "$(git -C "$repo" ls-remote origin refs/heads/feature)" == "$head_oid"* ]]
            [ "$status" -eq 1 ]
            [[ "$output" == *'Failed — verification unavailable; preserved [1]:'*'cause: worktree attachment inspection failed (status 1)'* ]]
        done
        chmod 600 "$update_file"
    done
}

@test "R2 attachment failures preserve refs and report the actual inspection status" {
    prune_r1_fixture
    export BASE_TEST_PRUNE_REPO="$repo" BASE_TEST_REAL_GIT="$(command -v git)"
    export BASE_TEST_R2_LIST_COUNT="$TEST_STATE_DIR/lists"
    export BASE_TEST_PRUNE_GIT="$TEST_STATE_DIR/git-failure"
    cat > "$BASE_TEST_PRUNE_GIT" <<'GIT'
#!/usr/bin/env bash
if [[ "$BASE_TEST_R2_FAILURE" == common && "$1 $2" == 'rev-parse --git-common-dir' ]]; then exit 23; fi
if [[ "$BASE_TEST_R2_FAILURE" == final && "$1 $2" == 'worktree list' ]]; then
    count=0
    [[ ! -f "$BASE_TEST_R2_LIST_COUNT" ]] || read -r count < "$BASE_TEST_R2_LIST_COUNT"
    count=$((count + 1)); printf '%s\n' "$count" > "$BASE_TEST_R2_LIST_COUNT"
    ((count != 2)) || exit 29
fi
exec "$BASE_TEST_REAL_GIT" "$@"
GIT
    chmod +x "$BASE_TEST_PRUNE_GIT"
    export BASE_TEST_R2_FAILURE=common
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 1 ]
    [[ "$output" == *'Failed — verification unavailable; preserved [1]:'*'cause: worktree attachment inspection failed (status 23)'* ]]
    export BASE_TEST_R2_FAILURE=final
    prune_run branch prune --yes
    [ "$(git -C "$repo" rev-parse --verify refs/heads/feature)" = "$head_oid" ]
    [ "$status" -eq 1 ]
    [[ "$output" == *'Failed — local branch deletion failed [1]:'*'cause: worktree attachment inspection failed (status 29)'* ]]
}

prune_reftable_fixture() {
    repo="$TEST_TMPDIR/reftable"
    remote="$TEST_TMPDIR/origin.git"
    local init_output init_status=0
    init_output="$(LC_ALL=C git init -q --ref-format=reftable "$repo" 2>&1)" || init_status=$?
    if ((init_status)); then
        case "$init_output" in
            *'unknown option'*|*'unknown ref storage format'*|*'unknown ref format'*)
                skip "requires Git with --ref-format=reftable (Git >= 2.45); $(git --version): ${init_output%%$'\n'*}" ;;
            *) printf '%s\n' "$init_output" >&2; return "$init_status" ;;
        esac
    fi
    repo="$(cd "$repo" && pwd -P)"
    wt_path="${repo%/*}/reftable-worktree"
    [ "$(git -C "$repo" config --get extensions.refStorage)" = reftable ]
    git -C "$repo" checkout -qB master
    git -C "$repo" config user.name 'Bats Test'
    git -C "$repo" config user.email bats@example.com
    printf 'base\n' > "$repo/base.txt"
    commit_all "$repo" base
    printf 'covered\n' >> "$repo/base.txt"
    commit_all "$repo" covered
    head_oid="$(git -C "$repo" rev-parse refs/heads/master)"
    git init -q --bare "$remote"
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push -qu origin master
    git --git-dir="$remote" symbolic-ref HEAD refs/heads/master
    git -C "$repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
    cat > "$TEST_MOCKBIN/gh" <<'MOCK'
#!/usr/bin/env bash
printf 'unexpected GitHub call in ancestry-only reftable fixture\n' >&2
exit 99
MOCK
    chmod +x "$TEST_MOCKBIN/gh"
}

@test "R3 reftable branch prune preserves attachments and rebase reservations" {
    prune_reftable_fixture
    git -C "$repo" branch covered master
    git -C "$repo" branch attached master
    git -C "$repo" worktree add -q "$wt_path" attached
    local mode delete_label retain_label
    for mode in --dry-run --yes; do
        prune_run branch prune "$mode"
        [ "$status" -eq 0 ]
        if [[ "$mode" == --dry-run ]]; then
            delete_label='Would delete'; retain_label='Would retain'
            [[ "$output" == *'Inspected: 3 | Would delete: 1 | Would retain: 2 | Partial: 0 | Failed: 0'* ]]
            [ "$(git -C "$repo" rev-parse refs/heads/covered)" = "$head_oid" ]
            assert_prune_counts '0,0,0,0,0,0'
        else
            delete_label=Deleted; retain_label=Retained
            [[ "$output" == *'Inspected: 3 | Deleted: 1 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
            assert_ref_absent "$repo" refs/heads/covered
            assert_prune_counts '0,0,0,0,1,0'
        fi
        [ "$(prune_group "$output" "$delete_label [1]:")" = "$delete_label [1]:"$'\n  refs/heads/covered' ]
        [ "$(prune_group "$output" "$retain_label — attached worktree [1]:")" = "$retain_label — attached worktree [1]:"$'\n  '"refs/heads/attached (worktree: $wt_path)" ]
        [ "$(prune_group "$output" "$retain_label — current/default [1]:")" = "$retain_label — current/default [1]:"$'\n  refs/heads/master' ]
        [ "$(git -C "$repo" rev-parse refs/heads/attached)" = "$head_oid" ]
        [ -d "$wt_path" ]
    done
    prune_pause_rebase "$wt_path"
    prune_run branch prune --yes
    [ "$status" -eq 0 ]
    [ "$(prune_group "$output" 'Retained — attached worktree [1]:')" = $'Retained — attached worktree [1]:\n  '"refs/heads/attached (worktree: $wt_path)" ]
    [ "$(prune_group "$output" 'Retained — current/default [1]:')" = $'Retained — current/default [1]:\n  refs/heads/master' ]
    [[ "$output" == *'Inspected: 2 | Deleted: 0 | Retained: 2 | Partial: 0 | Failed: 0'* ]]
    [ "$(git -C "$repo" rev-parse refs/heads/attached)" = "$head_oid" ]
    assert_prune_counts '0,0,0,0,0,0'
    GIT_EDITOR=true git -C "$wt_path" rebase --continue >/dev/null
}

@test "R3 reftable worktree prune removes a covered directory and branch" {
    prune_reftable_fixture
    git -C "$repo" branch done1 master
    git -C "$repo" worktree add -q "$wt_path" done1
    prune_run worktree prune --yes
    [ ! -e "$wt_path" ]
    [ "$status" -eq 0 ]
    assert_ref_absent "$repo" refs/heads/done1
    [ "$(prune_group "$output" 'Removed worktree and local branch [1]:')" = $'Removed worktree and local branch [1]:\n  '"$wt_path (refs/heads/done1)" ]
    [ "$(prune_group "$output" 'Retained — current/default [1]:')" = $'Retained — current/default [1]:\n  '"$repo (refs/heads/master)" ]
    [[ "$output" == *'Registered: 2 | Inspected: 2 | Excluded detached: 0'* ]]
    [[ "$output" == *'Inspected: 2 | Removed completely: 1 | Retained: 1 | Partial: 0 | Failed: 0'* ]]
    assert_prune_counts '0,0,0,0,1,1'
}

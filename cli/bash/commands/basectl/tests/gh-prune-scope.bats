#!/usr/bin/env bats

load ./basectl_helpers.bash

scope_fixture() {
    export FIXTURE="$TEST_STATE_DIR" REAL_GIT
    REAL_GIT="$(command -v git)"
    export GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=test@example.org
    export GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=test@example.org
    git init -q --bare "$FIXTURE/server"
    git init -q -b main "$FIXTURE/repo"
    cd "$FIXTURE/repo" || return 1
    git remote add origin https://github.com/fixture/base.git
    git commit -qm root --allow-empty
    git switch -qc topic
    echo content > file
    git add file
    git commit -qm topic
    head="$(git rev-parse HEAD)"
    git switch -q main
    git commit -qm concurrent --allow-empty
    case "${1:-merge}" in
        squash) git merge --squash topic && git commit -qm squash ;;
        rebase) git cherry-pick topic ;;
        merge) git merge -q --no-ff topic -m merge ;;
    esac
    merged="$(git rev-parse HEAD)"
    git branch other "$head"
    git push -q "$FIXTURE/server" topic other
    git update-ref refs/remotes/origin/topic "$head"
    git update-ref refs/remotes/origin/other "$head"
    git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/other
    git worktree add -q "$FIXTURE/other" other
    git worktree add -q --detach "$FIXTURE/review" "$head"
    mkdir -p .git/base-review/worktrees
    jq -n --arg path "$FIXTURE/review" '{worktree_path:$path}' > .git/base-review/worktrees/test.json
    jq -n --arg head "$head" --arg merged "$merged" '
        [1,2] | map({number:.,state:"closed",merged_at:"2026-12-01T00:00:00Z",merge_commit_sha:$merged,
        head:{ref:(if .==1 then "topic" else "other" end),sha:$head,repo:{full_name:"fixture/base"}},
        base:{ref:"main",repo:{full_name:"fixture/base"}}})' > "$FIXTURE/pulls"
    cat > "$TEST_MOCKBIN/gh" <<'SH'
#!/usr/bin/env bash
case "$2" in
    repos/fixture/base) printf 'fixture/base\tmain\n' ;;
    repos/fixture/base/pulls)
        [[ " $* " == *" --paginate "* && " $* " == *" state=all "* ]] || exit 96
        echo page >> "$FIXTURE/log"
        if [[ "$FAULT" == drift && "$(wc -l < "$FIXTURE/log")" -gt 1 ]]; then
            "$REAL_GIT" update-ref refs/heads/topic HEAD
        fi
        jq -c ".[:1] | (${!#})" "$FIXTURE/pulls" || exit 1
        [[ "$FAULT" != page ]] || exit 98
        jq -c ".[1:] | (${!#})" "$FIXTURE/pulls" ;;
    *) exit 97 ;;
esac
SH
    cat > "$TEST_MOCKBIN/git" <<'SH'
#!/usr/bin/env bash
args=("$@")
case "$1 $2" in
    "ls-remote --heads"|"push "*)
        for i in "${!args[@]}"; do
            [[ "${args[i]}" != https://github.com/fixture/base.git ]] || args[i]="$FIXTURE/server"
        done
        [[ " ${args[*]} " == *" $FIXTURE/server "* ]] || exit 93
        if [[ "$1" == ls-remote && "$FAULT" == inventory ]]; then
            "$REAL_GIT" "${args[@]}"
            exit 94
        fi
        if [[ "$1" == push && "$FAULT" == tracking ]]; then
            "$REAL_GIT" update-ref refs/remotes/origin/topic HEAD
        fi
        if [[ "$1" == push && "$FAULT" == lease ]]; then
            "$REAL_GIT" push -q "$FIXTURE/server" HEAD:refs/heads/topic || exit 95
        fi ;;
    "remote prune"|"fetch "* ) echo broad > "$FIXTURE/broad"; exit 99 ;;
    "update-ref -d") [[ "$FAULT" != partial ]] || exit 90 ;;
    "worktree list") if [[ "$FAULT" == registrations ]]; then "$REAL_GIT" "$@"; exit 91; fi ;;
    "for-each-ref "*) if [[ "$FAULT" == refs ]]; then "$REAL_GIT" "$@"; exit 92; fi ;;
esac
exec "$REAL_GIT" "${args[@]}"
SH
    chmod +x "$TEST_MOCKBIN/gh" "$TEST_MOCKBIN/git"
}

scope_run() {
    run env -u GH_TOKEN -u GITHUB_TOKEN HOME="$TEST_HOME" GH_HOST=github.com GH_REPO=fixture/base \
        BASE_CACHE_DIR="$FIXTURE/cache" PATH="$TEST_MOCKBIN:$PATH" \
        "$BASE_REPO_ROOT/bin/basectl" gh "$@"
    echo "$output"
    [ ! -e "$FIXTURE/broad" ]
    [ "$(git rev-parse other)" = "$head" ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse other)" = "$head" ]
    [ "$(git rev-parse origin/other)" = "$head" ]
    [ "$(git symbolic-ref refs/remotes/origin/HEAD)" = refs/remotes/origin/other ]
    [ "$(git -C "$FIXTURE/other" rev-parse HEAD)" = "$head" ]
    [ "$(git -C "$FIXTURE/review" rev-parse HEAD)" = "$head" ]
    [ -f .git/base-review/worktrees/test.json ]
}

change_pull() {
    jq "$1" "$FIXTURE/pulls" > "$FIXTURE/next"
    mv "$FIXTURE/next" "$FIXTURE/pulls"
}

@test "selected preview, lease and tracking deletion isolate a squash merge and repeat safely" {
    scope_fixture squash
    scope_run branch prune --pr 1 --remote
    [ "$status" -eq 0 ]
    [[ "$output" == *"Would remove"* ]]
    [ "$(git rev-parse topic)" = "$head" ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$head" ]
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -eq 0 ]
    [ -z "$(git for-each-ref refs/heads/topic)" ]
    [ -z "$(git for-each-ref refs/remotes/origin/topic)" ]
    [ -z "$(git --git-dir="$FIXTURE/server" for-each-ref refs/heads/topic)" ]
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"No matching"* ]]
}

@test "selected rebase worktree respects attachments, locks and untracked files" {
    scope_fixture rebase
    git worktree add -q "$FIXTURE/selected" topic
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -eq 0 ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$head" ]
    git worktree lock "$FIXTURE/selected"
    scope_run worktree prune --pr 1 --yes
    [ "$status" -eq 0 ]
    git worktree unlock "$FIXTURE/selected"
    touch "$FIXTURE/selected/untracked"
    git -C "$FIXTURE/selected" config status.showUntrackedFiles no
    scope_run worktree prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [ -f "$FIXTURE/selected/untracked" ]
    mv "$FIXTURE/selected/untracked" "$FIXTURE/saved"
    scope_run worktree prune --pr 1 --dry-run
    [ "$status" -eq 0 ]
    [ -d "$FIXTURE/selected" ]
    scope_run worktree prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [ ! -e "$FIXTURE/selected" ]
    [ -z "$(git for-each-ref refs/heads/topic)" ]
    [ "$(git rev-parse origin/topic)" = "$head" ]
}

@test "selectors validate before discovery and never fall back to global prune" {
    scope_fixture
    for domain in branch worktree; do
        scope_run "$domain" prune --help
        [[ "$output" == *"--pr <number>"* ]]
        for arg in 0 -1 1x +1 ''; do
            scope_run "$domain" prune --yes --pr "$arg"
            [ "$status" -ne 0 ]
        done
        scope_run "$domain" prune --pr
        [ "$status" -ne 0 ]
        scope_run "$domain" prune --pr 1 --pr 1 --yes
        [ "$status" -ne 0 ]
        scope_run "$domain" prune --pr 1 --dry-run --yes
        [ "$status" -ne 0 ]
    done
    [ ! -e "$FIXTURE/log" ]
    scope_run branch prune --pr 9 --yes
    [ "$status" -ne 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
}

@test "selected source requires unique ownership even when directly merged" {
    scope_fixture
    cp "$FIXTURE/pulls" "$FIXTURE/original"
    for edit in '.[1].head.ref="topic"' '.[0].head.repo.full_name="fork/base"' \
        '.[0].state="open" | .[0].merged_at=null' '.[0].head.ref="main"'; do
        cp "$FIXTURE/original" "$FIXTURE/pulls"
        change_pull "$edit"
        scope_run branch prune --pr 1 --yes
        [ "$status" -eq 0 ]
        [[ "$output" == *Retained* ]]
        [ "$(git rev-parse topic)" = "$head" ]
        [ "$(git rev-parse main)" = "$merged" ]
    done
    cp "$FIXTURE/original" "$FIXTURE/pulls"
    change_pull '.[1].head.ref="topic" | .[1].head.repo=null'
    scope_run branch prune --pr 1 --yes
    [ "$status" -ne 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
    change_pull '.[1].head.repo.full_name="fork/base"'
    scope_run branch prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [ -z "$(git for-each-ref refs/heads/topic)" ]
}

@test "discard consent is separate and never covers later work" {
    scope_fixture
    scope_run branch prune --pr 1 --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
    change_pull '.[0].merged_at=null'
    scope_run branch prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
    git update-ref refs/heads/topic HEAD
    scope_run branch prune --pr 1 --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ "$(git rev-parse topic)" = "$merged" ]
    git update-ref refs/heads/topic "$head"
    scope_run branch prune --pr 1 --closed-unmerged --yes
    [ "$status" -eq 0 ]
    [ -z "$(git for-each-ref refs/heads/topic)" ]
}

@test "partial inventories fail before local cleanup in both modes" {
    scope_fixture
    for fault in inventory refs registrations page; do
        for mode in --dry-run --yes; do
            FAULT="$fault" scope_run branch prune --pr 1 --remote "$mode"
            [ "$status" -ne 0 ]
            [ "$(git rev-parse topic)" = "$head" ]
            [ "$(git rev-parse origin/topic)" = "$head" ]
            [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$head" ]
        done
    done
}

@test "selected remote rejects redirects and nonstandard fetch mappings" {
    scope_fixture
    git remote set-url origin https://github.com/elsewhere/base.git
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -ne 0 ]
    git remote set-url origin https://github.com/fixture/base.git
    git remote set-url --push origin https://github.com/elsewhere/base.git
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -ne 0 ]
    git config --unset remote.origin.pushurl
    git config --add remote.origin.fetch '+refs/heads/topic:refs/remotes/origin/other'
    scope_run branch prune --pr 1 --remote --yes
    [ "$status" -ne 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$head" ]
}

@test "deleted origin permits stale tracking cleanup but gone upstream retains local" {
    scope_fixture
    git push "$FIXTURE/server" :refs/heads/topic
    scope_run branch prune --remote --pr 1 --yes
    [ "$status" -eq 0 ]
    [ -z "$(git for-each-ref refs/remotes/origin/topic refs/heads/topic)" ]
    git branch topic "$head"
    git config branch.topic.remote origin
    git config branch.topic.merge refs/heads/topic
    scope_run branch prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *upstream* ]]
    [ "$(git rev-parse topic)" = "$head" ]
}

@test "checkout rejects registered submodule-style gitdir and reports partial deletion" {
    scope_fixture
    git worktree add -q "$FIXTURE/selected" topic
    mv "$FIXTURE/selected/.git" "$FIXTURE/original"
    mkdir -p .git/modules
    git init -q --separate-git-dir="$FIXTURE/repo/.git/modules/lookalike" "$FIXTURE/selected"
    scope_run worktree prune --pr 1 --yes
    [ "$status" -ne 0 ]
    [ -d "$FIXTURE/selected" ]
    mv "$FIXTURE/original" "$FIXTURE/selected/.git"
    FAULT=partial scope_run worktree prune --pr 1 --yes
    [ "$status" -ne 0 ]
    [[ "$output" == *Partial* ]]
    [ ! -e "$FIXTURE/selected" ]
    [ "$(git rev-parse topic)" = "$head" ]
}

@test "changed candidate or concurrent tracking update stops apply" {
    scope_fixture
    FAULT=drift scope_run branch prune --pr 1 --yes
    [ "$status" -ne 0 ]
    [ "$(git rev-parse topic)" = "$merged" ]
    git update-ref refs/heads/topic "$head"
    FAULT=tracking scope_run branch prune --pr 1 --yes --remote
    [ "$status" -ne 0 ]
    [ "$(git rev-parse origin/topic)" = "$merged" ]
    [ -z "$(git --git-dir="$FIXTURE/server" for-each-ref refs/heads/topic)" ]
}

@test "lease rejects server-side drift and preserves tracking" {
    scope_fixture
    FAULT=lease scope_run branch prune --pr 1 --yes --remote
    [ "$status" -ne 0 ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$merged" ]
    [ "$(git rev-parse origin/topic)" = "$head" ]
}

@test "direct ancestry alone cannot replace selected merge or head proof" {
    scope_fixture
    change_pull '.[0].merge_commit_sha="0000000000000000000000000000000000000000"'
    scope_run branch prune --pr 1 --yes
    [ "$status" -ne 0 ]
    [ "$(git rev-parse topic)" = "$head" ]
    root="$(git rev-list --max-parents=0 HEAD)"
    change_pull ".[0].merge_commit_sha=\"$root\""
    scope_run branch prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"merge-tree result differs"* ]]
    [ "$(git rev-parse topic)" = "$head" ]
    scope_run branch prune --yes
    [ "$status" -eq 0 ]
    [ -z "$(git for-each-ref refs/heads/topic)" ]
}

@test "selected cleanup protects symbolic tracking refs and independent reservations" {
    scope_fixture
    git symbolic-ref refs/remotes/origin/topic refs/remotes/origin/other
    scope_run branch prune --pr 1 --yes --remote
    [ "$status" -eq 0 ]
    [ "$(git symbolic-ref refs/remotes/origin/topic)" = refs/remotes/origin/other ]
    [ "$(git --git-dir="$FIXTURE/server" rev-parse topic)" = "$head" ]
    git worktree add -q "$FIXTURE/selected" topic
    mkdir -p .git/rebase-merge
    printf 'refs/heads/topic\n%s\n%s\n' "$head" "$merged" > .git/rebase-merge/update-refs
    scope_run worktree prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *reserved* ]]
    [ "$(git -C "$FIXTURE/selected" rev-parse HEAD)" = "$head" ]
}

@test "open PR retention precedes checkout inspection even with damaged registration" {
    scope_fixture
    git worktree add -q "$FIXTURE/selected" topic
    mv "$FIXTURE/selected/.git" "$FIXTURE/original"
    change_pull '.[0].state="open" | .[0].merged_at=null'
    scope_run worktree prune --pr 1 --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"open PR source"* ]]
    [ -d "$FIXTURE/selected" ]
    [ "$(git rev-parse topic)" = "$head" ]
}

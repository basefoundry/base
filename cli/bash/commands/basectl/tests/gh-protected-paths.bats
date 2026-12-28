#!/usr/bin/env bats

load ./basectl_helpers.bash

PROTECTED_LIST='# comment
gates governance/protected-paths.txt
gates base_manifest.yaml
workflows .github/workflows/
installers install.sh
governance governance/
governance docs/governance/
mcp **/.mcp.json
mcp **/.claude/
rulesets .github/base-review-policy.yml
trust src/trust.sh
credentials src/auth.sh'

create_protected_repo() {
    repo="$TEST_TMPDIR/protected-repo"
    remote="$TEST_TMPDIR/protected-remote.git"
    init_git_repo "$repo"
    repo="$(cd "$repo" && pwd -P)"
    mkdir -p "$repo/.github/workflows" "$repo/governance" "$repo/docs/governance" "$repo/src"
    printf '%s\n' "${1-$PROTECTED_LIST}" > "$repo/governance/protected-paths.txt"
    printf 'schema_version: 1\n' > "$repo/base_manifest.yaml"
    seq 1 40 > "$repo/.github/workflows/tests.yml"
    seq 41 80 > "$repo/install.sh"
    seq 81 120 > "$repo/docs/governance/DESIGN.md"
    seq 121 160 > "$repo/src/app.py"
    commit_all "$repo" "Initial commit"
    git init --bare "$remote" >/dev/null 2>&1
    git -C "$repo" remote add origin "$remote"
    git -C "$repo" push -u origin master >/dev/null 2>&1
    git -C "$repo" switch -c change >/dev/null 2>&1
    write_protected_gh_mock
}

write_protected_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'MOCK'
#!/usr/bin/env bash
state="$BASE_GH_TEST_STATE_DIR"
case "$*" in
    'api repos/basefoundry/base/pulls/7') cat "$state/pr.json" ;;
    'api repos/basefoundry/base/commits/'*'/check-runs?check_name=Core%20product%20validation&filter=latest&per_page=100')
        cat "$state/checks.json" ;;
    'api repos/basefoundry/base/commits/'*'/status?per_page=100') cat "$state/status.json" ;;
    'run view --repo basefoundry/base --job 55 --log')
        [[ ! -f "$state/hook" ]] || bash "$state/hook" >/dev/null 2>&1
        cat "$state/log" ;;
    *) printf 'unexpected gh args: %s\n' "$*" >&2; exit 99 ;;
esac
MOCK
    chmod +x "$TEST_MOCKBIN/gh"
}

# Commit the change, publish head and merge refs and write matching evidence.
publish_change() {
    commit_all "$repo" "Change"
    head="$(git -C "$repo" rev-parse HEAD)"
    git -C "$repo" switch master >/dev/null 2>&1
    git -C "$repo" push origin master "$head:refs/pull/7/head" --force >/dev/null 2>&1
    main="$(git -C "$repo" rev-parse HEAD)"
    make_merge "$main" "$head"
    changed="$(git -C "$repo" diff --name-only -M "$(git -C "$repo" merge-base "$main" "$head")" "$head" | wc -l | tr -d ' ')"
    write_pr "$changed"
    jq -n --arg head "$head" '{total_count:1,check_runs:[{id:55,name:"Core product validation",head_sha:$head,
        app:{slug:"github-actions"},status:"completed",conclusion:"success"}]}' > "$TEST_STATE_DIR/checks.json"
    jq -n --arg head "$head" '{sha:$head,total_count:1,statuses:[{context:"base/issue-branch-policy",state:"success"}]}' \
        > "$TEST_STATE_DIR/status.json"
    write_log "$main" "$head" "$merge"
}

make_merge() {
    local tree="${3:-}"
    [[ -n "$tree" ]] || tree="$(git -C "$repo" merge-tree --write-tree "$1" "$2")"
    merge="$(git -C "$repo" commit-tree -p "$1" -p "$2" -m Merge "$tree")"
    git -C "$repo" push origin "$merge:refs/pull/7/merge" --force >/dev/null 2>&1
}

write_pr() {
    jq -n --arg head "$head" --argjson changed "$1" '{number:7,state:"open",changed_files:$changed,head:{sha:$head},
        base:{ref:"master",repo:{full_name:"basefoundry/base",default_branch:"master"}}}' > "$TEST_STATE_DIR/pr.json"
}

write_log() {
    printf 'Core product validation\tStep\t2026-12-28T07:32:24.2917849Z   CI_REVISION: basefoundry/base:pull_request:%s:%s:%s\n' \
        "$1" "$2" "$3" > "$TEST_STATE_DIR/log"
}

run_protected() {
    run env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" BASE_BASH_LIBS_DIR="$(base_bash_libs_fixture_dir)" \
        BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" REAL_ROOT="${REAL_ROOT:-}" TEST_HOOK="${TEST_HOOK:-}" \
        PATH="$TEST_MOCKBIN:$PATH" bash -c '
            cd "$BASE_GH_TEST_CWD"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_protected_paths.sh"
            base_gh_infer_github_repo() { printf "basefoundry/base\\n"; }
            if [[ -z "$REAL_ROOT" ]]; then
                base_gh_protected_paths_running_root() { pwd -P; }
            fi
            eval "$TEST_HOOK"
            base_gh_subcommand_main pr protected-paths "$@"
        ' bash "${@:-7}"
}

assert_stopped() {
    [ "$status" -eq 1 ]
    [[ "$output" == *"Protected paths check stopped: "*"$1"* ]]
    [[ "$output" != *"Result:"* ]]
}

@test "protected paths check reports a clean change with every revision" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    refs="$(git -C "$repo" for-each-ref)"
    run_protected
    [ "$status" -eq 0 ]
    [[ "$output" == *"basefoundry/base #7"* && "$output" == *"Result: no match"* ]]
    [[ "$output" == *"Main and list revision: $main"* && "$output" == *"Head: $head"* && "$output" == *"Merge revision: $merge"* ]]
    [ "$(git -C "$repo" for-each-ref)" = "$refs" ]
    [ ! -e "$repo/.git/FETCH_HEAD" ]
}

@test "protected paths check separates governance from other protected paths" {
    create_protected_repo
    echo more >> "$repo/docs/governance/DESIGN.md"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: governance match only"* && "$output" == *"governance: M docs/governance/DESIGN.md"* ]]

    git -C "$repo" switch change >/dev/null 2>&1
    echo more >> "$repo/.github/workflows/tests.yml"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"workflows: M .github/workflows/tests.yml"* ]]
}

@test "protected paths check never treats its own list or the gates as governance alone" {
    create_protected_repo
    sed '/install/d' "$repo/governance/protected-paths.txt" > "$TEST_TMPDIR/list"
    cp "$TEST_TMPDIR/list" "$repo/governance/protected-paths.txt"
    echo more >> "$repo/install.sh"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"gates: M governance/protected-paths.txt"* ]]
    # The list on main applies, not the shorter one in the pull request.
    [[ "$output" == *"installers: M install.sh"* ]]
}

@test "protected paths check sees both names of a rename and a deletion" {
    create_protected_repo
    git -C "$repo" mv .github/workflows/tests.yml src/moved.yml
    git -C "$repo" mv src/app.py .github/workflows/app.yml
    git -C "$repo" rm -q install.sh
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"workflows: R .github/workflows/tests.yml -> src/moved.yml"* ]]
    [[ "$output" == *"workflows: R src/app.py -> .github/workflows/app.yml"* ]]
    [[ "$output" == *"installers: D install.sh"* ]]
}

@test "protected paths check matches a file that replaces a protected folder and escapes control characters" {
    create_protected_repo
    git -C "$repo" rm -qr .github/workflows
    mkdir -p "$repo/.github"
    echo file > "$repo/.github/workflows"
    echo odd > "$repo/docs/governance/a"$'\n'"Result: no match"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"workflows: A .github/workflows"* ]]
    [ "$(grep -c '^Result: ' <<< "$output")" -eq 1 ]
}

@test "protected paths check finds an ordinary file that main moved into a protected folder" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    commit_all "$repo" "Edit the old path"
    git -C "$repo" switch master >/dev/null 2>&1
    git -C "$repo" mv src/app.py .github/workflows/app.yml
    commit_all "$repo" "Move the file"
    git -C "$repo" switch change >/dev/null 2>&1
    git -C "$repo" commit --allow-empty -m "Change" >/dev/null
    commit_all() { :; }
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"workflows: M .github/workflows/app.yml"* && "$output" != *"src/app.py"* ]]
}

@test "protected paths check stops on an incomplete file list or a missing or invalid list" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    write_pr 2
    run_protected
    assert_stopped "list of changed files is incomplete"

    local bad
    for bad in '' 'installers install.sh' $'gates governance/protected-paths.txt\nother install.sh' \
        $'gates governance/protected-paths.txt\ninstallers /install.sh' \
        $'gates governance/protected-paths.txt\ninstallers a/../install.sh' \
        $'gates governance/protected-paths.txt\nend of list\ninstallers install.sh' \
        $'gates governance/protected-paths.txt\ninstallers install.sh\nend of list' \
        $'gates governance/protected-paths.txt\ninstallers **/' \
        $'gates governance/protected-paths.txt\ninstallers src/*.sh' \
        $'gates governance/protected-paths.txt\ninstallers install.sh '; do
        rm -rf "$repo" "$remote"
        create_protected_repo "$bad"
        echo more >> "$repo/src/app.py"
        publish_change
        run_protected
        assert_stopped "governance/protected-paths.txt is missing or invalid"
    done
}

@test "protected paths check stops when the list is missing on main" {
    create_protected_repo
    git -C "$repo" switch master >/dev/null 2>&1
    git -C "$repo" rm -q governance/protected-paths.txt
    commit_all "$repo" "Remove the list"
    git -C "$repo" switch -C change >/dev/null 2>&1
    echo more >> "$repo/src/app.py"
    publish_change
    run_protected
    assert_stopped "missing or invalid"
}

@test "protected paths check stops on a conflict and on a merge revision with other parents" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    make_merge "$head" "$main" "$(git -C "$repo" rev-parse "$head^{tree}")"
    run_protected
    assert_stopped "merge revision was not made from current master"

    git -C "$repo" push origin ":refs/pull/7/merge" >/dev/null 2>&1
    run_protected
    assert_stopped "There may be a conflict"
}

@test "protected paths check stops when the required check used another merge revision" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    # Same parents and a different tree, as when GitHub makes the merge again.
    old="$merge"
    make_merge "$main" "$head" "$(git -C "$repo" rev-parse "$main^{tree}")"
    [ "$merge" != "$old" ]
    run_protected
    assert_stopped "required check ran on a different merge revision"

    write_log "$main" "$head" "$merge"
    printf 'x\ty\t2026-12-28T07:32:24.1Z   CI_REVISION: other\n' >> "$TEST_STATE_DIR/log"
    run_protected
    assert_stopped "required check ran on a different merge revision"
    : > "$TEST_STATE_DIR/log"
    run_protected
    assert_stopped "required check ran on a different merge revision"
}

@test "protected paths check stops when the required check did not pass" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    cp "$TEST_STATE_DIR/checks.json" "$TEST_TMPDIR/passed.json"
    local filter
    for filter in '.check_runs[0].conclusion = "failure"' '.check_runs[0].status = "in_progress"' \
        '.check_runs[0].app.slug = "other"' '.check_runs[0].head_sha = "other"' '.total_count = 2' \
        '.check_runs = [] | .total_count = 0' \
        '.check_runs += [.check_runs[0] | .id = 56 | .conclusion = "failure"] | .total_count = 2'; do
        jq "$filter" "$TEST_TMPDIR/passed.json" > "$TEST_STATE_DIR/checks.json"
        run_protected
        assert_stopped "has not passed on this head"
    done
}

@test "protected paths check stops when the branch policy status is missing, pending or failed" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    cp "$TEST_STATE_DIR/status.json" "$TEST_TMPDIR/status.json"
    local filter
    for filter in '.statuses[0].state = "pending"' '.statuses[0].state = "failure"' '.statuses[0].context = "other"' \
        '.statuses = [] | .total_count = 0' '.total_count = 2' '.sha = "other"' \
        '.statuses += [.statuses[0] | .state = "failure"] | .total_count = 2'; do
        jq "$filter" "$TEST_TMPDIR/status.json" > "$TEST_STATE_DIR/status.json"
        run_protected
        assert_stopped "'base/issue-branch-policy' has not passed on this head"
    done
}

@test "protected paths check never reports a clean result when a text tool fails" {
    create_protected_repo
    echo more >> "$repo/install.sh"
    publish_change
    local tool
    for tool in sort sed grep awk; do
        printf '#!/usr/bin/env bash\nexit 2\n' > "$TEST_MOCKBIN/$tool"
        chmod +x "$TEST_MOCKBIN/$tool"
        run_protected
        [ "$status" -ne 0 ]
        [[ "$output" != *"no match"* && "$output" != *"governance match only"* ]]
        rm "$TEST_MOCKBIN/$tool"
    done
    run_protected
    [ "$status" -eq 3 ]
}

@test "protected paths check stops when a tool fails after partial output" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    local tool
    for tool in sed sort; do
        printf '#!/usr/bin/env bash\n%q "$@"\nexit 2\n' "$(command -v "$tool")" > "$TEST_MOCKBIN/$tool"
        chmod +x "$TEST_MOCKBIN/$tool"
        run_protected
        assert_stopped "required check ran on a different merge revision"
        rm "$TEST_MOCKBIN/$tool"
    done

    printf '#!/usr/bin/env bash\n[[ "$1" != status ]] || exit 128\nexec %q "$@"\n' "$(command -v git)" > "$TEST_MOCKBIN/git"
    chmod +x "$TEST_MOCKBIN/git"
    run_protected
    assert_stopped "could not read the state of this checkout"
    rm "$TEST_MOCKBIN/git"
    run_protected
    [ "$status" -eq 0 ]
}

@test "protected paths check stops when a tool fails after printing the expected value" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    local real step
    for step in awk jq; do
        printf '#!/usr/bin/env bash\n%q "$@"\nexit 2\n' "$(command -v "$step")" > "$TEST_MOCKBIN/$step"
        chmod +x "$TEST_MOCKBIN/$step"
        run_protected
        assert_stopped
        rm "$TEST_MOCKBIN/$step"
    done

    # Only the query for the head fails here, after it prints the right head.
    printf '#!/usr/bin/env bash\n%q "$@" || exit\n[[ "$*" != *.head.sha* ]] || exit 2\n' "$(command -v jq)" > "$TEST_MOCKBIN/jq"
    chmod +x "$TEST_MOCKBIN/jq"
    run_protected
    assert_stopped "the pull request moved while it was read"
    rm "$TEST_MOCKBIN/jq"

    real="$(command -v git)"
    for step in 'rev-parse --show-toplevel' 'rev-parse --is-shallow-repository' 'rev-parse HEAD' 'ls-remote ' \
        'status ' 'fetch ' 'show -s' 'merge-base ' 'show '*:governance/protected-paths.txt 'diff '; do
        printf '#!/usr/bin/env bash\n%q "$@" || exit\n[[ "$*" != %q* ]] || exit 2\n' "$real" "$step" > "$TEST_MOCKBIN/git"
        [[ "$step" != *:governance* ]] ||
            printf '#!/usr/bin/env bash\n%q "$@" || exit\n[[ "$*" != *:governance/protected-paths.txt ]] || exit 2\n' \
                "$real" > "$TEST_MOCKBIN/git"
        chmod +x "$TEST_MOCKBIN/git"
        run_protected
        assert_stopped
        rm "$TEST_MOCKBIN/git"
    done
    run_protected
    [ "$status" -eq 0 ]
}

@test "protected paths check gives no result when any input is cut short" {
    create_protected_repo
    # Main moves the edited file into a protected folder, so only the merge comparison finds it.
    echo more >> "$repo/src/app.py"
    commit_all "$repo" "Edit the old path"
    git -C "$repo" switch master >/dev/null 2>&1
    git -C "$repo" mv src/app.py .github/workflows/app.yml
    commit_all "$repo" "Move the file"
    git -C "$repo" switch change >/dev/null 2>&1
    git -C "$repo" commit --allow-empty -m "Change" >/dev/null
    commit_all() { :; }
    publish_change

    # Each hook makes one read end early, as when Bash cannot use its temporary file.
    TEST_HOOK='read() { [[ "${FUNCNAME[1]} $2" != "base_gh_protected_paths_run line" ]] && builtin read "$@"; }' run_protected
    assert_stopped "could not read every match"
    # The list ends right after the entry that protects itself.
    TEST_HOOK='read() { [[ "${FUNCNAME[1]} ${protects_itself:-0}" != "base_gh_protected_paths_read_list 1" ]] && builtin read "$@"; }' \
        run_protected
    assert_stopped "missing or invalid"
    # Only the comparison with the merge revision has no expected count.
    TEST_HOOK='read() { [[ "${FUNCNAME[1]} ${expected:-none}" != "base_gh_changed_paths_read none" ]] && builtin read "$@"; }' \
        run_protected
    assert_stopped "could not compare the merge result"
    run_protected
    [ "$status" -eq 3 ]
}

@test "protected paths check classifies the output controls on the real list" {
    local name result
    for name in workspace_pull workspace_configure workspace_setup; do
        for result in alone mixed; do
            # Name the test folders in full, because repo and remote are not set yet here.
            rm -rf "${TEST_TMPDIR:?}/protected-repo" "${TEST_TMPDIR:?}/protected-remote.git"
            create_protected_repo "$(cat "$BASE_REPO_ROOT/governance/protected-paths.txt")"
            mkdir -p "$repo/cli/python/base_projects"
            echo change > "$repo/cli/python/base_projects/$name.py"
            [[ "$result" == alone ]] || echo more >> "$repo/docs/governance/DESIGN.md"
            publish_change
            run_protected
            [ "$status" -eq 3 ]
            [[ "$output" == *"Result: protected match"* ]]
            [[ "$output" == *"credentials: A cli/python/base_projects/$name.py"* ]]
        done
    done
}

@test "protected paths check never treats a trust change as governance alone" {
    create_protected_repo
    echo trust > "$repo/src/trust.sh"
    echo more >> "$repo/docs/governance/DESIGN.md"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"trust: A src/trust.sh"* ]]
    [[ "$output" == *"governance: M docs/governance/DESIGN.md"* ]]
    [ "$(grep -c '^  ' <<< "$output")" -eq 2 ]
}

@test "protected paths check matches nested MCP files and a first review policy, alone and with governance" {
    create_protected_repo
    mkdir -p "$repo/sub/.claude"
    echo '{}' > "$repo/sub/.mcp.json"
    echo '{}' > "$repo/sub/.claude/settings.json"
    echo '{}' > "$repo/sub/x.mcp.json"
    echo policy > "$repo/.github/base-review-policy.yml"
    echo trust > "$repo/src/trust.sh"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"mcp: A sub/.mcp.json"* ]]
    [[ "$output" == *"mcp: A sub/.claude/settings.json"* && "$output" != *"x.mcp.json"* ]]
    [[ "$output" == *"rulesets: A .github/base-review-policy.yml"* && "$output" == *"trust: A src/trust.sh"* ]]

    git -C "$repo" switch change >/dev/null 2>&1
    git -C "$repo" rm -qr sub/.claude .github/base-review-policy.yml src/trust.sh
    echo more >> "$repo/docs/governance/DESIGN.md"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"mcp: A sub/.mcp.json"* ]]
    [[ "$output" == *"governance: M docs/governance/DESIGN.md"* ]]
}

@test "protected paths check matches a first MCP file and credentials mixed with governance" {
    create_protected_repo
    echo '{}' > "$repo/.mcp.json"
    echo auth > "$repo/src/auth.sh"
    echo more >> "$repo/docs/governance/DESIGN.md"
    publish_change
    run_protected
    [ "$status" -eq 3 ]
    [[ "$output" == *"Result: protected match"* && "$output" == *"mcp: A .mcp.json"* ]]
    [[ "$output" == *"credentials: A src/auth.sh"* && "$output" == *"governance: M docs/governance/DESIGN.md"* ]]
}

@test "protected paths check stops when a revision moves during the check" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    local target
    for target in refs/heads/master refs/pull/7/head refs/pull/7/merge; do
        other="$(git -C "$repo" commit-tree -p "$head" -p "$main" -m Moved "$head^{tree}")"
        printf 'git -C %q push --force origin %s:%s\n' "$repo" "$other" "$target" > "$TEST_STATE_DIR/hook"
        run_protected
        assert_stopped "moved during the check"
        rm "$TEST_STATE_DIR/hook"
        git -C "$repo" push --force origin "$main:refs/heads/master" "$head:refs/pull/7/head" \
            "$merge:refs/pull/7/merge" >/dev/null 2>&1
    done
    run_protected
    [ "$status" -eq 0 ]
}

@test "protected paths check runs only from a clean checkout of current main" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    REAL_ROOT=yes run_protected
    assert_stopped "run this checkout's own command"

    touch "$repo/stray"
    run_protected
    assert_stopped "local changes"
    rm "$repo/stray"

    git -C "$repo" switch change >/dev/null 2>&1
    run_protected
    assert_stopped "not at current master"
}

@test "protected paths check rejects closed pull requests, other bases and bad arguments" {
    create_protected_repo
    echo more >> "$repo/src/app.py"
    publish_change
    cp "$TEST_STATE_DIR/pr.json" "$TEST_TMPDIR/pr.json"
    local filter argument
    for filter in '.state = "closed"' '.base.ref = "release"' '.base.repo.full_name = "other/base"' \
        '.number = 8' '.changed_files = 0' 'del(.changed_files)'; do
        jq "$filter" "$TEST_TMPDIR/pr.json" > "$TEST_STATE_DIR/pr.json"
        run_protected
        assert_stopped "could not read #7"
    done
    for argument in 0 abc --yes; do
        run_protected "$argument"
        [ "$status" -eq 2 ]
    done
    run_protected 7 8
    [ "$status" -eq 2 ]
    run_protected --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"This does not prove that the change is safe"* ]]
}

#!/usr/bin/env bats

load ./basectl_helpers.bash

write_gh_args_recorder() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

write_auth_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${BASE_GH_TEST_STATE_DIR:?}/gh-calls"
case "$*" in
    "auth status --hostname github.com")
        printf 'Logged in to github.com account codeforester (keyring)\nToken scopes: gist, repo, project\n'
        exit 0
        ;;
    auth\ refresh\ --hostname\ github.com*)
        printf 'OAuth refresh complete\n'
        exit 0
        ;;
esac
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

write_auth_network_failure_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status --hostname github.com" ]]; then
    printf 'error connecting to api.github.com: lookup api.github.com: no such host\n' >&2
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

write_project_scope_failure_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "project" ]]; then
    printf 'error: missing required scopes [read:project]\n' >&2
    exit 1
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

add_github_origin() {
    git -C "$1" remote add origin https://github.com/basefoundry/base.git
}

write_branch_issue_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${BASE_GH_TEST_STATE_DIR:?}/gh-calls"
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
if [[ "$1" == "api" && "$2" == repos/*/issues/117 ]]; then
    case "${BASE_GH_TEST_ISSUE_MODE:-valid}" in
        wrong-repo)
            [[ "$2" == repos/other/project/issues/117 ]] && exit 1
            exit 96
            ;;
        nonexistent)
            printf 'gh: Not Found (HTTP 404)\n' >&2
            exit 1
            ;;
        pull-request)
            printf 'pull_request\n'
            exit 0
            ;;
    esac
    if [[ "$*" == *".title"* ]]; then
        printf 'issue\n%s\n' "${BASE_GH_TEST_ISSUE_TITLE:-Add basectl gh workflow for issues}"
        exit 0
    fi
    if [[ "$*" == *".labels[].name"* ]]; then
        printf 'issue\n'
        case "${BASE_GH_TEST_ISSUE_MODE:-valid}" in
            valid)
                printf 'enhancement\nneeds-demo\n'
                ;;
            missing-category)
                printf 'needs-demo\n'
                ;;
            multiple-categories)
                printf 'bug\nenhancement\n'
                ;;
            *)
                printf 'unexpected issue mode: %s\n' "$BASE_GH_TEST_ISSUE_MODE" >&2
                exit 98
                ;;
        esac
        exit 0
    fi
    printf 'unexpected issue api args: %s\n' "$*" >&2
    exit 98
fi
if [[ "$1" == "pr" && "$2" == "create" ]]; then
    printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
    body_file=""
    while (($#)); do
        if [[ "$1" == "--body-file" ]]; then
            body_file="$2"
            break
        fi
        shift
    done
    [[ -z "$body_file" ]] || cat "$body_file" > "${BASE_GH_TEST_STATE_DIR:?}/body"
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
case "${BASE_GH_TEST_PROJECT_STATUS_MODE:-success}" in
    failure)
        printf 'simulated Project status update failure\n' >&2
        exit 42
        ;;
    missing-project)
        printf "ERROR: Project 'base' was not found for owner 'upstream'.\n" >&2
        exit 1
        ;;
esac
exit 0
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"
    export BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper"
}

create_branch_pr_repo() {
    local branch="$2"
    local repo="$1"

    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "$branch" >/dev/null
    write_branch_issue_gh_mock
}

run_branch_pr_create() {
    local repo="$1" mode="$2"
    shift 2
    run_branch_pr "$repo" "$mode" create "$@"
}

run_branch_pr() {
    local issue_mode="$2"
    local repo="$1"
    shift 2

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_ISSUE_MODE="$issue_mode" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            shift
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main pr "$@"
        ' bash "$repo" "$@"
}

write_issue_readiness_gh_mock() {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" >> "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "view" ]]; then
    if [[ "${BASE_GH_TEST_FAIL_ISSUE_VIEW:-0}" == "1" ]]; then
        printf 'GraphQL: Could not resolve to an Issue\n' >&2
        exit 1
    fi
    if [[ "$*" == *"--json body --jq .body"* ]]; then
        cat "${BASE_GH_TEST_STATE_DIR:?}/issue-body"
        exit 0
    fi
    if [[ "$*" == *"--json labels --jq .labels[].name"* ]]; then
        printf 'enhancement\nagent-ready\n'
        exit 0
    fi
    if [[ "$*" == *"--json assignees --jq .assignees[].login"* ]]; then
        printf 'codeforester\n'
        exit 0
    fi
fi
if [[ "$1" == "api" ]]; then
    if [[ "${BASE_GH_TEST_FAIL_PROJECT:-0}" == "1" && "$*" == *"projectsV2"* ]]; then
        printf 'Project API unavailable\n' >&2
        exit 1
    fi
    if [[ "$*" == *"orgs/basefoundry/issue-fields?per_page=100"* ]]; then
        if [[ "${BASE_GH_TEST_RISK_FIELD_EXISTS:-0}" == "1" ]]; then
            printf '%s\n' '[{"id":43373537,"name":"Priority"},{"id":43373538,"name":"Start date"},{"id":43373540,"name":"Effort"},{"id":99999999,"name":"Risk tier"}]'
        else
            printf '%s\n' '[{"id":43373537,"name":"Priority"},{"id":43373538,"name":"Start date"},{"id":43373540,"name":"Effort"}]'
        fi
        exit 0
    fi
    if [[ "$*" == *"contents/.github/base-project.yml"* ]]; then
        case "${BASE_GH_TEST_FIELD_SOURCE:-unset}" in
            issue_fields) printf 'project:\n  field_source: issue_fields\n' ;;
            project_fields) printf 'project:\n  field_source: project_fields\n' ;;
            *) printf 'project: {}\n' ;;
        esac
        exit 0
    fi
    if [[ "$*" == *"repos/basefoundry/consumer/issues/123/issue-field-values"* ]]; then
        printf '%s\n' "${BASE_GH_TEST_ISSUE_FIELD_VALUES:-[]}"
        exit 0
    fi
    if [[ "$*" == *"users/basefoundry"* ]]; then
        printf 'Organization\n'
        exit 0
    fi
    if [[ -n "${BASE_GH_TEST_IDENTITY_CASE:-}" ]]; then
        if [[ "$*" == *"projectsV2/10/fields"* ]]; then
            jq --arg case "$BASE_GH_TEST_IDENTITY_CASE" '.[$case].fields' "$BASE_GH_TEST_IDENTITY_FIXTURES"
            exit 0
        fi
        if [[ "$*" == *"projectsV2/10/items"* ]]; then
            jq --arg case "$BASE_GH_TEST_IDENTITY_CASE" '
                [[{content:{number:123,repository:{full_name:"basefoundry/consumer"}},fields:
                  [.[$case].fields[] | {id,name,value:{name:{raw:
                    (if .id == 900 then "High" elif .id == 11 then "P2" elif .id == 12 then "S"
                     elif .id == 111 then "P1" elif .id == 112 then "M" elif .name == "Status" then "Ready"
                     elif .name == "Area" then "CLI" elif .name == "Initiative" then "Contract Hardening" else "" end)}}}]}]]
            ' "$BASE_GH_TEST_IDENTITY_FIXTURES"
            exit 0
        fi
    fi
    if [[ "$*" == *"projectsV2/10/fields"* ]]; then
        if [[ "${BASE_GH_TEST_LEGACY_FIELDS:-0}" == "1" ]]; then
            printf '%s\n' '[{"id":"status-id","name":"Status"},{"id":"legacy-priority-id","name":"Legacy priority"},{"id":"legacy-size-id","name":"Legacy size"},{"id":"area-id","name":"Area"},{"id":"initiative-id","name":"Initiative"}]'
            exit 0
        fi
        if [[ "${BASE_GH_TEST_BOTH_FIELDS:-0}" == "1" ]]; then
            printf '%s\n' '[{"id":"status-id","name":"Status"},{"id":"priority-id","name":"Priority"},{"id":"size-id","name":"Size"},{"id":"legacy-priority-id","name":"Legacy priority"},{"id":"legacy-size-id","name":"Legacy size"},{"id":"area-id","name":"Area"},{"id":"initiative-id","name":"Initiative"}]'
            exit 0
        fi
        printf '%s\n' '[{"id":"status-id","name":"Status"},{"id":"priority-id","name":"Priority"},{"id":"size-id","name":"Size"},{"id":"area-id","name":"Area"},{"id":"initiative-id","name":"Initiative"}]'
        exit 0
    fi
    if [[ "$*" == *"projectsV2/10/items"* ]]; then
        case "${BASE_GH_TEST_PROJECT_MODE:-complete}" in
            complete)
                if [[ "${BASE_GH_TEST_LEGACY_FIELDS:-0}" == "1" ]]; then
                    printf '%s\n' '[[{"content":{"number":123,"repository":{"full_name":"basefoundry/consumer"}},"fields":[{"id":"status-id","name":"Status","value":{"name":{"raw":"Ready"}}},{"id":"legacy-priority-id","name":"Legacy priority","value":{"name":{"raw":"P1"}}},{"id":"legacy-size-id","name":"Legacy size","value":{"name":{"raw":"M"}}},{"id":"area-id","name":"Area","value":{"name":{"raw":"CLI"}}},{"id":"initiative-id","name":"Initiative","value":{"name":{"raw":"Agentic Coding Platform"}}}]}]]'
                elif [[ "${BASE_GH_TEST_BOTH_FIELDS:-0}" == "1" ]]; then
                    printf '%s\n' '[[{"content":{"number":123,"repository":{"full_name":"basefoundry/consumer"}},"fields":[{"id":"status-id","name":"Status","value":{"name":{"raw":"Ready"}}},{"id":"priority-id","name":"Priority","value":null},{"id":"size-id","name":"Size","value":null},{"id":"legacy-priority-id","name":"Legacy priority","value":{"name":{"raw":"P1"}}},{"id":"legacy-size-id","name":"Legacy size","value":{"name":{"raw":"M"}}},{"id":"area-id","name":"Area","value":{"name":{"raw":"CLI"}}},{"id":"initiative-id","name":"Initiative","value":{"name":{"raw":"Agentic Coding Platform"}}}]}]]'
                else
                    printf '%s\n' '[[{"content":{"number":123,"repository":{"full_name":"basefoundry/consumer"}},"fields":[{"id":"status-id","name":"Status","value":{"name":{"raw":"Ready"}}},{"id":"priority-id","name":"Priority","value":{"name":{"raw":"P2"}}},{"id":"size-id","name":"Size","value":{"name":{"raw":"M"}}},{"id":"area-id","name":"Area","value":{"name":{"raw":"CLI"}}},{"id":"initiative-id","name":"Initiative","value":{"name":{"raw":"Agentic Coding Platform"}}}]}]]'
                fi
                ;;
            missing)
                printf '%s\n' '[[{"content":{"number":123,"repository":{"full_name":"basefoundry/consumer"}},"fields":[{"id":"status-id","name":"Status","value":{"name":{"raw":"Ready"}}},{"id":"priority-id","name":"Priority","value":{"name":{"raw":"P2"}}},{"id":"size-id","name":"Size","value":null},{"id":"area-id","name":"Area","value":{"name":{"raw":"CLI"}}},{"id":"initiative-id","name":"Initiative","value":null}]}]]'
                ;;
            none)
                printf '%s\n' '[[]]'
                ;;
        esac
        exit 0
    fi
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
}

write_complete_issue_readiness_body() {
    cat > "$TEST_STATE_DIR/issue-body" <<'EOF'
## Goal
Make agent assignment deterministic.

## Background
Base needs issue context before a coding agent starts.

## Scope
- Add a read-only readiness check.

## Acceptance Criteria
- Complete issues report ready.

## Validation
- Run focused BATS coverage.

## Non-Goals
- Do not assign issues.

## Project Fields
- Priority, Status, Size, Area, Initiative are required.

## Agent Assignment
- Assign to codeforester after readiness passes.
EOF
}

write_field_source_repo() {
    local repo="$1" field_source="$2"

    init_git_repo "$repo"
    mkdir -p "$repo/.github"
    if [[ -n "$field_source" ]]; then
        cat > "$repo/.github/base-project.yml" <<EOF
project:
  field_source: $field_source
EOF
    else
        cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  issue_defaults:
    priority: P2
    size: S
EOF
    fi
}

write_issue_defaults_wrapper() {
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" project issue defaults "* ]]; then
    config_path=""
    while (($#)); do
        if [[ "$1" == "--config" && $# -ge 2 ]]; then
            config_path="$2"
            shift 2
        else
            shift
        fi
    done
    if [[ -n "$config_path" && -f "$config_path" ]]; then
        awk '$1 == "field_source:" { print "field_source\t" $2 }' "$config_path"
    elif [[ -n "${BASE_GH_TEST_FIELD_SOURCE:-}" ]]; then
        printf 'field_source\t%s\n' "$BASE_GH_TEST_FIELD_SOURCE"
    fi
fi
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"
}

write_incomplete_issue_readiness_body() {
    cat > "$TEST_STATE_DIR/issue-body" <<'EOF'
## Goal
Make agent assignment deterministic.

## Background
Base needs issue context before a coding agent starts.

## Scope
- Add a read-only readiness check.
EOF
}

run_gh_subcommand() {
    local cwd="${BASE_GH_TEST_CWD:-$TEST_HOME}"
    local project_wrapper="${BASE_GH_PROJECT_WRAPPER:-}"

    if [[ "$1" == "issue" && "$2" == "readiness" && -z "$project_wrapper" ]]; then
        write_issue_defaults_wrapper
        project_wrapper="$TEST_MOCKBIN/project-wrapper"
    fi

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_CWD="$cwd" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$project_wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$BASE_GH_TEST_CWD"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main "$@"
        ' bash "$@"
}

@test "basectl gh imports reusable GitHub CLI helpers" {
    local bash_libs_dir

    bash_libs_dir="$(base_bash_libs_fixture_dir)"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            [[ "$(type -t base_gh_require_cli)" == "function" ]]
            [[ "$(type -t base_gh_auth_status_diagnostics)" == "function" ]]
            [[ "$(type -t base_gh_run)" == "function" ]]
            [[ "$(type -t base_git_detect_default_branch)" == "function" ]]
            [[ "$(type -t base_gh_infer_repo_from_origin)" == "function" ]]
            [[ "$(type -t base_git_worktree_path_for_branch)" == "function" ]]
            [[ "$(type -t base_git_branch_merged_to_ref)" == "function" ]]
        '

    [ "$status" -eq 0 ]
}

@test "gh issue readiness is guarded and lazy-loaded" {
    local bash_libs_dir

    bash_libs_dir="$(base_bash_libs_fixture_dir)"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            [[ "$(type -t base_gh_issue_readiness)" != "function" ]]
            base_gh_subcommand_main issue readiness --help
            [[ "$(type -t base_gh_issue_readiness)" == "function" ]]
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_issue_readiness.sh"
            [[ "${_base_gh_issue_readiness_sourced:-}" == "1" ]]
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh issue readiness <number> [options]"* ]]
}

@test "gh issue and pr areas are sourced on demand" {
    local bash_libs_dir

    bash_libs_dir="$(base_bash_libs_fixture_dir)"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            [[ -z "${_base_gh_issue_sourced:-}" ]]
            [[ -z "${_base_gh_pr_sourced:-}" ]]
            base_gh_subcommand_main issue --help >/dev/null
            [[ "${_base_gh_issue_sourced:-}" == "1" ]]
            [[ -z "${_base_gh_pr_sourced:-}" ]]
            base_gh_subcommand_main pr --help >/dev/null
            [[ "${_base_gh_pr_sourced:-}" == "1" ]]
        '

    [ "$status" -eq 0 ]
}

@test "basectl gh auth status reports stored credential state" {
    write_auth_gh_mock

    run_gh_subcommand auth status

    [ "$status" -eq 0 ]
    [[ "$output" == *"Logged in to github.com account codeforester (keyring)"* ]]
    [[ "$output" == *"Token scopes: gist, repo, project"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == "auth status --hostname github.com" ]]
}

@test "basectl gh auth status forwards a custom hostname through the shared parser" {
    write_gh_args_recorder

    run_gh_subcommand auth status --hostname ghe.example.com

    [ "$status" -eq 0 ]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == "auth status --hostname ghe.example.com" ]]
}

@test "basectl gh auth refresh combines repeatable scopes and forwards them" {
    write_auth_gh_mock

    run_gh_subcommand auth refresh --scope project --scope read:org

    [ "$status" -eq 0 ]
    [[ "$output" == *"GitHub credentials refreshed for 'github.com'."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == "auth refresh --hostname github.com --scopes project,read:org" ]]
}

@test "basectl gh auth refresh preserves mixed scope order and clipboard forwarding" {
    write_gh_args_recorder

    run_gh_subcommand auth refresh \
        --hostname ghe.example.com \
        --scopes project,read:org \
        --scope workflow \
        --clipboard

    [ "$status" -eq 0 ]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == "auth refresh --hostname ghe.example.com --scopes project,read:org,workflow --clipboard" ]]
}

@test "basectl gh auth refresh rejects a missing scope value" {
    run_gh_subcommand auth refresh --scope

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--scope' requires a scope argument."* ]]
}

@test "basectl gh auth status preserves rejection of equals-form hostname options" {
    run_gh_subcommand auth status --hostname=github.com

    [ "$status" -eq 2 ]
    [[ "$output" == *"Unknown auth status option '--hostname=github.com'."* ]]
}

@test "basectl gh auth refresh refuses to hide an environment token override" {
    write_auth_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_CWD="$TEST_HOME" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        GH_TOKEN="test-token" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$BASE_GH_TEST_CWD"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main auth refresh --scope project
        ' bash

    [ "$status" -eq 2 ]
    [[ "$output" == *"Cannot refresh the stored GitHub credential while GH_TOKEN is set."* ]]
    [ ! -f "$TEST_STATE_DIR/gh-calls" ]
}

@test "basectl gh auth status warns when an environment token overrides storage" {
    write_auth_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_CWD="$TEST_HOME" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        GH_TOKEN="test-token" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$BASE_GH_TEST_CWD"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main auth status
        ' bash

    [ "$status" -eq 0 ]
    [[ "$output" == *"GitHub CLI is using GH_TOKEN from the environment"* ]]
}

@test "basectl gh auth status distinguishes network failures from auth failures" {
    write_auth_network_failure_gh_mock

    run_gh_subcommand auth status

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to reach GitHub while checking authentication"* ]]
    [[ "$output" != *"Run 'gh auth login"* ]]
}

@test "basectl gh project failures suggest the auth scope refresh" {
    write_project_scope_failure_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_run project item-list 10
        ' bash

    [ "$status" -eq 1 ]
    [[ "$output" == *"missing required scopes [read:project]"* ]]
    [[ "$output" == *"basectl gh auth refresh --scope project"* ]]
}

@test "basectl gh default branch and repo inference delegate to reusable gh helpers" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_git_detect_default_branch() {
                printf -v "$2" "%s" "develop"
            }
            base_gh_infer_repo_from_origin() {
                printf -v "$2" "%s" "owner/repo"
            }
            printf "default=%s\n" "$(base_gh_default_branch)"
            printf "repo=%s\n" "$(base_gh_infer_github_repo)"
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"default=develop"* ]]
    [[ "$output" == *"repo=owner/repo"* ]]
}

@test "basectl gh joins CSV output through reusable string helper" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_str_join() {
                printf "%s\n" "$*" > "${BASE_GH_TEST_STATE_DIR:?}/str-join"
                printf -v "$1" "%s" "joined-by-helper"
            }
            base_gh_join_csv Status Priority Area
        '

    [ "$status" -eq 0 ]
    [ "$output" = "joined-by-helper" ]
    [ "$(cat "$TEST_STATE_DIR/str-join")" = "joined ,  values" ]
}

@test "basectl gh prints help" {
    run_basectl gh --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl gh auth status"* ]]
    [[ "$output" == *"basectl gh auth refresh"* ]]
    [[ "$output" == *"basectl gh issue start <number>"* ]]
    [[ "$output" == *"basectl gh project doctor --project <title>"* ]]
    [[ "$output" == *"basectl gh project configure --project <title>"* ]]
    [[ "$output" == *"basectl gh project issue set-fields <number>"* ]]
    [[ "$output" == *"basectl gh worktree prune"* ]]
    [[ "$output" != *"basectl gh todo"* ]]
    [[ "$output" == *"<category>/<issue>-<YYYYMMDD>-<slug>"* ]]
    [[ "$output" == *"sets project.issue_defaults.assignee"* ]]
}

@test "basectl gh auth prints command-scoped help" {
    run_basectl gh auth --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh auth status [--hostname <host>]"* ]]
    [[ "$output" == *"--scope <scope>"* ]]
    [[ "$output" == *"GH_TOKEN/GITHUB_TOKEN"* ]]

    run_basectl gh auth refresh --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Additional OAuth scope"* ]]
}

@test "basectl gh issue prints area help" {
    run_basectl gh issue --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh issue list"* ]]
    [[ "$output" == *"basectl gh issue create"* ]]
    [[ "$output" == *"basectl gh issue readiness <number>"* ]]
    [[ "$output" == *"basectl gh issue start <number>"* ]]
    [[ "$output" == *"Issue create project options:"* ]]
    [[ "$output" == *"--assignee <login>"* ]]
    [[ "$output" == *"--no-assignee"* ]]
    [[ "$output" == *"--size <T|S|M|L>"* ]]
    [[ "$output" == *"sets Effort when project.field_source is issue_fields"* ]]
    [[ "$output" == *"--repo, -R <owner/name>"* ]]
    [[ "$output" == *"the explicit option, GH_REPO, then the origin remote"* ]]
    [[ "$output" == *"Default category: enhancement."* ]]
    [[ "$output" == *"Default assignee: none unless project.issue_defaults.assignee is set in .github/base-project.yml."* ]]
    [[ "$output" == *"Categories: bug, enhancement, documentation, ci, security."* ]]
    [[ "$output" != *"basectl gh pr create"* ]]
    [[ "$output" != *"basectl gh worktree prune"* ]]
}

@test "basectl gh issue start prints leaf help without an issue number" {
    run_basectl gh issue start --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl gh issue start <number>"* ]]
    [[ "$output" == *"--repo, -R <owner/name>"* ]]
    [[ "$output" == *"--category <category>"* ]]
    [[ "$output" == *"--title <title>"* ]]
    [[ "$output" == *"--project <title>"* ]]
    [[ "$output" == *"--project-owner <login>"* ]]
    [[ "$output" == *"--no-project"* ]]
    [[ "$output" == *"--allow-cross-repo"* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
    [[ "$output" != *"ERROR:"* ]]
}

@test "basectl gh issue leaves print command-scoped help" {
    run_basectl gh issue list --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh issue list [gh options...]"* ]]
    [[ "$output" != *"--category"* ]]

    run_basectl gh issue create --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh issue create --title <title> [options]"* ]]
    [[ "$output" == *"--no-project"* ]]
    [[ "$output" == *"--allow-cross-repo"* ]]
    [[ "$output" != *"--project-number"* ]]

    run_basectl gh issue readiness --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh issue readiness <number> [options]"* ]]
    [[ "$output" == *"--project-number <number>"* ]]
    [[ "$output" == *"--mode <before-review|before-start>"* ]]
    [[ "$output" != *"--category"* ]]
}

@test "basectl gh issue readiness reports ready when body and Project metadata are complete" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 0 ]
    [[ "$output" == *"Issue #123 readiness: ready"* ]]
    [[ "$output" == *"Repository: basefoundry/consumer"* ]]
    [[ "$output" == *"Body sections: ok"* ]]
    [[ "$output" == *"Project fields: ok"* ]]
    [[ "$output" == *"Labels: enhancement, agent-ready"* ]]
    [[ "$output" == *"Assignees: codeforester"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" != *"issue-field-values"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" != *"issue-fields?per_page=100"* ]]
}

@test "basectl gh issue readiness requires issue Priority and Effort in issue_fields mode without assuming Risk exists" {
    local repo

    repo="$TEST_TMPDIR/issue-fields"
    write_field_source_repo "$repo" issue_fields
    write_issue_defaults_wrapper
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_FIELD_SOURCE=issue_fields BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        BASE_GH_TEST_RISK_FIELD_EXISTS=0 \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project fields: missing Priority, Effort, Risk tier (organization field missing)"* ]]
}

@test "basectl gh issue readiness requires Risk tier in issue_fields mode once the organization field exists" {
    local repo

    repo="$TEST_TMPDIR/issue-fields"
    write_field_source_repo "$repo" issue_fields
    write_issue_defaults_wrapper
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_FIELD_SOURCE=issue_fields BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        BASE_GH_TEST_RISK_FIELD_EXISTS=1 \
        BASE_GH_TEST_ISSUE_FIELD_VALUES='[{"issue_field_name":"Priority","single_select_option":{"name":"High"}},{"issue_field_name":"Effort","single_select_option":{"name":"Small"}}]' \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project fields: missing Risk tier (issue value missing)"* ]]
}

@test "basectl gh issue readiness requires Risk tier in project_fields rollback mode once the organization field exists" {
    local repo

    repo="$TEST_TMPDIR/project-fields"
    write_field_source_repo "$repo" project_fields
    write_issue_defaults_wrapper
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_FIELD_SOURCE=project_fields BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        BASE_GH_TEST_LEGACY_FIELDS=1 BASE_GH_TEST_RISK_FIELD_EXISTS=1 \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project fields: missing Risk tier (issue value missing)"* ]]
}

@test "basectl gh issue readiness prefers empty standard fields over populated legacy fields" {
    local repo="$TEST_TMPDIR/project-fields-with-restored-names"

    write_field_source_repo "$repo" project_fields
    write_issue_defaults_wrapper
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_FIELD_SOURCE=project_fields BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        BASE_GH_TEST_BOTH_FIELDS=1 BASE_GH_TEST_RISK_FIELD_EXISTS=0 \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project fields: missing Priority, Effort, Risk tier (organization field missing)"* ]]
}

@test "issue readiness reads another repository's field-source config through the Contents API" {
    write_issue_readiness_gh_mock
    write_issue_defaults_wrapper
    cat > "$TEST_MOCKBIN/ruby" <<'EOF'
#!/usr/bin/env bash
touch "${BASE_GH_TEST_STATE_DIR:?}/ruby-called"
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/ruby"

    run env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" BASE_GH_TEST_FIELD_SOURCE=issue_fields \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        bash -c '
            cd "$BASE_HOME"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh_issue_readiness.sh"
            base_gh_issue_readiness_field_source_for_repo basefoundry/consumer
        '

    [ "$status" -eq 0 ]
    [ "$output" = "issue_fields" ]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == *"repos/basefoundry/consumer/contents/.github/base-project.yml"* ]]
    [ ! -e "$TEST_STATE_DIR/ruby-called" ]
}

@test "basectl gh issue readiness paginates Project items through the REST API" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 0 ]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == *"api --method GET --paginate --slurp orgs/basefoundry/projectsV2/10/items"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" != *"project item-list"* ]]
}

@test "basectl gh issue readiness reports partial when Project validation is omitted" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    run_gh_subcommand issue readiness 123 --repo basefoundry/consumer

    [ "$status" -eq 1 ]
    [[ "$output" == *"Issue #123 readiness: partial"* ]]
    [[ "$output" == *"Body sections: ok"* ]]
    [[ "$output" == *"Project fields: skipped"* ]]
    [[ "$output" == *"Pass --project-owner and --project-number to validate Project fields."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" != *"project item-list"* ]]
}

@test "basectl gh issue readiness parses the selected leaf through the shared helper" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    run_gh_subcommand issue readiness 123 --repo --format

    [ "$status" -eq 1 ]
    [[ "$output" == *"Issue #123 readiness: partial"* ]]
    [[ "$output" == *"Repository: --format"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == *"issue view 123 --repo --format"* ]]
}

@test "basectl gh issue readiness reports missing body sections with fix hints" {
    write_issue_readiness_gh_mock
    write_incomplete_issue_readiness_body

    run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Issue #123 readiness: not ready"* ]]
    [[ "$output" == *"Body sections: missing Acceptance Criteria, Validation, Non-Goals, Project Fields, Agent Assignment"* ]]
    [[ "$output" == *"Fix hint: add non-empty ## sections for the missing issue context."* ]]
}

@test "basectl gh issue readiness reports missing Project metadata" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_PROJECT_MODE=missing \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Issue #123 readiness: not ready"* ]]
    [[ "$output" == *"Project fields: missing Initiative, Size"* ]]
    [[ "$output" == *"Fix hint: set missing Project fields before assigning implementation work."* ]]
}

@test "basectl gh issue readiness distinguishes a missing Project item" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_PROJECT_MODE=none \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project fields: missing Project item, Status, Priority, Size, Area, Initiative"* ]]
}

@test "basectl gh issue readiness reports Project API failures" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_FAIL_PROJECT=1 \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10

    [ "$status" -eq 1 ]
    [[ "$output" == *"Project API unavailable"* ]]
    [[ "$output" == *"GitHub command failed: gh api --method GET orgs/basefoundry/projectsV2/10/fields -f per_page=100"* ]]
}

@test "basectl gh issue readiness reports GitHub API failures" {
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body

    BASE_GH_TEST_FAIL_ISSUE_VIEW=1 \
        run_gh_subcommand issue readiness 123 --repo basefoundry/consumer

    [ "$status" -eq 1 ]
    [[ "$output" == *"GraphQL: Could not resolve to an Issue"* ]]
    [[ "$output" == *"GitHub command failed: gh issue view 123 --repo basefoundry/consumer --json body --jq .body"* ]]
}

@test "basectl gh pr prints area help" {
    run_basectl gh pr --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh pr create"* ]]
    [[ "$output" == *"basectl gh pr checks"* ]]
    [[ "$output" == *"basectl gh pr merge"* ]]
    [[ "$output" == *"basectl gh pr create [--no-fixes] [gh options...]"* ]]
    [[ "$output" == *"--no-fixes"* ]]
    [[ "$output" == *"issue-linked PR workflow"* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
    [[ "$output" != *"basectl gh branch prune"* ]]
}

@test "basectl gh pr leaves print command-scoped help" {
    run_basectl gh pr create --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh pr create [gh options...]"* ]]
    [[ "$output" == *"--no-fixes"* ]]
    [[ "$output" != *"basectl gh pr merge"* ]]

    run_basectl gh pr status --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh pr status [gh options...]"* ]]
    [[ "$output" != *"--no-fixes"* ]]
    [[ "$output" != *"basectl gh pr create"* ]]
}

@test "basectl gh project prints area help" {
    run_basectl gh project --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh project doctor --project <title>"* ]]
    [[ "$output" == *"basectl gh project views --project <title>"* ]]
    [[ "$output" == *"basectl gh project configure --project <title>"* ]]
    [[ "$output" == *"basectl gh project issue set-fields <number>"* ]]
    [[ "$output" == *"Project operations delegate to Base's Python Project engine."* ]]
    [[ "$output" != *"basectl gh issue create"* ]]
    [[ "$output" != *"basectl gh worktree prune"* ]]
}

@test "basectl gh project configure help lists delegated Python options" {
    run_basectl gh project configure --help

    [ "$status" -eq 0 ]
    for flag in "--schema base-project" "--config <path>" "--copy-fields-from <title>" "--replace-project" "--initiative-option <name>" "--dry-run"; do
        [[ "$output" == *"$flag"* ]]
    done
}

@test "basectl gh project and branch leaves print command-scoped help" {
    run_basectl gh project doctor --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh project doctor --project <title> [options]"* ]]
    [[ "$output" == *"--schema base-project"* ]]
    [[ "$output" == *"--config <path>"* ]]
    [[ "$output" != *"--dry-run"* ]]
    [[ "$output" != *"basectl gh project configure"* ]]

    run_basectl gh project views --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh project views --project <title> [--owner <login>] [--config <path>] [--write] [--recreate [--journal <path>]]"* ]]
    [[ "$output" == *"--write            Create missing views and issue fields"* ]]
    [[ "$output" == *"--journal <path>   Append-only JSONL recovery journal"* ]]

    run_basectl gh branch stale --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh branch stale [--days <days>]"* ]]
    [[ "$output" != *"--dry-run"* ]]
    [[ "$output" != *"--remote"* ]]

    run_basectl gh branch prune --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh branch prune [options]"* ]]
    [[ "$output" == *"--dry-run"* ]]
    [[ "$output" == *"--remote"* ]]
    [[ "$output" != *"--days"* ]]
}

@test "basectl gh project issue set-fields prints concrete help" {
    run_basectl gh project issue set-fields --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl gh project issue set-fields <number>"* ]]
    [[ "$output" == *"--status <name>"* ]]
    [[ "$output" == *"--priority <name>"* ]]
    [[ "$output" == *"--area <name>"* ]]
    [[ "$output" == *"--initiative <name>"* ]]
    [[ "$output" == *"--size <T|S|M|L>"* ]]
    [[ "$output" == *"--allow-cross-repo"* ]]
    [[ "$output" != *"[field options...]"* ]]
    [[ "$output" != *"basectl gh project configure"* ]]
}

@test "basectl gh set-fields help lists no-defaults in its usage line" {
    local usage_line

    run_basectl gh project issue set-fields --help

    [ "$status" -eq 0 ]
    usage_line="$(printf '%s\n' "$output" | sed -n '/^  basectl gh project issue set-fields <number>/p')"
    [[ "$usage_line" == *"[--no-defaults]"* ]]
}

@test "basectl gh set-fields help explains the no-defaults option" {
    local option_line

    run_basectl gh project issue set-fields --help

    [ "$status" -eq 0 ]
    option_line="$(printf '%s\n' "$output" | sed -n '/^  --no-defaults /p')"
    [[ "$option_line" == *"Write only the fields passed; don't fill the others from the config's issue defaults."* ]]
}

@test "basectl gh set-fields help qualifies configured default filling" {
    local config_line

    run_basectl gh project issue set-fields --help

    [ "$status" -eq 0 ]
    config_line="$(printf '%s\n' "$output" | sed -n '/^  --config /p')"
    [[ "$config_line" == *"Field options you omit are filled from its issue_defaults where one is set, replacing differing current values."* ]]
}

@test "basectl gh help lists no-defaults on its set-fields line" {
    local usage_line

    run_basectl gh --help

    [ "$status" -eq 0 ]
    usage_line="$(printf '%s\n' "$output" | sed -n '/^  basectl gh project issue set-fields <number>/p')"
    [[ "$usage_line" == *"[--no-defaults]"* ]]
}

@test "basectl gh project help lists config and no-defaults on its set-fields line" {
    local usage_line

    run_basectl gh project --help

    [ "$status" -eq 0 ]
    usage_line="$(printf '%s\n' "$output" | sed -n '/^  basectl gh project issue set-fields <number>/p')"
    [[ "$usage_line" == *"[--config <path>] [--no-defaults]"* ]]
}

@test "basectl gh rejects retired todo area" {
    run_basectl gh todo --help

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Unknown gh area 'todo'."* ]]
    [[ "$output" != *"TODO.md"* ]]
    [[ "$output" != *"basectl gh todo plan"* ]]
}

@test "basectl gh usage errors return status 2" {
    run_basectl gh issue unknown

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Unknown gh issue command 'unknown'."* ]]
    [[ "$output" == *"basectl gh issue create"* ]]

    run_basectl gh issue create

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Missing required --title."* ]]

    run_basectl gh issue create --bad-option

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Unknown option '--bad-option'."* ]]
}

@test "basectl gh slug generation does not require tr or sed" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            tr() { printf "tr should not run\n" >&2; return 97; }
            sed() { printf "sed should not run\n" >&2; return 98; }
            printf "slug=%s\n" "$(base_gh_slug "  A/B: Thing -- #42!  ")"
            printf "fallback=%s\n" "$(base_gh_slug "!!!")"
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"slug=a-b-thing-42"* ]]
    [[ "$output" == *"fallback=work"* ]]
    [[ "$output" != *"tr should not run"* ]]
    [[ "$output" != *"sed should not run"* ]]
}

@test "basectl gh issue create accepts explicit assignee" {
    write_gh_args_recorder

    run_gh_subcommand issue create --category bug --title "Repair branch pruning" \
        --repo codeforester/base --assignee codeforester --no-project

    [ "$status" -eq 0 ]
    [[ "$output" != *"Using default --category"* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Repair branch pruning --label bug --assignee codeforester --repo codeforester/base" ]
}

@test "basectl gh issue create preserves shared parser duplicate values" {
    write_gh_args_recorder

    run_gh_subcommand issue create \
        --category bug --category enhancement \
        --title "First title" --title "Second title" \
        --repo codeforester/base --no-project

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Second title --label enhancement --repo codeforester/base" ]
}

@test "basectl gh issue create announces default category without forcing an assignee" {
    write_gh_args_recorder

    run_gh_subcommand issue create --title "Default category issue" \
        --repo codeforester/base --no-project

    [ "$status" -eq 0 ]
    [[ "$output" == *"Using default --category: enhancement"* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Default category issue --label enhancement --repo codeforester/base" ]
}

@test "basectl gh issue create uses repo config assignee default" {
    write_gh_args_recorder
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
if [[ "$*" == *" base_github_projects project issue defaults "* ]]; then
    printf 'assignee\tcodeforester\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    BASE_GH_TEST_CWD="$BASE_REPO_ROOT" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        run_gh_subcommand issue create --category bug --title "Base repo issue" \
            --repo basefoundry/base --no-project

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Base repo issue --label bug --assignee codeforester --repo basefoundry/base" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue defaults --config $BASE_REPO_ROOT/.github/base-project.yml" ]
}

@test "basectl gh issue create reads assignee defaults through Python project config" {
    local repo
    local repo_root

    repo="$TEST_TMPDIR/base-like"
    init_git_repo "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    git -C "$repo" remote add origin git@github.com:basefoundry/base-like.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  issue_defaults: {assignee: codeforester}
EOF
    write_gh_args_recorder
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
if [[ "$*" == *" base_github_projects project issue defaults "* ]]; then
    printf 'assignee\tcodeforester\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    BASE_GH_TEST_CWD="$repo" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        run_gh_subcommand issue create --category bug --title "Base-like repo issue" \
            --repo basefoundry/base-like --no-project

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Base-like repo issue --label bug --assignee codeforester --repo basefoundry/base-like" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue defaults --config $repo_root/.github/base-project.yml" ]
}

@test "basectl gh issue create --no-assignee ignores repo config assignee default" {
    write_gh_args_recorder

    BASE_GH_TEST_CWD="$BASE_REPO_ROOT" \
        run_gh_subcommand issue create --category bug --title "Unassigned Base repo issue" \
            --repo basefoundry/base --no-assignee --no-project

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Unassigned Base repo issue --label bug --repo basefoundry/base" ]
}

@test "basectl gh issue create continues when auth status is transiently unavailable" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    printf 'github.com\n' >&2
    printf '  X failed to reach api.github.com\n' >&2
    exit 1
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "create" ]]; then
    printf 'https://github.com/codeforester/base/issues/749\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category bug --title "Make auth preflight resilient" --repo codeforester/base --assignee codeforester --no-project
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"https://github.com/codeforester/base/issues/749"* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Make auth preflight resilient --label bug --assignee codeforester --repo codeforester/base" ]
}

@test "basectl gh issue create updates repo project metadata when repo is known" {
    local repo
    local repo_root

    repo="$TEST_TMPDIR/bankbuddy"
    init_git_repo "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    git -C "$repo" remote add origin git@github.com:codeforester/bankbuddy.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  areas:
    - CLI
  initiatives:
    - MVP
  issue_defaults:
    status: Backlog
    priority: P1
    size: M
    area: CLI
    initiative: MVP
EOF
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "create" ]]; then
    printf 'https://github.com/codeforester/bankbuddy/issues/51\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" base_github_projects project issue defaults "* ]]; then
    printf 'status\tBacklog\n'
    printf 'priority\tP1\n'
    printf 'size\tM\n'
    printf 'area\tCLI\n'
    printf 'initiative\tMVP\n'
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category enhancement --title "Add transaction filter" --allow-cross-repo
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"https://github.com/codeforester/bankbuddy/issues/51"* ]]
    [[ "$output" == *"Project 'bankbuddy': Status=Backlog, Priority=P1, Size=M, Area=CLI, Initiative=MVP applied."* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Add transaction filter --label enhancement --repo codeforester/bankbuddy" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 51 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml --allow-cross-repo" ]
}

@test "basectl gh issue create accepts explicit project size override" {
    local repo
    local repo_root

    repo="$TEST_TMPDIR/bankbuddy"
    init_git_repo "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    git -C "$repo" remote add origin git@github.com:codeforester/bankbuddy.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  issue_defaults:
    status: Backlog
    priority: P2
    size: S
EOF
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "create" ]]; then
    printf 'https://github.com/codeforester/bankbuddy/issues/52\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" base_github_projects project issue defaults "* ]]; then
    printf 'status\tBacklog\n'
    printf 'priority\tP2\n'
    printf 'size\tS\n'
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category enhancement --title "Fix typo" --size T
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"https://github.com/codeforester/bankbuddy/issues/52"* ]]
    [[ "$output" == *"Project 'bankbuddy': Status=Backlog, Priority=P2, Size=T applied."* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Fix typo --label enhancement --repo codeforester/bankbuddy" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 52 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml --size T" ]
}

@test "basectl gh issue create reports explicit issue-field overrides" {
    local repo
    local repo_root

    repo="$TEST_TMPDIR/bankbuddy"
    init_git_repo "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    git -C "$repo" remote add origin git@github.com:codeforester/bankbuddy.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  field_source: issue_fields
  issue_defaults:
    status: Backlog
    priority: Medium
    effort: Small
EOF
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "create" ]]; then
    printf 'https://github.com/codeforester/bankbuddy/issues/53\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" base_github_projects project issue defaults "* ]]; then
    printf 'field_source\tissue_fields\n'
    printf 'status\tBacklog\n'
    printf 'priority\tMedium\n'
    printf 'effort\tSmall\n'
    printf 'area\tProduct\n'
    printf 'initiative\tAdoption Polish\n'
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category enhancement --title "Fix typo" --priority P1 --size L
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"https://github.com/codeforester/bankbuddy/issues/53"* ]]
    [[ "$output" == *"Project 'bankbuddy': Status=Backlog, Priority=High, Effort=Large, Area=Product, Initiative=Adoption Polish applied."* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Fix typo --label enhancement --repo codeforester/bankbuddy" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 53 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml --size L --priority P1" ]

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category enhancement --title "Fix typo" --priority High --effort Large
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Project 'bankbuddy': Status=Backlog, Priority=High, Effort=Large, Area=Product, Initiative=Adoption Polish applied."* ]]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 53 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml --priority High --effort Large" ]
}

@test "basectl gh issue create warns when project metadata update fails" {
    local repo
    local repo_root

    repo="$TEST_TMPDIR/bankbuddy"
    init_git_repo "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    git -C "$repo" remote add origin git@github.com:codeforester/bankbuddy.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  issue_defaults:
    status: Backlog
    priority: P2
    size: S
EOF
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/gh-args"
if [[ "$1" == "issue" && "$2" == "create" ]]; then
    printf 'https://github.com/codeforester/bankbuddy/issues/53\n'
fi
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
printf 'project engine failed\n' >&2
exit 17
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --category enhancement --title "Fix project metadata warning"
        ' bash "$repo"

    [ "$status" -eq 17 ]
    [[ "$output" == *"https://github.com/codeforester/bankbuddy/issues/53"* ]]
    [[ "$output" == *"project engine failed"* ]]
    [[ "$output" == *"Issue #53 was created, but Project metadata is incomplete."* ]]
    [[ "$output" == *"Project field update failed. Set fields manually or resume the metadata update with:"* ]]
    [[ "$output" == *"basectl gh project issue set-fields 53 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml"* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "issue create --title Fix project metadata warning --label enhancement --repo codeforester/bankbuddy" ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 53 --project bankbuddy --owner codeforester --repo codeforester/bankbuddy --config $repo_root/.github/base-project.yml" ]
}

@test "basectl gh issue create help does not require authentication" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue create --help
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl gh issue create"* ]]
    [[ "$output" == *"sets Effort when project.field_source is issue_fields"* ]]
    [[ "$output" != *"GitHub CLI authentication is not ready."* ]]
    [[ "$output" != *"unexpected gh args"* ]]
}

@test "basectl gh project dispatches to Python engine" {
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
printf '%s\n' "${BASE_CLI_DISPLAY_COMMAND:-}" > "${BASE_GH_TEST_STATE_DIR:?}/display-command"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main project doctor --project "Base Roadmap" --owner codeforester
        '

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project doctor --project Base Roadmap --owner codeforester" ]
    [ "$(cat "$TEST_STATE_DIR/display-command")" = "basectl gh" ]
}

@test "basectl forwards project-scoped config to the Python Project engine" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"
    config_path="$TEST_TMPDIR/base-project.yml"
    : > "$config_path"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" gh project configure \
        --project base-bash-libs --owner basefoundry --repo basefoundry/base-bash-libs \
        --config "$config_path"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project configure --project base-bash-libs --owner basefoundry --repo basefoundry/base-bash-libs --config $config_path" ]

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" gh project doctor \
        --project base-bash-libs --owner basefoundry --config "$config_path"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project doctor --project base-bash-libs --owner basefoundry --config $config_path" ]

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" gh project views \
        --project base-bash-libs --owner basefoundry --config "$config_path"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project views --project base-bash-libs --owner basefoundry --config $config_path" ]
}

@test "basectl forwards project issue config to the Python Project engine" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    exit 0
fi
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"
    config_path="$TEST_TMPDIR/base-project.yml"
    : > "$config_path"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" gh project issue defaults --config "$config_path"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue defaults --config $config_path" ]

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
        PATH="$TEST_MOCKBIN:$TEST_BASH_BIN_DIR:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" gh project issue set-fields 2247 \
        --project base --owner basefoundry --repo basefoundry/base --config "$config_path"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 2247 --project base --owner basefoundry --repo basefoundry/base --config $config_path" ]
}

@test "basectl gh issue list reports command failure with auth diagnostics" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "auth status -h github.com" ]]; then
    printf 'github.com\n' >&2
    printf '  X failed to reach api.github.com\n' >&2
    printf '  - check your internet connection or GitHub API access\n' >&2
    exit 1
fi
if [[ "$*" == "issue list" ]]; then
    printf 'HTTP 401: Bad credentials\n' >&2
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
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue list
        '

    [ "$status" -eq 1 ]
    [[ "$output" == *"HTTP 401: Bad credentials"* ]]
    [[ "$output" == *"GitHub command failed: gh issue list"* ]]
    [[ "$output" == *"gh auth status: github.com"* ]]
    [[ "$output" == *"gh auth status:   X failed to reach api.github.com"* ]]
    [[ "$output" == *"gh auth status:   - check your internet connection or GitHub API access"* ]]
    [[ "$output" != *"unexpected gh args"* ]]
}

@test "basectl gh issue start prints worktree command from issue metadata" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$(printf '%s\n' "$output" | sed -n '1p')" == "enhancement/117-"*"-add-basectl-gh-workflow-for-issues" ]]
    [ "$(printf '%s\n' "$output" | sed -n '2p')" = "" ]
    [ "$(printf '%s\n' "$output" | sed -n '3p')" = "To create a worktree:" ]
    [[ "$(printf '%s\n' "$output" | sed -n '4p')" == "  git worktree add -b enhancement/117-"*"-add-basectl-gh-workflow-for-issues "*"/repo-worktrees/117-add-basectl-gh-workflow-for-issues origin/master" ]]
    [ "$(git -C "$repo" branch --show-current)" = "master" ]
    [[ "$output" == *"Project status: In Progress (verified for issue #117)."* ]]
}

@test "basectl gh issue start moves the Project item to In Progress before handoff" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/upstream/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117

    [ "$status" -eq 0 ]
    [[ "$output" == *"Project status: In Progress (verified for issue #117)."* ]]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 117 --project base --owner upstream --repo upstream/base --status In Progress --no-defaults" ]
}

@test "basectl gh issue start uses configured source and fills an empty Start date" {
    local config_path repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/upstream/base.git
    mkdir -p "$repo/.github"
    cat > "$repo/.github/base-project.yml" <<'EOF'
project:
  field_source: issue_fields
  issue_defaults:
    priority: Medium
    effort: Small
EOF
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock
    cat > "$TEST_MOCKBIN/project-wrapper" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *" project issue defaults "* ]]; then
    printf 'field_source\tissue_fields\n'
    exit 0
fi
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
exit 0
EOF
    chmod +x "$TEST_MOCKBIN/project-wrapper"
    config_path="$(git -C "$repo" rev-parse --show-toplevel)/.github/base-project.yml"

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/wrapper-args")" = "--project base base_github_projects project issue set-fields 117 --project base --owner upstream --repo upstream/base --status In Progress --no-defaults --config $config_path --start-date-today-if-empty" ]
}

@test "basectl gh issue start blocks the worktree handoff when Project status fails" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/upstream/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_PROJECT_STATUS_MODE=failure run_gh_subcommand issue start 117

    [ "$status" -eq 42 ]
    [[ "$output" == *"Unable to move issue #117 to Project Status=In Progress."* ]]
    [[ "$output" == *"Worktree handoff was not printed"* ]]
    [[ "$output" != *"To create a worktree:"* ]]
}

@test "basectl gh issue start preserves the handoff when no linked Project exists" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_PROJECT_STATUS_MODE=missing-project run_gh_subcommand issue start 117 --repo upstream/base

    [ "$status" -eq 0 ]
    [[ "$output" == *"enhancement/117-"*"-add-basectl-gh-workflow-for-issues"* ]]
    [[ "$output" == *"No linked Project was found"* ]]
    [[ "$output" == *"To create a worktree:"* ]]
    [[ "$output" == *"Project status: not updated (no linked Project found; handoff continued)."* ]]
}

@test "basectl gh issue start supports an intentional Project-independent handoff" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/upstream/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117 --no-project

    [ "$status" -eq 0 ]
    [[ "$output" == *"Project status: skipped (--no-project)."* ]]
    [ ! -e "$TEST_STATE_DIR/wrapper-args" ]
}

@test "basectl gh issue start parses the selected leaf through the shared helper" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_arg_parse() {
                local options_name="$1" positionals_name="$2"
                shift 4
                printf "%s\n" "$*" > "$BASE_GH_TEST_STATE_DIR/parser-args"
                eval "$options_name=([category]=enhancement [title]=\"Prune merged branches\" [repo]=upstream/base)"
                eval "$positionals_name=()"
            }
            base_gh_subcommand_main issue start 117 --category enhancement --title "Prune merged branches" -R upstream/base
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == "enhancement/117-"*"-prune-merged-branches"* ]]
    [ "$(cat "$TEST_STATE_DIR/parser-args")" = "--category=enhancement --title=Prune merged branches --repo=upstream/base" ]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/upstream/base/issues/117 --jq"* ]]
}

@test "basectl gh issue start reports a missing repository argument before GitHub lookup" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --repo
        ' bash "$repo"

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--repo' requires a repository argument."* ]]
    [ ! -f "$TEST_STATE_DIR/gh-calls" ]
}

@test "basectl gh issue start verifies an explicit category and title against the issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --category enhancement --title "Prune merged branches"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$(printf '%s\n' "$output" | sed -n '1p')" == "enhancement/117-"*"-prune-merged-branches" ]]
    [ "$(printf '%s\n' "$output" | sed -n '2p')" = "" ]
    [ "$(printf '%s\n' "$output" | sed -n '3p')" = "To create a worktree:" ]
    [[ "$(printf '%s\n' "$output" | sed -n '4p')" == "  git worktree add -b enhancement/117-"*"-prune-merged-branches "*"/repo-worktrees/117-prune-merged-branches origin/master" ]]
    [ "$(git -C "$repo" branch --show-current)" = "master" ]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/basefoundry/base/issues/117 --jq"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"issue view 117"* ]]
}

@test "basectl gh issue start honors an explicit upstream repository before GH_REPO and origin" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/fork-owner/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        GH_REPO="github.com/environment/base" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 -R upstream/base --title "Prune merged branches"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == "enhancement/117-"*"-prune-merged-branches"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/upstream/base/issues/117 --jq"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"repos/environment/base/issues/117"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"repos/fork-owner/base/issues/117"* ]]
}

@test "basectl gh issue start honors GH_REPO before a fork origin" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/fork-owner/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        GH_REPO="github.com/upstream/base" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --title "Prune merged branches"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == "enhancement/117-"*"-prune-merged-branches"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/upstream/base/issues/117 --jq"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"repos/fork-owner/base/issues/117"* ]]
}

@test "basectl gh issue start rejects an explicit category that mismatches the issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --category bug --title "Prune merged branches"
        ' bash "$repo"

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--category bug' does not match issue #117 category 'enhancement'."* ]]
    [[ "$output" != *"To create a worktree:"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/basefoundry/base/issues/117 --jq"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"issue view 117"* ]]
}

@test "basectl gh issue start gets branch date without date command" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock

    cat > "$TEST_MOCKBIN/date" <<'EOF'
#!/usr/bin/env bash
printf 'date should not run: %s\n' "$*" >&2
exit 42
EOF
    chmod +x "$TEST_MOCKBIN/date"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --category enhancement --title "Prune merged branches"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "enhancement/117-"*"-prune-merged-branches" ]]
    [[ "$output" != *"date should not run"* ]]
}

@test "basectl gh issue start truncates worktree slug without cut or sed" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock

    for tool in cut sed; do
        cat > "$TEST_MOCKBIN/$tool" <<'EOF'
#!/usr/bin/env bash
printf '%s should not run\n' "$(basename "$0")" >&2
exit 42
EOF
        chmod +x "$TEST_MOCKBIN/$tool"
    done

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main issue start 117 --category enhancement \
                --title "Alpha beta gamma delta epsilon zeta eta theta iota kappa"
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"/repo-worktrees/117-alpha-beta-gamma-delta-epsilon-zeta-eta origin/"* ]]
    [[ "$output" != *"cut should not run"* ]]
    [[ "$output" != *"sed should not run"* ]]
}

@test "basectl gh pr preflight and create share CI verdicts and owner" {
    local repo="$TEST_TMPDIR/repo" branch mode owner finding target expected
    create_branch_pr_repo "$repo" initial
    while IFS=$'\t' read -r branch mode owner finding; do
        git -C "$repo" switch -q -c "$branch"
        target=basefoundry/base
        [[ "$mode" != wrong-repo ]] || target=other/project
        expected=2
        case "$finding" in
            ok) expected=0 ;;
            issue_lookup) expected=1 ;;
        esac
        : > "$TEST_STATE_DIR/gh-calls"
        run_branch_pr "$repo" "$mode" preflight --repo "$target" --format json
        [ "$status" -eq "$expected" ]
        output="$(printf '%s\n' "$output" | tail -1)"
        jq -e --arg id "$finding" --arg owner "$owner" '
            .command == "gh pr preflight" and
            ((.data.issue // .error.details.issue // "-") | tostring) == $owner and
            (.data.findings[0] // .error.details.finding // "ok") == $id
        ' <<< "$output"
        ! grep -q "pr create" "$TEST_STATE_DIR/gh-calls" || return 1
        : > "$TEST_STATE_DIR/gh-calls"
        run_branch_pr_create "$repo" "$mode" -R "$target"
        [ "$status" -eq "$expected" ]
        if [[ "$owner" != - ]]; then
            grep -F "api repos/$target/issues/$owner " "$TEST_STATE_DIR/gh-calls"
        fi
        if [[ "$finding" == ok ]]; then
            grep -F "Fixes #$owner" "$TEST_STATE_DIR/body"
        else
            [[ "$output" == *"[$finding]"* ]]
            [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
        fi
    done < "$BASE_REPO_ROOT/tests/fixtures/issue-branch-policy/cases.tsv"
}

@test "basectl gh pr preflight checks head overrides even without linking" {
    local repo="$TEST_TMPDIR/repo" branch=enhancement/117-20270101-valid
    create_branch_pr_repo "$repo" "$branch"
    run_branch_pr "$repo" valid preflight --head "$branch"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Validated $branch against basefoundry/base#117"* ]]
    run_branch_pr "$repo" valid preflight --format json --unknown
    [ "$status" -eq 2 ]
    jq -e '.error.type == "usage_error"' <<< "$output"
    run_branch_pr_create "$repo" valid --head=bug/22-20270101-other --no-fixes
    [ "$status" -eq 2 ]
    [[ "$output" == *"[head_conflict]"* ]]
    run_branch_pr_create "$repo" valid -H other --body "Custom"
    [ "$status" -eq 2 ]
    [ ! -f "$TEST_STATE_DIR/gh-args" ]
}

@test "basectl gh pr create links current branch issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "enhancement/117-20260528-basectl-gh-workflow" >/dev/null
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main pr create
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Auto-linking PR to issue #117 from branch name. Pass --no-fixes to suppress."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == pr\ create\ --fill\ --body-file* ]]
    [ "$(cat "$TEST_STATE_DIR/body")" = "Fixes #117" ]
}

@test "basectl gh branch policy accepts only canonical issue-backed names" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/github_policy.sh"
            [[ "$(base_github_branch_name enhancement 117 valid-branch 20260528)" == "enhancement/117-20260528-valid-branch" ]] || exit 1
            [[ "$(base_github_branch_name enhancement 117 leap-day 20240229)" == "enhancement/117-20240229-leap-day" ]] || exit 1
            for category in bug enhancement documentation ci security; do
                base_github_branch_category_is_valid "$category" || exit 1
                base_github_branch_name_is_valid "$category/117-20260528-valid-branch" || exit 1
            done
            if base_github_branch_category_is_valid feat; then
                printf "unexpected valid category: feat\n" >&2
                exit 1
            fi
            if base_github_branch_name feat 117 valid-branch 20260528 ||
                base_github_branch_name enhancement 0 valid-branch 20260528 ||
                base_github_branch_name enhancement 117 Invalid-slug 20260528; then
                printf "unexpected canonical branch generation success\n" >&2
                exit 1
            fi
            for branch in \
                117-missing-category \
                feat/117-20260528-wrong-category \
                enhancement/117-missing-date \
                enhancement/0-20260528-zero-issue \
                enhancement/117-2026052-short-date \
                enhancement/117-00000101-zero-year \
                enhancement/117-20260229-non-leap-day \
                enhancement/117-20260431-impossible-day \
                enhancement/117-20261301-impossible-month \
                enhancement/117-20260528-Uppercase-slug \
                enhancement/117-20260528-double--hyphen; do
                if base_github_branch_name_is_valid "$branch"; then
                    printf "unexpected valid branch: %s\n" "$branch" >&2
                    exit 1
                fi
            done
        '

    [ "$status" -eq 0 ]
}

@test "basectl gh pr target repository honors gh selectors before origin" {
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        GH_REPO="github.com/environment/project" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_infer_github_repo() {
                printf "origin/project\n"
            }

            [[ "$(base_gh_pr_target_repo --repo explicit/value)" == "explicit/value" ]] || exit 1
            [[ "$(base_gh_pr_target_repo --repo=equals/value)" == "equals/value" ]] || exit 1
            [[ "$(base_gh_pr_target_repo -R short/value)" == "short/value" ]] || exit 1
            [[ "$(base_gh_pr_target_repo -R=short-equals/value)" == "short-equals/value" ]] || exit 1
            [[ "$(base_gh_pr_target_repo --title Example)" == "environment/project" ]] || exit 1
            unset GH_REPO
            [[ "$(base_gh_pr_target_repo --title Example)" == "origin/project" ]] || exit 1
        '

    [ "$status" -eq 0 ]
}

@test "basectl gh pr create rejects a noncanonical branch before gh" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "feat/117-20260528-basectl-gh-workflow" >/dev/null

    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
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
            base_gh_subcommand_main pr create --no-fixes
        ' bash "$repo"

    [ "$status" -eq 2 ]
    [[ "$output" == *"Branch 'feat/117-20260528-basectl-gh-workflow' does not follow <category>/<issue>-<YYYYMMDD>-<slug>."* ]]
    [[ "$output" == *"Categories: bug, enhancement, documentation, ci, security."* ]]
    [[ "$output" == *"basectl gh issue start <number>"* ]]
    [[ "$output" != *"unexpected gh args"* ]]
}

@test "basectl gh pr create rejects a branch category that mismatches the issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    create_branch_pr_repo "$repo" "bug/117-20260528-basectl-gh-workflow"

    run_branch_pr_create "$repo" valid

    [ "$status" -eq 2 ]
    [[ "$output" == *"Branch category 'bug' does not match issue #117 category 'enhancement'."* ]]
    [[ "$output" == *"basectl gh issue start 117"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
}

@test "basectl gh pr create rejects a nonexistent issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    create_branch_pr_repo "$repo" "enhancement/117-20260528-basectl-gh-workflow"

    run_branch_pr_create "$repo" nonexistent

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unable to determine the category label for GitHub issue #117 in 'basefoundry/base'. Confirm that the issue exists and is accessible."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
}

@test "basectl gh pr create rejects a pull request number as its issue" {
    local repo

    repo="$TEST_TMPDIR/repo"
    create_branch_pr_repo "$repo" "enhancement/117-20260528-basectl-gh-workflow"

    run_branch_pr_create "$repo" pull-request

    [ "$status" -eq 2 ]
    [[ "$output" == *"GitHub reference #117 in 'basefoundry/base' is a pull request, not an issue."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
}

@test "basectl gh pr create rejects multiple standard issue category labels" {
    local repo

    repo="$TEST_TMPDIR/repo"
    create_branch_pr_repo "$repo" "enhancement/117-20260528-basectl-gh-workflow"

    run_branch_pr_create "$repo" multiple-categories

    [ "$status" -eq 2 ]
    [[ "$output" == *"GitHub issue #117 in 'basefoundry/base' must have exactly one category label: bug, enhancement, documentation, ci, or security."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
}

@test "basectl gh pr create rejects an issue missing a standard category label" {
    local repo

    repo="$TEST_TMPDIR/repo"
    create_branch_pr_repo "$repo" "enhancement/117-20260528-basectl-gh-workflow"

    run_branch_pr_create "$repo" missing-category

    [ "$status" -eq 2 ]
    [[ "$output" == *"GitHub issue #117 in 'basefoundry/base' must have exactly one category label: bug, enhancement, documentation, ci, or security."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"pr create"* ]]
}

@test "basectl gh pr create uses reusable temp helper for PR body" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "enhancement/117-20260528-basectl-gh-workflow" >/dev/null
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            eval "$(declare -f base_std_make_temp_file | sed "1s/base_std_make_temp_file/__orig_std_make_temp_file/")"
            base_std_make_temp_file() {
                printf "%s\n" "$*" >> "${BASE_GH_TEST_STATE_DIR:?}/temp-helper"
                __orig_std_make_temp_file "$@"
            }
            base_gh_subcommand_main pr create
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/temp-helper")" = "body_file basectl-gh-pr" ]
}

@test "basectl gh pr create renders project PR policy body" {
    local repo repo_root

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    repo_root="$(cd "$repo" && pwd -P)"
    mkdir -p "$repo/docs"
    cat > "$repo/base_manifest.yaml" <<'EOF'
project:
  name: demo
github:
  pr:
    required_sections:
      default:
        - Summary
        - Issue
        - Validation
      labels:
        needs-demo:
          - Demo Impact
      paths:
        docs/**:
          - Docs Impact
artifacts: []
EOF
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "enhancement/117-20260528-basectl-gh-workflow" >/dev/null
    printf 'docs\n' > "$repo/docs/workflow.md"
    commit_all "$repo" "Update docs"
    write_branch_issue_gh_mock
    cat > "$TEST_MOCKBIN/base-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/wrapper-args"
cat <<'BODY'
## Summary

## Issue

Fixes #117

## Validation

## Demo Impact

## Docs Impact
BODY
EOF
    chmod +x "$TEST_MOCKBIN/base-wrapper"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_PYTHON_WRAPPER="$TEST_MOCKBIN/base-wrapper" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main pr create --repo upstream/project
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Auto-linking PR to issue #117 from branch name. Pass --no-fixes to suppress."* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-args")" == pr\ create\ --fill\ --body-file*"--repo upstream/project"* ]]
    [[ "$(cat "$TEST_STATE_DIR/wrapper-args")" == *"base_pr_policy body --manifest $repo_root/base_manifest.yaml --issue 117"* ]]
    [[ "$(cat "$TEST_STATE_DIR/wrapper-args")" == *"--label needs-demo"* ]]
    [[ "$(cat "$TEST_STATE_DIR/wrapper-args")" == *"--path docs/workflow.md"* ]]
    [[ "$(cat "$TEST_STATE_DIR/body")" == *"## Demo Impact"* ]]
    [[ "$(cat "$TEST_STATE_DIR/body")" == *"## Docs Impact"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" == *"api repos/upstream/project/issues/117 --jq"* ]]
    [[ "$(cat "$TEST_STATE_DIR/gh-calls")" != *"api repos/basefoundry/base/issues/117"* ]]
}

@test "basectl gh pr create preserves explicit ownership without injecting a second body" {
    local repo="$TEST_TMPDIR/repo" text
    create_branch_pr_repo "$repo" "enhancement/117-20260528-basectl-gh-workflow"
    for text in "Part of #117 — S2" "Part of #117 — S1 after merge" "Fixes #117 — S1"; do
        run_branch_pr_create "$repo" valid --body "$text"
        [ "$status" -eq 0 ]
        [ "$(cat "$TEST_STATE_DIR/gh-args")" = "pr create --fill --body $text" ]
        run_branch_pr_create "$repo" valid -b "$text"
        [ "$status" -eq 0 ]
        [ "$(cat "$TEST_STATE_DIR/gh-args")" = "pr create --fill -b $text" ]
    done
    printf '%s\n' 'Part of #117 — S3' > "$TEST_TMPDIR/authored.md"
    run_branch_pr_create "$repo" valid --body-file "$TEST_TMPDIR/authored.md"
    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "pr create --fill --body-file $TEST_TMPDIR/authored.md" ]
    cmp "$TEST_TMPDIR/authored.md" "$TEST_STATE_DIR/body"
    run_branch_pr_create "$repo" valid --no-fixes --body-file "$TEST_TMPDIR/authored.md"
    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "pr create --fill --body-file $TEST_TMPDIR/authored.md" ]
    cmp "$TEST_TMPDIR/authored.md" "$TEST_STATE_DIR/body"
}

@test "basectl gh pr create supports no-fixes opt out" {
    local repo

    repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    git -C "$repo" switch -c "enhancement/117-20260528-basectl-gh-workflow" >/dev/null
    write_branch_issue_gh_mock

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_GH_TEST_STATE_DIR="$TEST_STATE_DIR" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            cd "$1"
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main pr create --no-fixes
        ' bash "$repo"

    [ "$status" -eq 0 ]
    [[ "$output" != *"Auto-linking PR"* ]]
    [ "$(cat "$TEST_STATE_DIR/gh-args")" = "pr create --fill" ]
    [ ! -e "$TEST_STATE_DIR/body" ]
}

@test "basectl gh pr create help does not require authentication" {
    cat > "$TEST_MOCKBIN/gh" <<'EOF'
#!/usr/bin/env bash
printf 'unexpected gh args: %s\n' "$*" >&2
exit 99
EOF
    chmod +x "$TEST_MOCKBIN/gh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        PATH="$TEST_MOCKBIN:$PATH" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/gh.sh"
            base_gh_subcommand_main pr create --help
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl gh pr create"* ]]
    [[ "$output" != *"GitHub CLI authentication is not ready."* ]]
    [[ "$output" != *"unexpected gh args"* ]]
}


@test "basectl gh issue readiness resolves every field-identity fixture in unset and project_fields modes" {
    local mode case_name repo
    write_issue_defaults_wrapper
    write_issue_readiness_gh_mock
    write_complete_issue_readiness_body
    for mode in unset project_fields; do
        repo="$TEST_TMPDIR/identity-$mode"
        if [[ "$mode" == unset ]]; then
            write_field_source_repo "$repo" ""
        else
            write_field_source_repo "$repo" "$mode"
        fi
        git -C "$repo" remote add origin https://github.com/basefoundry/consumer.git
        for case_name in A1 A2 A2-synthetic B1 B2 C D1 D2 M; do
            BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_FIELD_SOURCE="$mode" \
                BASE_GH_PROJECT_WRAPPER="$TEST_MOCKBIN/project-wrapper" \
                BASE_GH_TEST_IDENTITY_CASE="$case_name" \
                BASE_GH_TEST_IDENTITY_FIXTURES="$BASE_REPO_ROOT/tests/fixtures/project-field-identity.json" \
                BASE_GH_TEST_RISK_FIELD_EXISTS=1 \
                BASE_GH_TEST_ISSUE_FIELD_VALUES='[{"issue_field_name":"Risk tier","single_select_option":{"name":"Low"}}]' \
                run_gh_subcommand issue readiness 123 --repo basefoundry/consumer --project-owner basefoundry --project-number 10 --format json
            case "$case_name" in
                C|D1|D2)
                    [ "$status" -eq 1 ]
                    jq -e '.data.project.missing_fields | index("Priority") != null' <<<"$output" >/dev/null
                    ;;
                *)
                    [ "$status" -eq 0 ] || { printf '%s/%s: %s\n' "$mode" "$case_name" "$output" >&2; return 1; }
                    jq -e '.data.project.fields.priority == "P2" and .data.project.fields.size == "S"' <<<"$output" >/dev/null || { printf '%s\n' "$output" >&2; return 1; }
                    ;;
            esac
        done
    done
}

write_governed_issue_mock() {
    write_branch_issue_gh_mock
    export BASE_SETUP_VENV_DIR="$TEST_TMPDIR/venv"
    mkdir -p "$BASE_SETUP_VENV_DIR/bin"
    cat > "$BASE_SETUP_VENV_DIR/bin/python" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${BASE_GH_TEST_STATE_DIR:?}/governed-args"
if [[ "${BASE_GH_TEST_PROJECT_STATUS_MODE:-}" == failure ]]; then
    exit 42
fi
EOF
    chmod +x "$BASE_SETUP_VENV_DIR/bin/python"
}

@test "another repository's issue start does not consult Base activation or self-review" {
    local repo="$TEST_TMPDIR/repo"
    init_git_repo "$repo"
    git -C "$repo" remote add origin https://github.com/upstream/base.git
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117 --no-project
    [ "$status" -eq 0 ]
    [[ "$output" == *"To create a worktree:"* ]]
    [ ! -e "$TEST_STATE_DIR/governed-args" ]
}

@test "Base readiness sends read-only modes to the same governed evaluator" {
    write_governed_issue_mock
    run_gh_subcommand issue readiness 117 --repo GitHub.com/BaseFoundry/Base
    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/governed-args")" = "-m base_github_projects.issue_readiness 117 --mode before-review --format text" ]

    run_gh_subcommand issue readiness 117 --repo codeforester/base --mode before-start --format json \
        --project-owner basefoundry --project-number 10
    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/governed-args")" = "-m base_github_projects.issue_readiness 117 --mode before-start --format json --project-owner=basefoundry --project-number=10" ]
}

@test "Base readiness rejects invalid modes, ungoverned opt-in and conflicting hosts" {
    write_governed_issue_mock
    run_gh_subcommand issue readiness 117 --repo basefoundry/base --mode execute --format json
    [ "$status" -eq 2 ]
    jq -e '.error.type == "usage_error"' <<<"$output" >/dev/null
    run_gh_subcommand issue readiness 117 --repo upstream/base --mode before-review
    [ "$status" -eq 2 ]
    run_gh_subcommand issue readiness 117 --repo other.example/basefoundry/base --format json
    [ "$status" -eq 2 ]
    jq -e '.error.type == "usage_error"' <<<"$output" >/dev/null
    [ ! -e "$TEST_STATE_DIR/governed-args" ]
}

@test "Base start always gates the handoff, including GH_REPO and Project bypass requests" {
    local repo="$TEST_TMPDIR/repo" refs worktrees
    init_git_repo "$repo"
    add_github_origin "$repo"
    printf 'hello\n' > "$repo/README.md"
    commit_all "$repo" "Initial commit"
    write_governed_issue_mock
    refs="$(git -C "$repo" show-ref)"
    worktrees="$(git -C "$repo" worktree list --porcelain)"

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117 -R other.example/basefoundry/base
    [ "$status" -eq 2 ]
    [[ "$output" != *'git worktree add'* ]]
    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117 -R basefoundry/%62ase --no-project
    [ "$status" -eq 2 ]
    [[ "$output" != *'git worktree add'* ]]
    [ ! -e "$TEST_STATE_DIR/governed-args" ]
    [ ! -e "$TEST_STATE_DIR/wrapper-args" ]

    BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_PROJECT_STATUS_MODE=failure run_gh_subcommand issue start 117 --no-project
    [ "$status" -eq 42 ]
    [[ "$output" != *'git worktree add'* ]]
    [ "$(cat "$TEST_STATE_DIR/governed-args")" = "-m base_github_projects.issue_readiness 117 --mode before-start --format text --start --no-project" ]

    git -C "$repo" remote set-url origin https://github.com/upstream/base.git
    GH_REPO=github.com/BaseFoundry/Base BASE_GH_TEST_CWD="$repo" BASE_GH_TEST_PROJECT_STATUS_MODE=failure \
        run_gh_subcommand issue start 117 --project wrong --project-owner another --allow-cross-repo
    [ "$status" -eq 42 ]
    [[ "$output" != *'git worktree add'* ]]
    [[ "$(cat "$TEST_STATE_DIR/governed-args")" == *"base_github_projects.issue_readiness 117 --mode before-start --format text --start --project=wrong --project-owner=another --allow-cross-repo" ]]
    [ "$refs" = "$(git -C "$repo" show-ref)" ]
    [ "$worktrees" = "$(git -C "$repo" worktree list --porcelain)" ]
    [ ! -e "$TEST_TMPDIR/repo-worktrees" ]

    BASE_GH_TEST_CWD="$repo" run_gh_subcommand issue start 117 -R basefoundry/base
    [ "$status" -eq 0 ]
    [[ "$output" == *"git worktree add -b enhancement/117-"* ]]
    [ "$(cat "$TEST_STATE_DIR/governed-args")" = "-m base_github_projects.issue_readiness 117 --mode before-start --format text --start" ]
}

@test "gh watch forwards invalid options and propagates the watcher's usage error" {
    local sha="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    run_basectl gh watch --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--authorized-retry-job"* ]]
    [[ "$output" == *"90-minute"* ]]

    # The BATS job has no project venv. Exercise the real parser in test_monitor.py.
    cat > "$TEST_MOCKBIN/base-wrapper" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@"
exit 2
EOF
    chmod +x "$TEST_MOCKBIN/base-wrapper"
    export BASE_GH_PYTHON_WRAPPER="$TEST_MOCKBIN/base-wrapper"
    for invalid in "--timeout 46" "--timeout 0" "--retries 2" "--release --timeout 91"; do
        read -ra flags <<< "$invalid"
        args=(--repo owner/repo --run 1 --sha "$sha" "${flags[@]}")
        run_basectl gh watch "${args[@]}"
        [ "$status" -eq 2 ]
        [[ "$output" == "$(printf '%s\n' --project base base_gh_watch "${args[@]}")" ]]
    done
}

@test "basectl gh pr review-evidence requires an explicit trusted record" {
    run_basectl gh pr review-evidence --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--trusted-record"* ]]
    mkdir -p "$TEST_HOME/.base.d/base/.venv/bin"
    ln -s "$(command -v python3)" "$TEST_HOME/.base.d/base/.venv/bin/python"
    run_basectl gh pr review-evidence 2980 --format json
    [ "$status" -eq 2 ]
    [[ "$output" == *'"command": "gh pr review-evidence"'* ]]
    [[ "$output" == *'"type": "usage_error"'* ]]
}

@test "basectl gh delegation help works without a project Python environment" {
    local operation
    for operation in format ready pr_merge; do
        run_basectl gh delegation "$operation" --help
        [ "$status" -eq 0 ]
        [[ "$output" == *"basectl gh delegation $operation"* ]]
        [[ "$output" == *"No writes."* ]]
    done
}

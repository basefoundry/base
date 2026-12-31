#!/usr/bin/env bats

load ./setup_helpers.bash


create_ci_project() {
    local workspace="$1"
    local project="${2:-demo}"
    local project_dir="$workspace/$project"

    mkdir -p "$project_dir"
    cat > "$project_dir/base_manifest.yaml" <<EOF
schema_version: 1

project:
  name: $project

python: {}
EOF
}

prepare_ci_runtime() {
    local workspace="$1"

    create_xcode_stubs
    create_brew_stub
    create_ci_project "$workspace" demo
    touch "$TEST_STATE_DIR/xcode-installed"
    touch "$TEST_STATE_DIR/python-installed"
    touch "$TEST_STATE_DIR/pyyaml-installed"
    touch "$TEST_STATE_DIR/click-installed"
    BASE_SETUP_TEST_WORKSPACE="$workspace" create_project_setup_venv_stub "$TEST_HOME/.base.d/base/.venv"
    BASE_SETUP_TEST_WORKSPACE="$workspace" create_project_setup_venv_stub "$workspace/demo/.venv"
}

@test "basectl ci remains a deprecated compatibility alias" {
    run_base_command ci --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl ci setup [project] [options]"* ]]
    [[ "$output" == *"Deprecated compatibility alias"* ]]
}

@test "basectl ci delegates setup with the canonical CI flag" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"

    run_base_command BASE_SETUP_TEST_WORKSPACE="$workspace" ci setup demo --dry-run --yes --no-notify

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-base-ci")" = "true" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-ci")" = "true" ]
}

@test "basectl check --ci delegates with CI defaults and JSON output" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"

    run_base_command BASE_SETUP_TEST_WORKSPACE="$workspace" check --ci demo --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    assert_base_check_json_status_for_readiness "$output"
    [[ "$output" == *'"project": "demo"'* ]]
    [ "$(cat "$TEST_STATE_DIR/project-setup-args")" = "$(printf '%s\n' --manifest "$workspace/demo/base_manifest.yaml" --action check --format json demo)" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-project")" = "demo" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-base-ci")" = "true" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-ci")" = "true" ]
}

@test "basectl setup --ci disables notifications and writes JSON when requested" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"
    create_osascript_stub

    run_base_command BASE_SETUP_TEST_WORKSPACE="$workspace" setup --ci demo --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"command": "setup"'* ]]
    [[ "$output" == *'"project": "demo"'* ]]
    [[ "$output" == *'"status": "ok"'* ]]
    [ "$(cat "$TEST_STATE_DIR/project-setup-base-ci")" = "true" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-ci")" = "true" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-notify")" = "false" ]
    [ ! -f "$TEST_STATE_DIR/osascript-args" ]
}

@test "basectl doctor --ci delegates with CI defaults and JSON output" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"

    run_base_command BASE_SETUP_TEST_WORKSPACE="$workspace" BASE_TEST_REAL_PYTHON="$(command -v python3)" \
        doctor --ci demo --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"project": "demo"'* ]]
    [[ "$output" == *'"project_findings":'* ]]
    [ "$(cat "$TEST_STATE_DIR/project-setup-args")" = "$(printf '%s\n' --manifest "$workspace/demo/base_manifest.yaml" --action doctor --format json demo)" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-project")" = "demo" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-base-ci")" = "true" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-ci")" = "true" ]
}

@test "basectl doctor --ci logs a blocking summary at error level" {
    create_system_python3_stub
    create_project_setup_venv_stub "$TEST_HOME/.base.d/base/.venv"
    touch "$TEST_STATE_DIR/pyyaml-installed"

    run_base_command OSTYPE=linux-gnu doctor --ci base

    [ "$status" -eq 1 ]
    [[ "$output" == *" ERROR "*"Base CI doctor found 1 blocking issue(s) for project 'base'."* ]]
}

@test "basectl setup --ci json output summarizes stderr without embedding log stream" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"
    printf '%s\n' \
        "2026-06-10 10:15:32 INFO    setup_common.sh:122 Homebrew is already installed." \
        "2026-06-10 10:15:33 ERROR   setup_common.sh:801 Python project setup layer failed." \
        > "$TEST_STATE_DIR/project-setup-stderr"
    printf '%s\n' 17 > "$TEST_STATE_DIR/project-setup-exit-code"

    run_base_command_separate_stderr BASE_SETUP_TEST_WORKSPACE="$workspace" setup --ci demo --format json

    [ "$status" -eq 17 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"status": "error"'* ]]
    [[ "$output" == *'"output": "Python project setup layer failed."'* ]]
    [[ "$output" == *'"output_lines": ['* ]]
    [[ "$output" == *'"Homebrew is already installed."'* ]]
    [[ "$output" == *'"Python project setup layer failed."'* ]]
    [[ "$output" != *"setup_common.sh"* ]]
    [[ "$stderr" == *"Homebrew is already installed."* ]]
    [[ "$stderr" == *"Python project setup layer failed."* ]]
}

@test "basectl setup --ci json output preserves utf8" {
    local workspace="$TEST_TMPDIR/workspace"

    prepare_ci_runtime "$workspace"
    printf '%s\n' \
        "2026-06-10 10:15:33 ERROR   setup_common.sh:801 Café setup failed for 東京." \
        > "$TEST_STATE_DIR/project-setup-stderr"
    printf '%s\n' 17 > "$TEST_STATE_DIR/project-setup-exit-code"

    run_base_command_separate_stderr BASE_SETUP_TEST_WORKSPACE="$workspace" setup --ci demo --format json

    [ "$status" -eq 17 ]
    [[ "$output" == *'"status": "error"'* ]]
    [[ "$output" == *'"Café setup failed for 東京."'* ]]
    [[ "$output" != *"\\u00e9"* ]]
    [[ "$output" != *"\\u6771"* ]]
    [[ "$stderr" == *"Café setup failed for 東京."* ]]
}

@test "basectl check --ci supports Linux runtime-only JSON checks" {
    create_system_python3_stub
    create_project_setup_venv_stub "$TEST_HOME/.base.d/base/.venv"
    touch "$TEST_STATE_DIR/pyyaml-installed"
    touch "$TEST_STATE_DIR/click-installed"

    run_base_command OSTYPE=linux-gnu check --ci base --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"status": "ok"'* ]]
    [[ "$output" == *'"name":"python","message":"Python is available for CI runtime checks."'* ]]
    [[ "$output" != *"Homebrew"* ]]
    [[ "$output" != *"Xcode"* ]]
}

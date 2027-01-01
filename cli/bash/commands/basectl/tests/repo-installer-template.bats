#!/usr/bin/env bats

load ./basectl_helpers.bash

line_at() {
    local text="$1"
    local line_number="$2"

    printf '%s\n' "$text" | sed -n "${line_number}p"
}

run_loaded_repo_helper_script() {
    local bash_libs_dir
    local script="$1"

    bash_libs_dir="$(base_bash_libs_fixture_dir)"
    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        bash -c "source \"\$BASE_HOME/base_init.sh\"; source \"\$BASE_HOME/cli/bash/commands/basectl/subcommands/repo.sh\"; base_repo_load_installer_template || exit \$?; $script"
}

@test "repo check help does not source installer-template helpers" {
    local bash_libs_dir
    local module_dir="$TEST_TMPDIR/repo-module"

    bash_libs_dir="$(base_bash_libs_fixture_dir)"
    mkdir -p "$module_dir"
    cp "$BASE_REPO_ROOT/cli/bash/commands/basectl/subcommands/repo.sh" "$module_dir/repo.sh"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$BASE_REPO_ROOT" \
        BASE_BASH_LIBS_DIR="$bash_libs_dir" \
        BASE_REPO_TEST_MODULE_DIR="$module_dir" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_REPO_TEST_MODULE_DIR/repo.sh"
            base_repo_subcommand_main check --help
        '

    [ "$status" -eq 0 ]
    [[ "$output" == *"basectl repo check [path] [options]"* ]]
    [[ "$output" != *"repo_installer_template.sh"* ]]
}

@test "repo installer-template helper rejects an empty --repo assignment" {
    run_loaded_repo_helper_script 'base_repo_installer_template "$HOME/install.sh" --repo= --pr --dry-run'

    [ "$status" -eq 2 ]
    [ "$(line_at "$output" 1)" = "ERROR: Option '--repo' requires an argument." ]
    [ "$(line_at "$output" 2)" = "Run 'basectl repo installer-template --help' for usage." ]
    [[ "$output" != *"Usage:"* ]]
    [ ! -e "$TEST_HOME/install.sh" ]
}

@test "repo installer-template helper resolves the maintained template path" {
    run_loaded_repo_helper_script 'base_repo_installer_template_path'

    [ "$status" -eq 0 ]
    [ "$output" = "$BASE_REPO_ROOT/templates/project-install.sh" ]
}

@test "repo installer-template helper renders the pull request body command" {
    run_loaded_repo_helper_script 'base_repo_create_installer_template_pr_body "/tmp/My Project/install.sh" "codeforester/base-demo" "705" "documentation"'

    [ "$status" -eq 0 ]
    [[ "$output" == *"Add the maintained Base project installer template."* ]]
    [[ "$output" == *'basectl repo installer-template "/tmp/My Project/install.sh" --repo codeforester/base-demo --issue 705 --category documentation --pr'* ]]
}

check_project_installer_repair() {
    local upstream="$TEST_TMPDIR/upstream"
    local base="$TEST_HOME/work/base"
    local installer="$TEST_TMPDIR/install.sh"
    local before checksum

    git init -q "$upstream"
    mkdir -p "$upstream/bin"
    printf '#!/bin/sh\ntest -f "$HOME/work/base-bash-libs/lib/bash/std/lib_std.sh"\n' > "$upstream/bin/basectl"
    chmod +x "$upstream/bin/basectl"
    touch "$upstream/base_manifest.yaml"
    git -C "$upstream" add .
    git -C "$upstream" -c user.name=fixture -c user.email=test@example.org commit -qm initial
    git clone -q "$upstream" "$base"
    if [[ "$1" == detached ]]; then
        git -C "$base" checkout -q --detach
    fi
    before="$(git -C "$base" rev-parse HEAD)"
    git -C "$upstream" -c user.name=fixture -c user.email=test@example.org commit -qm later --allow-empty

    cat > "$installer" <<'SCRIPT'
#!/usr/bin/env bash
[[ "$1" == --dir && "$2" == "$HOME/work/base" && "$3" == --no-profile ]] || exit 1
mkdir -p "$HOME/work/base-bash-libs/lib/bash/std"
touch "$HOME/work/base-bash-libs/lib/bash/std/lib_std.sh"
SCRIPT

    checksum="$(shasum -a 256 "$installer")"
    run env -i PATH="$PATH" HOME="$TEST_HOME" RUN_UPDATE_PROFILE=false BASE_INSTALL_SHA256="${checksum%% *}" \
        BASE_INSTALL_URL="file://$installer" PROJECT_REPO_URL="$upstream" \
        "$BASH" "$BASE_REPO_ROOT/templates/project-install.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Verified Base installer SHA-256"* ]]
    [ -f "$TEST_HOME/work/base-bash-libs/lib/bash/std/lib_std.sh" ]
    [ "$(git -C "$base" rev-parse HEAD)" = "$before" ]
    [[ "$output" != *"pull --ff-only"* ]]
}

@test "project installer repairs missing libraries without moving a Base branch" {
    check_project_installer_repair branch
}

@test "project installer repairs missing libraries on a detached release checkout" {
    check_project_installer_repair detached
}

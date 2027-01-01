#!/usr/bin/env bats

load ./test_helper.sh
bats_require_minimum_version 1.5.0

setup() {
    setup_test_tmpdir
    TEST_HOME="$TEST_TMPDIR/home"
    TEST_MOCKBIN="$TEST_TMPDIR/mockbin"
    TEST_COMMAND_LOG="$TEST_TMPDIR/install-commands"
    mkdir -p "$TEST_HOME" "$TEST_MOCKBIN"
}

run_installer() {
    run env \
        HOME="$TEST_HOME" \
        "$BASE_REPO_ROOT/install.sh" "$@"
}

create_supported_bash_stub() {
    cat > "$TEST_MOCKBIN/bash" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${BASE_INSTALL_TEST_COMMAND_LOG:?}"
if [[ ! -x "${1:-}" ]]; then
    printf 'expected executable basectl path, got: %s\n' "${1:-}" >&2
    exit 1
fi
case "${2:-}" in
    setup|update-profile)
        exit 0
        ;;
    *)
        printf 'unexpected basectl command: %s\n' "${2:-}" >&2
        exit 1
        ;;
esac
EOF
    chmod +x "$TEST_MOCKBIN/bash"
}

create_homebrew_installer_stub() {
    local installer="$TEST_TMPDIR/homebrew-installer.sh"

    cat > "$installer" <<'EOF'
#!/usr/bin/env bash
touch "${BASE_INSTALL_TEST_MARKER:?}"
EOF
    chmod +x "$installer"
    printf '%s\n' "$installer"
}

sha256_file() {
    local checksum

    checksum="$(shasum -a 256 "$1")"
    printf '%s\n' "${checksum%% *}"
}

create_install_source_repo() {
    local source_dir="$TEST_TMPDIR/source-repo"

    git clone "$BASE_REPO_ROOT" "$source_dir" >/dev/null 2>&1
    git -C "$source_dir" checkout -B master >/dev/null 2>&1
    printf '%s\n' "$source_dir"
}

run_real_installer() {
    run env \
        HOME="$TEST_HOME" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_BASH_VERSION=32 \
        BASE_INSTALL_BASH_CANDIDATES="$TEST_MOCKBIN/bash" \
        BASE_INSTALL_TEST_COMMAND_LOG="$TEST_COMMAND_LOG" \
        "$BASE_REPO_ROOT/install.sh" "$@"
}

assert_base_init_loads() {
    local install_dir="$1"
    local resolved_install_dir
    resolved_install_dir="$(cd -L "$install_dir" && pwd -L)"

    run env -i \
        HOME="$TEST_HOME" \
        BASE_HOME="$install_dir" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASH" -c '\
            source "$BASE_HOME/base_init.sh" || exit 1; \
            printf "BASE_HOME=%s\n" "$BASE_HOME"; \
            if declare -F import_base_lib >/dev/null 2>&1; then \
                printf "IMPORT_BASE_LIB=1\n"; \
            fi'

    [ "$status" -eq 0 ]
    [[ "$output" == *"BASE_HOME=$resolved_install_dir"* ]]
    [[ "$output" == *"IMPORT_BASE_LIB=1"* ]]
}

@test "installer prints planned actions in dry-run mode" {
    run_installer --dry-run --dir "$TEST_HOME/work/base" --repo-url https://example.test/base.git --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"Base installer"* ]]
    [[ "$output" == *"Repository: https://example.test/base.git"* ]]
    [[ "$output" == *"Install path: $TEST_HOME/work/base"* ]]
    [[ "$output" == *"[DRY-RUN] Would run: mkdir -p $TEST_HOME/work"* ]]
    [[ "$output" == *"[DRY-RUN] Would run: git clone https://example.test/base.git $TEST_HOME/work/base"* ]]
    [[ "$output" == *"$TEST_HOME/work/base/bin/basectl setup"* ]]
    [[ "$output" != *"update-profile"* ]]
}

@test "installer can pin a stable release ref explicitly" {
    run_installer --dry-run --dir "$TEST_HOME/work/base" --repo-url https://example.test/base.git --branch v1.8.0 --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"[DRY-RUN] Would run: git clone --branch v1.8.0 https://example.test/base.git $TEST_HOME/work/base"* ]]
}

@test "installer expands tilde install paths" {
    local install_dir
    local tilde="~"

    install_dir="${tilde}/custom/base"

    run_installer --dry-run --dir "$install_dir" --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"Install path: $TEST_HOME/custom/base"* ]]
}

@test "installer includes update-profile by default" {
    run_installer --dry-run --dir "$TEST_HOME/work/base"

    [ "$status" -eq 0 ]
    [[ "$output" == *"$TEST_HOME/work/base/bin/basectl update-profile"* ]]
    [[ "$output" == *"Restart your shell with: exec \"\$SHELL\" -l"* ]]
}

@test "installer avoids shell strict mode" {
    run grep -nE '^[[:space:]]*set[[:space:]].*(-e|-u|pipefail)' "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "installer command failures use explicit handling" {
    run awk '
        /^[[:space:]]*install_run[[:space:]]/ && $0 !~ /\|\|/ {
            print NR ":" $0
        }
    ' "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 0 ]
    [ "$output" = "" ]
}

@test "installer uses scoped colon splitting for candidate lists" {
    run grep -n 'old_ifs' "$BASE_REPO_ROOT/install.sh"
    [ "$status" -eq 1 ]
    [ "$output" = "" ]

    run grep -c 'IFS=: read -ra' "$BASE_REPO_ROOT/install.sh"
    [ "$status" -eq 0 ]
    [ "$output" -eq 2 ]
}

@test "installer rejects unsupported macOS before checking prerequisites" {
    run env \
        HOME="$TEST_HOME" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_OS=Darwin \
        BASE_INSTALL_TEST_MACOS_VERSION=13.6 \
        BASE_INSTALL_TEST_BASH_VERSION=32 \
        BASE_INSTALL_BASH_CANDIDATES="$TEST_TMPDIR/missing-bash" \
        BASE_INSTALL_BREW_CANDIDATES="$TEST_TMPDIR/missing-brew" \
        "$BASE_REPO_ROOT/install.sh" --dry-run --dir "$TEST_HOME/work/base" --no-profile

    [ "$status" -eq 1 ]
    [[ "$output" == *"ERROR: Unsupported macOS version detected: 13.6."* ]]
    [[ "$output" == *"Base requires macOS 14 Sonoma or newer."* ]]
    [[ "$output" == *"Install stopped before installing Homebrew, Git, Bash, or Base."* ]]
    [[ "$output" != *"Installing Homebrew"* ]]
    [[ "$output" != *"Cloning Base"* ]]
}

@test "installer rejects macOS when its version cannot be determined" {
    run env \
        HOME="$TEST_HOME" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_OS=Darwin \
        BASE_INSTALL_TEST_MACOS_VERSION_UNAVAILABLE=true \
        "$BASE_REPO_ROOT/install.sh" --dry-run --dir "$TEST_HOME/work/base" --no-profile

    [ "$status" -eq 1 ]
    [[ "$output" == *"ERROR: Unable to determine the macOS version."* ]]
    [[ "$output" == *"No Homebrew, Git, Bash, or Base installation was attempted."* ]]
    [[ "$output" != *"Cloning Base"* ]]
}

@test "installer and bootstrap share first-mile Homebrew helper snippet" {
    local bootstrap_block="$TEST_TMPDIR/bootstrap-first-mile.txt"
    local install_block="$TEST_TMPDIR/install-first-mile.txt"

    awk '
        /# BEGIN shared first-mile Homebrew helpers/ { capture = 1 }
        capture { print }
        /# END shared first-mile Homebrew helpers/ { capture = 0 }
    ' "$BASE_REPO_ROOT/bootstrap.sh" > "$bootstrap_block"
    awk '
        /# BEGIN shared first-mile Homebrew helpers/ { capture = 1 }
        capture { print }
        /# END shared first-mile Homebrew helpers/ { capture = 0 }
    ' "$BASE_REPO_ROOT/install.sh" > "$install_block"

    [ -s "$bootstrap_block" ]
    [ -s "$install_block" ]
    run cmp -s "$install_block" "$bootstrap_block"
    [ "$status" -eq 0 ]
}

@test "installer bootstraps Homebrew Bash before setup when system Bash is too old" {
    run env \
        HOME="$TEST_HOME" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_OS=Darwin \
        BASE_INSTALL_TEST_MACOS_VERSION=14.0 \
        BASE_INSTALL_TEST_BASH_VERSION=32 \
        BASE_INSTALL_BASH_CANDIDATES="$TEST_TMPDIR/missing-bash" \
        BASE_INSTALL_BREW_CANDIDATES="$TEST_TMPDIR/missing-brew" \
        "$BASE_REPO_ROOT/install.sh" --dry-run --dir "$TEST_HOME/work/base" --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"A supported Bash was not found; bootstrapping Homebrew Bash before running basectl."* ]]
    [[ "$output" == *"Installing Homebrew."* ]]
    [[ "$output" == *"Homebrew installer trust policy: using Homebrew's official mutable installer without checksum verification."* ]]
    [[ "$output" == *"[DRY-RUN] Would run: /bin/bash -c <Homebrew installer from https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh>"* ]]
    [[ "$output" == *"[DRY-RUN] Would run: brew install bash"* ]]
    [[ "$output" == *"[DRY-RUN] Would run: /opt/homebrew/bin/bash $TEST_HOME/work/base/bin/basectl setup"* ]]
}

@test "installer dry-run reports pinned Homebrew installer verification" {
    local installer
    local checksum

    installer="$(create_homebrew_installer_stub)"
    checksum="$(sha256_file "$installer")"

    run env \
        HOME="$TEST_HOME" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_BASH_VERSION=32 \
        BASE_INSTALL_BASH_CANDIDATES="$TEST_TMPDIR/missing-bash" \
        BASE_INSTALL_BREW_CANDIDATES="$TEST_TMPDIR/missing-brew" \
        BASE_HOMEBREW_INSTALLER_URL="$installer" \
        BASE_HOMEBREW_INSTALLER_SHA256="$checksum" \
        "$BASE_REPO_ROOT/install.sh" --dry-run --dir "$TEST_HOME/work/base" --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"Using pinned Homebrew installer from $installer."* ]]
    [[ "$output" == *"[DRY-RUN] Would verify Homebrew installer SHA-256 $checksum"* ]]
    [[ "$output" == *"[DRY-RUN] Would run: /bin/bash <verified Homebrew installer from $installer>"* ]]
}

@test "installer rejects pinned Homebrew installer without checksum" {
    local installer

    installer="$(create_homebrew_installer_stub)"

    run env \
        BASE_INSTALL_TESTING=true \
        BASE_INSTALL_HOMEBREW_INSTALLER_URL="$installer" \
        "$BASH" -c 'source "$1"; install_homebrew' _ "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Pinned Homebrew installer URL and SHA-256 are both required."* ]]
}

@test "installer rejects pinned Homebrew checksum without installer location" {
    run env \
        BASE_INSTALL_TESTING=true \
        BASE_INSTALL_DRY_RUN=true \
        BASE_INSTALL_HOMEBREW_INSTALLER_SHA256=0000000000000000000000000000000000000000000000000000000000000000 \
        "$BASH" -c 'source "$1"; install_homebrew' _ "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Pinned Homebrew installer URL and SHA-256 are both required."* ]]
}

@test "installer rejects mismatched pinned Homebrew installer checksum" {
    local installer
    local marker="$TEST_TMPDIR/homebrew-install-ran"

    installer="$(create_homebrew_installer_stub)"

    run env \
        BASE_INSTALL_TESTING=true \
        BASE_INSTALL_HOMEBREW_INSTALLER_URL="$installer" \
        BASE_INSTALL_HOMEBREW_INSTALLER_SHA256=0000000000000000000000000000000000000000000000000000000000000000 \
        BASE_INSTALL_TEST_MARKER="$marker" \
        "$BASH" -c 'source "$1"; install_homebrew' _ "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Homebrew installer checksum mismatch"* ]]
    [ ! -e "$marker" ]
}

@test "installer runs verified pinned Homebrew installer" {
    local installer
    local checksum
    local marker="$TEST_TMPDIR/homebrew-install-ran"

    installer="$(create_homebrew_installer_stub)"
    checksum="$(sha256_file "$installer")"

    run env \
        BASE_INSTALL_TESTING=true \
        BASE_INSTALL_HOMEBREW_INSTALLER_URL="$installer" \
        BASE_INSTALL_HOMEBREW_INSTALLER_SHA256="$checksum" \
        BASE_INSTALL_TEST_MARKER="$marker" \
        "$BASH" -c 'source "$1"; install_homebrew' _ "$BASE_REPO_ROOT/install.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Using pinned Homebrew installer from $installer."* ]]
    [ -f "$marker" ]
}

@test "installer rejects an existing non-git install path" {
    mkdir -p "$TEST_HOME/work/base"

    run_installer --dir "$TEST_HOME/work/base"

    [ "$status" -eq 1 ]
    [[ "$output" == *"exists but is not a Git checkout"* ]]
}

@test "installer clones and sets up Base in a fresh directory" {
    copy_base_bash_libs_fixture "$TEST_HOME/work/base-bash-libs/lib/bash"
    create_supported_bash_stub
    local install_dir="$TEST_HOME/work/base"
    local repo_url
    repo_url="$(create_install_source_repo)"

    run_real_installer --dir "$install_dir" --repo-url "$repo_url" --branch master

    [ "$status" -eq 0 ]
    [[ "$output" == *"Cloning Base into '$install_dir'."* ]]
    [[ "$output" == *"Running basectl setup."* ]]
    [[ "$output" == *"Updating shell startup files."* ]]
    [[ "$output" == *"Base installation is complete."* ]]
    [ -d "$install_dir/.git" ]
    [ -x "$install_dir/bin/basectl" ]
    [ -f "$install_dir/base_init.sh" ]
    grep -Fqx "$install_dir/bin/basectl setup" "$TEST_COMMAND_LOG"
    grep -Fqx "$install_dir/bin/basectl update-profile" "$TEST_COMMAND_LOG"

    assert_base_init_loads "$install_dir"
}

@test "installer reruns idempotently on an existing Base checkout" {
    copy_base_bash_libs_fixture "$TEST_HOME/work/base-bash-libs/lib/bash"
    create_supported_bash_stub
    local install_dir="$TEST_HOME/work/base"
    local repo_url
    repo_url="$(create_install_source_repo)"

    run_real_installer --dir "$install_dir" --repo-url "$repo_url" --branch master --no-profile
    [ "$status" -eq 0 ]
    local installed_head
    installed_head="$(git -C "$install_dir" rev-parse HEAD)"

    run_real_installer --dir "$install_dir" --repo-url "$repo_url" --branch master --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"Updating existing Base checkout at '$install_dir'."* ]]
    [ "$(git -C "$install_dir" rev-parse HEAD)" = "$installed_head" ]
    [ -x "$install_dir/bin/basectl" ]
    [ -f "$install_dir/base_init.sh" ]
}

@test "installer uses BASE_HOME as the default install directory" {
    create_supported_bash_stub
    local install_dir="$TEST_HOME/base-home-install"
    copy_base_bash_libs_fixture "$TEST_HOME/base-bash-libs/lib/bash"
    local repo_url
    repo_url="$(create_install_source_repo)"

    run env \
        HOME="$TEST_HOME" \
        BASE_HOME="$install_dir" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_BASH_VERSION=32 \
        BASE_INSTALL_BASH_CANDIDATES="$TEST_MOCKBIN/bash" \
        BASE_INSTALL_TEST_COMMAND_LOG="$TEST_COMMAND_LOG" \
        "$BASE_REPO_ROOT/install.sh" --repo-url "$repo_url" --branch master --no-profile

    [ "$status" -eq 0 ]
    [[ "$output" == *"Install path: $install_dir"* ]]
    [ -d "$install_dir/.git" ]
    [ -x "$install_dir/bin/basectl" ]
}

@test "installer fails when the target directory cannot be created" {
    create_supported_bash_stub
    local parent="$TEST_TMPDIR/unwritable"
    local install_dir="$parent/base"
    local repo_url
    repo_url="$(create_install_source_repo)"
    mkdir -p "$parent"
    chmod a-w "$parent"

    run_real_installer --dir "$install_dir" --repo-url "$repo_url" --branch master --no-profile
    chmod u+w "$parent"

    [ "$status" -ne 0 ]
    [[ "$output" == *"Permission denied"* || "$output" == *"could not create work tree dir"* ]]
    [ ! -e "$install_dir" ]
}

@test "installer leaves basectl executable and base_init loadable after install" {
    create_supported_bash_stub
    local install_dir="$TEST_HOME/loadable/base"
    copy_base_bash_libs_fixture "$TEST_HOME/loadable/base-bash-libs/lib/bash"
    local repo_url
    repo_url="$(create_install_source_repo)"

    run_real_installer --dir "$install_dir" --repo-url "$repo_url" --branch master --no-profile

    [ "$status" -eq 0 ]
    [ -x "$install_dir/bin/basectl" ]
    [ -f "$install_dir/base_init.sh" ]
    assert_base_init_loads "$install_dir"
}

prepare_library_install() {
    create_supported_bash_stub
    base_source="$(create_install_source_repo)"
    base_path="$TEST_HOME/work space/base"
    sibling="$TEST_HOME/work space/base-bash-libs"
    mirror="$TEST_TMPDIR/libs"
    init_git_repo "$mirror"
    copy_base_bash_libs_fixture "$mirror/lib/bash"
    commit_all "$mirror"
    pin="$(git -C "$mirror" rev-parse HEAD)"
    # Only the disposable copy can accept the test repository's commit.
    sed "s/^BASE_INSTALL_BASH_LIBS_COMMIT=.*/BASE_INSTALL_BASH_LIBS_COMMIT=$pin/" \
        "$BASE_REPO_ROOT/install.sh" > "$TEST_TMPDIR/install.sh"
}

isolated_install() {
    run env -i HOME="$TEST_HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_INSTALL_TEST_BASH_VERSION=32 BASE_INSTALL_BASH_CANDIDATES="$TEST_MOCKBIN/bash" \
        BASE_INSTALL_TEST_COMMAND_LOG="$TEST_COMMAND_LOG" BASE_INSTALL_BASH_LIBS_REPO_URL="$mirror" \
        "$@" "$BASH" "$TEST_TMPDIR/install.sh" --repo-url "$base_source" --dir "$base_path" --no-profile
}

@test "source libraries load in a clean shell at the pinned commit despite a newer mirror tip" {
    prepare_library_install
    echo newer > "$mirror/newer"
    commit_all "$mirror"
    mkdir -p "$TEST_HOME/opt/base-bash-libs/libexec/lib/bash/std"
    touch "$TEST_HOME/opt/base-bash-libs/libexec/lib/bash/std/lib_std.sh"
    isolated_install
    [ "$status" -eq 0 ]
    [ "$(git -C "$sibling" rev-parse HEAD)" = "$pin" ]
    assert_base_init_loads "$base_path"
}

@test "source libraries reject a mirror without the pin before setup and clean the temporary clone" {
    prepare_library_install
    mirror="$TEST_TMPDIR/wrong"
    init_git_repo "$mirror"
    touch "$mirror/other"
    commit_all "$mirror"
    local actual
    actual="$(git -C "$mirror" rev-parse HEAD)"
    isolated_install BASE_INSTALL_BASH_LIBS_COMMIT="$actual"
    [ "$status" -ne 0 ]
    [[ "$output" == *"$pin"* && "$output" == *"$actual"* ]]
    [ ! -e "$TEST_COMMAND_LOG" ]
    [ "$(ls -A "$TEST_HOME/work space")" = base ]
}

@test "source libraries leave an existing usable sibling untouched" {
    prepare_library_install
    mkdir -p "$sibling/lib/bash/std"
    echo local > "$sibling/lib/bash/std/lib_std.sh"
    mirror="$TEST_TMPDIR/missing"
    isolated_install
    [ "$status" -eq 0 ]
    [ "$(cat "$sibling/lib/bash/std/lib_std.sh")" = local ]
    [ ! -e "$sibling/.git" ]
}

@test "source libraries respect a valid explicit directory without creating a sibling" {
    prepare_library_install
    isolated_install BASE_BASH_LIBS_DIR="$mirror/lib/bash"
    [ "$status" -eq 0 ]
    [[ "$output" == *"BASE_BASH_LIBS_DIR"* ]]
    [ ! -e "$sibling" ]
}

@test "source libraries reject an invalid explicit directory without falling back" {
    prepare_library_install
    isolated_install BASE_BASH_LIBS_DIR="$mirror"
    [ "$status" -ne 0 ]
    [[ "$output" == *"std/lib_std.sh"* ]]
    [ ! -e "$sibling" ]
    [ ! -e "$TEST_COMMAND_LOG" ]
}

@test "source libraries preserve incomplete folders, files and broken or unusable links" {
    prepare_library_install
    mkdir -p "$TEST_HOME/work space" "$TEST_HOME/incomplete"
    local item before
    for item in folder file broken link; do
        sibling="$TEST_HOME/work space/$item/base-bash-libs"
        base_path="$TEST_HOME/work space/$item/base"
        mkdir -p "$(dirname "$sibling")"
        case "$item" in
            folder) mkdir "$sibling" ;;
            file) echo original > "$sibling" ;;
            broken) ln -s "$TEST_HOME/absent" "$sibling" ;;
            link) ln -s "$TEST_HOME/incomplete" "$sibling" ;;
        esac
        before="$(ls -lid "$sibling")"
        isolated_install
        [ "$status" -ne 0 ]
        [[ "$output" == *"$sibling"* && "$output" == *"move"* ]]
        [ "$(ls -lid "$sibling")" = "$before" ]
        [ ! -e "$TEST_COMMAND_LOG" ]
        if [[ -d "$sibling" ]]; then [ -z "$(ls -A "$sibling")" ]; fi
        if [[ -f "$sibling" ]]; then [ "$(cat "$sibling")" = original ]; fi
    done
}

check_source_retry() {
    prepare_library_install
    local revision
    isolated_install BASE_INSTALL_BASH_LIBS_REPO_URL="$mirror-missing"
    [ "$status" -ne 0 ]
    [[ "$output" == *"base-bash-libs"* && "$output" == *"install.sh"* ]]
    [ ! -e "$TEST_COMMAND_LOG" ]
    revision="$(git -C "$base_path" rev-parse HEAD)"
    if [[ "$1" == detached ]]; then git -C "$base_path" checkout --detach; fi
    git -C "$base_source" -c user.name=test -c user.email=test@example.com commit --allow-empty -m newer
    # Only the repair clone runs here. Check template inheritance without installing hooks.
    mkdir "$TEST_TMPDIR/template"
    touch "$TEST_TMPDIR/template/caller-marker"
    isolated_install GIT_TEMPLATE_DIR="$TEST_TMPDIR/template"
    [ "$status" -eq 0 ]
    [ ! -e "$sibling/.git/caller-marker" ]
    [ "$(git -C "$base_path" rev-parse HEAD)" = "$revision" ]
    [ "$(git -C "$sibling" rev-parse HEAD)" = "$pin" ]
    grep -Fqx "$base_path/bin/basectl setup" "$TEST_COMMAND_LOG"
    assert_base_init_loads "$base_path"
}

@test "source libraries retry without pulling a branch" {
    check_source_retry branch
}

@test "source libraries retry without pulling a detached release" {
    check_source_retry detached
}

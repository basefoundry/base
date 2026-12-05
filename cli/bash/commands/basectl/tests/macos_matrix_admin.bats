#!/usr/bin/env bats

load ./basectl_helpers.bash

setup() {
    TEST_ROOT="$BATS_TEST_TMPDIR/matrix-admin"
    mkdir -p "$TEST_ROOT/bin"
    SHELLS_FILE="$TEST_ROOT/shells"
    SUDOERS_FILE="$TEST_ROOT/sudoers.d/base-matrix"
    STATE_FILE="$TEST_ROOT/state"
    printf '/bin/zsh\n' >"$SHELLS_FILE"
    cat >"$TEST_ROOT/dscl-state" <<'EOF'
base-source-bash=/bin/bash
base-source-zsh=/bin/zsh
base-brew-bash=/bin/zsh
base-brew-zsh=/bin/bash
EOF
    cp "$TEST_ROOT/dscl-state" "$TEST_ROOT/original-shells"
}

write_stub_commands() {
    cat >"$TEST_ROOT/bin/id" <<'EOF'
#!/bin/sh
if [ "$1" = "-u" ]; then
    printf '0\n'
else
    printf 'matrix-admin\n'
fi
EOF
    cat >"$TEST_ROOT/bin/dscl" <<'EOF'
#!/bin/sh
state="${BASE_MATRIX_DSCL_STATE:?}"
if [ "$2" = "-read" ]; then
    user="${3##*/}"
    if [ -f "$BASE_MATRIX_DSCL_FAIL_READ_FILE" ] &&
        [ "$(cat "$BASE_MATRIX_DSCL_FAIL_READ_FILE")" = "$user" ]; then
        exit 1
    fi
    shell="$(awk -F= -v user="$user" '$1 == user {print $2; found=1; exit} END {if (!found) exit 1}' "$state")" || exit 1
    printf 'UserShell: %s\n' "$shell"
    exit 0
fi
if [ "$2" = "-create" ]; then
    user="${3##*/}"
    printf '%s=%s\n' "$user" "$5" >>"$BASE_MATRIX_DSCL_WRITES"
    awk -F= -v user="$user" '$1 != user' "$state" >"$state.tmp" || exit 1
    printf '%s=%s\n' "$user" "$5" >>"$state.tmp" || exit 1
    mv "$state.tmp" "$state"
    exit 0
fi
exit 2
EOF
    cat >"$TEST_ROOT/bin/visudo" <<'EOF'
#!/bin/sh
exit 0
EOF
    cat >"$TEST_ROOT/bin/mv" <<'EOF'
#!/bin/sh
if [ -f "$BASE_MATRIX_FAIL_PUBLISH_FILE" ] && [ "$2" = "$BASE_MATRIX_STATE_FILE" ]; then
    exit 1
fi
exec /bin/mv "$@"
EOF
    cat >"$TEST_ROOT/bin/install" <<'EOF'
#!/bin/sh
while [ "$#" -gt 0 ]; do
    case "$1" in
        -o|-g|-m) shift 2 ;;
        *) break ;;
    esac
done
source="$1"
destination="$2"
mkdir -p "$(dirname "$destination")"
cp "$source" "$destination"
EOF
    chmod +x "$TEST_ROOT/bin/id" "$TEST_ROOT/bin/dscl" "$TEST_ROOT/bin/visudo" "$TEST_ROOT/bin/install" "$TEST_ROOT/bin/mv"
}

run_admin() {
    run env \
        PATH="$TEST_ROOT/bin:$PATH" \
        BASE_MATRIX_BASH_PATH=/opt/homebrew/bin/bash \
        BASE_MATRIX_SHELLS_FILE="$SHELLS_FILE" \
        BASE_MATRIX_SUDOERS_FILE="$SUDOERS_FILE" \
        BASE_MATRIX_STATE_FILE="$STATE_FILE" \
        BASE_MATRIX_OPERATOR=matrix-admin \
        BASE_MATRIX_DSCL="$TEST_ROOT/bin/dscl" \
        BASE_MATRIX_DSCL_STATE="$TEST_ROOT/dscl-state" \
        BASE_MATRIX_DSCL_FAIL_READ_FILE="$TEST_ROOT/fail-read" \
        BASE_MATRIX_DSCL_WRITES="$TEST_ROOT/dscl-writes" \
        BASE_MATRIX_FAIL_PUBLISH_FILE="$TEST_ROOT/fail-publish" \
        BASE_MATRIX_VISUDO="$TEST_ROOT/bin/visudo" \
        BASE_MATRIX_INSTALL="$TEST_ROOT/bin/install" \
        "$BASE_REPO_ROOT/tools/macos_matrix_admin.sh" "$@"
}

@test "macOS matrix admin dry-run is non-mutating and shows blast radius" {
    run env \
        BASE_MATRIX_BASH_PATH=/opt/homebrew/bin/bash \
        BASE_MATRIX_SHELLS_FILE="$SHELLS_FILE" \
        BASE_MATRIX_SUDOERS_FILE="$SUDOERS_FILE" \
        BASE_MATRIX_STATE_FILE="$STATE_FILE" \
        BASE_MATRIX_OPERATOR=matrix-admin \
        "$BASE_REPO_ROOT/tools/macos_matrix_admin.sh" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"DRY-RUN: would configure matrix accounts"* ]]
    [[ "$output" == *"DRY-RUN: would grant matrix-admin passwordless sudo"* ]]
    [[ "$output" == *"DRY-RUN: would set base-source-bash login shell"* ]]
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]
}

@test "macOS matrix admin apply is idempotent and remove restores recorded state" {
    write_stub_commands

    run_admin
    [ "$status" -eq 0 ]
    [ -f "$STATE_FILE" ]
    [ -f "$SUDOERS_FILE" ]
    grep -Fxq /opt/homebrew/bin/bash "$SHELLS_FILE"
    grep -Fxq 'matrix-admin ALL = (base-source-bash, base-source-zsh, base-brew-bash, base-brew-zsh) NOPASSWD: ALL' "$SUDOERS_FILE"
    cp "$STATE_FILE" "$TEST_ROOT/saved-state"
    cp "$TEST_ROOT/dscl-writes" "$TEST_ROOT/saved-writes"

    run_admin
    [ "$status" -eq 0 ]
    [ "$(grep -Fc /opt/homebrew/bin/bash "$SHELLS_FILE")" -eq 1 ]
    cmp "$STATE_FILE" "$TEST_ROOT/saved-state"
    cmp "$TEST_ROOT/dscl-writes" "$TEST_ROOT/saved-writes"

    run_admin --remove
    [ "$status" -eq 0 ]
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]
    cmp <(sort "$TEST_ROOT/original-shells") <(sort "$TEST_ROOT/dscl-state")
    [[ "$output" == *"macOS install-matrix admin setup removed."* ]]
}

@test "macOS matrix admin failed state capture leaves no rollback file and retry restores every shell" {
    write_stub_commands
    printf 'base-source-zsh\n' >"$TEST_ROOT/fail-read"

    run_admin
    [ "$status" -ne 0 ]
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ ! -e "$TEST_ROOT/dscl-writes" ]
    cmp "$TEST_ROOT/original-shells" "$TEST_ROOT/dscl-state"
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]

    rm "$TEST_ROOT/fail-read"
    run_admin
    [ "$status" -eq 0 ]
    [ "$(awk -F '\t' '$1 == "user" {count++} END {print count}' "$STATE_FILE")" -eq 4 ]
    local mode
    mode="$(stat -c '%a' "$STATE_FILE" 2>/dev/null || stat -f '%Lp' "$STATE_FILE")"
    [ "$mode" = 600 ]

    run_admin --remove
    [ "$status" -eq 0 ]
    cmp <(sort "$TEST_ROOT/original-shells") <(sort "$TEST_ROOT/dscl-state")
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]
}

@test "macOS matrix admin refuses an empty captured shell before changing configuration" {
    write_stub_commands
    printf 'base-source-bash=\nbase-source-zsh=/bin/zsh\nbase-brew-bash=/bin/zsh\nbase-brew-zsh=/bin/bash\n' >"$TEST_ROOT/dscl-state"
    cp "$TEST_ROOT/dscl-state" "$TEST_ROOT/empty-shells"

    run_admin
    [ "$status" -ne 0 ]
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ ! -e "$TEST_ROOT/dscl-writes" ]
    cmp "$TEST_ROOT/empty-shells" "$TEST_ROOT/dscl-state"
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]
}

@test "macOS matrix admin refuses incomplete or invalid saved state before apply or removal" {
    write_stub_commands
    run_admin
    [ "$status" -eq 0 ]
    cp "$STATE_FILE" "$TEST_ROOT/valid-state"
    cp "$SHELLS_FILE" "$TEST_ROOT/saved-shells"
    cp "$SUDOERS_FILE" "$TEST_ROOT/saved-sudoers"
    cp "$TEST_ROOT/dscl-state" "$TEST_ROOT/configured-shells"
    cp "$TEST_ROOT/dscl-writes" "$TEST_ROOT/configured-writes"

    local corruption action
    for corruption in missing-user empty-shell relative-shell duplicate-user missing-flag invalid-flag unsupported-version; do
        case "$corruption" in
            missing-user)
                awk -F '\t' '!($1 == "user" && $2 == "base-brew-zsh")' "$TEST_ROOT/valid-state" >"$STATE_FILE" ;;
            empty-shell|relative-shell)
                local shell=""
                [[ "$corruption" == relative-shell ]] && shell=relative-shell
                awk -F '\t' -v shell="$shell" 'BEGIN {OFS="\t"} $1 == "user" && $2 == "base-brew-zsh" {$3=shell} {print}' \
                    "$TEST_ROOT/valid-state" >"$STATE_FILE" ;;
            duplicate-user)
                cat "$TEST_ROOT/valid-state" >"$STATE_FILE"
                printf 'user\tbase-brew-zsh\t/bin/zsh\n' >>"$STATE_FILE" ;;
            missing-flag)
                sed '/^shell_added=/d' "$TEST_ROOT/valid-state" >"$STATE_FILE" ;;
            invalid-flag)
                sed 's/^shell_added=.*/shell_added=2/' "$TEST_ROOT/valid-state" >"$STATE_FILE" ;;
            unsupported-version)
                sed 's/^version=.*/version=2/' "$TEST_ROOT/valid-state" >"$STATE_FILE" ;;
        esac
        cp "$STATE_FILE" "$TEST_ROOT/invalid-state"
        for action in apply remove preview-apply preview-remove; do
            case "$action" in
                apply) run_admin ;;
                remove) run_admin --remove ;;
                preview-apply) run_admin --dry-run ;;
                preview-remove) run_admin --remove --dry-run ;;
            esac
            [ "$status" -ne 0 ]
            [[ "$output" == *"Invalid or incomplete matrix state"* ]]
            cmp "$STATE_FILE" "$TEST_ROOT/invalid-state"
            cmp "$SHELLS_FILE" "$TEST_ROOT/saved-shells"
            cmp "$SUDOERS_FILE" "$TEST_ROOT/saved-sudoers"
            cmp "$TEST_ROOT/dscl-state" "$TEST_ROOT/configured-shells"
            cmp "$TEST_ROOT/dscl-writes" "$TEST_ROOT/configured-writes"
        done
    done
}

@test "macOS matrix admin failed state publication leaves configuration unchanged" {
    write_stub_commands
    touch "$TEST_ROOT/fail-publish"

    run_admin
    [ "$status" -ne 0 ]
    [ ! -e "$STATE_FILE" ]
    [ ! -e "$SUDOERS_FILE" ]
    [ ! -e "$TEST_ROOT/dscl-writes" ]
    cmp "$TEST_ROOT/original-shells" "$TEST_ROOT/dscl-state"
    [ "$(cat "$SHELLS_FILE")" = "/bin/zsh" ]

    rm "$TEST_ROOT/fail-publish"
    run_admin
    [ "$status" -eq 0 ]
    run_admin --remove
    [ "$status" -eq 0 ]
    cmp <(sort "$TEST_ROOT/original-shells") <(sort "$TEST_ROOT/dscl-state")
}

@test "macOS matrix admin dry runs explain root-only saved state instead of calling it invalid" {
    if [[ "$(/usr/bin/id -u)" -eq 0 ]]; then
        skip "root can read a mode 000 state file"
    fi
    write_stub_commands
    run_admin
    [ "$status" -eq 0 ]
    cp "$STATE_FILE" "$TEST_ROOT/valid-state"
    chmod 000 "$STATE_FILE"

    local action
    for action in preview-apply preview-remove; do
        case "$action" in
            preview-apply) run_admin --dry-run ;;
            preview-remove) run_admin --remove --dry-run ;;
        esac
        [ "$status" -ne 0 ]
        [[ "$output" == *"Cannot read matrix state at '$STATE_FILE'"* ]]
        [[ "$output" == *"rerun with sudo"* ]]
        [[ "$output" != *"Invalid or incomplete matrix state"* ]]
        [[ "$output" != *"can't open file"* ]]
        [[ "$output" != *"DRY-RUN:"* ]]
    done

    chmod 600 "$STATE_FILE"
    cmp "$STATE_FILE" "$TEST_ROOT/valid-state"
}

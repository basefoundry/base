#!/usr/bin/env bats

load ./basectl_helpers.bash


normalize_tty_output() {
    local text="$1"
    text="${text//$'\r'/}"
    text="${text//$'\b'/}"
    printf '%s' "$text"
}

create_doctor_uname_stub() {
    local fake_bin="$1"

    cat > "$fake_bin/uname" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
    ""|-s)
        printf 'Darwin\n'
        exit 0
        ;;
esac

if [[ -x /usr/bin/uname ]]; then
    exec /usr/bin/uname "$@"
fi
exec /bin/uname "$@"
EOF
    chmod +x "$fake_bin/uname"
}

run_tty_script() {
    local script_path="$1"
    local command
    shift

    command -v script >/dev/null 2>&1 || skip "The 'script' command is required for tty tests."

    if script --version >/dev/null 2>&1; then
        printf -v command '%q ' "$script_path" "$@"
        run script -q -e -c "${command% }" /dev/null
    else
        run script -q /dev/null "$script_path" "$@"
    fi
}

create_doctor_success_stubs() {
    local fake_bin="$1"
    local venv_python="$2"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
if [[ "${1:-}" == "doctor" ]]; then
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
}

create_doctor_linux_success_stubs() {
    local fake_bin="$1"
    local venv_python="$2"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    cat > "$fake_bin/python3" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "venv" && "${3:-}" == "--help" ]]; then
    printf 'usage: python3 -m venv ENV_DIR\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/python3" "$venv_python"
    for tool in git gh bats shellcheck jq go; do
        cat > "$fake_bin/$tool" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
        chmod +x "$fake_bin/$tool"
    done
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
}

write_doctor_tty_script() {
    local script_path="$1"
    local fake_bin="$2"
    local term_value="$3"
    local no_color_value="$4"
    local doctor_args="$5"

    cat > "$script_path" <<EOF
#!/usr/bin/env bash
export HOME="$TEST_HOME"
export OSTYPE="darwin24"
export TERM="$term_value"
export PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin"
export BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools"
export BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools"
EOF
    if [[ -n "$no_color_value" ]]; then
        printf 'export NO_COLOR=%q\n' "$no_color_value" >> "$script_path"
    else
        printf 'unset NO_COLOR\n' >> "$script_path"
    fi
    printf 'exec %q/bin/basectl doctor %s\n' "$BASE_REPO_ROOT" "$doctor_args" >> "$script_path"
    chmod +x "$script_path"
}

@test "basectl doctor prints help" {
    run_basectl doctor --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl doctor [project] [options]"* ]]
    [[ "$output" == *"basectl doctor explain <finding-id>"* ]]
    [[ "$output" == *"--profile <list>"* ]]
    [[ "$output" == *"Profile lists are comma-separated, for example: --profile dev,sre."* ]]
    [[ "$output" == *"dev       - Base development tooling for this repository."* ]]
    [[ "$output" == *"sre       - production/SRE prerequisite tooling."* ]]
    [[ "$output" == *"ai        - AI coding assistant tooling."* ]]
    [[ "$output" == *"linux-lab - Multipass tooling for local Ubuntu lab VMs on macOS hosts."* ]]
    [[ "$output" == *"infer an omitted project"* ]]
    [[ "$output" == *"requires project or --manifest"* ]]
    [[ "$output" == *"--no-color"* ]]
    [[ "$output" != *"--dev"* ]]
    [[ "$output" == *"Diagnose the local Base CLI environment"* ]]
    [[ "$output" == *"Use doctor for finding IDs and fix hints; use check for a quick pass/fail result."* ]]
    [[ "$output" == *"Use doctor explain for local, provider-neutral guidance"* ]]
    [[ "$output" == *"See also:"* ]]
    [[ "$output" == *"basectl check [project] [options]"* ]]
}

@test "basectl doctor explain prints help without requiring diagnostics" {
    run_basectl doctor explain --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" == *"basectl doctor explain <finding-id>"* ]]
    [[ "$output" == *"--format <text|json>"* ]]
    [[ "$output" == *"Print local, deterministic guidance"* ]]
}

@test "basectl doctor explain delegates to the local explanation renderer" {
    cat > "$TEST_MOCKBIN/python3" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "-c" || ( "${1:-}" == "-m" && "${2:-}" == "base_setup.diagnostics" && "${3:-}" == "--help" ) ]]; then
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup.finding_explanations" ]]; then
    printf 'ARGS=%s\n' "${*:3}"
    exit 0
fi
printf 'unexpected doctor explain python args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$TEST_MOCKBIN/python3"

    run env \
        HOME="$TEST_HOME" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        "$BASE_REPO_ROOT/bin/basectl" doctor explain BASE-D001 --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *"ARGS=BASE-D001 --format json"* ]]
}

@test "basectl doctor explain reports usage errors before Python dispatch" {
    run_basectl doctor explain

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: The 'doctor explain' command requires a finding ID."* ]]
    [[ "$output" == *"Run 'basectl doctor explain --help' for usage."* ]]

    run_basectl doctor explain --format

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Option '--format' requires an argument."* ]]

    run_basectl doctor explain BASE-D001 --format yaml

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR: Unsupported doctor explain output format 'yaml'."* ]]
}

@test "basectl doctor uses visual status indicators on a color-capable tty" {
    local fake_bin="$TEST_TMPDIR/bin"
    local normalized script="$TEST_TMPDIR/doctor-tty.sh"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_success_stubs "$fake_bin" "$venv_python"
    cat > "$fake_bin/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh version test\n'
EOF
    chmod +x "$fake_bin/gh"
    write_doctor_tty_script "$script" "$fake_bin" "xterm-256color" "" ""

    run_tty_script "$script"

    [ "$status" -eq 0 ]
    normalized="$(normalize_tty_output "$output")"
    [[ "$normalized" == *$'\033[0;32m✓ ok\033[0m'*"BASE-D001"*"Homebrew"*"Homebrew is installed."* ]]
    [[ "$normalized" == *$'\033[0;32m✓ ok\033[0m'*"BASE-D004"*"Base virtualenv"*"Virtual environment is healthy at"* ]]
    [[ "$normalized" != *"GitHub CLI:"*$'\n\n'* ]]
    [[ "$normalized" == *" INFO "*"Base doctor found no blocking issues."* ]]
    [[ "$normalized" != *$'\n\n'*"Base doctor found no blocking issues."* ]]
}

@test "basectl doctor --no-color disables visual status indicators on a tty" {
    local fake_bin="$TEST_TMPDIR/bin"
    local normalized script="$TEST_TMPDIR/doctor-no-color-tty.sh"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_success_stubs "$fake_bin" "$venv_python"
    write_doctor_tty_script "$script" "$fake_bin" "xterm-256color" "" "--no-color"

    run_tty_script "$script"

    [ "$status" -eq 0 ]
    normalized="$(normalize_tty_output "$output")"
    [[ "$normalized" == *"ok     BASE-D001"*"Homebrew"*"Homebrew is installed."* ]]
    [[ "$normalized" != *"✓ ok"* ]]
    [[ "$normalized" != *$'\033['* ]]
}

@test "basectl doctor honors NO_COLOR on a tty" {
    local fake_bin="$TEST_TMPDIR/bin"
    local normalized script="$TEST_TMPDIR/doctor-no-color-env-tty.sh"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_success_stubs "$fake_bin" "$venv_python"
    write_doctor_tty_script "$script" "$fake_bin" "xterm-256color" "1" ""

    run_tty_script "$script"

    [ "$status" -eq 0 ]
    normalized="$(normalize_tty_output "$output")"
    [[ "$normalized" == *"ok     BASE-D001"*"Homebrew"*"Homebrew is installed."* ]]
    [[ "$normalized" != *"✓ ok"* ]]
    [[ "$normalized" != *$'\033['* ]]
}

@test "basectl doctor keeps plain status indicators for dumb terminals" {
    local fake_bin="$TEST_TMPDIR/bin"
    local normalized script="$TEST_TMPDIR/doctor-dumb-tty.sh"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_success_stubs "$fake_bin" "$venv_python"
    write_doctor_tty_script "$script" "$fake_bin" "dumb" "" ""

    run_tty_script "$script"

    [ "$status" -eq 0 ]
    normalized="$(normalize_tty_output "$output")"
    [[ "$normalized" == *"ok     BASE-D001"*"Homebrew"*"Homebrew is installed."* ]]
    [[ "$normalized" != *"✓ ok"* ]]
    [[ "$normalized" != *$'\033['* ]]
}

@test "basectl doctor reports ok findings and includes dev checks" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13|bats-core) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/gh" <<'EOF'
#!/usr/bin/env bash
printf 'gh version test\n'
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_dev" && "${3:-}" == "doctor" ]]; then
    printf 'ok     bats-core                   Artifact '\''bats-core'\'' is installed via Homebrew package '\''bats-core'\''.\n'
    printf 'ok     gh                          Artifact '\''gh'\'' is installed via Homebrew package '\''gh'\''.\n'
    exit 0
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$fake_bin/gh" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor --profile dev

    [ "$status" -eq 0 ]
    [[ "$output" == *"Base doctor"* ]]
    [[ "$output" == *"ok"*"Homebrew"*"Homebrew is installed."* ]]
    [[ "$output" == *"ok"*"bats-core"*"Artifact 'bats-core' is installed via Homebrew package 'bats-core'."* ]]
    [[ "$output" == *"ok"*"gh"*"Artifact 'gh' is installed via Homebrew package 'gh'."* ]]
    [[ "$output" == *"ok"*"Base virtualenv"*"Virtual environment is healthy at"* ]]
    [[ "$output" == *"Base doctor found no blocking issues."* ]]
}

@test "basectl doctor supports linux-debian without Homebrew or Xcode probes" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_linux_success_stubs "$fake_bin" "$venv_python"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-debian \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 0 ]
    [[ "$output" == *"Base doctor"* ]]
    [[ "$output" == *"ok"*"BASE-D003"*"Python"*"Python is available for Ubuntu/Debian runtime checks."* ]]
    [[ "$output" == *"ok"*"BASE-D004"*"Base virtualenv"*"Virtual environment is healthy at"* ]]
    [[ "$output" == *"ok"*"BASE-D010"*"Git"*"Git is available for Ubuntu/Debian runtime checks."* ]]
    [[ "$output" == *"ok"*"BASE-D015"*"Go"*"Go is available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"Base doctor found no blocking issues."* ]]
    [[ "$output" != *"Homebrew"* ]]
    [[ "$output" != *"Xcode"* ]]
}

@test "basectl doctor reports the Ubuntu release baseline warning" {
    local fake_bin="$TEST_TMPDIR/bin"
    local release_path="$TEST_TMPDIR/os-release-ubuntu-22.04"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    printf 'ID=ubuntu\nVERSION_ID="22.04"\n' >"$release_path"
    create_doctor_linux_success_stubs "$fake_bin" "$venv_python"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-debian \
        BASE_SETUP_TEST_OS_RELEASE_PATH="$release_path" \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 0 ]
    [[ "$output" == *"warn"*"BASE-D016"*"Ubuntu 22.04 is outside the current coordinated Base release-tested baseline"* ]]
    [[ "$output" == *"Base doctor found no blocking issues."* ]]
}

@test "basectl doctor linux-debian treats missing dev tools as warnings" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_linux_success_stubs "$fake_bin" "$venv_python"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-debian \
        BASE_SETUP_TEST_MISSING_LINUX_TOOLS=gh,bats,shellcheck,jq,go \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 0 ]
    [[ "$output" == *"warn"*"BASE-D011"*"GitHub CLI"*"GitHub CLI 'gh' is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"warn"*"BASE-D012"*"BATS"*"BATS is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"warn"*"BASE-D013"*"ShellCheck"*"ShellCheck is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"warn"*"BASE-D014"*"jq"*"jq is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"warn"*"BASE-D015"*"Go"*"Go is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"Base doctor found no blocking issues."* ]]
}

@test "basectl doctor linux-debian reports missing prerequisite apt hints" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    cat > "$fake_bin/python3" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "venv" && "${3:-}" == "--help" ]]; then
    exit 1
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/python3" "$venv_python"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-debian \
        BASE_SETUP_TEST_MISSING_LINUX_TOOLS=git,gh,bats,shellcheck,jq,go \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 1 ]
    [[ "$output" == *"error"*"BASE-D009"*"Python venv support"*"Python venv support is not available for Ubuntu/Debian runtime checks."* ]]
    [[ "$output" == *"Fix: Install python3-venv with 'sudo apt-get install python3-venv', then rerun 'basectl check'."* ]]
    [[ "$output" == *"error"*"BASE-D010"*"Git"*"Git is not available for Ubuntu/Debian runtime checks."* ]]
    [[ "$output" == *"Fix: Install git with 'sudo apt-get install git', then rerun 'basectl check'."* ]]
    [[ "$output" == *"warn"*"BASE-D011"*"GitHub CLI"*"GitHub CLI 'gh' is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"Fix: Configure GitHub CLI's official Debian/Ubuntu apt repository before installing 'gh'"* ]]
    [[ "$output" == *"https://github.com/cli/cli/blob/trunk/docs/install_linux.md#debian"* ]]
    [[ "$output" == *"sudo apt install gh -y"* ]]
    [[ "$output" == *"warn"*"BASE-D015"*"Go"*"Go is not available for Ubuntu/Debian developer tooling checks."* ]]
    [[ "$output" == *"Fix: Install Go with 'sudo apt-get install golang-go', then rerun 'basectl check'."* ]]
    [[ "$output" != *"Homebrew"* ]]
    [[ "$output" != *"Xcode"* ]]
}

@test "basectl doctor warns when Homebrew reports outdated Xcode Command Line Tools" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
if [[ "${1:-}" == "doctor" ]]; then
    printf 'Warning: Your Command Line Tools are too outdated.\n'
    printf 'Update them from Software Update in System Settings.\n'
    exit 1
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 0 ]
    [[ "$output" == *"warn"*"BASE-D002"*"Xcode Command Line Tools"*"Homebrew reports they are outdated or incomplete."* ]]
    [[ "$output" == *"Fix: Update Xcode Command Line Tools from Software Update, or reinstall them with 'xcode-select --install'."* ]]
    [[ "$output" == *"Base doctor found no blocking issues."* ]]
}

@test "basectl doctor --profile dev reports missing GitHub CLI" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13|bats-core) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_dev" && "${3:-}" == "doctor" ]]; then
    printf 'ok     bats-core                   Artifact '\''bats-core'\'' is installed via Homebrew package '\''bats-core'\''.\n'
    printf 'error  gh                          Artifact '\''gh'\'' is not installed via Homebrew package '\''gh'\''.\n'
    printf '       Fix: basectl setup --profile dev\n'
    exit 1
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor --profile dev

    [ "$status" -eq 1 ]
    [[ "$output" == *"error"*"gh"*"Artifact 'gh' is not installed via Homebrew package 'gh'."* ]]
    [[ "$output" == *"Fix: basectl setup --profile dev"* ]]
}

@test "basectl doctor rejects unknown profiles" {
    run_basectl doctor --profile ops

    [ "$status" -eq 2 ]
    [[ "$output" == *"Unsupported profile 'ops'. Expected one of: dev, sre, ai, linux-lab."* ]]
}

@test "basectl doctor reports errors with suggested fixes" {
    create_doctor_uname_stub "$TEST_MOCKBIN"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_SETUP_BREW_BIN="$TEST_TMPDIR/missing-brew" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/missing-xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 1 ]
    [[ "$output" == *"Base doctor"* ]]
    [[ "$output" == *"error"*"Homebrew"*"Homebrew is not installed."* ]]
    [[ "$output" == *"Fix: Run 'basectl setup' to install Homebrew, or install it manually from https://brew.sh/."* ]]
    [[ "$output" == *$'\n       Fix: Run '\''basectl setup'\'' to install Homebrew, or install it manually from https://brew.sh/.'* ]]
    [[ "$output" == *" ERROR "*"Base doctor found"*"blocking issue(s)."* ]]
    [[ "$output" != *$'\n\n'*"Base doctor found"* ]]
}

@test "basectl doctor rejects unsupported BASE_PLATFORM before Homebrew probes" {
    run env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-unknown \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 1 ]
    [[ "$output" == *"supports macOS and Ubuntu/Debian Linux only"* ]]
    [[ "$output" == *"BASE_PLATFORM='linux-unknown'"* ]]
    [[ "$output" != *"Homebrew is not installed."* ]]
    [[ "$output" != *"Xcode Command Line Tools are not installed."* ]]
}

@test "basectl doctor text uses shared base check recovery hints" {
    create_doctor_uname_stub "$TEST_MOCKBIN"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_SETUP_BREW_BIN="$TEST_TMPDIR/missing-brew" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/missing-xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 1 ]
    [[ "$output" == *"Fix: Run 'basectl setup' to install Homebrew, or install it manually from https://brew.sh/."* ]]
    [[ "$output" == *"Fix: Run 'xcode-select --install' in an interactive terminal, complete the installer, then rerun 'basectl setup'."* ]]
    [[ "$output" == *"Fix: Run 'basectl setup' to install Homebrew Python, or run 'brew install python@3.13'."* ]]
}

@test "basectl doctor reports missing pip in the Base virtualenv" {
    python3 -I -m venv --without-pip "$TEST_HOME/.base.d/base/.venv"
    run_basectl doctor --format json
    [ "$status" -eq 1 ]
    [[ "$output" == *'"id":"BASE-D004","status":"error"'*"pip"*"basectl setup --recreate-venv"* ]]
}

@test "basectl doctor reports broken Base virtualenv integrity" {
    local fake_bin="$TEST_TMPDIR/bin"
    local missing_home="$TEST_TMPDIR/missing-python-home"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    printf 'home = %s\n' "$missing_home" > "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor

    [ "$status" -eq 1 ]
    [[ "$output" == *"error"*"BASE-D004"*"Base virtualenv"*"home path '$missing_home'"* ]]
    [[ "$output" == *"Fix: Run 'basectl setup --recreate-venv' to back up and recreate the Base virtual environment."* ]]
}

@test "basectl doctor --format json reports structured findings" {
    create_doctor_uname_stub "$TEST_MOCKBIN"

    run --separate-stderr env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$TEST_MOCKBIN:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_SETUP_BREW_BIN="$TEST_TMPDIR/missing-brew" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/missing-xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor --format json

    [ "$status" -eq 1 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"status": "error"'* ]]
    [[ "$output" == *'"findings":'* ]]
    [[ "$output" != *'"ok":'* ]]
    [[ "$output" == *'"id":"BASE-D001","status":"error","name":"homebrew","message":"Homebrew is not installed.","fix":"Run '\''basectl setup'\'' to install Homebrew, or install it manually from https://brew.sh/."'* ]]
    assert_base_bash_libraries_json_finding "$output"
    [[ "$output" == *'"id":"BASE-D002","status":"error","name":"xcode_command_line_tools"'* ]]
    [[ "$output" == *'"id":"BASE-D003","status":"error","name":"python"'* ]]
    [[ "$output" == *'"id":"BASE-D004","status":"error","name":"base_virtualenv"'* ]]
    [[ "$output" == *'"id":"BASE-D005","status":"error","name":"pyyaml"'* ]]
    [[ "$output" == *'"id":"BASE-D006","status":"error","name":"click"'* ]]
    [[ "$output" != *"Base doctor"* ]]
    [ "${stderr:-}" = "" ]
}

@test "basectl doctor --format json supports linux-debian readiness findings" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    create_doctor_linux_success_stubs "$fake_bin" "$venv_python"

    run --separate-stderr env \
        HOME="$TEST_HOME" \
        OSTYPE="linux-gnu" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_MODE=true \
        BASE_SETUP_TEST_PLATFORM=linux-debian \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        "$BASE_REPO_ROOT/bin/basectl" doctor --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"status": "ok"'* || "$output" == *'"status": "warn"'* ]]
    [[ "$output" == *'"findings":'* ]]
    [[ "$output" == *'"id":"BASE-D003","status":"ok","name":"python","message":"Python is available for Ubuntu/Debian runtime checks."'* ]]
    [[ "$output" == *'"id":"BASE-D004","status":"ok","name":"base_virtualenv"'* ]]
    [[ "$output" == *'"id":"BASE-D005","status":"ok","name":"pyyaml"'* ]]
    [[ "$output" == *'"id":"BASE-D006","status":"ok","name":"click"'* ]]
    [[ "$output" == *'"id":"BASE-D008","status":"ok","name":"bash"'* ]]
    [[ "$output" == *'"id":"BASE-D009","status":"ok","name":"python_venv"'* ]]
    [[ "$output" == *'"id":"BASE-D010","status":"ok","name":"git"'* ]]
    [[ "$output" == *'"id":"BASE-D011","status":"ok","name":"gh"'* ]]
    [[ "$output" == *'"id":"BASE-D012","status":"ok","name":"bats"'* ]]
    [[ "$output" == *'"id":"BASE-D013","status":"ok","name":"shellcheck"'* ]]
    [[ "$output" == *'"id":"BASE-D014","status":"ok","name":"jq"'* ]]
    [[ "$output" == *'"id":"BASE-D015","status":"ok","name":"go"'* ]]
    assert_base_bash_libraries_json_finding "$output"
    [[ "$output" != *'"name":"homebrew"'* ]]
    [[ "$output" != *'"name":"xcode_command_line_tools"'* ]]
    [ "${stderr:-}" = "" ]
}

@test "basectl doctor --format json reports outdated Xcode Command Line Tools warning" {
    local fake_bin="$TEST_TMPDIR/bin"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")"
    create_doctor_uname_stub "$fake_bin"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
if [[ "${1:-}" == "doctor" ]]; then
    printf 'Warning: Your Command Line Tools are too outdated.\n'
    printf 'Update them from Software Update in System Settings.\n'
    exit 1
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
exit 1
EOF
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$venv_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"

    run --separate-stderr env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"status": "warn"'* ]]
    [[ "$output" == *'"id":"BASE-D002","status":"warn","name":"xcode_command_line_tools","message":"Xcode Command Line Tools are installed, but Homebrew reports they are outdated or incomplete.","fix":"Update Xcode Command Line Tools from Software Update, or reinstall them with '\''xcode-select --install'\''."'* ]]
    [ "${stderr:-}" = "" ]
}

@test "basectl doctor project includes project artifact findings" {
    local fake_bin="$TEST_TMPDIR/bin"
    local project_python="$TEST_TMPDIR/workspace/demo/.venv/bin/python"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"
    local workspace="$TEST_TMPDIR/workspace"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")" "$(dirname "$project_python")" "$workspace/demo"
    create_doctor_uname_stub "$fake_bin"
    printf 'project:\n  name: demo\nartifacts: []\n' > "$workspace/demo/base_manifest.yaml"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "resolve" && "${4:-}" == "demo" ]]; then
    base_test_protocol_project_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup" ]]; then
    if [[ "$*" == *"--action route"* ]]; then
        base_test_protocol_project_setup_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
            "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false true
        exit 0
    fi
    printf 'ok     demo-artifact               Project artifact check passed.\n'
    exit 0
fi
printf 'unexpected doctor project python args: %s\n' "$*" >&2
exit 1
EOF
    cp "$venv_python" "$project_python"
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$venv_python" "$project_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
    touch "$workspace/demo/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor demo

    [ "$status" -eq 0 ]
    [[ "$output" != *"Base doctor for project 'demo'"* ]]
    [[ "$output" != *"Project doctor: demo"* ]]
    [[ "$output" != *"Resolved project 'demo' at '$workspace/demo'."* ]]
    [[ "$output" != *"Running Python project doctor layer."* ]]
    [[ "$output" == *"ok"*"demo-artifact"*"Project artifact check passed."* ]]
    [[ "$output" == *"Base doctor found no blocking issues for project 'demo'."* ]]
}

@test "basectl doctor shell-only project runs from Base runtime without project venv" {
    local fake_bin="$TEST_TMPDIR/bin"
    local project_root="$TEST_TMPDIR/shell-only"
    local manifest_path="$project_root/base_manifest.yaml"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$project_root"
    create_doctor_success_stubs "$fake_bin" "$venv_python"
    cp "$BASE_REPO_ROOT/cli/bash/commands/basectl/tests/fixtures/shell-only/base_manifest.yaml" "$manifest_path"
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-c" || ( "${1:-}" == "-m" && "${2:-}" == "base_setup.diagnostics" && "${3:-}" == "--help" ) ]]; then
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "resolve" ]]; then
    base_test_protocol_project_route shell-only "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup" ]]; then
    if [[ "$*" == *"--action route"* ]]; then
        base_test_protocol_project_setup_route shell-only "${BASE_TEST_PROJECT_ROOT:?}" \
            "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false false
        exit 0
    fi
    printf '%s\n' "$0" > "${BASE_SETUP_TEST_STATE_DIR:?}/project-setup-python"
    printf 'ok     demo-artifact               Project artifact check passed.\n'
    exit 0
fi
printf 'unexpected doctor shell-only Python args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$venv_python"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ROOT="$project_root" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_TEST_STATE_DIR="$TEST_STATE_DIR" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor shell-only --manifest "$manifest_path"

    [ "$status" -eq 0 ]
    [ ! -e "$project_root/.venv" ]
    [ "$(cat "$TEST_STATE_DIR/project-setup-python")" = "$venv_python" ]
    [[ "$output" != *"Project virtualenv"* ]]
    [[ "$output" != *"BASE-P050"* ]]
}

@test "basectl doctor project passes opt-in remote network diagnostics flag" {
    local fake_bin="$TEST_TMPDIR/bin"
    local project_python="$TEST_TMPDIR/workspace/demo/.venv/bin/python"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"
    local workspace="$TEST_TMPDIR/workspace"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")" "$(dirname "$project_python")" "$workspace/demo"
    create_doctor_uname_stub "$fake_bin"
    printf 'project:\n  name: demo\nartifacts: []\n' > "$workspace/demo/base_manifest.yaml"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "resolve" && "${4:-}" == "demo" ]]; then
    base_test_protocol_project_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "manifest" ]]; then
    base_test_protocol_project_reference demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml"
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup" ]]; then
    if [[ "$*" == *"--action route"* ]]; then
        base_test_protocol_project_setup_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
            "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false true
        exit 0
    fi
    printf '%s\n' "$@" > "${BASE_TEST_PROJECT_ARGS:?}"
    printf 'ok     demo-artifact               Project artifact check passed.\n'
    exit 0
fi
printf 'unexpected doctor project python args: %s\n' "$*" >&2
exit 1
EOF
    cp "$venv_python" "$project_python"
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$venv_python" "$project_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
    touch "$workspace/demo/.venv/pyvenv.cfg"

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ARGS="$TEST_TMPDIR/project-args" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor demo --remote-network

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_TMPDIR/project-args")" = "$(printf '%s\n' -m base_setup --manifest "$workspace/demo/base_manifest.yaml" --action doctor --format text --remote-network demo)" ]

    run env \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ARGS="$TEST_TMPDIR/project-args" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor \
            --manifest "$workspace/demo/base_manifest.yaml" \
            --remote-network

    [ "$status" -eq 0 ]
    [[ "$output" == *"Base doctor found no blocking issues for project 'demo'."* ]]
    [ "$(cat "$TEST_TMPDIR/project-args")" = "$(printf '%s\n' -m base_setup --manifest "$workspace/demo/base_manifest.yaml" --action doctor --format text --remote-network demo)" ]
}

@test "basectl doctor project --format json includes project findings" {
    local fake_bin="$TEST_TMPDIR/bin"
    local project_python="$TEST_TMPDIR/workspace/demo/.venv/bin/python"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"
    local workspace="$TEST_TMPDIR/workspace"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")" "$(dirname "$project_python")" "$workspace/demo"
    create_doctor_uname_stub "$fake_bin"
    printf 'project:\n  name: demo\nartifacts: []\n' > "$workspace/demo/base_manifest.yaml"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-f" && "${2:-}" == "clang" ]]; then
    printf '/tmp/fake-clang\n'
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-c" && "${2:-}" == "import base_setup.diagnostics" ]]; then
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "resolve" && "${4:-}" == "demo" ]]; then
    base_test_protocol_project_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "manifest" ]]; then
    base_test_protocol_project_reference demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml"
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup.diagnostics" && "${3:-}" == "doctor-json" ]]; then
    shift 3
    project=""
    project_findings="[]"
    while (($#)); do
        case "$1" in
            --project=*)
                project="${1#--project=}"
                ;;
            --embedded-payload)
                shift
                if [[ "${1:-}" == "project_findings" ]]; then
                    shift
                    project_findings="${1:-[]}"
                fi
                ;;
        esac
        shift || true
    done
    [[ -n "$project" ]] || exit 1
    printf '{"schema_version": 1, "status": "warn", "project": "%s", "project_findings": %s}\n' \
        "$project" "$project_findings"
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup" ]]; then
    if [[ "$*" == *"--action route"* ]]; then
        base_test_protocol_project_setup_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
            "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false true
        exit 0
    fi
    printf '[{"id":"BASE-P033","status":"warn","name":"demo-artifact","message":"Optional project artifact is not installed.","fix":"basectl setup demo"}]\n'
    exit 0
fi
printf 'unexpected doctor project json python args: %s\n' "$*" >&2
exit 1
EOF
    cp "$venv_python" "$project_python"
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$fake_bin/xcrun" "$venv_python" "$project_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
    touch "$workspace/demo/.venv/pyvenv.cfg"

    run --separate-stderr env \
        BASE_TEST_REAL_PYTHON="$(command -v python3)" \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor demo --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"status": "warn"'* ]]
    [[ "$output" == *'"project": "demo"'* ]]
    [[ "$output" == *'"project_findings":'* ]]
    [[ "$output" != *'"ok":'* ]]
    [[ "$output" == *'"id":"BASE-P033","status":"warn","name":"demo-artifact","message":"Optional project artifact is not installed.","fix":"basectl setup demo"'* ]]
    [[ "$output" != *"Running Python project doctor layer."* ]]
    [ "${stderr:-}" = "" ]

    run --separate-stderr env \
        BASE_TEST_REAL_PYTHON="$(command -v python3)" \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor \
            --manifest "$workspace/demo/base_manifest.yaml" \
            --format json

    [ "$status" -eq 0 ]
    [[ "$output" == *'"project": "demo"'* ]]
    [[ "$output" == *'"project_findings":'* ]]
    [ "${stderr:-}" = "" ]
}

@test "basectl doctor rejects remote network diagnostics without a project selector" {
    run_basectl doctor --remote-network

    [ "$status" -eq 2 ]
    [[ "$output" == *"Option '--remote-network' requires a project or '--manifest <path>'."* ]]
}

@test "basectl doctor reports an invalid manifest instead of ignoring it" {
    local manifest_path="$TEST_TMPDIR/missing/base_manifest.yaml"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"

    mkdir -p "$(dirname "$venv_python")"
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "manifest" ]]; then
    printf 'Manifest not found: %s\n' "${4:-}" >&2
    exit 1
fi
printf 'unexpected invalid-manifest Python args: %s\n' "$*" >&2
exit 1
EOF
    chmod +x "$venv_python"

    run_basectl doctor --manifest "$manifest_path"

    [ "$status" -eq 1 ]
    [[ "$output" == *"Manifest not found: $manifest_path"* ]]
    [[ "$output" == *"Unable to resolve a project from manifest '$manifest_path'."* ]]

    run_basectl doctor --manifest "$manifest_path" --format json

    [ "$status" -eq 1 ]
    [[ "$output" == *"Manifest not found: $manifest_path"* ]]
    [[ "$output" == *"Unable to resolve a project from manifest '$manifest_path'."* ]]
}

@test "basectl doctor project --format json reports broken project virtualenv integrity" {
    local fake_bin="$TEST_TMPDIR/bin"
    local missing_home="$TEST_TMPDIR/missing-project-python-home"
    local project_python="$TEST_TMPDIR/workspace/demo/.venv/bin/python"
    local venv_python="$TEST_HOME/.base.d/base/.venv/bin/python"
    local workspace="$TEST_TMPDIR/workspace"

    mkdir -p "$fake_bin" "$(dirname "$venv_python")" "$(dirname "$project_python")" "$workspace/demo"
    create_doctor_uname_stub "$fake_bin"
    printf 'project:\n  name: demo\nartifacts: []\n' > "$workspace/demo/base_manifest.yaml"
    cat > "$fake_bin/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "list" ]]; then
    case "${2:-}" in
        python@3.13) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "--prefix" ]]; then
    printf '/tmp/fake-prefix\n'
    exit 0
fi
exit 1
EOF
    cat > "$fake_bin/xcode-select" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-p" ]]; then
    printf '%s\n' "${BASE_TEST_XCODE_TOOLS_DIR:?}"
    exit 0
fi
exit 1
EOF
    cat > "$venv_python" <<'EOF'
#!/usr/bin/env bash
# Bash 3 reads BASH_ENV before assigning script arguments.
source "${BASH_ENV:?}"
if [[ "${1:-}" == "--version" ]]; then
    printf 'Python 3.13.test\n'
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "pip" && "${3:-}" == "show" ]]; then
    case "${4:-}" in
        PyYAML|click) exit 0 ;;
    esac
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_projects" && "${3:-}" == "resolve" && "${4:-}" == "demo" ]]; then
    base_test_protocol_project_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
        "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false
    exit 0
fi
if [[ "${1:-}" == "-m" && "${2:-}" == "base_setup" ]]; then
    if [[ "$*" == *"--action route"* ]]; then
        base_test_protocol_project_setup_route demo "${BASE_TEST_PROJECT_ROOT:?}" \
            "${BASE_TEST_PROJECT_ROOT:?}/base_manifest.yaml" "${BASE_TEST_PROJECT_ROOT:?}/.venv" false false true
        exit 0
    fi
    printf '%s\n' "$@" > "${BASE_TEST_PROJECT_ARGS:?}"
    shift 2
    action="setup"
    output_format="text"
    while (($#)); do
        case "$1" in
            --action)
                shift
                action="${1:-}"
                ;;
            --format)
                shift
                output_format="${1:-}"
                ;;
        esac
        shift || true
    done
    if [[ "$action" == "predoctor" && "$output_format" == "json" ]]; then
        printf '[{"id":"BASE-P080","status":"ok","name":"git_repository","message":"Project is inside a Git repository.","fix":""}]\n'
        exit 0
    fi
fi
printf 'unexpected doctor project broken venv python args: %s\n' "$*" >&2
exit 1
EOF
    cp "$venv_python" "$project_python"
    chmod +x "$fake_bin/brew" "$fake_bin/xcode-select" "$venv_python" "$project_python"
    mkdir -p "$TEST_TMPDIR/xcode-tools/usr/bin"
    touch "$TEST_TMPDIR/xcode-tools/usr/bin/clang"
    touch "$TEST_HOME/.base.d/base/.venv/pyvenv.cfg"
    printf 'home = %s\n' "$missing_home" > "$workspace/demo/.venv/pyvenv.cfg"

    run --separate-stderr env \
        BASE_TEST_REAL_PYTHON="$(command -v python3)" \
        HOME="$TEST_HOME" \
        OSTYPE="darwin24" \
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        BASE_TEST_PROJECT_ARGS="$TEST_TMPDIR/project-args" \
        BASE_TEST_PROJECT_ROOT="$workspace/demo" \
        BASE_TEST_XCODE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        BASE_SETUP_XCODE_COMMAND_LINE_TOOLS_DIR="$TEST_TMPDIR/xcode-tools" \
        "$BASE_REPO_ROOT/bin/basectl" doctor demo --verify-project-runtime --remote-network --format json

    [ "$status" -eq 1 ]
    [[ "$output" == *'"schema_version": 1'* ]]
    [[ "$output" == *'"status": "error"'* ]]
    [[ "$output" == *'"project": "demo"'* ]]
    [[ "$output" == *'"project_findings":'* ]]
    [[ "$output" != *'"ok":'* ]]
    [[ "$output" == *'"id":"BASE-P080","status":"ok","name":"git_repository"'* ]]
    [[ "$output" == *'"id":"BASE-P050","status":"error","name":"project_virtualenv"'* ]]
    [[ "$output" == *"Virtual environment Python is broken because home path '$missing_home' no longer provides Python."* ]]
    [[ "$output" == *"Run 'basectl setup demo --recreate-venv' to back up and recreate the project virtual environment."* ]]
    [ "$(cat "$TEST_TMPDIR/project-args")" = "$(printf '%s\n' -m base_setup --manifest "$workspace/demo/base_manifest.yaml" --action predoctor --format json --remote-network demo)" ]
    [ "${stderr:-}" = "" ]
}

load ./doctor_layer_helpers.bash

@test "doctor JSON reports an unknown project" {
    run_doctor_layer python unknown '' 1 nosuch
    assert_layer_failure BASE-P003 nosuch
}

@test "doctor JSON handles an option-shaped project" {
    run_doctor_layer python unknown '' 1 --project -missing
    assert_layer_failure BASE-P003 -missing
}

@test "doctor JSON handles a missing manifest" {
    run_doctor_layer python unknown '' 1 --manifest /missing/manifest
    assert_layer_failure BASE-P003 /missing/manifest
    jq -e '.project_findings==[]' <<<"$output"
}

@test "doctor JSON handles a fatal project exit" {
    run_doctor_layer python crash '' 1 demo
    assert_layer_failure BASE-P003 demo
}

@test "doctor JSON without Base Python uses the fallback to report the project failure" {
    run_doctor_layer fallback missing '' 1 demo
    assert_layer_failure BASE-P003 demo
}

@test "doctor JSON escapes control characters in layer error subjects" {
    run_doctor_layer python unknown '' 1 $'missing\nstatus=ok'
    assert_layer_failure BASE-P003 'missing\nstatus=ok'
}

@test "doctor JSON reports a profile failure without a project" {
    run_doctor_layer python profile '' 19 --profile dev,sre
    assert_layer_failure BASE-D109 dev,sre
    jq -e '.profile_findings==[]' <<<"$output"
}

@test "doctor JSON rejects unusable layer lists even after successful exits" {
    local raw
    for raw in '' '[' '[broken]' '[] []' '[{}]' '[{"status":"bad"}]'; do
        run_doctor_layer python project "$raw" 0 demo
        assert_layer_failure BASE-P003 demo
        jq -e '.project_findings==[]' <<<"$output"
    done
}

@test "doctor JSON keeps a failed profile error regardless of spacing" {
    check_profile_error python
}

@test "doctor JSON keeps warnings and reports a failed project layer" {
    run_doctor_layer python project '[{"id":"BASE-P033","status":"warn","name":"demo","message":"missing","fix":"retry"}]' 1 demo
    assert_layer_failure BASE-P003 demo
    jq -e '[.project_findings[].id]==["BASE-P033"]' <<<"$output"
}

@test "doctor JSON keeps manifest-only resolution in history" {
    run_doctor_layer python project '[]' 0 --manifest /demo/base_manifest.yaml
    [ "$status" -eq 0 ]
    jq -e '.project=="demo" and .project_findings==[]' <<<"$output"
    jq -e '.project=="demo" and .project_root=="/demo" and .manifest=="/demo/base_manifest.yaml"' \
        "$TEST_TMPDIR/cache/base/history/runs.jsonl"
}

@test "doctor JSON validates the pre-environment layer before adding the venv finding" {
    check_pre_environment python
}

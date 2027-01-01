#!/usr/bin/env bash

# Base shell standards require explicit error handling instead of shell strict mode.

BASE_BOOTSTRAP_BASH_LIBS_COMMIT="bad4a77d87750341fd344f660ff155088d40d8b7"
BASE_DEFAULT_HOMEBREW_INSTALLER_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

bootstrap_script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
if [[ -f "$bootstrap_script_dir/lib/base/homebrew_install.sh" ]]; then
    # shellcheck source=/dev/null
    source "$bootstrap_script_dir/lib/base/homebrew_install.sh"
fi

bootstrap_usage() {
    cat <<'EOF'
Usage:
  bootstrap.sh [options]

Options:
  --source                 Install or update Base from a Git checkout.
  --brew                   Install Base through Homebrew.
  --ensure-bash            Verify or install Bash 4.2+ only.
  --install-dir <path>     Source checkout path. Defaults to ~/work/base.
  --repo-url <url>         Git repository URL for source mode.
  --branch <name>          Clone a specific branch for a new source checkout.
  --no-homebrew-install    Fail instead of installing Homebrew when missing.
  --dry-run                Print planned actions without making changes.
  --yes                    Allow ensure-bash to make Ubuntu/Debian apt changes.
  -h, --help               Show this help text.

Supported macOS: 14 Sonoma or newer. Older macOS versions stop before any
Homebrew, Git, Bash, or Base installation action is attempted.

Mode selection uses this precedence:
  command-line flag, BASE_BOOTSTRAP_MODE, existing Homebrew install,
  existing source checkout, then source mode.
EOF
}

bootstrap_log() {
    printf '%s\n' "$*"
}

bootstrap_die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

bootstrap_expand_path() {
    local path="$1"

    case "$path" in
        "~") printf '%s\n' "$HOME" ;;
        "~"/*) printf '%s/%s\n' "$HOME" "${path#"~/"}" ;;
        *) printf '%s\n' "$path" ;;
    esac
}

# BEGIN shared first-mile Homebrew helpers
# This block is duplicated in install.sh and bootstrap.sh because both scripts
# must run before Base runtime libraries are available. Keep copies identical.
base_first_mile_fetch_homebrew_installer() {
    local installer_url="$1"
    local target="$2"
    local installer_path

    case "$installer_url" in
        file://*)
            installer_path="${installer_url#file://}"
            cp "$installer_path" "$target"
            ;;
        /*|./*|../*)
            cp "$installer_url" "$target"
            ;;
        *)
            command -v curl >/dev/null 2>&1 || return 127
            curl -fsSL "$installer_url" -o "$target"
            ;;
    esac
}

base_first_mile_run_verified_homebrew_installer() {
    local installer_url="$1"
    local expected_sha256="$2"
    local die_fn="$3"
    local installer_file
    local checksum
    local actual_sha256
    local exit_code

    installer_file="$(mktemp "${TMPDIR:-/tmp}/base-homebrew-installer.XXXXXX")" || "$die_fn" "Failed to create a temporary Homebrew installer file."
    base_first_mile_fetch_homebrew_installer "$installer_url" "$installer_file" || {
        rm -f "$installer_file"
        "$die_fn" "Failed to read pinned Homebrew installer content from '$installer_url'."
    }

    command -v shasum >/dev/null 2>&1 || {
        rm -f "$installer_file"
        "$die_fn" "shasum is required to verify pinned Homebrew installer content."
    }
    checksum="$(shasum -a 256 "$installer_file")" || {
        rm -f "$installer_file"
        "$die_fn" "Failed to compute Homebrew installer checksum."
    }
    actual_sha256="${checksum%% *}"
    if [[ "$actual_sha256" != "$expected_sha256" ]]; then
        rm -f "$installer_file"
        "$die_fn" "Homebrew installer checksum mismatch (expected $expected_sha256, got $actual_sha256)."
    fi

    /bin/bash "$installer_file"
    exit_code=$?
    rm -f "$installer_file"
    [[ "$exit_code" -eq 0 ]] || "$die_fn" "Homebrew installer failed."
}
# END shared first-mile Homebrew helpers

bootstrap_parent_dir() {
    local path="${1%/}"

    case "$path" in
        */*) printf '%s\n' "${path%/*}" ;;
        *) printf '.\n' ;;
    esac
}

bootstrap_run() {
    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        printf '[DRY-RUN] Would run:'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi

    "$@"
}

bootstrap_uname() {
    if [[ -n "${BASE_BOOTSTRAP_TEST_OS:-}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_TEST_OS"
        return 0
    fi

    uname -s
}

bootstrap_linux_os_release_path() {
    printf '%s\n' "${BASE_BOOTSTRAP_TEST_OS_RELEASE_PATH:-/etc/os-release}"
}

bootstrap_detect_linux_platform() {
    local ID="" ID_LIKE=""
    local id id_like
    local os_release_path

    os_release_path="$(bootstrap_linux_os_release_path)"
    if [[ -r "$os_release_path" ]]; then
        # shellcheck source=/dev/null
        source "$os_release_path"
    fi

    id="${ID,,}"
    id_like="${ID_LIKE,,}"
    case " $id $id_like " in
        *" ubuntu "*|*" debian "*)
            printf 'linux-debian\n'
            ;;
        *)
            printf 'linux-unknown\n'
            ;;
    esac
}

bootstrap_current_platform() {
    local os_name

    if [[ -n "${BASE_BOOTSTRAP_TEST_PLATFORM:-}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_TEST_PLATFORM"
        return 0
    fi

    os_name="$(bootstrap_uname)"
    case "$os_name" in
        Darwin)
            printf 'macos\n'
            ;;
        Linux)
            bootstrap_detect_linux_platform
            ;;
        *)
            printf 'unsupported\n'
            ;;
    esac
}

bootstrap_macos_version() {
    if [[ "${BASE_BOOTSTRAP_TEST_MACOS_VERSION_UNAVAILABLE:-false}" == "true" ]]; then
        return 1
    fi
    if [[ -n "${BASE_BOOTSTRAP_TEST_MACOS_VERSION:-}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_TEST_MACOS_VERSION"
        return 0
    fi

    [[ -x /usr/bin/sw_vers ]] || return 1
    /usr/bin/sw_vers -productVersion 2>/dev/null
}

bootstrap_macos_version_supported() {
    local major
    local version="$1"

    IFS=. read -r major _ <<< "$version"
    [[ "$major" =~ ^[0-9]+$ ]] || return 1
    ((major >= 14))
}

bootstrap_require_supported_macos() {
    local macos_version

    macos_version="$(bootstrap_macos_version || true)"
    if [[ -z "$macos_version" ]]; then
        bootstrap_log "ERROR: Unable to determine the macOS version." >&2
        bootstrap_log "Base requires macOS 14 Sonoma or newer." >&2
        bootstrap_log "No Homebrew, Git, Bash, or Base installation was attempted." >&2
        bootstrap_log "Run '/usr/bin/sw_vers -productVersion' and retry bootstrap." >&2
        return 1
    fi

    if bootstrap_macos_version_supported "$macos_version"; then
        return 0
    fi

    bootstrap_log "ERROR: Unsupported macOS version detected: $macos_version." >&2
    bootstrap_log "Base requires macOS 14 Sonoma or newer." >&2
    bootstrap_log "Bootstrap stopped before installing Homebrew, Git, Bash, or Base." >&2
    bootstrap_log "Upgrade this Mac to macOS 14 or newer, then rerun bootstrap." >&2
    bootstrap_log "Older macOS versions may work from a manually prepared source checkout, but they are outside Base's tested support contract." >&2
    return 1
}

bootstrap_linux_debian_apt_packages() {
    printf '%s\n' "bash git python3 python3-venv python3-pip bats shellcheck jq golang-go"
}

bootstrap_linux_debian_github_cli_install_url() {
    printf '%s\n' "https://github.com/cli/cli/blob/trunk/docs/install_linux.md#debian"
}

bootstrap_linux_debian_github_cli_install_guidance() {
    printf "Configure GitHub CLI's official Debian/Ubuntu apt repository before installing 'gh': %s.\n" "$(bootstrap_linux_debian_github_cli_install_url)"
}

# Both source paths leave the library checkout to the user. Withhold setup
# commands if they would lead straight to a missing or unusable provider.
bootstrap_print_source_libraries() {
    local sibling="$1/base-bash-libs"

    if [[ -n "${BASE_BASH_LIBS_DIR:-}" ]]; then
        if [[ ! -f "$BASE_BASH_LIBS_DIR/std/lib_std.sh" ]]; then
            bootstrap_log "Fix or unset BASE_BASH_LIBS_DIR ('$BASE_BASH_LIBS_DIR' lacks std/lib_std.sh), then rerun bootstrap."
            return 1
        fi
        bootstrap_log "Keep BASE_BASH_LIBS_DIR set to '$BASE_BASH_LIBS_DIR'."
    elif [[ -f "$sibling/lib/bash/std/lib_std.sh" ]]; then
        bootstrap_log "Using existing Bash libraries at '$sibling'."
    elif [[ -e "$sibling" || -L "$sibling" ]]; then
        bootstrap_log "Move '$sibling' aside and rerun bootstrap. It does not contain lib/bash/std/lib_std.sh."
        return 1
    else
        printf '  git clone https://github.com/basefoundry/base-bash-libs.git %q\n' "$sibling"
        printf '  git -C %q checkout --detach %s\n' "$sibling" "$BASE_BOOTSTRAP_BASH_LIBS_COMMIT"
    fi
}

bootstrap_print_linux_debian_source_path() {
    local branch="$3"
    local install_dir="$2"
    local parent_dir
    local repo_url="$1"

    parent_dir="$(bootstrap_parent_dir "$install_dir")"

    bootstrap_log "Ubuntu/Debian Linux bootstrap path"
    bootstrap_log "Install mode: source"
    bootstrap_log ""
    bootstrap_log "Review and run these commands on Ubuntu/Debian Linux:"
    bootstrap_log "  sudo apt-get update"
    bootstrap_log "  sudo apt-get install -y $(bootstrap_linux_debian_apt_packages)"
    bootstrap_log "  $(bootstrap_linux_debian_github_cli_install_guidance)"
    bootstrap_log "  mkdir -p $parent_dir"
    if [[ -n "$branch" ]]; then
        bootstrap_log "  git clone --branch $branch $repo_url $install_dir"
    else
        bootstrap_log "  git clone $repo_url $install_dir"
    fi
    bootstrap_print_source_libraries "$parent_dir" || return 0
    bootstrap_log "  $install_dir/bin/basectl setup --dry-run"
    bootstrap_log "  $install_dir/bin/basectl setup --yes"
    bootstrap_log "  $install_dir/bin/basectl update-profile"
    bootstrap_log "  exec \"\$SHELL\" -l"
}

bootstrap_run_linux_debian_bootstrap() {
    local branch="$4"
    local install_dir="$3"
    local mode="$1"
    local repo_url="$2"

    case "$mode" in
        ""|source)
            bootstrap_print_linux_debian_source_path "$repo_url" "$install_dir" "$branch"
            ;;
        brew)
            bootstrap_die "Homebrew bootstrap mode is macOS-only; use --source on Ubuntu/Debian Linux."
            ;;
    esac
}

bootstrap_find_brew() {
    local candidate
    local candidates="${BASE_BOOTSTRAP_BREW_CANDIDATES:-/opt/homebrew/bin/brew:/usr/local/bin/brew}"
    local -a candidate_paths

    if [[ -n "${BASE_BOOTSTRAP_BREW_BIN:-}" && -x "${BASE_BOOTSTRAP_BREW_BIN:-}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_BREW_BIN"
        return 0
    fi

    if command -v brew >/dev/null 2>&1; then
        command -v brew
        return 0
    fi

    IFS=: read -ra candidate_paths <<< "$candidates"
    for candidate in "${candidate_paths[@]}"; do
        [[ -n "$candidate" ]] || continue
        [[ -x "$candidate" ]] || continue
        printf '%s\n' "$candidate"
        return 0
    done

    return 1
}

bootstrap_refresh_brew() {
    local result_var="$1"
    local brew_bin
    local brew_dir

    brew_bin="$(bootstrap_find_brew || true)"
    [[ -n "$brew_bin" ]] || return 1

    printf -v "$result_var" '%s' "$brew_bin"
    brew_dir="$(bootstrap_parent_dir "$brew_bin")"
    case ":$PATH:" in
        *":$brew_dir:"*) ;;
        *) PATH="$brew_dir:$PATH"; export PATH ;;
    esac
    return 0
}

bootstrap_homebrew_pinned_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ||
        -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256+x}" ]]
}

bootstrap_homebrew_pinned_url_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL+x}" ]]
}

bootstrap_homebrew_pinned_sha256_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ||
        -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256+x}" ]]
}

bootstrap_homebrew_installer_url() {
    if [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ]]; then
        printf '%s\n' "$BASE_HOMEBREW_INSTALLER_URL"
        return 0
    fi
    if [[ -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL+x}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL"
        return 0
    fi
    printf '%s\n' "$BASE_DEFAULT_HOMEBREW_INSTALLER_URL"
}

bootstrap_homebrew_installer_sha256() {
    if [[ -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ]]; then
        printf '%s\n' "$BASE_HOMEBREW_INSTALLER_SHA256"
        return 0
    fi
    if [[ -n "${BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256+x}" ]]; then
        printf '%s\n' "$BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256"
        return 0
    fi
}

bootstrap_log_homebrew_mutable_policy() {
    bootstrap_log "Homebrew installer trust policy: using Homebrew's official mutable installer without checksum verification."
    bootstrap_log "Set BASE_HOMEBREW_INSTALLER_URL and BASE_HOMEBREW_INSTALLER_SHA256 to use a pinned verified installer for all Homebrew entry points."
    bootstrap_log "For bootstrap.sh only, set BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL and BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256."
}

bootstrap_fetch_homebrew_installer() {
    base_first_mile_fetch_homebrew_installer "$@"
}

bootstrap_run_verified_homebrew_installer() {
    base_first_mile_run_verified_homebrew_installer "$1" "$2" bootstrap_die
}

bootstrap_install_homebrew() {
    local result_var="$1"
    local installer
    local installer_url
    local installer_sha256
    local pinned_selected=false
    local pinned_url_selected=false
    local pinned_sha256_selected=false

    installer_url="$(bootstrap_homebrew_installer_url)"
    installer_sha256="$(bootstrap_homebrew_installer_sha256)"

    if declare -F base_homebrew_install >/dev/null 2>&1; then
        bootstrap_homebrew_pinned_selected && pinned_selected=true
        bootstrap_homebrew_pinned_url_selected && pinned_url_selected=true
        bootstrap_homebrew_pinned_sha256_selected && pinned_sha256_selected=true
        base_homebrew_install \
            "$installer_url" \
            "$installer_sha256" \
            "${BASE_BOOTSTRAP_DRY_RUN:-false}" \
            "$pinned_selected" \
            "$pinned_url_selected" \
            "$pinned_sha256_selected" \
            bootstrap_log \
            bootstrap_die \
            bootstrap_log_homebrew_mutable_policy \
            bootstrap_fetch_homebrew_installer \
            base_homebrew_run_mutable_installer \
            "$result_var"
        return $?
    fi

    # A raw bootstrap.sh download has no adjacent Base checkout to source.
    # Keep this standalone fallback for that first-mile invocation.
    bootstrap_log "Installing Homebrew."
    if bootstrap_homebrew_pinned_selected; then
        bootstrap_homebrew_pinned_url_selected &&
            bootstrap_homebrew_pinned_sha256_selected &&
            [[ -n "$installer_url" && -n "$installer_sha256" ]] ||
            bootstrap_die "Pinned Homebrew installer URL and SHA-256 are both required."
        bootstrap_log "Using pinned Homebrew installer from $installer_url."
        if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
            bootstrap_log "[DRY-RUN] Would verify Homebrew installer SHA-256 $installer_sha256"
            bootstrap_log "[DRY-RUN] Would run: /bin/bash <verified Homebrew installer from $installer_url>"
            printf -v "$result_var" '%s' brew
            return 0
        fi
        bootstrap_run_verified_homebrew_installer "$installer_url" "$installer_sha256"
        return 0
    fi

    bootstrap_log_homebrew_mutable_policy
    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        bootstrap_log "[DRY-RUN] Would run: /bin/bash -c <Homebrew installer from $installer_url>"
        printf -v "$result_var" '%s' brew
        return 0
    fi

    command -v curl >/dev/null 2>&1 || bootstrap_die "curl is required to install Homebrew."
    installer="$(curl -fsSL "$installer_url")" || bootstrap_die "Failed to download the Homebrew installer."
    /bin/bash -c "$installer" || bootstrap_die "Homebrew installer failed."
}

bootstrap_ensure_homebrew() {
    local allow_install="$1"
    local result_var="$2"
    local resolved_brew_bin

    if bootstrap_refresh_brew resolved_brew_bin; then
        printf -v "$result_var" '%s' "$resolved_brew_bin"
        bootstrap_log "Homebrew is available at '$resolved_brew_bin'."
        return 0
    fi

    [[ "$allow_install" == "true" ]] || bootstrap_die "Homebrew is required. Install Homebrew from https://brew.sh/ or rerun without --no-homebrew-install."

    bootstrap_install_homebrew resolved_brew_bin || bootstrap_die "Homebrew installation failed."
    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        printf -v "$result_var" '%s' "$resolved_brew_bin"
        return 0
    fi

    bootstrap_refresh_brew resolved_brew_bin || bootstrap_die "Homebrew installation completed, but 'brew' was not found."
    printf -v "$result_var" '%s' "$resolved_brew_bin"
    bootstrap_log "Homebrew is available at '$resolved_brew_bin'."
}

bootstrap_git_usable() {
    command -v git >/dev/null 2>&1 || return 1
    git --version >/dev/null 2>&1
}

bootstrap_ensure_git() {
    local brew_bin="$1"

    if bootstrap_git_usable; then
        bootstrap_log "Git is available."
        return 0
    fi

    bootstrap_log "Installing Git through Homebrew."
    bootstrap_run "$brew_bin" install git || bootstrap_die "Failed to install Git through Homebrew."
    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        return 0
    fi

    bootstrap_git_usable || bootstrap_die "Git was installed, but 'git --version' still does not work."
}

bootstrap_bash_version_supported_parts() {
    local major="$1"
    local minor="$2"

    [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] || return 1
    ((major > 4 || (major == 4 && minor >= 2)))
}

bootstrap_current_bash_supported() {
    local major
    local minor
    local test_version="${BASE_BOOTSTRAP_TEST_BASH_VERSION:-}"

    if [[ -n "$test_version" ]]; then
        major="${test_version:0:1}"
        minor="${test_version:1}"
        [[ -n "$minor" ]] || minor=0
    else
        major="${BASH_VERSINFO[0]:-0}"
        minor="${BASH_VERSINFO[1]:-0}"
    fi

    bootstrap_bash_version_supported_parts "$major" "$minor"
}

bootstrap_bash_candidate_supported() {
    local candidate="$1"
    local major
    local minor
    local version_output

    [[ -x "$candidate" ]] || return 1
    version_output="$("$candidate" -c 'printf "%s %s\n" "${BASH_VERSINFO[0]:-0}" "${BASH_VERSINFO[1]:-0}"' 2>/dev/null)" || return 1
    read -r major minor _ <<< "$version_output"
    bootstrap_bash_version_supported_parts "${major:-0}" "${minor:-0}"
}

bootstrap_find_supported_bash() {
    local candidate
    local candidates="${1:-${BASE_BOOTSTRAP_BASH_CANDIDATES:-/opt/homebrew/bin/bash:/usr/local/bin/bash}}"
    local -a candidate_paths

    if bootstrap_current_bash_supported; then
        printf '%s\n' "${BASH:-bash}"
        return 0
    fi

    IFS=: read -ra candidate_paths <<< "$candidates"
    for candidate in "${candidate_paths[@]}"; do
        [[ -n "$candidate" ]] || continue
        bootstrap_bash_candidate_supported "$candidate" || continue
        printf '%s\n' "$candidate"
        return 0
    done

    return 1
}

bootstrap_ensure_supported_bash() {
    local brew_bin="$1"

    if bootstrap_find_supported_bash >/dev/null 2>&1; then
        bootstrap_log "Bash 4.2+ is available for Base."
        return 0
    fi

    bootstrap_log "Installing Bash 4.2+ through Homebrew."
    bootstrap_run "$brew_bin" install bash || bootstrap_die "Failed to install Bash through Homebrew."
    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        return 0
    fi

    bootstrap_find_supported_bash >/dev/null 2>&1 || bootstrap_die "Bash was installed, but a supported Bash was not found."
}

bootstrap_linux_debian_bash_apt_update_command() {
    printf '%s\n' "sudo apt-get update"
}

bootstrap_linux_debian_bash_apt_install_command() {
    printf '%s\n' "sudo apt-get install -y bash"
}

bootstrap_ensure_linux_debian_bash() {
    local yes="$1"

    bootstrap_log "Bash 4.2+ is not available for Base."

    if [[ "${BASE_BOOTSTRAP_DRY_RUN:-false}" == "true" ]]; then
        bootstrap_log "[DRY-RUN] Would run: $(bootstrap_linux_debian_bash_apt_update_command)"
        bootstrap_log "[DRY-RUN] Would run: $(bootstrap_linux_debian_bash_apt_install_command)"
        return 0
    fi

    [[ "$yes" == "true" ]] ||
        bootstrap_die "Installing Bash on Ubuntu/Debian requires --yes. Run 'bootstrap.sh --ensure-bash --dry-run' to review the apt commands, then rerun with '--yes'."

    bootstrap_log "Installing Bash 4.2+ through apt."
    sudo apt-get update || bootstrap_die "Failed to update apt package lists."
    sudo apt-get install -y bash || bootstrap_die "Failed to install Bash through apt."
    bootstrap_log "Bash install command completed; start a new shell or rerun bootstrap if the current shell is still too old."
}

bootstrap_run_ensure_bash() {
    local allow_homebrew_install="$2"
    local brew_bin=""
    local linux_bash_candidates="${BASE_BOOTSTRAP_BASH_CANDIDATES:-/usr/bin/bash:/bin/bash}"
    local platform="$1"
    local yes="$3"

    case "$platform" in
        macos)
            if bootstrap_find_supported_bash >/dev/null 2>&1; then
                bootstrap_log "Bash 4.2+ is available for Base."
                return 0
            fi
            bootstrap_ensure_homebrew "$allow_homebrew_install" brew_bin || return $?
            bootstrap_ensure_supported_bash "$brew_bin"
            ;;
        linux-debian)
            if bootstrap_find_supported_bash "$linux_bash_candidates" >/dev/null 2>&1; then
                bootstrap_log "Bash 4.2+ is available for Base."
                return 0
            fi
            bootstrap_ensure_linux_debian_bash "$yes"
            ;;
        *)
            bootstrap_die "bootstrap.sh --ensure-bash currently supports macOS and Ubuntu/Debian Linux only."
            ;;
    esac
}

bootstrap_source_checkout_present() {
    local install_dir="$1"

    [[ -d "$install_dir/.git" || -x "$install_dir/bin/basectl" ]]
}

bootstrap_brew_base_installed() {
    local brew_bin="$1"
    local formula="$2"

    [[ -n "$brew_bin" ]] || return 1
    "$brew_bin" list --formula "$formula" >/dev/null 2>&1
}

bootstrap_validate_mode() {
    local mode="$1"

    case "$mode" in
        ""|source|brew) return 0 ;;
        *) bootstrap_die "Invalid bootstrap mode '$mode'. Use --source, --brew, or BASE_BOOTSTRAP_MODE=source|brew." ;;
    esac
}

bootstrap_select_mode() {
    local requested_mode="$1"
    local install_dir="$2"
    local formula="$3"
    local brew_bin="$4"

    if [[ -n "$requested_mode" ]]; then
        printf '%s\n' "$requested_mode"
        return 0
    fi

    if bootstrap_brew_base_installed "$brew_bin" "$formula"; then
        printf 'brew\n'
        return 0
    fi

    if bootstrap_source_checkout_present "$install_dir"; then
        printf 'source\n'
        return 0
    fi

    printf 'source\n'
}

bootstrap_install_source() {
    local repo_url="$1"
    local install_dir="$2"
    local branch="$3"
    local parent_dir

    if [[ -d "$install_dir/.git" ]]; then
        bootstrap_log "Updating existing Base source checkout at '$install_dir'."
        bootstrap_run git -C "$install_dir" pull --ff-only || bootstrap_die "Failed to update Base source checkout."
        return 0
    fi

    if [[ -e "$install_dir" ]]; then
        bootstrap_die "Install path '$install_dir' exists but is not a Git checkout."
    fi

    bootstrap_log "Cloning Base into '$install_dir'."
    parent_dir="$(bootstrap_parent_dir "$install_dir")"
    bootstrap_run mkdir -p "$parent_dir" || bootstrap_die "Failed to create install parent directory '$parent_dir'."
    if [[ -n "$branch" ]]; then
        bootstrap_run git clone --branch "$branch" "$repo_url" "$install_dir" || bootstrap_die "Failed to clone Base repository."
    else
        bootstrap_run git clone "$repo_url" "$install_dir" || bootstrap_die "Failed to clone Base repository."
    fi
}

bootstrap_install_brew_base() {
    local brew_bin="$1"
    local formula="$2"

    if bootstrap_brew_base_installed "$brew_bin" "$formula"; then
        bootstrap_log "Base Homebrew formula '$formula' is already installed."
        return 0
    fi

    bootstrap_log "Installing Base with Homebrew formula '$formula'."
    bootstrap_run "$brew_bin" install "$formula" || bootstrap_die "Failed to install Base Homebrew formula '$formula'."
}

bootstrap_find_homebrew_basectl() {
    local brew_bin="$1"
    local active_basectl
    local candidate
    local prefix

    if [[ -n "$brew_bin" && "$brew_bin" != "brew" ]]; then
        prefix="$("$brew_bin" --prefix 2>/dev/null || true)"
        if [[ -n "$prefix" ]]; then
            candidate="$prefix/bin/basectl"
            if [[ -x "$candidate" ]]; then
                printf '%s\n' "$candidate"
                return 0
            fi
        fi
    fi

    active_basectl="$(command -v basectl 2>/dev/null || true)"
    case "$active_basectl" in
        /opt/homebrew/*|/usr/local/*)
            printf '%s\n' "$active_basectl"
            return 0
            ;;
    esac

    return 1
}

bootstrap_print_provenance() {
    local active_basectl
    local brew_bin="$3"
    local brew_basectl
    local install_dir="$1"
    local mode="$2"

    brew_basectl="$(bootstrap_find_homebrew_basectl "$brew_bin" || true)"
    active_basectl="$(command -v basectl 2>/dev/null || true)"

    bootstrap_log ""
    bootstrap_log "Base provenance:"
    if [[ "$mode" == "source" || -e "$install_dir" ]]; then
        bootstrap_log "  source checkout: $install_dir"
    else
        bootstrap_log "  source checkout: not found at $install_dir"
    fi
    if [[ -n "$brew_basectl" ]]; then
        bootstrap_log "  Homebrew basectl: $brew_basectl"
    else
        bootstrap_log "  Homebrew basectl: not found on PATH"
    fi
    if [[ -n "$active_basectl" ]]; then
        bootstrap_log "  active basectl: $active_basectl"
    else
        bootstrap_log "  active basectl: not found on PATH"
    fi
}

bootstrap_brew_basectl_command() {
    local brew_bin="$1"
    local brew_basectl
    local prefix

    brew_basectl="$(bootstrap_find_homebrew_basectl "$brew_bin" || true)"
    if [[ -n "$brew_basectl" ]]; then
        printf '%s\n' "$brew_basectl"
        return 0
    fi

    if [[ -n "$brew_bin" && "$brew_bin" != "brew" ]]; then
        prefix="$("$brew_bin" --prefix 2>/dev/null || true)"
        if [[ -n "$prefix" ]]; then
            printf '%s\n' "$prefix/bin/basectl"
            return 0
        fi
    fi

    printf 'basectl\n'
}

bootstrap_print_next_steps() {
    local basectl_command
    local brew_bin="$3"
    local install_dir="$1"
    local mode="$2"

    if [[ "$mode" == "source" ]]; then
        basectl_command="$install_dir/bin/basectl"
    else
        basectl_command="$(bootstrap_brew_basectl_command "$brew_bin")"
    fi

    bootstrap_log ""
    bootstrap_log "Run these commands to finish Base setup and shell integration:"
    if [[ "$mode" == "source" ]]; then
        bootstrap_print_source_libraries "$(bootstrap_parent_dir "$install_dir")" || return 0
    fi
    bootstrap_log "  $basectl_command setup"
    bootstrap_log "  $basectl_command update-profile"
    bootstrap_log "  exec \"\$SHELL\" -l"
}

bootstrap_main() {
    local allow_homebrew_install="${BASE_BOOTSTRAP_HOMEBREW_INSTALL:-true}"
    local branch="${BASE_BOOTSTRAP_BRANCH:-}"
    local brew_bin=""
    local ensure_bash_only=false
    local formula="${BASE_BOOTSTRAP_BREW_FORMULA:-basefoundry/base/base}"
    local install_dir="${BASE_BOOTSTRAP_INSTALL_DIR:-${BASE_HOME:-$HOME/work/base}}"
    local mode="${BASE_BOOTSTRAP_MODE:-}"
    local platform
    local repo_url="${BASE_BOOTSTRAP_REPO_URL:-https://github.com/basefoundry/base.git}"
    local yes=false

    BASE_BOOTSTRAP_DRY_RUN="${BASE_BOOTSTRAP_DRY_RUN:-false}"

    while (($# > 0)); do
        case "$1" in
            -h|--help)
                bootstrap_usage
                return 0
                ;;
            --source)
                mode=source
                shift
                ;;
            --brew)
                mode=brew
                shift
                ;;
            --ensure-bash)
                ensure_bash_only=true
                shift
                ;;
            --install-dir|--dir)
                [[ -n "${2:-}" ]] || bootstrap_die "Option '$1' requires an argument."
                install_dir="$2"
                shift 2
                ;;
            --repo-url)
                [[ -n "${2:-}" ]] || bootstrap_die "Option '--repo-url' requires an argument."
                repo_url="$2"
                shift 2
                ;;
            --branch)
                [[ -n "${2:-}" ]] || bootstrap_die "Option '--branch' requires an argument."
                branch="$2"
                shift 2
                ;;
            --no-homebrew-install)
                allow_homebrew_install=false
                shift
                ;;
            --dry-run)
                BASE_BOOTSTRAP_DRY_RUN=true
                shift
                ;;
            --yes)
                yes=true
                shift
                ;;
            *)
                bootstrap_usage >&2
                bootstrap_die "Unknown option '$1'."
                ;;
        esac
    done

    install_dir="$(bootstrap_expand_path "$install_dir")" || return $?

    bootstrap_log "Base bootstrap"
    platform="$(bootstrap_current_platform)" || return $?
    if [[ "$platform" == "macos" ]]; then
        bootstrap_require_supported_macos || return $?
    fi
    if [[ "$ensure_bash_only" == "true" ]]; then
        bootstrap_run_ensure_bash "$platform" "$allow_homebrew_install" "$yes"
        return $?
    fi

    bootstrap_validate_mode "$mode" || return $?
    case "$platform" in
        macos)
            ;;
        linux-debian)
            bootstrap_run_linux_debian_bootstrap "$mode" "$repo_url" "$install_dir" "$branch"
            return $?
            ;;
        *)
            bootstrap_die "bootstrap.sh currently supports macOS and Ubuntu/Debian Linux only."
            ;;
    esac
    bootstrap_ensure_homebrew "$allow_homebrew_install" brew_bin || return $?
    bootstrap_ensure_git "$brew_bin" || return $?
    bootstrap_ensure_supported_bash "$brew_bin" || return $?

    mode="$(bootstrap_select_mode "$mode" "$install_dir" "$formula" "$brew_bin")" || return $?
    bootstrap_log "Install mode: $mode"

    case "$mode" in
        source)
            bootstrap_log "Repository: $repo_url"
            bootstrap_log "Install path: $install_dir"
            bootstrap_install_source "$repo_url" "$install_dir" "$branch" || return $?
            ;;
        brew)
            bootstrap_log "Formula: $formula"
            bootstrap_install_brew_base "$brew_bin" "$formula" || return $?
            ;;
    esac

    bootstrap_print_provenance "$install_dir" "$mode" "$brew_bin" || return $?
    bootstrap_print_next_steps "$install_dir" "$mode" "$brew_bin" || return $?
}

if [[ "${BASE_BOOTSTRAP_TESTING:-false}" != "true" ]]; then
    bootstrap_main "$@"
fi

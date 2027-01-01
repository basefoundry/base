#!/usr/bin/env bash

# Base shell standards require explicit error handling instead of shell strict mode.

BASE_INSTALL_BASH_LIBS_COMMIT=bad4a77d87750341fd344f660ff155088d40d8b7
BASE_DEFAULT_HOMEBREW_INSTALLER_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

install_script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
if [[ -f "$install_script_dir/lib/base/homebrew_install.sh" ]]; then
    # shellcheck source=/dev/null
    source "$install_script_dir/lib/base/homebrew_install.sh"
fi

install_usage() {
    cat <<'EOF'
Usage:
  install.sh [options]

Options:
  --dir <path>       Install or update Base at this path. Defaults to ~/work/base.
  --repo-url <url>   Git repository URL to clone. Defaults to https://github.com/basefoundry/base.git.
  --branch <name>    Clone a specific branch when installing into a new directory.
  --no-profile       Skip basectl update-profile after setup.
  --dry-run          Print planned actions without making changes.
  -h, --help         Show this help text.

Environment:
  BASE_INSTALL_BASH_LIBS_REPO_URL  Mirror of basefoundry/base-bash-libs (same pinned commit).
  BASE_BASH_LIBS_DIR              Use an existing lib/bash directory instead of cloning.

Supported macOS: 14 Sonoma or newer. Older macOS versions stop before any
Homebrew, Git, Bash, or Base installation action is attempted.

Install or update Base, run basectl setup, and optionally update shell startup files.
EOF
}

install_log() {
    printf '%s\n' "$*"
}

install_die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

install_current_platform() {
    if [[ -n "${BASE_INSTALL_TEST_OS:-}" ]]; then
        printf '%s\n' "$BASE_INSTALL_TEST_OS"
        return 0
    fi

    uname -s
}

install_macos_version() {
    if [[ "${BASE_INSTALL_TEST_MACOS_VERSION_UNAVAILABLE:-false}" == "true" ]]; then
        return 1
    fi
    if [[ -n "${BASE_INSTALL_TEST_MACOS_VERSION:-}" ]]; then
        printf '%s\n' "$BASE_INSTALL_TEST_MACOS_VERSION"
        return 0
    fi

    [[ -x /usr/bin/sw_vers ]] || return 1
    /usr/bin/sw_vers -productVersion 2>/dev/null
}

install_macos_version_supported() {
    local major
    local version="$1"

    IFS=. read -r major _ <<< "$version"
    [[ "$major" =~ ^[0-9]+$ ]] || return 1
    ((major >= 14))
}

install_require_supported_macos() {
    local macos_version

    macos_version="$(install_macos_version || true)"
    if [[ -z "$macos_version" ]]; then
        install_log "ERROR: Unable to determine the macOS version." >&2
        install_log "Base requires macOS 14 Sonoma or newer." >&2
        install_log "No Homebrew, Git, Bash, or Base installation was attempted." >&2
        install_log "Run '/usr/bin/sw_vers -productVersion' and retry the install." >&2
        return 1
    fi

    if install_macos_version_supported "$macos_version"; then
        return 0
    fi

    install_log "ERROR: Unsupported macOS version detected: $macos_version." >&2
    install_log "Base requires macOS 14 Sonoma or newer." >&2
    install_log "Install stopped before installing Homebrew, Git, Bash, or Base." >&2
    install_log "Upgrade this Mac to macOS 14 or newer, then rerun the install." >&2
    install_log "Older macOS versions may work from a manually prepared source checkout, but they are outside Base's tested support contract." >&2
    return 1
}

install_expand_path() {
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

install_run() {
    if [[ "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
        printf '[DRY-RUN] Would run:'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    "$@"
}

install_bash_version_number() {
    printf '%s\n' "${BASE_INSTALL_TEST_BASH_VERSION:-${BASH_VERSINFO[0]}${BASH_VERSINFO[1]}}"
}

install_find_supported_bash() {
    local candidate
    local candidates="${BASE_INSTALL_BASH_CANDIDATES:-/opt/homebrew/bin/bash:/usr/local/bin/bash}"
    local current_version
    local -a candidate_paths

    current_version="$(install_bash_version_number)"
    if [[ "$current_version" -ge 42 ]]; then
        printf '%s\n' "${BASH:-bash}"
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

install_find_brew() {
    local candidate
    local candidates="${BASE_INSTALL_BREW_CANDIDATES:-/opt/homebrew/bin/brew:/usr/local/bin/brew}"
    local -a candidate_paths

    if [[ -n "${BASE_INSTALL_BREW_BIN:-}" && -x "${BASE_INSTALL_BREW_BIN:-}" ]]; then
        printf '%s\n' "$BASE_INSTALL_BREW_BIN"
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

install_homebrew_pinned_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_INSTALL_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ||
        -n "${BASE_INSTALL_HOMEBREW_INSTALLER_SHA256+x}" ]]
}

install_homebrew_pinned_url_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ||
        -n "${BASE_INSTALL_HOMEBREW_INSTALLER_URL+x}" ]]
}

install_homebrew_pinned_sha256_selected() {
    [[ -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ||
        -n "${BASE_INSTALL_HOMEBREW_INSTALLER_SHA256+x}" ]]
}

install_homebrew_installer_url() {
    if [[ -n "${BASE_HOMEBREW_INSTALLER_URL+x}" ]]; then
        printf '%s\n' "$BASE_HOMEBREW_INSTALLER_URL"
        return 0
    fi
    if [[ -n "${BASE_INSTALL_HOMEBREW_INSTALLER_URL+x}" ]]; then
        printf '%s\n' "$BASE_INSTALL_HOMEBREW_INSTALLER_URL"
        return 0
    fi
    printf '%s\n' "$BASE_DEFAULT_HOMEBREW_INSTALLER_URL"
}

install_homebrew_installer_sha256() {
    if [[ -n "${BASE_HOMEBREW_INSTALLER_SHA256+x}" ]]; then
        printf '%s\n' "$BASE_HOMEBREW_INSTALLER_SHA256"
        return 0
    fi
    if [[ -n "${BASE_INSTALL_HOMEBREW_INSTALLER_SHA256+x}" ]]; then
        printf '%s\n' "$BASE_INSTALL_HOMEBREW_INSTALLER_SHA256"
        return 0
    fi
}

install_log_homebrew_mutable_policy() {
    install_log "Homebrew installer trust policy: using Homebrew's official mutable installer without checksum verification."
    install_log "Set BASE_HOMEBREW_INSTALLER_URL and BASE_HOMEBREW_INSTALLER_SHA256 to use a pinned verified installer."
}

install_fetch_homebrew_installer() {
    base_first_mile_fetch_homebrew_installer "$@"
}

install_run_verified_homebrew_installer() {
    base_first_mile_run_verified_homebrew_installer "$1" "$2" install_die
}

install_homebrew() {
    local installer
    local installer_url
    local installer_sha256
    local pinned_selected=false
    local pinned_url_selected=false
    local pinned_sha256_selected=false

    installer_url="$(install_homebrew_installer_url)"
    installer_sha256="$(install_homebrew_installer_sha256)"

    if declare -F base_homebrew_install >/dev/null 2>&1; then
        install_homebrew_pinned_selected && pinned_selected=true
        install_homebrew_pinned_url_selected && pinned_url_selected=true
        install_homebrew_pinned_sha256_selected && pinned_sha256_selected=true
        base_homebrew_install \
            "$installer_url" \
            "$installer_sha256" \
            "${BASE_INSTALL_DRY_RUN:-false}" \
            "$pinned_selected" \
            "$pinned_url_selected" \
            "$pinned_sha256_selected" \
            install_log \
            install_die \
            install_log_homebrew_mutable_policy \
            install_fetch_homebrew_installer \
            base_homebrew_run_mutable_installer
        return $?
    fi

    # A raw install.sh download has no adjacent Base checkout to source. Keep
    # this standalone fallback for that first-mile invocation.
    install_log "Installing Homebrew."
    if install_homebrew_pinned_selected; then
        install_homebrew_pinned_url_selected &&
            install_homebrew_pinned_sha256_selected &&
            [[ -n "$installer_url" && -n "$installer_sha256" ]] ||
            install_die "Pinned Homebrew installer URL and SHA-256 are both required."
        install_log "Using pinned Homebrew installer from $installer_url."
        if [[ "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
            install_log "[DRY-RUN] Would verify Homebrew installer SHA-256 $installer_sha256"
            install_log "[DRY-RUN] Would run: /bin/bash <verified Homebrew installer from $installer_url>"
            return 0
        fi
        install_run_verified_homebrew_installer "$installer_url" "$installer_sha256"
        return 0
    fi

    install_log_homebrew_mutable_policy
    if [[ "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
        install_log "[DRY-RUN] Would run: /bin/bash -c <Homebrew installer from $installer_url>"
        return 0
    fi
    command -v curl >/dev/null 2>&1 || install_die "curl is required to install Homebrew."
    installer="$(curl -fsSL "$installer_url")" || install_die "Failed to download the Homebrew installer."
    /bin/bash -c "$installer" || install_die "Homebrew installer failed."
}

install_ensure_homebrew() {
    if install_find_brew >/dev/null 2>&1; then
        return 0
    fi
    install_homebrew || install_die "Homebrew installation failed."
}

install_ensure_supported_bash() {
    local brew_bin

    if install_find_supported_bash >/dev/null 2>&1; then
        return 0
    fi

    install_log "A supported Bash was not found; bootstrapping Homebrew Bash before running basectl."
    install_ensure_homebrew || install_die "Homebrew installation failed."
    brew_bin="$(install_find_brew || true)"
    if [[ -z "$brew_bin" && "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
        brew_bin=brew
    fi
    [[ -n "$brew_bin" ]] || install_die "Homebrew was installed, but 'brew' was not found."
    install_run "$brew_bin" install bash || install_die "Failed to install Bash through Homebrew."

    if [[ "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
        return 0
    fi
    install_find_supported_bash >/dev/null 2>&1 || install_die "Bash was installed, but a supported Bash was not found."
}

install_run_basectl() {
    local install_dir="$1"
    shift
    local bash_bin

    bash_bin="$(install_find_supported_bash || true)"
    if [[ -z "$bash_bin" && "${BASE_INSTALL_DRY_RUN:-false}" == "true" ]]; then
        bash_bin="${BASE_INSTALL_DRY_RUN_BASH:-/opt/homebrew/bin/bash}"
    fi
    [[ -n "$bash_bin" ]] || install_die "A supported Bash was not found."
    install_run "$bash_bin" "$install_dir/bin/basectl" "$@" || install_die "basectl $* failed."
}

# Keep temporary state and cleanup local to this clone. Never check out the
# mirror's default branch or run setup with an unverified revision.
install_fetch_bash_libs() (
    local target="$1" tmp actual
    local url="${BASE_INSTALL_BASH_LIBS_REPO_URL:-https://github.com/basefoundry/base-bash-libs.git}"
    local pin="$BASE_INSTALL_BASH_LIBS_COMMIT"

    install_log "Installing base-bash-libs at '$target' ($pin)."
    if [[ "$BASE_INSTALL_DRY_RUN" == true ]]; then
        install_log "[DRY-RUN] Would clone base-bash-libs and verify $pin before setup."
        return 0
    fi

    tmp="$(mktemp -d "$target.tmp.XXXXXXXX")" || install_die "Cannot stage base-bash-libs beside '$target'."
    trap 'rm -rf -- "$tmp"' EXIT
    # A caller inside another Git repository must not redirect checkout or verification.
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
    unset GIT_TEMPLATE_DIR
    export GIT_NO_REPLACE_OBJECTS=1
    git clone --no-checkout --no-local -- "$url" "$tmp" ||
        install_die "Failed to clone basefoundry/base-bash-libs. Retry with: $install_retry"
    if ! git -C "$tmp" checkout --quiet --detach "$pin"; then
        actual="$(git -C "$tmp" rev-parse HEAD)" || actual=unknown
        install_die "base-bash-libs expected $pin but could not check it out (HEAD $actual)."
    fi
    actual="$(git -C "$tmp" rev-parse HEAD)" || install_die "Cannot verify base-bash-libs HEAD."
    [[ "$actual" == "$pin" ]] || install_die "base-bash-libs expected $pin but got $actual."
    [[ -f "$tmp/lib/bash/std/lib_std.sh" ]] || install_die "base-bash-libs $pin lacks std/lib_std.sh."
    if [[ -e "$target" || -L "$target" ]]; then
        install_die "Cannot install base-bash-libs. Check and move '$target' first."
    fi
    if ! mv -n -- "$tmp" "$target" || [[ -d "$tmp" ]]; then
        install_die "Could not install '$target'."
    fi
)

# A retry must also work on a detached release. Only update an existing
# checkout if its libraries were already present at the start of this run.
install_prepare_bash_libs() {
    local target
    if [[ -n "${BASE_BASH_LIBS_DIR:-}" ]]; then
        [[ -f "$BASE_BASH_LIBS_DIR/std/lib_std.sh" ]] ||
            install_die "BASE_BASH_LIBS_DIR '$BASE_BASH_LIBS_DIR' lacks std/lib_std.sh."
        install_log "Keep BASE_BASH_LIBS_DIR set to '$BASE_BASH_LIBS_DIR' in new shells."
        return 0
    fi
    if [[ -d "$1" ]]; then
        target="$(cd -P -- "$1/.." && pwd -P)" || install_die "Cannot locate the Base parent directory."
    else
        target="$(dirname -- "$1")" || install_die "Cannot locate the Base parent directory."
    fi
    target="$target/base-bash-libs"
    if [[ -f "$target/lib/bash/std/lib_std.sh" ]]; then
        return 0
    fi
    if [[ -e "$target" || -L "$target" ]]; then
        install_die "Please move '$target' aside. It does not contain lib/bash/std/lib_std.sh."
    fi
    install_fetch_bash_libs "$target" || exit 1
    repaired_libs=true
}

install_clone_or_update() {
    local repo_url="$1"
    local install_dir="$2"
    local branch="$3"

    if [[ "${BASE_INSTALL_DRY_RUN:-false}" != "true" ]] && ! command -v git >/dev/null 2>&1; then
        install_die "Git is required to install Base."
    fi

    if [[ -d "$install_dir/.git" ]]; then
        install_prepare_bash_libs "$install_dir"
        if [[ "$repaired_libs" == true ]]; then
            install_log "Keeping the existing Base revision during library recovery."
            return 0
        fi
        install_log "Updating existing Base checkout at '$install_dir'."
        install_run git -C "$install_dir" pull --ff-only || install_die "Failed to update existing Base checkout."
        return 0
    fi

    if [[ -e "$install_dir" ]]; then
        install_die "Install path '$install_dir' exists but is not a Git checkout."
    fi

    install_log "Cloning Base into '$install_dir'."
    install_run mkdir -p "$(dirname "$install_dir")" || install_die "Failed to create install parent directory."
    if [[ -n "$branch" ]]; then
        install_run git clone --branch "$branch" "$repo_url" "$install_dir" || install_die "Failed to clone Base repository."
    else
        install_run git clone "$repo_url" "$install_dir" || install_die "Failed to clone Base repository."
    fi
    install_prepare_bash_libs "$install_dir"
}

install_run_base_setup() {
    local install_dir="$1"

    install_log "Running basectl setup."
    install_ensure_supported_bash
    install_run_basectl "$install_dir" setup
}

install_run_update_profile() {
    local install_dir="$1"

    install_log "Updating shell startup files."
    install_run_basectl "$install_dir" update-profile
}

install_main() {
    local repaired_libs=false install_retry
    if [[ -f "${BASH_SOURCE[0]:-}" ]]; then
        printf -v install_retry '%q ' bash "${BASH_SOURCE[0]}" "$@"
    else
        printf -v install_retry '%q ' bash ./install.sh "$@"
        install_retry="download the same installer as ./install.sh and run $install_retry"
    fi
    local repo_url="${BASE_INSTALL_REPO_URL:-https://github.com/basefoundry/base.git}"
    local install_dir="${BASE_INSTALL_DIR:-${BASE_HOME:-$HOME/work/base}}"
    local branch="${BASE_INSTALL_BRANCH:-}"
    local update_profile="${BASE_INSTALL_UPDATE_PROFILE:-true}"
    BASE_INSTALL_DRY_RUN="${BASE_INSTALL_DRY_RUN:-false}"

    while (($# > 0)); do
        case "$1" in
            -h|--help)
                install_usage
                return 0
                ;;
            --dir)
                [[ -n "${2:-}" ]] || install_die "Option '--dir' requires an argument."
                install_dir="$2"
                shift 2
                ;;
            --repo-url)
                [[ -n "${2:-}" ]] || install_die "Option '--repo-url' requires an argument."
                repo_url="$2"
                shift 2
                ;;
            --branch)
                [[ -n "${2:-}" ]] || install_die "Option '--branch' requires an argument."
                branch="$2"
                shift 2
                ;;
            --no-profile)
                update_profile=false
                shift
                ;;
            --dry-run)
                BASE_INSTALL_DRY_RUN=true
                shift
                ;;
            *)
                install_usage >&2
                install_die "Unknown option '$1'."
                ;;
        esac
    done

    install_dir="$(install_expand_path "$install_dir")"

    if [[ "$(install_current_platform)" == "Darwin" ]]; then
        install_require_supported_macos || return $?
    fi

    install_log "Base installer"
    install_log "Repository: $repo_url"
    install_log "Install path: $install_dir"

    install_clone_or_update "$repo_url" "$install_dir" "$branch"
    install_run_base_setup "$install_dir"
    if [[ "$update_profile" == "true" ]]; then
        install_run_update_profile "$install_dir"
    fi

    install_log "Base installation is complete."
    if [[ "$update_profile" == "true" ]]; then
        install_log "Restart your shell with: exec \"\$SHELL\" -l"
    fi
}

if [[ "${BASE_INSTALL_TESTING:-false}" != "true" ]]; then
    install_main "$@"
fi

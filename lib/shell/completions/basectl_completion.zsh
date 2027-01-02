#
# Zsh completion for basectl.
#

typeset -g _BASE_BASECTL_COMPLETION_PROJECT_NAMES=''
typeset -gi _BASE_BASECTL_COMPLETION_PROJECT_NAMES_SET=0
typeset -gi _BASE_BASECTL_COMPLETION_PROJECT_NAMES_EXPIRES_AT=0
typeset -g _BASE_BASECTL_COMPLETION_DECODED_VALUE=''

_base_basectl_completion_project_cache_ttl() {
    local ttl="${BASE_COMPLETION_PROJECT_CACHE_TTL:-5}"

    case "$ttl" in
        ''|*[!0-9]*) ttl=5 ;;
    esac
    printf '%s\n' "$ttl"
}

_base_basectl_completion_now() {
    printf '%s\n' "${SECONDS:-0}"
}

_base_basectl_completion_validate_utf8_hex() {
    local encoded="$1"
    local pair
    integer byte continuation continuation_count continuation_max continuation_min first
    integer index=0 length=${#encoded}

    while ((index < length)); do
        pair="${encoded:$index:2}"
        byte=$((16#$pair))
        ((index += 2))
        if ((byte <= 0x7f)); then
            continue
        elif ((byte >= 0xc2 && byte <= 0xdf)); then
            continuation_count=1
            continuation_min=0x80
            continuation_max=0xbf
        elif ((byte >= 0xe0 && byte <= 0xef)); then
            continuation_count=2
            if ((byte == 0xe0)); then
                continuation_min=0xa0
                continuation_max=0xbf
            elif ((byte == 0xed)); then
                continuation_min=0x80
                continuation_max=0x9f
            else
                continuation_min=0x80
                continuation_max=0xbf
            fi
        elif ((byte >= 0xf0 && byte <= 0xf4)); then
            continuation_count=3
            if ((byte == 0xf0)); then
                continuation_min=0x90
                continuation_max=0xbf
            elif ((byte == 0xf4)); then
                continuation_min=0x80
                continuation_max=0x8f
            else
                continuation_min=0x80
                continuation_max=0xbf
            fi
        else
            return 1
        fi

        ((index + continuation_count * 2 <= length)) || return 1
        pair="${encoded:$index:2}"
        first=$((16#$pair))
        ((first >= continuation_min && first <= continuation_max)) || return 1
        ((index += 2))
        for ((continuation = 1; continuation < continuation_count; continuation += 1)); do
            pair="${encoded:$index:2}"
            byte=$((16#$pair))
            ((byte >= 0x80 && byte <= 0xbf)) || return 1
            ((index += 2))
        done
    done
}

_base_basectl_completion_decode_hex() {
    local encoded="$1"
    local byte decoded='' pair
    integer index

    if (( ${#encoded} % 2 != 0 )) || [[ "$encoded" == *[^0-9a-f]* ]]; then
        return 1
    fi
    _base_basectl_completion_validate_utf8_hex "$encoded" || return 1

    for ((index = 0; index < ${#encoded}; index += 2)); do
        pair="${encoded:$index:2}"
        [[ "$pair" != 00 ]] || return 1
        printf -v byte '%b' "\\x$pair"
        decoded+="$byte"
    done
    _BASE_BASECTL_COMPLETION_DECODED_VALUE="$decoded"
}

_base_basectl_completion_project_names_from_protocol() {
    # Completion loads independently of the Bash runtime, so keep a narrow,
    # strict reader for the versioned project-list-entry schema here.
    local payload="$1"
    local count_text='' encoded line names='' project_name
    integer ended=0 in_record=0 line_number=0 max_record_count=1000000
    integer next_record=0 phase=0 record_count=0

    while IFS= read -r line || [[ -n "$line" ]]; do
        ((line_number += 1))
        case "$line_number" in
            1)
                [[ "$line" == BASE_COMMAND_PROTOCOL_V1 ]] || return 1
                continue
                ;;
            2)
                [[ "$line" == record_type=project-list-entry ]] || return 1
                continue
                ;;
            3)
                [[ "$line" == record_count=* ]] || return 1
                count_text="${line#record_count=}"
                case "$count_text" in
                    ''|*[!0-9]*|0?*) return 1 ;;
                esac
                ((${#count_text} <= ${#max_record_count})) || return 1
                record_count=$((10#$count_text))
                ((record_count <= max_record_count)) || return 1
                continue
                ;;
        esac

        ((ended == 0)) || return 1
        if ((in_record == 0)); then
            if [[ "$line" == "record=$next_record" && next_record -lt record_count ]]; then
                in_record=1
                phase=1
                continue
            fi
            if [[ "$line" == end_protocol= && next_record -eq record_count ]]; then
                ended=1
                continue
            fi
            return 1
        fi

        case "$phase" in
            1)
                [[ "$line" == field.project_name:string=* ]] || return 1
                encoded="${line#field.project_name:string=}"
                _base_basectl_completion_decode_hex "$encoded" || return 1
                project_name="$_BASE_BASECTL_COMPLETION_DECODED_VALUE"
                phase=2
                ;;
            2)
                [[ "$line" == field.project_root:string=* ]] || return 1
                encoded="${line#field.project_root:string=}"
                _base_basectl_completion_decode_hex "$encoded" || return 1
                phase=3
                ;;
            3)
                [[ "$line" == "end_record=$next_record" ]] || return 1
                [[ -z "$names" ]] || names+=$'\n'
                names+="$project_name"
                ((next_record += 1))
                in_record=0
                phase=0
                ;;
            *)
                return 1
                ;;
        esac
    done <<<"$payload"

    ((line_number >= 3 && in_record == 0 && ended == 1)) || return 1
    print -r -- "$names"
}

_base_basectl_completion_manifest_names_from_protocol() {
    local payload="$1" record_type="$2"
    local candidate_field count_text='' encoded field kind line names='' value=''
    local -a fields kinds
    integer ended=0 in_record=0 line_number=0 max_record_count=1000000
    integer next_record=0 phase=1 record_count=0

    case "$record_type" in
        named-command)
            candidate_field=command_name
            fields=(project_name project_root manifest_path command_name command runner)
            kinds=(string string string string string nullable-string)
            ;;
        build-target)
            candidate_field=target_name
            fields=(project_name project_root manifest_path project_venv_dir uses_uv_manager manifest_command_trust_required target_name working_dir command description runner mise_config_path)
            kinds=(string string string string boolean boolean string string string nullable-string nullable-string nullable-string)
            ;;
        *) return 1 ;;
    esac

    while IFS= read -r line || [[ -n "$line" ]]; do
        ((line_number += 1))
        case "$line_number" in
            1)
                [[ "$line" == BASE_COMMAND_PROTOCOL_V1 ]] || return 1
                continue
                ;;
            2)
                [[ "$line" == "record_type=$record_type" ]] || return 1
                continue
                ;;
            3)
                [[ "$line" == record_count=* ]] || return 1
                count_text="${line#record_count=}"
                case "$count_text" in
                    ''|*[!0-9]*|0?*) return 1 ;;
                esac
                ((${#count_text} <= ${#max_record_count})) || return 1
                record_count=$((10#$count_text))
                ((record_count <= max_record_count)) || return 1
                continue
                ;;
        esac

        ((ended == 0)) || return 1
        if ((in_record == 0)); then
            if [[ "$line" == "record=$next_record" && next_record -lt record_count ]]; then
                in_record=1
                phase=1
                value=''
                continue
            fi
            if [[ "$line" == end_protocol= && next_record -eq record_count ]]; then
                ended=1
                continue
            fi
            return 1
        fi

        if ((phase <= ${#fields[@]})); then
            field="${fields[phase]}"
            kind="${kinds[phase]}"
            case "$kind" in
                string)
                    [[ "$line" == "field.${field}:string="* ]] || return 1
                    encoded="${line#*=}"
                    _base_basectl_completion_decode_hex "$encoded" || return 1
                    [[ "$field" != "$candidate_field" ]] || value="$_BASE_BASECTL_COMPLETION_DECODED_VALUE"
                    ;;
                nullable-string)
                    if [[ "$line" == "field.${field}:null=" ]]; then
                        :
                    elif [[ "$line" == "field.${field}:string="* ]]; then
                        encoded="${line#*=}"
                        _base_basectl_completion_decode_hex "$encoded" || return 1
                    else
                        return 1
                    fi
                    ;;
                boolean)
                    [[ "$line" == "field.${field}:boolean=true" || "$line" == "field.${field}:boolean=false" ]] || return 1
                    ;;
            esac
            ((phase += 1))
            continue
        fi

        [[ "$line" == "end_record=$next_record" ]] || return 1
        [[ -z "$names" ]] || names+=$'\n'
        names+="$value"
        ((next_record += 1))
        in_record=0
    done <<<"$payload"

    ((line_number >= 3 && in_record == 0 && ended == 1)) || return 1
    print -r -- "$names"
}

_base_basectl_completion_refresh_project_cache() {
    local names now ttl project_list
    local wrapper="${BASE_HOME:-}/bin/base-wrapper"

    if [[ ! -x "$wrapper" ]]; then
        _BASE_BASECTL_COMPLETION_PROJECT_NAMES=''
        _BASE_BASECTL_COMPLETION_PROJECT_NAMES_SET=1
        _BASE_BASECTL_COMPLETION_PROJECT_NAMES_EXPIRES_AT=0
        return 0
    fi

    ttl="$(_base_basectl_completion_project_cache_ttl)"
    now="$(_base_basectl_completion_now)"
    if ((ttl > 0)) &&
        ((_BASE_BASECTL_COMPLETION_PROJECT_NAMES_SET)) &&
        ((_BASE_BASECTL_COMPLETION_PROJECT_NAMES_EXPIRES_AT > now)); then
        return 0
    fi

    project_list="$("$wrapper" --project base base_projects list --dry-run --format command-protocol 2>/dev/null || true)"
    if ! names="$(_base_basectl_completion_project_names_from_protocol "$project_list")"; then
        names=''
    fi
    _BASE_BASECTL_COMPLETION_PROJECT_NAMES="$names"
    _BASE_BASECTL_COMPLETION_PROJECT_NAMES_SET=1
    if ((ttl > 0)); then
        _BASE_BASECTL_COMPLETION_PROJECT_NAMES_EXPIRES_AT=$((now + ttl))
    else
        _BASE_BASECTL_COMPLETION_PROJECT_NAMES_EXPIRES_AT=0
    fi
}

_base_basectl_completion_project_names() {
    _base_basectl_completion_refresh_project_cache || return 0
    printf '%s\n' "$_BASE_BASECTL_COMPLETION_PROJECT_NAMES"
}

_base_basectl_completion_describe_projects() {
    local -a project_names

    _base_basectl_completion_refresh_project_cache || return 0
    project_names=("${(@f)_BASE_BASECTL_COMPLETION_PROJECT_NAMES}")
    _describe -t projects 'Base project' project_names
}

_base_basectl_completion_is_registered_project() {
    local expected="$1" workspace="${2:-}" candidate names

    if [[ -n "$workspace" ]]; then
        names="$(_base_basectl_completion_lifecycle_project_names "$workspace")"
        for candidate in "${(@f)names}"; do
            [[ "$candidate" == "$expected" ]] && return 0
        done
        return 1
    fi
    _base_basectl_completion_refresh_project_cache || return 1
    for candidate in "${(@f)_BASE_BASECTL_COMPLETION_PROJECT_NAMES}"; do
        [[ "$candidate" == "$expected" ]] && return 0
    done
    return 1
}

_base_basectl_completion_lifecycle_project_names() {
    local workspace="${1:-}" output names wrapper="${BASE_HOME:-}/bin/base-wrapper"

    if [[ -z "$workspace" ]]; then
        _base_basectl_completion_project_names
        return 0
    fi
    [[ -x "$wrapper" ]] || return 0
    output="$("$wrapper" --project base base_projects list --workspace "$workspace" --dry-run --format command-protocol 2>/dev/null || true)"
    if names="$(_base_basectl_completion_project_names_from_protocol "$output")"; then
        print -r -- "$names"
    fi
}

_base_basectl_completion_lifecycle_context() {
    local expect='' word
    integer index

    typeset -g _BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT=''
    typeset -g _BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE=''
    typeset -gi _BASE_BASECTL_COMPLETION_LIFECYCLE_LIST=0
    typeset -gi _BASE_BASECTL_COMPLETION_LIFECYCLE_AFTER_SEPARATOR=0
    typeset -ga _BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS=()
    for ((index = 3; index < CURRENT; index += 1)); do
        word="${words[index]:-}"
        if [[ -n "$expect" ]]; then
            case "$expect" in
                project) _BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT="$word" ;;
                workspace) _BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE="$word" ;;
            esac
            expect=''
            continue
        fi
        case "$word" in
            --project) expect=project ;;
            --workspace) expect=workspace ;;
            --format) expect=format ;;
            --list) _BASE_BASECTL_COMPLETION_LIFECYCLE_LIST=1 ;;
            --)
                _BASE_BASECTL_COMPLETION_LIFECYCLE_AFTER_SEPARATOR=1
                break
                ;;
            -*) ;;
            *) _BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS+=("$word") ;;
        esac
    done
}

_base_basectl_completion_manifest_names() {
    local kind="$1" action record_type output names
    local wrapper="${BASE_HOME:-}/bin/base-wrapper"
    local first_operand="${_BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS[1]:-}"
    local -a command_args workspace_args

    [[ -x "$wrapper" ]] || return 0
    case "$kind" in
        run) action=run-commands; record_type=named-command ;;
        build) action=build-target-list; record_type=build-target ;;
        *) return 0 ;;
    esac
    command_args=("$action")
    if [[ -n "$_BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT" ]]; then
        command_args+=(--project "$_BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT")
    elif [[ -n "$first_operand" ]] && _base_basectl_completion_is_registered_project "$first_operand" "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE"; then
        command_args+=("$first_operand")
    elif [[ "$kind" == run && ${#_BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS[@]} -gt 0 ]]; then
        return 0
    fi
    [[ -z "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE" ]] || workspace_args=(--workspace "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE")

    output="$("$wrapper" --project base base_projects "${command_args[@]}" "${workspace_args[@]}" --dry-run --format command-protocol 2>/dev/null || true)"
    if names="$(_base_basectl_completion_manifest_names_from_protocol "$output" "$record_type")"; then
        print -r -- "$names"
    fi
}

_base_basectl_completion_describe_lifecycle() {
    local kind="$1" candidate
    local -a candidates project_names
    typeset -A seen

    _base_basectl_completion_lifecycle_context
    ((_BASE_BASECTL_COMPLETION_LIFECYCLE_AFTER_SEPARATOR == 0)) || return 0
    if ((_BASE_BASECTL_COMPLETION_LIFECYCLE_LIST)); then
        if [[ -z "$_BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT" && ${#_BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS[@]} -eq 0 ]]; then
            project_names=("${(@f)$(_base_basectl_completion_lifecycle_project_names "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE")}")
            ((${#project_names[@]})) && _describe -t projects 'Base project' project_names
        fi
        return 0
    fi
    if [[ -z "$_BASE_BASECTL_COMPLETION_LIFECYCLE_EXPLICIT_PROJECT" && ${#_BASE_BASECTL_COMPLETION_LIFECYCLE_OPERANDS[@]} -eq 0 ]]; then
        project_names=("${(@f)$(_base_basectl_completion_lifecycle_project_names "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE")}")
        for candidate in "${project_names[@]}"; do
            [[ -n "$candidate" ]] || continue
            candidates+=("$candidate")
            seen[$candidate]=1
        done
    fi
    for candidate in "${(@f)$(_base_basectl_completion_manifest_names "$kind")}"; do
        [[ -n "$candidate" && -z "${seen[$candidate]:-}" ]] || continue
        candidates+=("$candidate")
        seen[$candidate]=1
    done
    ((${#candidates[@]})) && _describe -t "${kind}-candidates" "Base project or $kind name" candidates
}

_base_basectl_completion_describe_lifecycle_projects() {
    local -a project_names

    _base_basectl_completion_lifecycle_context
    project_names=("${(@f)$(_base_basectl_completion_lifecycle_project_names "$_BASE_BASECTL_COMPLETION_LIFECYCLE_WORKSPACE")}")
    ((${#project_names[@]})) && _describe -t projects 'Base project' project_names
}

_base_basectl_completion() {
    local -a commands project_names
    local state

    commands=(
        'activate:Start an interactive Base runtime subshell for a project'
        'setup:Install and bootstrap the local Base CLI environment'
        'check:Verify the local Base CLI environment'
        'test:Run a project test command'
        'export-context:Export a project AI context bundle'
        'devcontainer:Preview or write a Dev Containers configuration'
        'devenv-report:Report Nix/devenv compatibility for a Base manifest'
        'build:Run project build targets'
        'demo:Run a project interactive demo'
        'run:Run a project command'
        'repo:Create, check, and configure repository baseline'
        'ci:Deprecated compatibility aliases for setup, check, and doctor'
        'release:Inspect release readiness, notes, and publishing'
        'prompt:Print repo-owned Markdown prompts'
        'docs:Open the Base documentation home page on GitHub'
        'clean:Remove old Base CLI runtime artifacts'
        'uninstall:Remove Base-managed local state and verify the removal'
        'logs:List and open recent Base CLI runtime logs'
        'history:List recent Base command history records'
        'config:Inspect Base machine-local user config'
        'trust:Manage manifest command trust approvals'
        'doctor:Diagnose the local Base environment'
        'gh:Manage GitHub issues, pull requests, branches, and hygiene'
        'onboard:Guide a user through first Base setup'
        'update-profile:Refresh Base-managed shell startup sections'
        'update:Update Base and rerun setup'
        'projects:List Base-managed projects'
        'workspace:Show workspace-level project status, checks, and diagnostics'
        'version:Show the installed Base version'
        'help:Show help text'
    )

    if ((CURRENT == 2)); then
        _describe -t commands 'basectl command' commands
        return
    fi

    case "${words[2]:-}" in
        activate)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly]:Base project:->projects' \
                '--no-cd[Preserve the caller current directory]' \
                '-v[Enable DEBUG logging]' \
                '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        projects)
            _arguments '2:projects command:(list)' \
                '--workspace[Workspace directory to scan]:path:_files' \
                '--format[Output format]:format:(text csv tsv yaml json)' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        trust)
            case "${words[3]:-}" in
                status)
                    _arguments '2:trust command:(status allow revoke)' \
                        '3::Base project:->projects' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                        '--format[Output format]:format:(text csv tsv yaml json)' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                allow)
                    _arguments '2:trust command:(status allow revoke)' \
                        '3:Base project:->projects' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                        '--manifest-sha256[Expected manifest SHA-256]:sha256:' \
                        '--test-requirements-sha256[Expected test-requirements SHA-256]:sha256:' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                revoke)
                    _arguments '2:trust command:(status allow revoke)' \
                        '3:Base project:->projects' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '2:trust command:(status allow revoke)'
                    ;;
            esac
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        workspace)
            case "${words[3]:-}" in
                check|doctor)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--format[Output format]:format:(text csv tsv yaml json)' \
                        '--verify-project-runtime[Allow execution of reviewed project runtimes and tool configuration]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                status|onboarding|agent-brief)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--format[Output format]:format:(text csv tsv yaml json)' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                clone)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to scan]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--include-optional[Include optional manifest repositories when cloning]' \
                        '--dry-run[Show planned workspace clone work without writing]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                pull)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--source[Canonical workspace manifest source]:url-or-path:' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--dry-run[Show planned workspace pull work without writing]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                update)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to update]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--repos[Comma-separated manifest repository names]:repository-names:' \
                        '--dry-run[Show the ordered workspace update plan without writing]' \
                        '--format[Output format]:format:(text json)' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                init)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '3:workspace source:' \
                        '--owner[GitHub owner for short workspace repository names]:owner:' \
                        '--path[Workspace configuration repository checkout path]:path:_files' \
                        '--workspace[Workspace directory for member repositories]:path:_files' \
                        '--manifest[Workspace manifest path or name]:path:_files' \
                        '--include-optional[Include optional manifest repositories when cloning]' \
                        '--dry-run[Show planned workspace initialization without writing]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                configure)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to configure]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--dry-run[Show planned workspace configuration without applying repo changes]' \
                        '--apply[Apply planned workspace configuration changes]' \
                        '--yes[Skip confirmation; requires --apply]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                setup)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to prepare]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--dry-run[Show the ordered workspace setup plan without writing]' \
                        '--yes[Apply setup changes that require confirmation]' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                test)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)' \
                        '--workspace[Workspace directory to test]:path:_files' \
                        '--manifest[Local workspace manifest]:path:_files' \
                        '--projects[Comma-separated workspace project names]:project-names:' \
                        '--fail-fast[Stop after the first project failure]' \
                        '--format[Output format]:format:(text json)' \
                        '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '2:workspace command:(status check doctor onboarding agent-brief clone pull update init configure setup test)'
                    ;;
            esac
            ;;
        setup)
            _arguments '--ci[Run setup with CI-safe defaults]' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--format[Output format for --ci]:format:(text json)' \
                '--profile[Install prerequisite profiles]:profile:(dev sre ai linux-lab dev,sre dev,ai dev,linux-lab sre,ai sre,linux-lab ai,linux-lab dev,sre,ai dev,sre,linux-lab dev,ai,linux-lab sre,ai,linux-lab dev,sre,ai,linux-lab)' \
                '--dry-run[Log without making changes]' \
                '--manifest[Use a specific manifest]:path:_files' \
                '--notify[Force a setup completion notification]' \
                '--no-notify[Disable setup completion notification]' \
                '--recreate-venv[Recreate the Base venv]' \
                '--upgrade-pip[Upgrade pip in the selected virtual environment]' \
                '--yes[Apply setup changes that require explicit confirmation]' \
                '--allow-project-ide-mutations[Approve project-originated IDE app, extension, and user-setting mutations]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        check)
            _arguments '--ci[Run checks with CI-safe defaults]' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--profile[Include prerequisite profiles]:profile:(dev sre ai linux-lab dev,sre dev,ai dev,linux-lab sre,ai sre,linux-lab ai,linux-lab dev,sre,ai dev,sre,linux-lab dev,ai,linux-lab sre,ai,linux-lab dev,sre,ai,linux-lab)' \
                '--format[Output format]:format:(text json)' \
                '--manifest[Use a specific manifest]:path:_files' \
                '--verify-project-runtime[Allow execution of reviewed project runtimes and tool configuration]' \
                '--remote-network[Opt in to bounded project Git origin reachability checks]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        test)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly]:Base project:->projects' \
                '--dry-run[Print the resolved test command without running it]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        export-context)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--format[Export format]:format:(markdown zip)' \
                '--output[Output path]:path:_files' \
                '--print[Print the Markdown export to stdout]' \
                '--list-files[List files in export order]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        devcontainer)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--format[Output format]:format:(text json)' \
                '--write[Write .devcontainer/devcontainer.json]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        devenv-report)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--format[Output format]:format:(text json)' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        build)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly]:Base project:->projects' \
                '--dry-run[Print resolved build commands without running them]' \
                '--list[List build targets]' \
                '--format[List output format]:format:(text csv tsv yaml json)' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Project or build target:->build_values' '*:Build target:->build_values'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_lifecycle_projects
            elif [[ "$state" == build_values ]]; then
                _base_basectl_completion_describe_lifecycle build
            fi
            ;;
        demo)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly]:Base project:->projects' \
                '--dry-run[Print the resolved demo script without running it]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        run)
            _arguments '--workspace[Workspace directory to scan]:path:_files' \
                '--project[Select a project explicitly]:Base project:->projects' \
                '--dry-run[Print the resolved command without running it]' \
                '--list[List runnable project commands]' \
                '--format[List output format]:format:(text csv tsv yaml json)' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Project or command:->run_values' '3:Project command:->run_values'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_lifecycle_projects
            elif [[ "$state" == run_values ]]; then
                _base_basectl_completion_describe_lifecycle run
            fi
            ;;
        prompt)
            case "${words[3]:-}" in
                list)
                    _arguments '2:prompt:(list product-self-review)' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '2:prompt:(list product-self-review)' \
                        '--output[Write rendered prompt Markdown to this path]:path:_files' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
            esac
            ;;
        docs)
            _arguments '--show-url[Print the documentation URL without opening a browser]' \
                '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        repo)
            case "${words[3]:-}" in
                init)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:repository name:' \
                        '--path[Target path]:path:_files' \
                        '--repo[GitHub repository]:repo:' \
                        '--issue[Issue number for pull request]:number:' \
                        '--category[Issue category for pull request dry-run]:category:(bug enhancement documentation ci security)' \
                        '--pr[Commit the generated baseline on a branch and open a pull request]' \
                        '--agent-ready[Also seed repo-local agent guidance files]' \
                        '--release[Seed the generic release contract and process documentation]' \
                        '--language[Add project language metadata; may be repeated]:csv:' \
                        '--description[Repository description]:description:' \
                        '--license[Repository license]:SPDX:(Apache-2.0)' \
                        '--private[Create a private GitHub repository when needed]' \
                        '--public[Create a public GitHub repository when needed]' \
                        '--no-configure[Skip GitHub configuration]' \
                        '--no-protect-default-branch[Skip Base-managed default branch protection]' \
                        '--project[GitHub Project title]:title:' \
                        '--project-owner[GitHub Project owner]:owner:' \
                        '--project-schema[Project metadata schema]:schema:(base-project)' \
                        '--initiative-option[Initiative option to seed]:name:' \
                        '--copy-project-fields-from[Copy missing Project item field values from another Project]:title:' \
                        '--no-project[Skip GitHub Project metadata configuration]' \
                        '--dry-run[Print planned changes]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                clone)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:repository name or owner/name:' \
                        '--owner[GitHub owner for short repository names]:owner:' \
                        '--path[Clone destination]:path:_files' \
                        '--dry-run[Print planned clone without modifying the filesystem]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                check)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:path:_files' \
                        '--agent-guidance[Include optional agent guidance files]' \
                        '--agent-ready[Include the agent-ready repo guidance contract]' \
                        '--release[Include the release contract and process document]' \
                        '--format[Output format]:format:(text json)' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                configure)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:path:_files' \
                        '--repo[GitHub repository]:repo:' \
                        '--no-protect-default-branch[Skip Base-managed default branch protection]' \
                        '--project[GitHub Project title]:title:' \
                        '--project-owner[GitHub Project owner]:owner:' \
                        '--project-schema[Project metadata schema]:schema:(base-project)' \
                        '--initiative-option[Initiative option to seed]:name:' \
                        '--copy-project-fields-from[Copy missing Project item field values from another Project]:title:' \
                        '--replace-project[Replace a nonstandard existing Project from base-project-template]' \
                        '--no-project[Skip GitHub Project metadata configuration]' \
                        '--release[Seed the generic release contract and process documentation]' \
                        '--dry-run[Print planned changes]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                agent-guidance)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:path:_files' \
                        '--repo[GitHub repository for pull request]:repo:' \
                        '--issue[Issue number for pull request]:number:' \
                        '--category[Issue category for pull request dry-run]:category:(bug enhancement documentation ci security)' \
                        '--repo-name[Repository name for generated guidance]:name:' \
                        '--default-branch[Default branch for generated guidance]:branch:' \
                        '--validation-command[Validation command for generated guidance]:command:' \
                        '--pr[Commit generated guidance files and open a draft pull request]' \
                        '--dry-run[Print planned changes]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                installer-template)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)' \
                        '3:path:_files' \
                        '--print[Print the maintained template to stdout instead of writing a file]' \
                        '--stdout[Alias for --print]' \
                        '--repo[GitHub repository for pull request]:repo:' \
                        '--issue[Issue number for pull request]:number:' \
                        '--category[Issue category for pull request dry-run]:category:(bug enhancement documentation ci security)' \
                        '--pr[Commit generated installer template and open a draft pull request]' \
                        '--dry-run[Print planned changes]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '2:repo command:(init clone check configure agent-guidance installer-template)'
                    ;;
            esac
            ;;
        ci)
            case "${words[3]:-}" in
                setup)
                    _arguments '3:ci command:(setup check doctor)' \
                        '--ci[Run setup with CI-safe defaults]' \
                        '--format[Output format]:format:(text json)' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--dry-run[Preview changes without applying them]' \
                        '--yes[Accept mutating setup actions]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                check)
                    _arguments '3:ci command:(setup check doctor)' \
                        '--ci[Run check with CI-safe defaults]' \
                        '--format[Output format]:format:(text json)' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--verify-project-runtime[Allow execution of reviewed project runtimes and tool configuration]' \
                        '--remote-network[Opt in to bounded project Git origin reachability diagnostics]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                doctor)
                    _arguments '3:ci command:(setup check doctor)' \
                        '--ci[Run doctor with CI-safe defaults]' \
                        '--format[Output format]:format:(text json)' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--verify-project-runtime[Allow execution of reviewed project runtimes and tool configuration]' \
                        '--remote-network[Opt in to bounded project Git origin reachability diagnostics]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '3:ci command:(setup check doctor)'
                    ;;
            esac
            ;;
        release)
            case "${words[3]:-}" in
                check)
                    _arguments '2:release command:(check plan notes publish)' \
                        '--version[Release version]:version:' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--bom[Validate an ecosystem release BOM]:path:_files' \
                        '--format[Output format]:format:(text csv tsv yaml json)' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                plan|notes)
                    _arguments '2:release command:(check plan notes publish)' \
                        '--version[Release version]:version:' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                publish)
                    _arguments '2:release command:(check plan notes publish)' \
                        '--version[Release version]:version:' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--bom[Validate an ecosystem release BOM]:path:_files' \
                        '--dry-run[Print publish actions without creating tags or releases]' \
                        '--yes[Publish without an interactive confirmation prompt]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                *)
                    _arguments '2:release command:(check plan notes publish)'
                    ;;
            esac
            ;;
        clean)
            _arguments '--older-than[Artifact age]:age:' \
                '--keep-last[Keep newest completed run bundles per owner namespace]:count:' \
                '--dry-run[Explicitly preview cleanup without deleting artifacts]' \
                '--yes[Delete matched artifacts after reviewing the preview]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        uninstall)
            _arguments '--all[Remove all Base-managed local state and workspace settings]' \
                '--project[Explicitly select a project, including one named help]:project:->projects' \
                '--workspace[Workspace directory used to resolve a project name]:path:_files' \
                '--dry-run[Preview removal without changing files]' \
                '--yes[Apply removal after reviewing the preview]' \
                '--verify[Verify that selected Base-managed state is absent]' \
                '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        logs)
            if [[ "${words[3]:-}" == last-failed ]]; then
                _arguments '2:logs command:(last-failed)' \
                    '--command[Select latest failure by command]:command:' \
                    '--lines[Maximum log-tail lines]:count:' \
                    '--format[Output format]:format:(text csv tsv yaml json)' \
                    '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            else
                _arguments '2:logs command:(last-failed)' \
                    '--command[Filter by command list]:command:' \
                    '--limit[Number of entries]:count:' \
                    '--latest[Print newest matching log path]' \
                    '--tail[Tail and follow most recent log]' \
                    '--open[Open most recent log]' \
                    '--lines[Lines to show before following]:count:' \
                    '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            fi
            ;;
        history)
            if (( ${words[(I)--report]} )); then
                _arguments '--project[Filter by Base project]:project:' \
                    '--command[Filter by command]:command:' \
                    '--status[Filter by status]:status:(ok warn error)' \
                    '--limit[Number of records]:count:' \
                    '--format[Output format]:format:(markdown json)' \
                    '--report[Print a privacy-conscious Markdown or JSON activity report]' \
                    '--oldest-first[Show the selected history window from oldest to newest]' \
                    '--last[Show records from the most recent duration]:duration:' \
                    '--since[Include records at or after a timestamp]:time:' \
                    '--until[Exclude records at or after a timestamp]:time:' \
                    '--local-time[Render text and Markdown timestamps in local time; defaults to UTC]' \
                    '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            else
                _arguments '--project[Filter by Base project]:project:' \
                    '--command[Filter by command]:command:' \
                    '--status[Filter by status]:status:(ok warn error)' \
                    '--limit[Number of records]:count:' \
                    '--format[Output format]:format:(text csv tsv yaml json)' \
                    '--report[Print a privacy-conscious Markdown or JSON activity report]' \
                    '--oldest-first[Show the selected history window from oldest to newest]' \
                    '--last[Show records from the most recent duration]:duration:' \
                    '--since[Include records at or after a timestamp]:time:' \
                    '--until[Exclude records at or after a timestamp]:time:' \
                    '--local-time[Render text and Markdown timestamps in local time; defaults to UTC]' \
                    '-v[Enable DEBUG logging]' '(-h --help)'{-h,--help}'[Show help text]'
            fi
            ;;
        config)
            _arguments '2:config command:(path show doctor)' \
                '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        doctor)
            case "${words[3]:-}" in
                explain)
                    _arguments '--format[Output format]:format:(text json)' \
                        '(-h --help)'{-h,--help}'[Show help text]' \
                        '3:finding id:'
                    ;;
                *)
                    _arguments '--ci[Run diagnostics with CI-safe defaults]' \
                        '--profile[Include prerequisite profiles]:profile:(dev sre ai linux-lab dev,sre dev,ai dev,linux-lab sre,ai sre,linux-lab ai,linux-lab dev,sre,ai dev,sre,linux-lab dev,ai,linux-lab sre,ai,linux-lab dev,sre,ai,linux-lab)' \
                        '--format[Output format]:format:(text json)' \
                        '--manifest[Use a specific manifest]:path:_files' \
                        '--verify-project-runtime[Allow execution of reviewed project runtimes and tool configuration]' \
                        '--remote-network[Opt in to bounded project Git origin reachability diagnostics]' \
                        '--no-color[Disable doctor status colors and symbols in text output]' \
                        '-v[Enable DEBUG logging]' \
                        '(-h --help)'{-h,--help}'[Show help text]' \
                        '2:doctor command or project:->doctor_targets'
                    if [[ "$state" == doctor_targets ]]; then
                        _alternative \
                            'commands:doctor command:(explain)' \
                            'projects:Base project:_base_basectl_completion_describe_projects'
                    fi
                    ;;
            esac
            ;;
        gh)
            case "${words[3]:-}" in
                delegation)
                    _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                        '3:delegation operation:(format ready pr_merge)' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                watch)
                    _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                        '--repo[Repository]:owner/name:' '--run[Actions run ID]:id:' '--sha[Expected SHA]:sha:' \
                        '--job[Exact job name]:name:' '--release[Release deadline]' '--timeout[Minutes]:minutes:' \
                        '--retries[Retry ceiling]:count:(0 1)' '--authorized-retry-job[Authorized job]:id:' \
                        '--resume[Require history]' '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                auth)
                    case "${words[4]:-}" in
                        status)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:auth command:(status refresh)' \
                                '--hostname[GitHub host]:host:' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        refresh)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:auth command:(status refresh)' \
                                '--hostname[GitHub host]:host:' \
                                '--scope[Additional OAuth scope]:scope:' \
                                '--scopes[Comma-separated OAuth scopes]:scopes:' \
                                '--clipboard[Copy the one-time OAuth device code]' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        *)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:auth command:(status refresh)' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                    esac
                    ;;
                issue)
                    case "${words[4]:-}" in
                        list)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:issue command:(list create start readiness)' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        create)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:issue command:(list create start readiness)' \
                                '--category[Issue category]:category:(bug enhancement documentation ci security)' \
                                '--title[Issue title]:title:' \
                                '--body[Issue body]:body:' \
                                '--repo[GitHub repository]:repo:' \
                                '--assignee[Issue assignee]:login:' \
                                '--no-assignee[Do not assign the issue]' \
                                '--project[GitHub Project title]:title:' \
                                '--project-owner[GitHub Project owner]:owner:' \
                                '--size[Project size option]:size:(T S M L)' \
                                '--no-project[Skip Project metadata updates]' \
                                '--allow-cross-repo[Allow updating a Project not linked to the issue repository]' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        start)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:issue command:(list create start readiness)' \
                                '4:issue number:' \
                                '--category[Issue category]:category:(bug enhancement documentation ci security)' \
                                '--title[Issue title]:title:' \
                                '(-R --repo)'{-R,--repo}'[Repository containing the issue]:repo:' \
                                '--project[GitHub Project title]:title:' \
                                '--project-owner[GitHub Project owner]:owner:' \
                                '--no-project[Skip the Project status transition outside basefoundry/base]' \
                                '--allow-cross-repo[Allow updating a Project not linked to the issue repository]' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        readiness)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:issue command:(list create start readiness)' \
                                '4:issue number:' \
                                '--repo[GitHub repository]:repo:' \
                                '--project-owner[GitHub Project owner]:owner:' \
                                '--project-number[GitHub Project number]:number:' \
                                '--mode[Base readiness check]:mode:(before-review before-start)' \
                                '--format[Output format]:format:(text json)' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        *)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:issue command:(list create start readiness)' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                    esac
                    ;;
                pr)
                    if [[ "${words[4]:-}" == preflight ]]; then
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:pr command:(create preflight status checks ready merge protected-paths review-evidence)' \
                            '(-R --repo)'{-R,--repo}'[Target repository]:repository:' \
                            '(-H --head)'{-H,--head}'[Current branch]:branch:' \
                            '--format[Output format]:format:(text json)' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    elif [[ "${words[4]:-}" == review-evidence ]]; then
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:pr command:(create preflight status checks ready merge protected-paths review-evidence)' \
                            '--trusted-record[Confirm verified review evidence on stdin]' \
                            '--format[Output format]:format:(text json)' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    elif [[ "${words[4]:-}" == create ]]; then
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:pr command:(create preflight status checks ready merge protected-paths review-evidence)' \
                            '--no-fixes[Do not add an issue-closing line derived from the branch]' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    else
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:pr command:(create preflight status checks ready merge protected-paths review-evidence)' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    fi
                    ;;
                branch)
                    if [[ "${words[4]:-}" == stale ]]; then
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:branch command:(stale prune)' \
                            '--days[Stale threshold in days]:days:' \
                            '--format[Output format]:format:(text json)' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    elif [[ "${words[4]:-}" == prune ]]; then
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:branch command:(stale prune)' \
                            '--dry-run[Show planned deletions]' \
                            '--yes[Apply branch pruning]' \
                            '--remote[Prune stale remote tracking refs]' \
                            '--pr[Limit cleanup to one verified PR]:number:' \
                            '--closed-unmerged[Include branches tied to closed, unmerged PRs]' \
                            '(-h --help)'{-h,--help}'[Show help text]'
                    else
                        _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                            '3:branch command:(stale prune)'
                    fi
                    ;;
                worktree)
                    _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                        '3:worktree command:(prune)' \
                        '--dry-run[Show planned removals]' \
                        '--yes[Apply worktree pruning]' \
                        '--pr[Limit cleanup to one verified PR]:number:' \
                        '--closed-unmerged[Include worktrees tied to closed, unmerged PRs]' \
                        '(-h --help)'{-h,--help}'[Show help text]'
                    ;;
                review)
                    case "${words[4]:-}" in
                        fetch)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:review command:(fetch prune)' \
                                '4:pull request number:' \
                                '--name[Review name]:slug:' \
                                '--repo[GitHub repository]:repo:' \
                                '--root[Review worktree root]:path:_files' \
                                '--refresh[Replace an existing clean review checkout]' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        prune)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:review command:(fetch prune)' \
                                '--dry-run[Show planned removals]' \
                                '--yes[Apply review pruning]' \
                                '--closed-unmerged[Include clean worktrees tied to closed, unmerged PRs]' \
                                '--pr[Restrict pruning to one pull request]:number:' \
                                '--root[Review worktree root]:path:_files' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        *)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:review command:(fetch prune)'
                            ;;
                    esac
                    ;;
                project)
                    case "${words[4]:-}" in
                        views)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:project command:(doctor views configure issue)' \
                                '--project[GitHub Project title]:title:' \
                                '--owner[GitHub Project owner]:owner:' \
                                '--config[Project intake config]:path:_files' \
                                '--write[Apply the standard view spec]' \
                                '--recreate[Recreate deferred grouping and sort drift]' \
                                '--journal[Append-only recreation journal]:path:_files' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        doctor)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:project command:(doctor views configure issue)' \
                                '--project[GitHub Project title]:title:' \
                                '--owner[GitHub Project owner]:owner:' \
                                '--schema[Project metadata schema]:schema:(base-project)' \
                                '--config[Project intake config]:path:_files' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        configure)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:project command:(doctor views configure issue)' \
                                '--project[GitHub Project title]:title:' \
                                '--owner[GitHub Project owner]:owner:' \
                                '--schema[Project metadata schema]:schema:(base-project)' \
                                '--config[Project intake config]:path:_files' \
                                '--copy-fields-from[Copy missing field values from another Project]:title:' \
                                '--initiative-option[Initiative option to seed]:name:' \
                                '--repo[GitHub repository]:repo:' \
                                '--replace-project[Replace a nonstandard existing Project from base-project-template]' \
                                '--dry-run[Print planned changes]' \
                                '(-h --help)'{-h,--help}'[Show help text]'
                            ;;
                        issue)
                            if [[ "${words[5]:-}" == copy-fields ]]; then
                                _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                    '3:project command:(doctor views configure issue)' \
                                    '4:issue command:(set-fields copy-fields)' \
                                    '--project[GitHub Project title]:title:' \
                                    '--owner[GitHub Project owner]:owner:' \
                                    '--direction[Copy direction]:direction:(project-to-issue issue-to-project)' \
                                    '--write[Apply changes after exporting the before-state]' \
                                    '--export[Before-state export path]:path:_files' \
                                    '(-h --help)'{-h,--help}'[Show help text]'
                            else
                                _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                    '3:project command:(doctor views configure issue)' \
                                    '4:issue command:(set-fields copy-fields)' \
                                    '5:issue number:' \
                                    '--repo[GitHub repository]:repo:' \
                                    '--project[GitHub Project title]:title:' \
                                    '--owner[GitHub Project owner]:owner:' \
                                    '--config[Project intake config]:path:_files' \
                                    '--no-defaults[Write only explicit fields without filling configured defaults]' \
                                    '--allow-cross-repo[Allow updating a Project not linked to the issue repository]' \
                                    '--status[Status option]:status:' \
                                    '--priority[Priority option]:priority:' \
                                    '--area[Area option]:area:' \
                                    '--initiative[Initiative option]:initiative:' \
                                    '--size[Size option]:size:' \
                                    '--effort[Effort issue-field value]:effort:' \
                                    '--risk-tier[Risk tier issue-field value]:risk tier:' \
                                    '--start-date[Start date issue-field value]:date (YYYY-MM-DD):' \
                                    '--target-date[Target date issue-field value]:date (YYYY-MM-DD):' \
                                    '--dry-run[Print planned changes]' \
                                    '(-h --help)'{-h,--help}'[Show help text]'
                            fi
                            ;;
                        *)
                            _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)' \
                                '3:project command:(doctor views configure issue)'
                            ;;
                    esac
                    ;;
                *)
                    _arguments '2:gh area:(auth issue pr branch worktree project review watch delegation)'
                    ;;
            esac
            ;;
        onboard)
            _arguments '--profile[Include prerequisite profiles]:profile:(dev sre ai linux-lab dev,sre dev,ai dev,linux-lab sre,ai sre,linux-lab ai,linux-lab dev,sre,ai dev,sre,linux-lab dev,ai,linux-lab sre,ai,linux-lab dev,sre,ai,linux-lab)' \
                '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--dry-run[Explain planned onboarding steps without making changes]' \
                '--yes[Accept default answers for setup and shell profile prompts]' \
                '--allow-project-ide-mutations[Approve project-originated IDE app, extension, and user-setting mutations]' \
                '--no-profile[Skip shell profile updates]' \
                '-v[Enable DEBUG logging]' \
                '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        update-profile)
            _arguments '--defaults[Enable shell defaults]' '--no-defaults[Disable shell defaults]' \
                '--remove[Remove Base-managed shell startup sections]' \
                '--dry-run[Log without changing files]' '-v[Enable DEBUG logging]' \
                '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        update)
            _arguments '--project[Select a project explicitly, including one named help]:Base project:->projects' \
                '--release[Upgrade to a later stable release tag]:tag:' \
                '--dry-run[Log without pulling or running setup]' '-v[Enable DEBUG logging]' \
                '(-h --help)'{-h,--help}'[Show help text]' \
                '2:Base project:->projects'
            if [[ "$state" == projects ]]; then
                _base_basectl_completion_describe_projects
            fi
            ;;
        version)
            _arguments '--all[Show all component identities]' '--json[Emit JSON; requires --all]' '(-h --help)'{-h,--help}'[Show help text]'
            ;;
        help)
            local -a help_words
            local help_current="$CURRENT"

            help_words=("${words[@]}")
            words=("$help_words[1]" "${help_words[@]:2}")
            CURRENT=$((help_current - 1))
            _base_basectl_completion
            words=("${help_words[@]}")
            CURRENT="$help_current"
            ;;
    esac
}

if ! whence -w compdef >/dev/null 2>&1; then
    autoload -Uz compinit
    compinit -i
fi

compdef _base_basectl_completion basectl

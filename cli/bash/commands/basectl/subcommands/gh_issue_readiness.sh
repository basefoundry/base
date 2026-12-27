#!/usr/bin/env bash

[[ -n "${_base_gh_issue_readiness_sourced:-}" ]] && return 0
_base_gh_issue_readiness_sourced=1
readonly _base_gh_issue_readiness_sourced

import_base_lib arg/lib_arg.sh

base_gh_issue_readiness_required_sections() {
    printf '%s\n' \
        "Goal" \
        "Background" \
        "Scope" \
        "Acceptance Criteria" \
        "Validation" \
        "Non-Goals" \
        "Project Fields" \
        "Agent Assignment"
}

base_gh_issue_readiness_required_project_fields() {
    printf '%s\n' Status Priority Size Area Initiative
}

base_gh_issue_readiness_has_section() {
    local section="$1"

    awk -v section="$section" '
        /^##[[:space:]]+/ {
            heading = $0
            sub(/^##[[:space:]]+/, "", heading)
            sub(/[[:space:]]+$/, "", heading)
            in_section = (heading == section)
            next
        }
        in_section && $0 !~ /^[[:space:]]*$/ {
            found = 1
        }
        END {
            exit(found ? 0 : 1)
        }
    '
}

base_gh_lines_to_csv() {
    local line
    local values=()

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -n "$line" ]] && values+=("$line")
    done

    if ((${#values[@]})); then
        base_gh_join_csv "${values[@]}"
    else
        printf 'none\n'
    fi
}

base_gh_issue_readiness_project_api_prefix() {
    local project_owner="$1" owner_type

    owner_type="$(base_cli_gh_run api "users/$project_owner" --jq .type)" || return $?
    case "$owner_type" in
        Organization)
            printf 'orgs/%s\n' "$project_owner"
            ;;
        User)
            printf 'users/%s\n' "$project_owner"
            ;;
        *)
            base_gh_error "Unsupported GitHub Project owner type '$owner_type'."
            return 1
            ;;
    esac
}

base_gh_issue_readiness_project_row() {
    local issue="$1" repo="$2" project_owner="$3" project_number="$4" field_source="${5:-}"
    local api_prefix fields_json field_ids_csv items_json priority_field="Priority" size_field="Size"

    api_prefix="$(base_gh_issue_readiness_project_api_prefix "$project_owner")" || return $?
    fields_json="$(base_cli_gh_run api --method GET \
        "$api_prefix/projectsV2/$project_number/fields" -f per_page=100)" || return $?
    fields_json="$(jq '[.[] | select(has("issue_field_id") | not)]' <<<"$fields_json")" || return $?
    if [[ "$field_source" != "issue_fields" ]]; then
        jq -e '.[] | select(.name == "Priority")' <<<"$fields_json" >/dev/null ||
            priority_field="Legacy priority"
        jq -e '.[] | select(.name == "Size")' <<<"$fields_json" >/dev/null ||
            size_field="Legacy size"
    fi
    field_ids_csv="$(jq -r --arg source "$field_source" '
        [ .[]
          | select(.name == "Status" or .name == "Area" or .name == "Initiative" or
              .name == "Priority" or .name == "Size" or .name == "Legacy priority" or .name == "Legacy size")
          | .id
        ] | join(",")
    ' <<<"$fields_json")" || return $?

    local field_args=(-f per_page=100)
    [[ -z "$field_ids_csv" ]] || field_args+=(-f "fields=$field_ids_csv")
    items_json="$(base_cli_gh_run api --method GET --paginate --slurp \
        "$api_prefix/projectsV2/$project_number/items" "${field_args[@]}")" || return $?
    jq -r --argjson issue "$issue" --arg repo "$repo" \
        --arg priority_field "$priority_field" --arg size_field "$size_field" --argjson fields "$fields_json" '
        def field_value($name):
            ([$fields[] | select(.name == $name) | .id | tostring][0] // "") as $id |
            [ (.fields // [])[]
              | select((.id | tostring) == $id)
              | (.value.name.raw // .value.raw // .value // "")
            ][0]
            | if type == "string" then . else "" end;

        [ .[][]
          | select((.content.number == $issue) and (.content.repository.full_name == $repo))
        ][0]
        | if . == null then
            empty
          else
            [field_value("Status"), field_value($priority_field), field_value($size_field),
             field_value("Area"), field_value("Initiative"), "", ""]
            | join("\u001f")
          end
    ' <<<"$items_json"
}

base_gh_issue_readiness_field_source_for_repo() {
    local repository="$1" repository_root current_repository="" config_path=""
    local content status defaults default_key default_value field_source=""

    repository_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    if [[ -n "$repository_root" ]]; then
        base_gh_infer_repo_from_origin "$repository_root" current_repository || current_repository=""
    fi
    if [[ "$repository" == "$current_repository" ]]; then
        config_path="$(base_gh_project_config_path || true)"
        if [[ -n "$config_path" ]]; then
            base_gh_issue_default_from_config "$config_path" field_source || true
            return 0
        fi
    fi

    if content="$(base_cli_gh_run api "repos/$repository/contents/.github/base-project.yml" \
        --jq '.content | @base64d' 2>&1)"; then
        :
    else
        status=$?
        if [[ "$content" == *"404"* ]]; then
            return 0
        fi
        printf '%s\n' "$content" >&2
        return "$status"
    fi

    config_path="$(mktemp "${TMPDIR:-/tmp}/base-project.XXXXXX")" || return 1
    if ! printf '%s\n' "$content" >"$config_path"; then
        rm -f "$config_path"
        return 1
    fi
    if defaults="$(base_gh_project_issue_defaults --config "$config_path" 2>&1)"; then
        while IFS=$'\t' read -r default_key default_value; do
            if [[ "$default_key" == "field_source" ]]; then
                field_source="$default_value"
                break
            fi
        done <<<"$defaults"
    else
        status=$?
        rm -f "$config_path"
        printf '%s\n' "$defaults" >&2
        return "$status"
    fi
    rm -f "$config_path"
    [[ -z "$field_source" ]] || printf '%s\n' "$field_source"
}

base_gh_issue_readiness_format_error() {
    local output_format="$1"
    local message="$2"

    if [[ "$output_format" == "json" ]]; then
        base_inspection_json_emit_error "gh issue readiness" usage_error "$message" '{}'
        return 2
    fi
    base_gh_usage_error base_gh_issue_usage "$message"
}

base_gh_issue_readiness_upstream_error() {
    local output_format="$1"
    local operation="$2"
    local status="$3"
    local details_json

    if [[ "$output_format" == "json" ]]; then
        printf -v details_json '{"operation":"%s"}' "$operation"
        base_inspection_json_emit_error \
            "gh issue readiness" upstream_error \
            "GitHub inspection failed during $operation." "$details_json"
    fi
    return "$status"
}

base_gh_issue_readiness_reset() {
    _BASE_GH_ISSUE_READINESS_MODE=""
    _BASE_GH_ISSUE_READINESS_ISSUE=""
    _BASE_GH_ISSUE_READINESS_REPOSITORY=""
    _BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT="text"
    _BASE_GH_ISSUE_READINESS_PROJECT_OWNER=""
    _BASE_GH_ISSUE_READINESS_PROJECT_NUMBER=""
    _BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED=0
    _BASE_GH_ISSUE_READINESS_EXIT_REQUESTED=0
    _BASE_GH_ISSUE_READINESS_BODY=""
    _BASE_GH_ISSUE_READINESS_LABELS_OUTPUT=""
    _BASE_GH_ISSUE_READINESS_ASSIGNEES_OUTPUT=""
    _BASE_GH_ISSUE_READINESS_LABELS_SUMMARY=""
    _BASE_GH_ISSUE_READINESS_ASSIGNEES_SUMMARY=""
    _BASE_GH_ISSUE_READINESS_PROJECT_ROW=""
    _BASE_GH_ISSUE_READINESS_PROJECT_STATUS=""
    _BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY=""
    _BASE_GH_ISSUE_READINESS_PROJECT_SIZE=""
    _BASE_GH_ISSUE_READINESS_PROJECT_AREA=""
    _BASE_GH_ISSUE_READINESS_PROJECT_INITIATIVE=""
    _BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_PRIORITY=""
    _BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_SIZE=""
    _BASE_GH_ISSUE_READINESS_ISSUE_PRIORITY=""
    _BASE_GH_ISSUE_READINESS_ISSUE_EFFORT=""
    _BASE_GH_ISSUE_READINESS_ISSUE_RISK_TIER=""
    _BASE_GH_ISSUE_READINESS_FIELD_SOURCE=""
    _BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE="ready"
    _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS=()
    _BASE_GH_ISSUE_READINESS_MISSING_SECTIONS=()
    _BASE_GH_ISSUE_READINESS_LABELS=()
    _BASE_GH_ISSUE_READINESS_ASSIGNEES=()
}

base_gh_issue_readiness_parse_args() {
    local requested_format=""
    # shellcheck disable=SC2034 # base_arg_parse receives caller-owned arrays by name.
    local -a option_specs=(
        "repo|value|--repo"
        "mode|value|--mode"
        "project_owner|value|--project-owner"
        "project_number|value|--project-number"
        "format|value|--format"
    )
    local -a parser_args=() positionals=()
    local -A parsed_options=()

    base_inspection_find_output_format _BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT "$@"

    _BASE_GH_ISSUE_READINESS_ISSUE="${1:-}"
    [[ -n "$_BASE_GH_ISSUE_READINESS_ISSUE" ]] || {
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Missing issue number."
        return $?
    }
    if [[ "$_BASE_GH_ISSUE_READINESS_ISSUE" == "help" || "$_BASE_GH_ISSUE_READINESS_ISSUE" == "-h" || "$_BASE_GH_ISSUE_READINESS_ISSUE" == "--help" ]]; then
        base_gh_issue_readiness_usage
        _BASE_GH_ISSUE_READINESS_EXIT_REQUESTED=1
        return 0
    fi
    [[ "$_BASE_GH_ISSUE_READINESS_ISSUE" =~ ^[0-9]+$ ]] || {
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Invalid issue number '$_BASE_GH_ISSUE_READINESS_ISSUE'."
        return $?
    }
    parser_args+=("$_BASE_GH_ISSUE_READINESS_ISSUE")
    shift

    while (($#)); do
        case "$1" in
            --mode)
                case "${2:-}" in
                    before-review|before-start) parser_args+=("--mode=$2") ;;
                    *)
                        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" \
                            "Option '--mode' requires before-review or before-start."
                        return $?
                        ;;
                esac
                shift
                ;;
            --repo)
                _BASE_GH_ISSUE_READINESS_REPOSITORY="${2:-}"
                [[ -n "$_BASE_GH_ISSUE_READINESS_REPOSITORY" ]] || {
                    base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Option '--repo' requires an argument."
                    return $?
                }
                parser_args+=("--repo=$2")
                shift
                ;;
            --project-owner)
                _BASE_GH_ISSUE_READINESS_PROJECT_OWNER="${2:-}"
                [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_OWNER" ]] || {
                    base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Option '--project-owner' requires an argument."
                    return $?
                }
                parser_args+=("--project-owner=$2")
                _BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED=1
                shift
                ;;
            --project-number)
                _BASE_GH_ISSUE_READINESS_PROJECT_NUMBER="${2:-}"
                [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER" ]] || {
                    base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Option '--project-number' requires an argument."
                    return $?
                }
                [[ "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER" =~ ^[0-9]+$ ]] || {
                    base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Invalid project number '$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER'."
                    return $?
                }
                parser_args+=("--project-number=$2")
                _BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED=1
                shift
                ;;
            --format)
                [[ -n "${2:-}" ]] || {
                    base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Option '--format' requires an argument."
                    return $?
                }
                requested_format="$2"
                case "$requested_format" in
                    text|json)
                        ;;
                    *)
                        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Unsupported issue readiness format '$requested_format'. Expected text or json."
                        return $?
                        ;;
                esac
                parser_args+=("--format=$2")
                _BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT="$requested_format"
                shift
                ;;
            -h|--help)
                base_gh_issue_readiness_usage
                _BASE_GH_ISSUE_READINESS_EXIT_REQUESTED=1
                return 0
                ;;
            *)
                base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Unknown option '$1'."
                return $?
                ;;
        esac
        shift
    done

    if ! base_arg_parse parsed_options positionals option_specs -- "${parser_args[@]}"; then
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" "Could not parse issue readiness arguments."
        return $?
    fi

    _BASE_GH_ISSUE_READINESS_ISSUE="${positionals[0]}"
    _BASE_GH_ISSUE_READINESS_MODE="${parsed_options[mode]:-}"
    _BASE_GH_ISSUE_READINESS_REPOSITORY="${parsed_options[repo]:-}"
    _BASE_GH_ISSUE_READINESS_PROJECT_OWNER="${parsed_options[project_owner]:-}"
    _BASE_GH_ISSUE_READINESS_PROJECT_NUMBER="${parsed_options[project_number]:-}"
    _BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT="${parsed_options[format]:-text}"
    if [[ -n "${parsed_options[project_owner]+set}" || -n "${parsed_options[project_number]+set}" ]]; then
        _BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED=1
    fi

    if ((_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)) &&
        { [[ -z "$_BASE_GH_ISSUE_READINESS_PROJECT_OWNER" ]] || [[ -z "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER" ]]; }; then
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" \
            "Options '--project-owner' and '--project-number' must be used together."
        return $?
    fi
}

base_gh_issue_readiness_resolve_repository() {
    [[ -n "$_BASE_GH_ISSUE_READINESS_REPOSITORY" ]] ||
        _BASE_GH_ISSUE_READINESS_REPOSITORY="$(base_gh_infer_github_repo || true)"
    [[ -n "$_BASE_GH_ISSUE_READINESS_REPOSITORY" ]] || {
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" \
            "Unable to infer GitHub repository. Pass --repo <owner/name>."
        return $?
    }
}

base_gh_issue_readiness_fetch_remote_data() {
    local status

    _BASE_GH_ISSUE_READINESS_BODY="$(base_cli_gh_run issue view "$_BASE_GH_ISSUE_READINESS_ISSUE" \
        --repo "$_BASE_GH_ISSUE_READINESS_REPOSITORY" --json body --jq .body)"
    status=$?
    ((status == 0)) || {
        base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" issue_view_body "$status"
        return $?
    }
    _BASE_GH_ISSUE_READINESS_LABELS_OUTPUT="$(base_cli_gh_run issue view "$_BASE_GH_ISSUE_READINESS_ISSUE" \
        --repo "$_BASE_GH_ISSUE_READINESS_REPOSITORY" --json labels --jq '.labels[].name')"
    status=$?
    ((status == 0)) || {
        base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" issue_view_labels "$status"
        return $?
    }
    _BASE_GH_ISSUE_READINESS_ASSIGNEES_OUTPUT="$(base_cli_gh_run issue view "$_BASE_GH_ISSUE_READINESS_ISSUE" \
        --repo "$_BASE_GH_ISSUE_READINESS_REPOSITORY" --json assignees --jq '.assignees[].login')"
    status=$?
    ((status == 0)) || {
        base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" issue_view_assignees "$status"
        return $?
    }
}

base_gh_issue_readiness_collect_body_findings() {
    local section

    while IFS= read -r section || [[ -n "$section" ]]; do
        [[ -n "$section" ]] || continue
        if ! base_gh_issue_readiness_has_section "$section" <<<"$_BASE_GH_ISSUE_READINESS_BODY"; then
            _BASE_GH_ISSUE_READINESS_MISSING_SECTIONS+=("$section")
        fi
    done < <(base_gh_issue_readiness_required_sections)
}

base_gh_issue_readiness_collect_project_findings() {
    local status repo_owner repo_name issue_fields_json organization_fields_json

    if _BASE_GH_ISSUE_READINESS_FIELD_SOURCE="$(base_gh_issue_readiness_field_source_for_repo \
        "$_BASE_GH_ISSUE_READINESS_REPOSITORY")"; then
        :
    else
        status=$?
        base_gh_issue_readiness_upstream_error \
            "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" project_config "$status"
        return $?
    fi

    if ((_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)); then
        _BASE_GH_ISSUE_READINESS_PROJECT_ROW="$(base_gh_issue_readiness_project_row \
            "$_BASE_GH_ISSUE_READINESS_ISSUE" "$_BASE_GH_ISSUE_READINESS_REPOSITORY" \
            "$_BASE_GH_ISSUE_READINESS_PROJECT_OWNER" "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER" \
            "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE")"
        status=$?
        ((status == 0)) || {
            base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" project_item_lookup "$status"
            return $?
        }
        if [[ -z "$_BASE_GH_ISSUE_READINESS_PROJECT_ROW" ]]; then
            _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS=("Project item")
            case "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE" in
                issue_fields) _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Status" "Area" "Initiative") ;;
                project_fields) _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Status" "Priority" "Effort" "Area" "Initiative") ;;
                *) _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Status" "Priority" "Size" "Area" "Initiative") ;;
            esac
        else
            IFS=$'\037' read -r \
                _BASE_GH_ISSUE_READINESS_PROJECT_STATUS \
                _BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY \
                _BASE_GH_ISSUE_READINESS_PROJECT_SIZE \
                _BASE_GH_ISSUE_READINESS_PROJECT_AREA \
                _BASE_GH_ISSUE_READINESS_PROJECT_INITIATIVE \
                _BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_PRIORITY \
                _BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_SIZE \
                <<<"$_BASE_GH_ISSUE_READINESS_PROJECT_ROW"
            [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_STATUS" ]] ||
                _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Status")
            [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_AREA" ]] ||
                _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Area")
            [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_INITIATIVE" ]] ||
                _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Initiative")
            case "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE" in
                issue_fields)
                    ;;
                project_fields)
                    [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY" ]] ||
                        _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Priority")
                    [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_SIZE" ]] ||
                        _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Effort")
                    ;;
                *)
                    [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY" ]] ||
                        _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Priority")
                    [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_SIZE" ]] ||
                        _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Size")
                    ;;
            esac
        fi

        if [[ -n "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE" ]]; then
            repo_owner="${_BASE_GH_ISSUE_READINESS_REPOSITORY%%/*}"
            repo_name="${_BASE_GH_ISSUE_READINESS_REPOSITORY#*/}"
            issue_fields_json="$(base_cli_gh_run api -H 'X-GitHub-Api-Version: 2026-03-10' \
                "repos/$repo_owner/$repo_name/issues/$_BASE_GH_ISSUE_READINESS_ISSUE/issue-field-values")"
            status=$?
            ((status == 0)) || {
                base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" issue_field_values "$status"
                return $?
            }
            IFS=$'\037' read -r \
                _BASE_GH_ISSUE_READINESS_ISSUE_PRIORITY \
                _BASE_GH_ISSUE_READINESS_ISSUE_EFFORT \
                _BASE_GH_ISSUE_READINESS_ISSUE_RISK_TIER \
                <<<"$(jq -r '
                    def rows: if type == "array" then . else (.issue_field_values // []) end;
                    def val($name): [rows[] | select(.issue_field_name == $name) | (.single_select_option.name // .value // "")][0] // "";
                    [val("Priority"), val("Effort"), val("Risk tier")] | join("\u001f")
                ' <<<"$issue_fields_json")"
            if [[ "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE" == "issue_fields" ]]; then
                [[ -n "$_BASE_GH_ISSUE_READINESS_ISSUE_PRIORITY" ]] ||
                    _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Priority")
                [[ -n "$_BASE_GH_ISSUE_READINESS_ISSUE_EFFORT" ]] ||
                    _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Effort")
            fi
            organization_fields_json="$(base_cli_gh_run api -H 'X-GitHub-Api-Version: 2026-03-10' \
                "orgs/$repo_owner/issue-fields?per_page=100")"
            status=$?
            ((status == 0)) || {
                base_gh_issue_readiness_upstream_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" issue_field_schema "$status"
                return $?
            }
            if jq -e '.[] | select(.name == "Risk tier")' <<<"$organization_fields_json" >/dev/null; then
                [[ -n "$_BASE_GH_ISSUE_READINESS_ISSUE_RISK_TIER" ]] ||
                    _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Risk tier (issue value missing)")
            else
                _BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS+=("Risk tier (organization field missing)")
            fi
        fi
    fi
}

base_gh_issue_readiness_classify() {
    _BASE_GH_ISSUE_READINESS_LABELS_SUMMARY="$(
        base_gh_lines_to_csv <<<"$_BASE_GH_ISSUE_READINESS_LABELS_OUTPUT"
    )"
    _BASE_GH_ISSUE_READINESS_ASSIGNEES_SUMMARY="$(
        base_gh_lines_to_csv <<<"$_BASE_GH_ISSUE_READINESS_ASSIGNEES_OUTPUT"
    )"

    if ((${#_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]} ||
        ${#_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]})); then
        _BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE="not ready"
    elif ((!_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)); then
        _BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE="partial"
    fi
}

base_gh_issue_readiness_render_json() {
    local value
    local body_status=ok project_check_status=skipped envelope_status command_status=0
    local missing_sections_json missing_project_json labels_json assignees_json
    local project_owner_json project_number_json fields_json issue_number_json data_json effective_priority effective_effort

    while IFS= read -r value || [[ -n "$value" ]]; do
        [[ -n "$value" ]] && _BASE_GH_ISSUE_READINESS_LABELS+=("$value")
    done <<<"$_BASE_GH_ISSUE_READINESS_LABELS_OUTPUT"
    while IFS= read -r value || [[ -n "$value" ]]; do
        [[ -n "$value" ]] && _BASE_GH_ISSUE_READINESS_ASSIGNEES+=("$value")
    done <<<"$_BASE_GH_ISSUE_READINESS_ASSIGNEES_OUTPUT"

    missing_sections_json="$(base_inspection_json_string_array "${_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]}")"
    missing_project_json="$(base_inspection_json_string_array "${_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]}")"
    labels_json="$(base_inspection_json_string_array "${_BASE_GH_ISSUE_READINESS_LABELS[@]}")"
    assignees_json="$(base_inspection_json_string_array "${_BASE_GH_ISSUE_READINESS_ASSIGNEES[@]}")"
    project_owner_json="$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_PROJECT_OWNER")"
    if [[ -n "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER" ]]; then
        project_number_json="$(base_inspection_json_decimal "$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER")"
    else
        project_number_json=null
    fi
    effective_priority="$_BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY"
    effective_effort="$_BASE_GH_ISSUE_READINESS_PROJECT_SIZE"
    case "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE" in
        issue_fields)
            effective_priority="$_BASE_GH_ISSUE_READINESS_ISSUE_PRIORITY"
            effective_effort="$_BASE_GH_ISSUE_READINESS_ISSUE_EFFORT"
            ;;
        project_fields)
            effective_priority="${_BASE_GH_ISSUE_READINESS_PROJECT_PRIORITY:-$_BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_PRIORITY}"
            effective_effort="${_BASE_GH_ISSUE_READINESS_PROJECT_SIZE:-$_BASE_GH_ISSUE_READINESS_PROJECT_LEGACY_SIZE}"
            ;;
    esac
    printf -v fields_json \
        '{"field_source":%s,"status":%s,"priority":%s,"size":%s,"effort":%s,"risk_tier":%s,"area":%s,"initiative":%s}' \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_FIELD_SOURCE")" \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_PROJECT_STATUS")" \
        "$(base_inspection_json_nullable_string "$effective_priority")" \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_PROJECT_SIZE")" \
        "$(base_inspection_json_nullable_string "$effective_effort")" \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_ISSUE_RISK_TIER")" \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_PROJECT_AREA")" \
        "$(base_inspection_json_nullable_string "$_BASE_GH_ISSUE_READINESS_PROJECT_INITIATIVE")"
    ((${#_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]})) && body_status=error
    if ((_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)); then
        if ((${#_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]})); then
            project_check_status=error
        else
            project_check_status=ok
        fi
    fi
    case "$_BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE" in
        ready)
            envelope_status=ok
            command_status=0
            ;;
        partial)
            envelope_status=warn
            command_status=1
            ;;
        *)
            envelope_status=error
            command_status=1
            ;;
    esac
    issue_number_json="$(base_inspection_json_decimal "$_BASE_GH_ISSUE_READINESS_ISSUE")"
    printf -v data_json \
        '{"issue_number":%s,"repository":%s,"readiness":%s,"body":{"status":%s,"missing_sections":%s},"project":{"requested":%s,"status":%s,"owner":%s,"number":%s,"missing_fields":%s,"fields":%s},"labels":%s,"assignees":%s}' \
        "$issue_number_json" \
        "$(base_inspection_json_string "$_BASE_GH_ISSUE_READINESS_REPOSITORY")" \
        "$(base_inspection_json_string "${_BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE// /_}")" \
        "$(base_inspection_json_string "$body_status")" \
        "$missing_sections_json" \
        "$( [[ "$_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED" -eq 1 ]] && printf true || printf false )" \
        "$(base_inspection_json_string "$project_check_status")" \
        "$project_owner_json" \
        "$project_number_json" \
        "$missing_project_json" \
        "$fields_json" \
        "$labels_json" \
        "$assignees_json"
    base_inspection_json_envelope "gh issue readiness" "$envelope_status" "$data_json" null
    return "$command_status"
}

base_gh_issue_readiness_render_text() {
    printf 'Issue #%s readiness: %s\n' "$_BASE_GH_ISSUE_READINESS_ISSUE" \
        "$_BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE"
    printf 'Repository: %s\n' "$_BASE_GH_ISSUE_READINESS_REPOSITORY"
    if ((${#_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]})); then
        printf 'Body sections: missing %s\n' \
            "$(base_gh_join_csv "${_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]}")"
    else
        printf 'Body sections: ok\n'
    fi
    if ((_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)); then
        if ((${#_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]})); then
            printf 'Project fields: missing %s\n' \
                "$(base_gh_join_csv "${_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]}")"
        else
            printf 'Project fields: ok\n'
        fi
    else
        printf 'Project fields: skipped\n'
        printf 'Pass --project-owner and --project-number to validate Project fields.\n'
    fi
    printf 'Labels: %s\n' "$_BASE_GH_ISSUE_READINESS_LABELS_SUMMARY"
    printf 'Assignees: %s\n' "$_BASE_GH_ISSUE_READINESS_ASSIGNEES_SUMMARY"

    if ((${#_BASE_GH_ISSUE_READINESS_MISSING_SECTIONS[@]})); then
        printf 'Fix hint: add non-empty ## sections for the missing issue context.\n'
    fi
    if ((${#_BASE_GH_ISSUE_READINESS_MISSING_PROJECT_FIELDS[@]})); then
        printf 'Fix hint: set missing Project fields before assigning implementation work.\n'
    fi

    [[ "$_BASE_GH_ISSUE_READINESS_ISSUE_READY_STATE" == "ready" ]]
}

# Use the resolved target, never a field or file controlled by the issue.
# GitHub still redirects the former codeforester/base repository to Base.
base_gh_issue_is_governed() {
    local repo="${1,,}"
    repo="${repo%/}"
    repo="${repo%.git}"
    case "$repo" in
        basefoundry/base|codeforester/base|*/basefoundry/base|*/codeforester/base) return 0 ;;
        *) return 1 ;;
    esac
}

base_gh_issue_governed_preflight() {
    local issue="$1" mode="$2" format="$3" target="${4,,}"
    local wrapper="$BASE_HOME/bin/base-wrapper"
    shift 4
    # The generic start resolver strips host prefixes. Keep the supplied
    # target here so a request for another host never writes to github.com.
    target="${target%/}"
    target="${target#https://}"
    if [[ "$target" == */*/* && "${target%%/*}" != github.com ]]; then
        base_gh_issue_readiness_format_error "$format" "Specify the Base repository on github.com."
        return $?
    fi
    if [[ ! -x "$wrapper" ]]; then
        if [[ "$format" == json ]]; then
            base_inspection_json_emit_error "gh issue readiness" environment_error \
                "The Base Python wrapper is unavailable. Check the Base installation." '{}'
        else
            base_gh_error "The Base Python wrapper is unavailable. Check the Base installation."
        fi
        return 1
    fi
    BASE_CLI_DISPLAY_COMMAND="basectl gh" "$wrapper" --project base base_github_projects.issue_readiness \
        "$issue" --mode "$mode" --format "$format" "$@"
}

base_gh_issue_readiness() {
    local -a project_args=()
    base_gh_issue_readiness_reset
    base_gh_issue_readiness_parse_args "$@" || return $?
    (( _BASE_GH_ISSUE_READINESS_EXIT_REQUESTED )) && return 0
    base_gh_issue_readiness_resolve_repository || return $?
    if base_gh_issue_is_governed "$_BASE_GH_ISSUE_READINESS_REPOSITORY"; then
        if ((_BASE_GH_ISSUE_READINESS_PROJECT_VALIDATION_REQUESTED)); then
            project_args+=("--project-owner=$_BASE_GH_ISSUE_READINESS_PROJECT_OWNER"
                "--project-number=$_BASE_GH_ISSUE_READINESS_PROJECT_NUMBER")
        fi
        base_gh_issue_governed_preflight "$_BASE_GH_ISSUE_READINESS_ISSUE" \
            "${_BASE_GH_ISSUE_READINESS_MODE:-before-review}" "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" \
            "$_BASE_GH_ISSUE_READINESS_REPOSITORY" "${project_args[@]}"
        return $?
    fi
    if [[ -n "$_BASE_GH_ISSUE_READINESS_MODE" ]]; then
        base_gh_issue_readiness_format_error "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" \
            "Option '--mode' applies only to basefoundry/base."
        return $?
    fi
    base_gh_issue_readiness_fetch_remote_data || return $?
    base_gh_issue_readiness_collect_body_findings
    base_gh_issue_readiness_collect_project_findings || return $?
    base_gh_issue_readiness_classify

    if [[ "$_BASE_GH_ISSUE_READINESS_OUTPUT_FORMAT" == "json" ]]; then
        base_gh_issue_readiness_render_json
    else
        base_gh_issue_readiness_render_text
    fi
}

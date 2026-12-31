# shellcheck shell=bash
# shellcheck disable=SC2154 # BATS run sets status and output.
# Use real renderers with controlled layer output and no host checks.
run_doctor_layer() {
    local renderer="$1" layer="$2" raw="$3" rc="$4" python
    shift 4
    python="${BASE_TEST_PYTHON:-$HOME/.base.d/base/.venv/bin/python}"
    [[ -x "$python" ]] || python="$(command -v python3)"
    run --separate-stderr env HOME="$TEST_HOME" BASE_HOME="$BASE_REPO_ROOT" \
        BASE_SETUP_VENV_DIR="$TEST_HOME/.base.d/base/.venv" \
        BASE_CACHE_DIR="$TEST_TMPDIR/cache" BASE_BASH_LIBS_DIR="$(base_bash_libs_fixture_dir)" \
        PYTHONPATH="$(base_cli_test_pythonpath)" TEST_PYTHON="$python" \
        TEST_LAYER="$layer" TEST_RENDERER="$renderer" RAW="$raw" RC="$rc" \
        bash -c '
            source "$BASE_HOME/base_init.sh"
            source "$BASE_HOME/cli/bash/commands/basectl/subcommands/doctor.sh"
            setup_collect_base_check_results() { setup_clear_check_results; }
            setup_run_diagnostics_json() {
                if [[ "$TEST_RENDERER" == fallback ]]; then
                    setup_diagnostics_fallback_json "$@"
                else
                    "$TEST_PYTHON" -m base_setup.diagnostics "$@"
                fi
            }
            setup_diagnostics_python_bin() { return 1; }
            if [[ "$TEST_LAYER" != missing ]]; then
                setup_base_venv_python_bin() { echo "$TEST_PYTHON"; }
            fi
            emit_layer() { printf "%s" "$RAW"; return "$RC"; }
            case "$TEST_LAYER" in
                unknown) setup_resolve_project_manifest() { return 1; } ;;
                crash) setup_run_project_artifact_doctor_json() { exit 19; } ;;
                project) setup_project_artifact_execute() { emit_layer; } ;;
                profile) setup_run_base_dev_layer() { emit_layer; } ;;
                pre)
                    setup_virtualenv_healthy_path() { _BASE_SETUP_VENV_HEALTH_MESSAGE=broken; return 1; }
                    setup_run_project_pre_venv_layer() { emit_layer; }
                    ;;
            esac
            if [[ "$TEST_LAYER" == project || "$TEST_LAYER" == pre ]]; then
                setup_project_artifact_resolve_context() {
                    _BASE_SETUP_PROJECT_ARTIFACT_PROJECT=demo
                    _BASE_SETUP_PROJECT_ARTIFACT_PYTHON_BIN="$TEST_PYTHON"
                    _BASE_SETUP_PROJECT_ARTIFACT_MANIFEST_PATH=/demo/base_manifest.yaml
                    _BASE_SETUP_PROJECT_ARTIFACT_RESOLVED_ROOT=/demo
                    _BASE_SETUP_PROJECT_ARTIFACT_PROJECT_VENV_DIR=/demo/.venv
                    _BASE_SETUP_PROJECT_ARTIFACT_REQUIRES_PYTHON=true
                    _BASE_SETUP_PROJECT_ARTIFACT_USES_UV_MANAGER=false
                    export BASE_SETUP_PROJECT_NAME=demo BASE_CLI_HISTORY_PROJECT=demo
                    export BASE_CLI_HISTORY_PROJECT_ROOT=/demo BASE_CLI_HISTORY_MANIFEST=/demo/base_manifest.yaml
                }
            fi
            base_doctor_subcommand_main "$@" --format json
            result=$?
            if [[ "$TEST_LAYER" == project && "$1" == --manifest ]]; then
                "$TEST_PYTHON" -m base_history.record --command doctor --run-id test --exit-code "$result" \
                    --project "$BASE_CLI_HISTORY_PROJECT" --project-root "$BASE_CLI_HISTORY_PROJECT_ROOT" \
                    --manifest "$BASE_CLI_HISTORY_MANIFEST" -- basectl doctor "$@"
            fi
            exit "$result"
        ' bash "$@"
}

assert_layer_failure() {
    [ "$status" -eq 1 ]
    jq -se --arg id "$1" --arg subject "$2" '
        length == 1 and (.[0] | .status == "error" and
        (.findings | length == 1 and .[0].id == $id and .[0].status == "error"
        and (.[0].message | contains($subject)) and (.[0].name | length > 0)
        and (.[0].fix | length > 0)))' <<<"$output"
}

check_profile_error() {
    local raw
    for raw in '"status":"error"' '"status" : "error"'; do
        run_doctor_layer "$1" profile "[{\"id\":\"BASE-D103\",$raw,\"name\":\"dev\",\"message\":\"failed\",\"fix\":\"retry\"}]" 1 --profile dev
        [ "$status" -eq 1 ]
        jq -e '.status=="error" and .findings==[] and [.profile_findings[].id]==["BASE-D103"]' <<<"$output"
    done
}

check_pre_environment() {
    local rc raw
    local warning='[{"id":"BASE-P033","status":"warn","name":"demo","message":"missing","fix":"retry"}]'
    for rc in 0 1; do
        run_doctor_layer "$1" pre '[broken]' "$rc" demo --verify-project-runtime
        assert_layer_failure BASE-P003 demo
        jq -e '[.project_findings[].id]==["BASE-P050"]' <<<"$output"
    done
    for raw in '[]' '[ ]' $'\n [ ]\n'; do
        run_doctor_layer "$1" pre "$raw" 0 demo --verify-project-runtime
        [ "$status" -eq 1 ]
        jq -e '.status=="error" and .findings==[] and [.project_findings[].id]==["BASE-P050"]' <<<"$output"
    done
    for rc in 0 1; do
        run_doctor_layer "$1" pre $'\n'"$warning"$'\n' "$rc" demo --verify-project-runtime
        [ "$status" -eq 1 ]
        jq -e '.status=="error" and [.project_findings[].id]==["BASE-P033","BASE-P050"]' <<<"$output"
        if ((rc)); then
            assert_layer_failure BASE-P003 demo
        else
            jq -e '.findings==[]' <<<"$output"
        fi
    done
}

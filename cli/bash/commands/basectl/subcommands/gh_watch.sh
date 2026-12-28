#!/usr/bin/env bash

base_gh_watch_main() {
    local wrapper="${BASE_GH_PYTHON_WRAPPER:-$BASE_HOME/bin/base-wrapper}"
    if [[ $# -eq 1 && ( "$1" == --help || "$1" == -h ) ]]; then
        cat <<'EOF'
Usage:
  basectl gh watch --repo <owner/name> --run <id> --sha <full-sha> [options]

Observe a GitHub.com Actions run for up to 45 minutes. Print one JSON result.
A stop never cancels the run. Exit zero requires verified success.

Options:
  --repo <owner/name>          GitHub repository.
  --run <id>                   Actions workflow run ID.
  --sha <full-sha>             Expected head revision.
  --job <name>                 Also require this exact job to succeed.
  --release                    Use the 90-minute release budget.
  --timeout <minutes>          Shorten the total wait to at least one minute.
  --resume                     Require a previous local observation.
  --retries <0|1>              Retry ceiling (default 1). Grants no permission.
  --authorized-retry-job <id>  Attest existing exclusive rerun authority for this
                               job and its dependents. Otherwise observe only.
  -h, --help                   Show this help.
EOF
        return 0
    fi
    BASE_CLI_DISPLAY_COMMAND="basectl gh watch" "$wrapper" --project base base_gh_watch "$@"
}

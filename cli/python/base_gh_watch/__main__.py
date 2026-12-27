from __future__ import annotations

import re

import base_cli
from base_cli_adapters.paths import base_state_root
from base_cli_profile import base_cli_app

from .monitor import monitor
from .state import Target

app = base_cli_app(name="base_gh_watch", help="Watch one GitHub Actions run with a durable deadline.")


@app.command(context_settings={"help_option_names": ["-h", "--help"]})
@base_cli.option("--repo", required=True, help="GitHub.com owner/repository.")
@base_cli.option("--run", "run_id", required=True, type=int, help="Actions run ID.")
@base_cli.option("--sha", required=True, help="Expected full head SHA.")
@base_cli.option("--job", help="Additionally require this exact job name to succeed.")
@base_cli.option("--release", is_flag=True, help="Use the 90-minute release budget instead of 45.")
@base_cli.option("--timeout", type=int, help="Shorter total budget in whole minutes, minimum 1.")
@base_cli.option("--retries", default=1, type=int, help="Retry ceiling (0 or 1). Grants no authority.")
@base_cli.option("--authorized-retry-job", type=int,
                 help="Job ID. Attest existing permission and exclusive ownership including dependent jobs.")
@base_cli.option("--resume", is_flag=True, help="Require existing local run history.")
def watch(ctx: base_cli.Context, **options) -> int:
    repo = options["repo"]
    sha = options["sha"]
    limit = 90 if options["release"] else 45
    minutes = limit if options["timeout"] is None else options["timeout"]
    authorized = options["authorized_retry_job"]
    invalid_target = (not re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9_.-]+", repo) or repo.split("/")[1] in (".", "..")
            or not re.fullmatch("[0-9a-fA-F]{40}", sha) or options["run_id"] <= 0)
    invalid_retry = authorized is not None and authorized <= 0
    if (invalid_target
            or options["job"] == "" or options["retries"] not in (0, 1)
            or invalid_retry or not 1 <= minutes <= limit):
        ctx.log.error("Invalid repository, run, SHA, job, retry limit or timeout.")
        return base_cli.ExitCode.USAGE_ERROR
    target = Target(repo, options["run_id"], sha.lower(), options["job"],
                    authorized, options["retries"], options["resume"])
    code, message = monitor(target, base_state_root() / "gh-watch", minutes * 60)
    print(message)
    return code


if __name__ == "__main__":
    raise SystemExit(base_cli.run_app(app))

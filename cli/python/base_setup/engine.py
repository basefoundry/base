from __future__ import annotations

import json
import sys
from dataclasses import dataclass
from pathlib import Path

import base_cli
from base_cli_profile import base_cli_app
from base_cli_adapters.config import UserConfig
from base_cli_adapters.paths import discover_manifest
from base_devcontainer.export import DevcontainerExportError
from base_devcontainer.export import build_devcontainer_export
from base_devcontainer.export import dumps_export_json
from base_devcontainer.export import print_devcontainer_export_text
from base_devcontainer.export import write_devcontainer_export
from base_devenv.report import build_devenv_report
from base_devenv.report import dumps_devenv_report_json
from base_devenv.report import print_devenv_report_text

from .checks import ArtifactCheck
from .checks import check_to_json
from .checks import checks_payload_to_json
from .checks import checks_status
from .checks import doctor_status
from .checks import print_doctor_finding
from .checks import publish_check_status
from .errors import ArtifactError
from .manifest import BaseManifest, ManifestError, read_manifest
from .manifest_checks import empty_user_config  # pylint: disable=unused-import
from .manifest_checks import IDE_EXTENSION_PROFILE  # pylint: disable=unused-import
from .manifest_checks import manifest_checks
from .manifest_checks import pre_venv_manifest_checks
from .manifest_checks import setup_profile_enabled  # pylint: disable=unused-import
from .project_routing import route_for_manifest
from .project_routing import route_to_text
from .runtime_inspection import runtime_verification_command
from .setup_reconcile import effective_manifest_with_user_config  # pylint: disable=unused-import
from .setup_reconcile import project_runtime_argument  # pylint: disable=unused-import
from .setup_reconcile import reconcile_bootstrap_artifacts
from .setup_reconcile import reconcile_manifest


app = base_cli_app(name="base_setup")


@dataclass(frozen=True)
class ManifestAction:
    action: str
    dry_run: bool
    output_format: str
    write: bool = False
    remote_network: bool = False
    allow_project_ide_mutations: bool = False
    verify_project_runtime: bool = False


def main(argv: list[str] | None = None) -> int:
    return base_cli.run_app(app, argv)


@app.command(context_settings={"help_option_names": ["-h", "--help"]})
@base_cli.argument("project", required=False)
@base_cli.option("--manifest", help="Path to base_manifest.yaml.")
@base_cli.option("--start-dir", default=".", help="Directory where manifest discovery should start.")
@base_cli.option("--dry-run", is_flag=True, help="Log planned changes without making them.")
@base_cli.option("--write", is_flag=True, help="Write actions that default to dry-run output.")
@base_cli.option(
    "--action",
    default="setup",
    help="Action to run: setup, bootstrap, check, doctor, or route. Defaults to setup.",
)
@base_cli.option("--format", "output_format", default="text", help="Output format for check/doctor: text or json.")
@base_cli.option(
    "--remote-network",
    is_flag=True,
    help="Opt in to bounded network reachability diagnostics for project Git origin.",
)
@base_cli.option(
    "--allow-project-ide-mutations",
    is_flag=True,
    help="Approve project-originated IDE app, extension, and user-setting mutations for setup.",
)
@base_cli.option(
    "--verify-project-runtime", is_flag=True,
    help="Authorize execution of project runtimes and configuration for check/doctor in this invocation.",
)
# pylint: disable=too-many-arguments,too-many-positional-arguments
def run(
    ctx: base_cli.Context,
    project: str | None,
    manifest: str | None,
    start_dir: str,
    dry_run: bool,
    write: bool,
    action: str,
    output_format: str,
    remote_network: bool,
    allow_project_ide_mutations: bool,
    verify_project_runtime: bool,
) -> int:
    manifest_path = Path(manifest).resolve() if manifest else discover_manifest(Path(start_dir))
    if manifest_path is not None:
        ctx.bind_project(None, manifest_path.parent, manifest_path)
    if manifest_path is None:
        if project:
            ctx.log.error("No base_manifest.yaml found for project '%s'.", project)
            return base_cli.ExitCode.FAILURE
        ctx.log.info("No base_manifest.yaml found; skipping project artifact work.")
        return base_cli.ExitCode.SUCCESS

    try:
        base_manifest = read_manifest(manifest_path)
        ctx.bind_project(base_manifest.project_name, manifest_path.parent, manifest_path)
        validate_project_name(base_manifest, project)
        if verify_project_runtime and action not in {"check", "doctor", "precheck", "predoctor"}:
            ctx.log.error("--verify-project-runtime is only supported for check and doctor.")
            return base_cli.ExitCode.USAGE_ERROR
        manifest_action = ManifestAction(
            action,
            dry_run,
            output_format,
            write,
            remote_network,
            allow_project_ide_mutations,
            verify_project_runtime,
        )
        if action == "route":
            status = route_manifest(ctx, manifest_action, base_manifest)
        elif action == "devcontainer":
            status = devcontainer_manifest(ctx, manifest_action, base_manifest)
        elif action == "devenv-report":
            status = devenv_report_manifest(ctx, manifest_action, base_manifest)
        else:
            default_manifest = read_default_manifest(ctx)
            status = run_manifest_action(
                ctx,
                manifest_action,
                default_manifest,
                base_manifest,
            )
    except ManifestError as exc:
        ctx.log.error(str(exc))
        status = base_cli.ExitCode.FAILURE
    except ValueError as exc:
        ctx.log.error(str(exc))
        status = base_cli.ExitCode.FAILURE
    except ArtifactError as exc:
        ctx.log.error(str(exc))
        status = base_cli.ExitCode.FAILURE
    except DevcontainerExportError as exc:
        ctx.log.error(str(exc))
        status = base_cli.ExitCode.FAILURE
    return status


def run_manifest_action(
    ctx: base_cli.Context,
    manifest_action: ManifestAction,
    default_manifest: BaseManifest,
    base_manifest: BaseManifest,
) -> int:
    action = manifest_action.action
    if action == "setup":
        reconcile_manifest(
            ctx,
            default_manifest,
            base_manifest,
            dry_run=manifest_action.dry_run,
            allow_project_ide_mutations=manifest_action.allow_project_ide_mutations,
        )
        status = 0
    elif action == "bootstrap":
        reconcile_bootstrap_artifacts(ctx, default_manifest, base_manifest, dry_run=manifest_action.dry_run)
        status = 0
    elif action == "check":
        status = check_manifest(
            ctx,
            default_manifest,
            base_manifest,
            output_format=manifest_action.output_format,
            remote_network=manifest_action.remote_network,
            verify_project_runtime=manifest_action.verify_project_runtime,
        )
    elif action == "doctor":
        status = doctor_manifest(
            default_manifest,
            base_manifest,
            output_format=manifest_action.output_format,
            remote_network=manifest_action.remote_network,
            user_config=ctx.user_config,
            verify_project_runtime=manifest_action.verify_project_runtime,
            ctx=ctx,
        )
    elif action == "precheck":
        status = check_pre_venv_manifest(
            ctx,
            base_manifest,
            output_format=manifest_action.output_format,
            remote_network=manifest_action.remote_network,
        )
    elif action == "predoctor":
        status = doctor_pre_venv_manifest(
            base_manifest,
            output_format=manifest_action.output_format,
            remote_network=manifest_action.remote_network,
            ctx=ctx,
        )
    else:
        ctx.log.error(
            "Unsupported base_setup action '%s'. Expected setup, bootstrap, check, doctor, "
            "route, devcontainer, devenv-report, precheck, or predoctor.",
            action,
        )
        status = base_cli.ExitCode.USAGE_ERROR
    return status


def devcontainer_manifest(
    ctx: base_cli.Context,
    manifest_action: ManifestAction,
    manifest: BaseManifest,
) -> int:
    if manifest_action.output_format not in ("text", "json"):
        ctx.log.error(
            "Unsupported devcontainer output format '%s'. Expected text or json.",
            manifest_action.output_format,
        )
        return base_cli.ExitCode.USAGE_ERROR

    export = build_devcontainer_export(manifest, write=manifest_action.write)
    if manifest_action.write:
        write_devcontainer_export(export)
        export = build_devcontainer_export(manifest, write=True)

    if manifest_action.output_format == "json":
        print(dumps_export_json(export), end="")
    else:
        print_devcontainer_export_text(export)
    return base_cli.ExitCode.SUCCESS


def devenv_report_manifest(
    ctx: base_cli.Context,
    manifest_action: ManifestAction,
    manifest: BaseManifest,
) -> int:
    if manifest_action.output_format not in ("text", "json"):
        ctx.log.error(
            "Unsupported devenv-report output format '%s'. Expected text or json.",
            manifest_action.output_format,
        )
        return base_cli.ExitCode.USAGE_ERROR

    report = build_devenv_report(manifest)
    if manifest_action.output_format == "json":
        print(dumps_devenv_report_json(report), end="")
    else:
        print_devenv_report_text(report)
    return base_cli.ExitCode.SUCCESS


def route_manifest(
    ctx: base_cli.Context,
    manifest_action: ManifestAction,
    manifest: BaseManifest,
) -> int:
    try:
        print(route_to_text(route_for_manifest(manifest), manifest_action.output_format))
    except ValueError as exc:
        ctx.log.error(str(exc))
        return base_cli.ExitCode.USAGE_ERROR
    return base_cli.ExitCode.SUCCESS


def validate_project_name(manifest: BaseManifest, expected_project: str | None) -> None:
    if expected_project and manifest.project_name != expected_project:
        raise ManifestError(
            f"{manifest.path}: project.name is '{manifest.project_name}', expected '{expected_project}'."
        )


def read_default_manifest(ctx: base_cli.Context) -> BaseManifest:
    if ctx.application_home is None:
        raise ManifestError("BASE_HOME is required to load Base's default artifact manifest.")
    default_manifest_path = ctx.application_home / "lib" / "base" / "default_manifest.yaml"
    return read_manifest(default_manifest_path)


def log_check_text_result(ctx: base_cli.Context, check: ArtifactCheck) -> None:
    status = doctor_status(check)
    if status == "warn":
        log_result = ctx.log.warning
    elif status == "ok":
        log_result = ctx.log.info
    else:
        log_result = ctx.log.error

    log_result(check.message)
    if check.fix:
        log_result("Fix: %s", check.fix)


def log_project_check_text_results(
    ctx: base_cli.Context,
    checks: tuple[ArtifactCheck, ...],
    manifest: BaseManifest,
    *,
    verify_project_runtime: bool,
) -> None:
    grouped = tuple(check for check in checks if check.details.get("verification") == "unverified")
    ordinary = tuple(check for check in checks if check.details.get("verification") != "unverified")
    for check in ordinary:
        log_check_text_result(ctx, check)
    if not grouped:
        return

    if verify_project_runtime:
        reason = "runtime verification is incomplete"
        ctx.log.info(
            "Project '%s': runtime verification incomplete; %d checks were not performed. "
            "Follow the prerequisite findings above.",
            manifest.project_name, len(grouped),
        )
    else:
        reason = "runtime verification was not requested"
        result = {"ok": "passed", "warn": "completed with warnings", "error": "found errors"}[checks_status(ordinary)]
        ctx.log.info(
            "Project '%s': static inspection %s; runtime verification was not requested (%d checks skipped).",
            manifest.project_name, result, len(grouped),
        )
        ctx.log.info(
            "Review the project runtime and configuration, then run '%s'.",
            runtime_verification_command(manifest.path),
        )
    for check in grouped:
        ctx.log.debug("Runtime check %s (%s): %s.", check.finding_id, check.name, reason)


def emit_checks_json(checks: tuple[ArtifactCheck, ...], project: str | None = None) -> None:
    payload: object
    if project is None:
        payload = [check_to_json(check) for check in checks]
    else:
        payload = checks_payload_to_json(checks, project=project)
    print(json.dumps(payload, indent=2))


def unsupported_output_format(
    ctx: base_cli.Context | None,
    command: str,
    output_format: str,
) -> int:
    message = f"Unsupported {command} output format '{output_format}'. Expected text or json."
    if ctx is None:
        print(message, file=sys.stderr)
    else:
        ctx.log.error(message)
    return base_cli.ExitCode.USAGE_ERROR


# pylint: disable=too-many-arguments
def check_manifest(
    ctx: base_cli.Context,
    default_manifest: BaseManifest,
    manifest: BaseManifest,
    output_format: str,
    remote_network: bool = False,
    *,
    verify_project_runtime: bool = False,
) -> int:
    checks = manifest_checks(
        default_manifest,
        manifest,
        remote_network=remote_network,
        user_config=ctx.user_config,
        verify_project_runtime=verify_project_runtime,
    )
    if output_format == "json":
        emit_checks_json(checks, project=manifest.project_name)
    elif output_format == "text":
        ctx.log.info("Checking project '%s' manifest requirements.", manifest.project_name)
        log_project_check_text_results(ctx, checks, manifest, verify_project_runtime=verify_project_runtime)
    else:
        return unsupported_output_format(ctx, "check", output_format)
    publish_check_status(checks_status(checks))
    if all(check.ok or doctor_status(check) == "warn" for check in checks):
        return base_cli.ExitCode.SUCCESS
    return base_cli.ExitCode.FAILURE


def check_pre_venv_manifest(
    ctx: base_cli.Context,
    manifest: BaseManifest,
    output_format: str,
    remote_network: bool = False,
) -> int:
    checks = pre_venv_manifest_checks(manifest, remote_network=remote_network)
    if output_format == "json":
        emit_checks_json(checks)
    elif output_format == "text":
        for check in checks:
            log_check_text_result(ctx, check)
    else:
        return unsupported_output_format(ctx, "check", output_format)
    publish_check_status(checks_status(checks))
    if all(check.ok or doctor_status(check) == "warn" for check in checks):
        return base_cli.ExitCode.SUCCESS
    return base_cli.ExitCode.FAILURE


# pylint: disable=too-many-arguments
def doctor_manifest(
    default_manifest: BaseManifest,
    manifest: BaseManifest,
    output_format: str,
    remote_network: bool = False,
    *,
    user_config: UserConfig | None = None,
    verify_project_runtime: bool = False,
    ctx: base_cli.Context | None = None,
) -> int:
    if output_format not in {"json", "text"}:
        return unsupported_output_format(ctx, "doctor", output_format)

    checks = manifest_checks(
        default_manifest,
        manifest,
        remote_network=remote_network,
        user_config=user_config,
        verify_project_runtime=verify_project_runtime,
    )
    if output_format == "json":
        emit_checks_json(checks)
        return min(sum(1 for check in checks if doctor_status(check) == "error"), 125)

    error_count = 0
    for check in checks:
        status = doctor_status(check)
        if status == "error":
            print_doctor_finding("error", check.finding_id, check.name, check.message, check.fix)
            error_count += 1
        else:
            print_doctor_finding(status, check.finding_id, check.name, check.message, check.fix)
    return min(error_count, 125)


def doctor_pre_venv_manifest(
    manifest: BaseManifest,
    output_format: str,
    remote_network: bool = False,
    *,
    ctx: base_cli.Context | None = None,
) -> int:
    if output_format not in {"json", "text"}:
        return unsupported_output_format(ctx, "doctor", output_format)

    checks = pre_venv_manifest_checks(manifest, remote_network=remote_network)
    if output_format == "json":
        emit_checks_json(checks)
        return min(sum(1 for check in checks if doctor_status(check) == "error"), 125)

    error_count = 0
    for check in checks:
        status = doctor_status(check)
        print_doctor_finding(status, check.finding_id, check.name, check.message, check.fix)
        if status == "error":
            error_count += 1
    return min(error_count, 125)

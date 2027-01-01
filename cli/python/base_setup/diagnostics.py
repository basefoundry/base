"""Internal pre-CLI JSON renderer for setup/check/doctor shell orchestration.

This module intentionally does not expose a public ``base_cli.App`` command.
``setup_common.sh`` calls it while collecting host diagnostics, including cases
where Click, PyYAML, or the normal Base CLI runtime may be missing or unhealthy.
It therefore accepts only its argparse subcommands, writes structured payloads
to stdout or explicit output files, and does not provide base_cli.App debug,
log-file, history, run-id, or standard-option behavior.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable

import base_cli

from .check_records import CHECK_RECORD_SCHEMA_VERSION, CheckRecordContext
from .checks import DIAGNOSTIC_JSON_SCHEMA_VERSION
from .checks import VALID_STATUSES
from .checks import merge_statuses
from .finding_list import read_findings
from .safe_writes import ensure_safe_write_path


CHECK_RECORD_WARNING_MESSAGE = "Latest check record could not be saved."
CHECK_RECORD_WARNING_FIX = "Ensure the Base state directory is writable, then rerun the check."
BASE_CHECK_FINDING_IDS = {
    "homebrew": "BASE-D001",
    "xcode_command_line_tools": "BASE-D002",
    "python": "BASE-D003",
    "base_virtualenv": "BASE-D004",
    "pyyaml": "BASE-D005",
    "click": "BASE-D006",
    "base_bash_libraries": "BASE-D007",
    "bash": "BASE-D008",
    "python_venv": "BASE-D009",
    "git": "BASE-D010",
    "gh": "BASE-D011",
    "bats": "BASE-D012",
    "shellcheck": "BASE-D013",
    "jq": "BASE-D014",
    "go": "BASE-D015",
    "linux_release_baseline": "BASE-D016",
    "profile_layer": "BASE-D109",
    "project_layer": "BASE-P003",
}
BASE_CHECK_DISPLAY_NAMES = {
    "homebrew": "Homebrew",
    "xcode_command_line_tools": "Xcode Command Line Tools",
    "python": "Python",
    "base_virtualenv": "Base virtualenv",
    "base_bash_libraries": "Base Bash libraries",
    "bash": "Bash",
    "python_venv": "Python venv support",
    "git": "Git",
    "gh": "GitHub CLI",
    "bats": "BATS",
    "shellcheck": "ShellCheck",
    "jq": "jq",
    "go": "Go",
    "linux_release_baseline": "Linux release baseline",
}


@dataclass(frozen=True)
class DiagnosticCheck:
    name: str
    status: str
    message: str
    fix: str = ""


@dataclass(frozen=True)
class BaseCheckMetadata:
    name: str
    finding_id: str
    display_name: str


class UnknownBaseCheckError(ValueError):
    """Raised when a base prerequisite has no registered stable finding ID."""


def validate_status(status: str) -> str:
    if status not in VALID_STATUSES:
        raise ValueError(f"Invalid diagnostic status '{status}'.")
    return status


def payload_status(payload: Any) -> str:
    if isinstance(payload, dict):
        status = payload.get("status", "ok")
        return validate_status(status) if isinstance(status, str) else "ok"
    if isinstance(payload, list):
        return merge_statuses(
            *(
                item.get("status", "ok")
                for item in payload
                if isinstance(item, dict) and isinstance(item.get("status", "ok"), str)
            )
        )
    return "ok"


def check_item(finding_id: str, check: DiagnosticCheck) -> dict[str, str]:
    return {
        "id": finding_id,
        "status": validate_status(check.status),
        "name": check.name,
        "message": check.message,
        "fix": check.fix,
    }


def base_check_display_name(name: str) -> str:
    if name == "pyyaml":
        return os.environ.get("BASE_SETUP_PYYAML_PACKAGE", "PyYAML")
    if name == "click":
        return os.environ.get("BASE_SETUP_CLICK_PACKAGE", "click")
    return BASE_CHECK_DISPLAY_NAMES.get(name, name)


def base_check_metadata(name: str) -> BaseCheckMetadata:
    if name not in BASE_CHECK_FINDING_IDS:
        raise UnknownBaseCheckError(
            f"Base check '{name}' has no registered stable finding ID; update BASE_CHECK_FINDING_IDS."
        )
    return BaseCheckMetadata(
        name=name,
        finding_id=BASE_CHECK_FINDING_IDS[name],
        display_name=base_check_display_name(name),
    )


def render_base_check_metadata(names: Iterable[str]) -> str:
    lines = []
    for name in names:
        metadata = base_check_metadata(name)
        lines.append(f"{metadata.name}\t{metadata.finding_id}\t{metadata.display_name}")
    return "\n".join(lines) + ("\n" if lines else "")


def base_check_item(check: DiagnosticCheck) -> dict[str, str]:
    return check_item(base_check_metadata(check.name).finding_id, check)


def project_venv_check_item(status: str, message: str, fix: str) -> dict[str, str]:
    return check_item(
        "BASE-P050",
        DiagnosticCheck(
            name="project_virtualenv",
            status=status,
            message=message,
            fix=fix,
        ),
    )


def compact_json(value: Any) -> str:
    return json.dumps(value, ensure_ascii=True, separators=(",", ":"))


def render_top_level_payload(payload: dict[str, Any]) -> str:
    lines = ["{"]
    items = list(payload.items())
    for index, (key, value) in enumerate(items):
        suffix = "," if index < len(items) - 1 else ""
        if isinstance(value, list):
            lines.append(f'  {json.dumps(key)}: [')
            for item_index, item in enumerate(value):
                item_suffix = "," if item_index < len(value) - 1 else ""
                lines.append(f"    {compact_json(item)}{item_suffix}")
            lines.append(f"  ]{suffix}")
        elif isinstance(value, dict):
            lines.append(f'  {json.dumps(key)}: {compact_json(value)}{suffix}')
        else:
            lines.append(f'  {json.dumps(key)}: {json.dumps(value, ensure_ascii=True)}{suffix}')
    lines.append("}")
    return "\n".join(lines) + "\n"


def render_base_diagnostic_payload(
    checks: tuple[DiagnosticCheck, ...],
    item_key: str,
    project: str | None = None,
    embedded_payloads: tuple[tuple[str, str], ...] = (),
) -> str:
    parse = read_findings if item_key == "findings" else json.loads
    embedded = tuple((key, parse(payload_text)) for key, payload_text in embedded_payloads)
    base_status = merge_statuses(*(check.status for check in checks))
    status = merge_statuses(base_status, *(payload_status(payload) for _key, payload in embedded))
    payload: dict[str, Any] = {
        "schema_version": DIAGNOSTIC_JSON_SCHEMA_VERSION,
        "status": status,
    }
    if project:
        payload["project"] = project
    payload[item_key] = [base_check_item(check) for check in checks]
    for key, embedded_payload in embedded:
        payload[key] = embedded_payload
    return render_top_level_payload(payload)


def render_base_check_payload(
    checks: tuple[DiagnosticCheck, ...],
    project: str | None = None,
    embedded_payloads: tuple[tuple[str, str], ...] = (),
) -> str:
    return render_base_diagnostic_payload(
        checks=checks,
        item_key="checks",
        project=project,
        embedded_payloads=embedded_payloads,
    )


def render_base_doctor_payload(
    checks: tuple[DiagnosticCheck, ...],
    project: str | None = None,
    embedded_payloads: tuple[tuple[str, str], ...] = (),
) -> str:
    return render_base_diagnostic_payload(
        checks=checks,
        item_key="findings",
        project=project,
        embedded_payloads=embedded_payloads,
    )


def render_project_venv_check_payload(
    project: str,
    status: str,
    message: str,
    fix: str,
    precheck_json: str = "[]",
) -> str:
    precheck_payload = json.loads(precheck_json)
    checks = precheck_payload if isinstance(precheck_payload, list) else precheck_payload.get("checks", [])
    check_items = [*checks, project_venv_check_item(status, message, fix)]
    payload = {
        "schema_version": DIAGNOSTIC_JSON_SCHEMA_VERSION,
        "status": merge_statuses(payload_status(precheck_payload), status),
        "project": project,
        "checks": check_items,
    }
    return render_top_level_payload(payload)


def render_project_venv_doctor_payload(
    status: str,
    message: str,
    fix: str,
    precheck_json: str = "[]",
) -> str:
    precheck_payload = json.loads(precheck_json)
    checks = precheck_payload if isinstance(precheck_payload, list) else precheck_payload.get("checks", [])
    return compact_json([*checks, project_venv_check_item(status, message, fix)]) + "\n"


def render_check_record(
    project: str, status: str, checked_at: str, *, command: str = "basectl check",
    identity: dict[str, str] | None = None,
) -> str:
    payload = {
        "schema_version": DIAGNOSTIC_JSON_SCHEMA_VERSION,
        "project": project,
        "command": command,
        "status": validate_status(status),
        "checked_at": checked_at,
    }
    if identity is not None:
        payload["schema_version"] = CHECK_RECORD_SCHEMA_VERSION
        payload["identity"] = identity
    return json.dumps(payload, ensure_ascii=True, indent=2) + "\n"


# pylint: disable-next=too-many-arguments
def write_check_record(
    path: Path,
    project: str,
    status: str,
    checked_at: str,
    *,
    command: str = "basectl check",
    context: CheckRecordContext | None = None,
) -> bool:
    temp_path: Path | None = None
    try:
        ensure_safe_write_path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        ensure_safe_write_path(path)
        if context is not None:
            record = render_check_record(project, status, checked_at, command=command, identity=context.identity())
        elif command == "basectl check":
            record = render_check_record(project, status, checked_at)
        else:
            record = render_check_record(project, status, checked_at, command=command)
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=path.parent,
            prefix=f".{path.name}.",
            suffix=".tmp",
            delete=False,
        ) as temp_file:
            temp_path = Path(temp_file.name)
            temp_file.write(record)
        if temp_path is None:
            return False
        temp_path.replace(path)
    except OSError:
        return False
    finally:
        if temp_path is not None:
            try:
                temp_path.unlink(missing_ok=True)
            except OSError:
                pass
    return True


def check_record_warning(path: Path) -> dict[str, str]:
    return {
        "status": "warn",
        "message": CHECK_RECORD_WARNING_MESSAGE,
        "fix": CHECK_RECORD_WARNING_FIX,
        "path": str(path),
    }


def diagnostic_check(name: str, status: str, message: str, fix: str = "") -> DiagnosticCheck:
    normalized_status = validate_status(status)
    return DiagnosticCheck(
        name=name,
        status=normalized_status,
        message=message,
        fix="" if normalized_status == "ok" else fix,
    )


def parse_check(values: list[str]) -> DiagnosticCheck:
    name, status, message, fix = values
    return diagnostic_check(name=name, status=status, message=message, fix=fix)


def read_shell_check_result(path: Path) -> DiagnosticCheck:
    fields: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").split("\n"):
        key, separator, value = line.partition("=")
        if separator:
            fields[key] = value

    name = fields.get("name", "")
    ok = fields.get("ok", "")
    status = fields.get("status", "")
    message = fields.get("message", "")
    recovery = fields.get("recovery", "")
    if not name:
        raise ValueError(f"Base check result file '{path}' is missing a name.")
    if not status:
        if ok == "true":
            status = "ok"
        elif ok == "false":
            status = "error"
        else:
            raise ValueError(f"Base check result file '{path}' has invalid ok value '{ok}'.")
    if not message:
        raise ValueError(f"Base check result file '{path}' is missing a message.")
    return diagnostic_check(name=name, status=status, message=message, fix=recovery)


def load_diagnostic_checks(
    values: list[list[str]],
    result_files: Iterable[Path],
) -> tuple[DiagnosticCheck, ...]:
    return (
        *(parse_check(check) for check in values),
        *(read_shell_check_result(path) for path in result_files),
    )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="base_setup.diagnostics")
    subparsers = parser.add_subparsers(dest="command", required=True)

    check_json = subparsers.add_parser("check-json")
    check_json.add_argument("--project")
    check_json.add_argument("--project-root", type=Path)
    check_json.add_argument("--manifest-path", type=Path)
    check_json.add_argument(
        "--check",
        action="append",
        nargs=4,
        default=[],
        metavar=("NAME", "STATUS", "MESSAGE", "FIX"),
    )
    check_json.add_argument("--check-result-file", action="append", type=Path, default=[])
    check_json.add_argument("--embedded-payload", action="append", nargs=2, default=[], metavar=("KEY", "JSON"))
    check_json.add_argument("--record-path")
    check_json.add_argument("--checked-at")

    doctor_json = subparsers.add_parser("doctor-json")
    doctor_json.add_argument("--project")
    doctor_json.add_argument(
        "--finding",
        action="append",
        nargs=4,
        default=[],
        metavar=("NAME", "STATUS", "MESSAGE", "FIX"),
    )
    doctor_json.add_argument("--finding-result-file", action="append", type=Path, default=[])
    doctor_json.add_argument("--embedded-payload", action="append", nargs=2, default=[], metavar=("KEY", "JSON"))

    record_check = subparsers.add_parser("record-check")
    record_check.add_argument("--project", required=True)
    record_check.add_argument("--project-root", type=Path)
    record_check.add_argument("--manifest-path", type=Path)
    record_check.add_argument("--status", required=True)
    record_check.add_argument("--checked-at", required=True)
    record_check.add_argument("--output-path", required=True)

    metadata = subparsers.add_parser("base-check-metadata")
    metadata.add_argument("--name", action="append", default=[])

    venv_check = subparsers.add_parser("project-venv-check-json")
    venv_check.add_argument("--project", required=True)
    venv_check.add_argument("--status", required=True)
    venv_check.add_argument("--message", required=True)
    venv_check.add_argument("--fix", default="")
    venv_check.add_argument("--precheck-json", default="[]")

    venv_doctor = subparsers.add_parser("project-venv-doctor-json")
    venv_doctor.add_argument("--status", required=True)
    venv_doctor.add_argument("--message", required=True)
    venv_doctor.add_argument("--fix", default="")
    venv_doctor.add_argument("--precheck-json", default="[]")
    return parser


def record_context_from_args(args: argparse.Namespace, parser: argparse.ArgumentParser) -> CheckRecordContext | None:
    if args.command not in {"check-json", "record-check"}:
        return None
    if bool(args.project_root) != bool(args.manifest_path):
        parser.error("--project-root and --manifest-path must be supplied together")
    if args.project_root is not None:
        return CheckRecordContext(args.project_root, args.manifest_path)
    return None


def _unknown_check_failure(exc: UnknownBaseCheckError) -> int:
    print(f"ERROR: {exc}", file=sys.stderr)
    return base_cli.ExitCode.FAILURE


def _handle_check_json(args: argparse.Namespace, record_context: CheckRecordContext | None) -> int:
    checks = load_diagnostic_checks(args.check, args.check_result_file)
    embedded_payloads = tuple((key, payload) for key, payload in args.embedded_payload)
    try:
        payload = render_base_check_payload(checks, project=args.project, embedded_payloads=embedded_payloads)
    except UnknownBaseCheckError as exc:
        return _unknown_check_failure(exc)
    payload_object = json.loads(payload)
    status = payload_status(payload_object)
    if args.record_path and args.project and args.checked_at:
        record_path = Path(args.record_path)
        if not write_check_record(record_path, args.project, status, args.checked_at, context=record_context):
            payload_object["record"] = check_record_warning(record_path)
            payload = render_top_level_payload(payload_object)
    print(payload, end="")
    return base_cli.ExitCode.SUCCESS if status != "error" else base_cli.ExitCode.FAILURE


def _handle_doctor_json(args: argparse.Namespace, _record_context: CheckRecordContext | None) -> int:
    checks = load_diagnostic_checks(args.finding, args.finding_result_file)
    embedded_payloads = tuple((key, payload) for key, payload in args.embedded_payload)
    try:
        payload = render_base_doctor_payload(checks, project=args.project, embedded_payloads=embedded_payloads)
    except UnknownBaseCheckError as exc:
        return _unknown_check_failure(exc)
    print(payload, end="")
    status = payload_status(json.loads(payload))
    return base_cli.ExitCode.SUCCESS if status != "error" else base_cli.ExitCode.FAILURE


def _handle_record_check(args: argparse.Namespace, record_context: CheckRecordContext | None) -> int:
    written = write_check_record(
        Path(args.output_path), args.project, args.status, args.checked_at, context=record_context,
    )
    return base_cli.ExitCode.SUCCESS if written else base_cli.ExitCode.FAILURE


def _handle_base_check_metadata(args: argparse.Namespace, _record_context: CheckRecordContext | None) -> int:
    try:
        payload = render_base_check_metadata(args.name)
    except UnknownBaseCheckError as exc:
        return _unknown_check_failure(exc)
    print(payload, end="")
    return base_cli.ExitCode.SUCCESS


def _handle_project_venv_check_json(args: argparse.Namespace, _record_context: CheckRecordContext | None) -> int:
    print(
        render_project_venv_check_payload(
            project=args.project,
            status=args.status,
            message=args.message,
            fix=args.fix,
            precheck_json=args.precheck_json,
        ),
        end="",
    )
    return base_cli.ExitCode.SUCCESS if args.status != "error" else base_cli.ExitCode.FAILURE


def _handle_project_venv_doctor_json(args: argparse.Namespace, _record_context: CheckRecordContext | None) -> int:
    print(
        render_project_venv_doctor_payload(
            status=args.status,
            message=args.message,
            fix=args.fix,
            precheck_json=args.precheck_json,
        ),
        end="",
    )
    return base_cli.ExitCode.SUCCESS if args.status != "error" else base_cli.ExitCode.FAILURE


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    record_context = record_context_from_args(args, parser)
    handlers = {
        "check-json": _handle_check_json,
        "doctor-json": _handle_doctor_json,
        "record-check": _handle_record_check,
        "base-check-metadata": _handle_base_check_metadata,
        "project-venv-check-json": _handle_project_venv_check_json,
        "project-venv-doctor-json": _handle_project_venv_doctor_json,
    }
    handler = handlers.get(args.command)
    if handler is None:
        parser.error(f"Unsupported diagnostics command '{args.command}'.")
    return handler(args, record_context)


if __name__ == "__main__":
    raise SystemExit(main())

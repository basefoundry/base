from __future__ import annotations

import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import TextIO

import base_cli


class ReleaseUsageError(RuntimeError):
    pass


@dataclass(frozen=True)
class ReleaseArguments:
    command: str
    version: str
    manifest_path: Path | None
    bom_path: Path | None = None
    output_format: str = "text"
    dry_run: bool = False
    yes: bool = False
    asset_paths: tuple[Path, ...] = ()


@dataclass
class ReleaseOptionState:
    version: str | None = None
    manifest_path: Path | None = None
    bom_path: Path | None = None
    output_format: str = "text"
    dry_run: bool = False
    yes: bool = False
    asset_paths: list[Path] = field(default_factory=list)


def parse_release_args(arguments: tuple[str, ...]) -> ReleaseArguments:
    if not arguments or arguments[0] in ("-h", "--help", "help"):
        print_usage()
        raise SystemExit(0)

    command = arguments[0]
    if command not in ("check", "plan", "notes", "publish"):
        raise ReleaseUsageError(f"Unknown release command '{command}'.")

    state = ReleaseOptionState()
    remaining = list(arguments[1:])
    index = 0
    while index < len(remaining):
        index = parse_release_option(command, remaining, index, state)

    if state.version is None:
        raise ReleaseUsageError(f"The 'release {command}' command requires --version.")
    return ReleaseArguments(
        command=command,
        version=state.version,
        manifest_path=state.manifest_path,
        bom_path=state.bom_path,
        output_format=state.output_format,
        dry_run=state.dry_run,
        yes=state.yes,
        asset_paths=tuple(state.asset_paths),
    )


# Each supported CLI option has one parsing branch.
# pylint: disable=too-many-return-statements
def parse_release_option(
    command: str,
    arguments: list[str],
    index: int,
    state: ReleaseOptionState,
) -> int:
    arg = arguments[index]
    if arg in ("-h", "--help"):
        print_usage()
        raise SystemExit(0)
    if arg == "--version":
        state.version = read_release_option_value(arguments, index, "--version")
        return index + 2
    if arg == "--manifest":
        state.manifest_path = Path(read_release_option_value(arguments, index, "--manifest")).expanduser()
        return index + 2
    if arg == "--asset":
        if command not in {"check", "plan", "publish"}:
            raise ReleaseUsageError("Option '--asset' is only supported by release check, plan and publish.")
        state.asset_paths.append(Path(read_release_option_value(arguments, index, "--asset")).expanduser())
        return index + 2
    if arg == "--bom":
        require_bom_option(command)
        state.bom_path = Path(read_release_option_value(arguments, index, "--bom")).expanduser()
        return index + 2
    if arg == "--format":
        require_check_option(command, "--format")
        state.output_format = read_release_option_value(arguments, index, "--format")
        if state.output_format not in base_cli.PUBLIC_OUTPUT_FORMATS:
            raise ReleaseUsageError(
                f"Unsupported release check format '{state.output_format}'. Expected one of: "
                f"{', '.join(base_cli.PUBLIC_OUTPUT_FORMATS)}."
            )
        return index + 2
    if arg == "--dry-run":
        require_publish_option(command, "--dry-run")
        state.dry_run = True
        return index + 1
    if arg == "--yes":
        require_publish_option(command, "--yes")
        state.yes = True
        return index + 1
    raise ReleaseUsageError(f"Unknown release {command} option '{arg}'.")


def read_release_option_value(arguments: list[str], index: int, option_name: str) -> str:
    value_index = index + 1
    if value_index >= len(arguments) or not arguments[value_index]:
        raise ReleaseUsageError(f"Option '{option_name}' requires an argument.")
    return arguments[value_index]


def require_publish_option(command: str, option_name: str) -> None:
    if command != "publish":
        raise ReleaseUsageError(f"Option '{option_name}' is only supported by release publish.")


def require_check_option(command: str, option_name: str) -> None:
    if command != "check":
        raise ReleaseUsageError(f"Option '{option_name}' is only supported by release check.")


def require_bom_option(command: str) -> None:
    if command not in {"check", "publish"}:
        raise ReleaseUsageError("Option '--bom' is only supported by release check and release publish.")


def selected_release_check_format(arguments: tuple[str, ...]) -> str:
    if not arguments or arguments[0] != "check":
        return "text"
    selected = "text"
    for index, argument in enumerate(arguments):
        if argument == "--format" and index + 1 < len(arguments):
            candidate = arguments[index + 1]
            if candidate in base_cli.PUBLIC_OUTPUT_FORMATS:
                selected = candidate
    return selected


def print_usage(file: TextIO = sys.stdout) -> None:
    command = base_cli.delegated_display_command("base_release")
    print(
        f"""Usage:
  {command} check --version <version> [--manifest <path>] [--bom <path>] [--asset <path>]...
      [--format <text|csv|tsv|yaml|json>]
  {command} plan --version <version> [--manifest <path>] [--asset <path>]...
  {command} notes --version <version> [--manifest <path>]
  {command} publish --version <version> [--manifest <path>] [--bom <path>] [--asset <path>]... [--dry-run] [--yes]

Purpose:
  Inspect release readiness and guarded GitHub publishing for a Base-managed
  project. A manifest with release.bom.required: true requires --bom for
  release check and publish. Repeat --asset on check/plan/publish for the complete
  canonical set named <prefix>-v<version>.<suffix> (suffix starts with a letter).
  Relative assets resolve against the manifest directory. Homebrew tap changes remain a manual handoff.""",
        file=file,
    )

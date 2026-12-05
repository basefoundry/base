"""Read-only preview command for the standard GitHub Project views."""
from __future__ import annotations

from pathlib import Path

import base_cli

from .project_config import ProjectConfig
from .project_config_resolution import ResolvedProjectConfig, render_config_resolution
from .project_model import ProjectArguments, ProjectInfo
from .project_operations import ProjectOperations
from .project_views import ViewAnalysis, analyze_project_views
from .project_views_write import RESERVED_SUFFIX, ViewJournal, write_project_views


def preview_recreation(
    args: ProjectArguments,
    owner: str,
    project: ProjectInfo,
    config: ProjectConfig,
    analysis: ViewAnalysis,
) -> None:
    if not args.recreate:
        return
    path = Path(args.journal_path).expanduser() if args.journal_path else None
    journal = ViewJournal.open_existing(path, owner=owner, project=project, config=config) if path else None
    print("Safe recreation preview:")
    deferred = [finding.name for finding in analysis.findings if finding.status == "view-deferred"]
    active_entries = tuple(
        entry for entry in journal.entries().values() if entry.state != "complete"
    ) if journal else ()
    if not deferred and not active_entries:
        print("  No existing standard view needs recreation.")
    for name in deferred:
        print(f"  {name}: capture -> preflight -> create reserved replacement -> validate -> delete original -> rename")
        if path is not None and journal is None:
            print(f"    Would start a journal at {path}.")
        elif journal is not None and not any(
            entry.capture.get("original_name") == name for entry in active_entries
        ):
            print(f"    Journal has no active capture for {name}; a new capture would be appended.")
    if active_entries:
        print("  Incomplete journal entries (recorded IDs and last step):")
        for entry in active_entries:
            replacement_id = entry.replacement_id or "(not recorded)"
            print(
                f"    original={entry.original_id}, replacement={replacement_id}, "
                f"last_step={entry.state}, capture_line={entry.capture_line}"
            )
    if path is None:
        print("  Apply with --write --recreate --journal <path>; no journal will be written by this preview.")
    else:
        print(f"  Journal preview only: {path}; this command will not create or append it.")


def views_command(
    args: ProjectArguments,
    ops: ProjectOperations,
    *,
    resolved: ResolvedProjectConfig,
) -> int:
    owner = ops.require_owner(args)
    render_config_resolution(resolved)
    owner_info = ops.find_owner_and_project(owner, args.project_title or "")
    if owner_info.project is None:
        print(f"MISSING Project {args.project_title}")
        return base_cli.ExitCode.FAILURE

    fields = ops.fetch_project_fields(owner_info.project.project_id)
    views = ops.fetch_project_views(owner_info.project.project_id)
    if args.write:
        print("Write requested: applying only the four standard Project views.")
        status, _fields, _views, _analysis = write_project_views(
            args,
            owner,
            owner_info.project,
            fields,
            views,
            resolved.config,
            ops,
        )
        return status

    analysis = analyze_project_views(fields, views, resolved.config)

    mode = resolved.config.field_source or "unset"
    print(f"Project: {owner_info.project.title} (owner {owner}); field_source={mode}.")
    print("Preview only: no Project views, fields or items were written.")
    print("Current view readback (visible columns are in configuration.visibleFields order):")
    for view in views:
        columns = ", ".join(field.name for field in view.visible_fields) or "(none)"
        groups = ", ".join(field.name for field in view.group_by_fields) or "(none)"
        board_columns = ", ".join(field.name for field in view.vertical_group_by_fields) or "(none)"
        sorts = ", ".join(f"{sort.field.name} {sort.direction}" for sort in view.sort_by_fields) or "(none)"
        print(
            f"  {view.name}: layout={view.layout}, filter={view.filter!r}, columns=[{columns}], "
            f"group_by=[{groups}], board_columns=[{board_columns}], sort=[{sorts}]"
        )

    print("Preview actions:")
    for action in analysis.actions:
        print(f"  - {action}")
    if not args.recreate:
        for view in views:
            if view.name.endswith(RESERVED_SUFFIX):
                print(
                    f"  - Reserved replacement '{view.name}' exists; --write will refuse until it is resumed "
                    "with --write --recreate --journal <path>."
                )
    if analysis.skipped_columns:
        print("Skipped columns:")
        for item in analysis.skipped_columns:
            print(f"  - {item}")
    if analysis.manual_steps:
        print("Manual steps:")
        for item in analysis.manual_steps:
            print(f"  - {item}")
    preview_recreation(args, owner, owner_info.project, resolved.config, analysis)

    if analysis.has_unresolved_required_columns:
        print("ERROR: one or more required fields could not be resolved; no writes were attempted.")
        return base_cli.ExitCode.FAILURE
    return base_cli.ExitCode.SUCCESS

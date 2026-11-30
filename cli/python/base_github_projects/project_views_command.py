"""Read-only preview command for the standard GitHub Project views."""
from __future__ import annotations

import base_cli

from .project_config_resolution import ResolvedProjectConfig, render_config_resolution
from .project_model import ProjectArguments
from .project_operations import ProjectOperations
from .project_views import analyze_project_views
from .project_views_write import preview_recreation, write_project_views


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

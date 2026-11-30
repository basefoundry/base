from __future__ import annotations

import base_cli

from .project_config_resolution import ResolvedProjectConfig, render_config_resolution, resolve_project_config
from .project_model import Finding, ProjectArguments
from .project_errors import ProjectError, ProjectTransportError
from .project_operations import ProjectOperations
from .project_schema import render_legacy_schema_fields, schema_for_config
from .project_views import analyze_project_views


def doctor_command(
    args: ProjectArguments, ops: ProjectOperations, *, resolved: ResolvedProjectConfig | None = None
) -> int:
    owner = ops.require_owner(args)
    resolved = resolved or resolve_project_config(args, owner)
    schema = schema_for_config(args, resolved.config)
    owner_info = ops.find_owner_and_project(owner, args.project_title or "")
    if owner_info.project is None:
        render_config_resolution(resolved)
        print(f"MISSING Project {args.project_title}")
        return base_cli.ExitCode.FAILURE
    fields = ops.fetch_project_fields(owner_info.project.project_id)
    workflows = ops.fetch_project_workflows(owner_info.project.project_id)
    view_error: ProjectError | None = None
    try:
        views = ops.fetch_project_views(owner_info.project.project_id)
    except ProjectTransportError:
        raise
    except ProjectError as exc:
        views = ()
        view_error = exc

    render_config_resolution(resolved)
    render_legacy_schema_fields(fields, schema)
    status_findings = ops.compare_schema(fields, schema) + tuple(
        Finding(
            "workflow",
            workflow.name,
            "Enabled; it writes Status outside DESIGN §5.2. "
            "Turn it off in the Project's Workflows settings.",
        )
        for workflow in workflows
        if workflow.name == "Pull request linked to issue" and workflow.enabled
    )
    for finding in status_findings:
        separator = " " if finding.status == "workflow" else ""
        print(f"{finding.status.upper():<8}{separator}{finding.name}  {finding.message}")
    if view_error is not None:
        print(f"WARNING  Project view readback unavailable; schema result is unchanged: {view_error}")
    else:
        view_analysis = analyze_project_views(fields, views, resolved.config)
        for finding in view_analysis.findings:
            print(f"{finding.status.upper():<16}{finding.name}  {finding.message}")
    if not status_findings:
        print(f"OK      Project {args.project_title}")
    return base_cli.ExitCode.FAILURE if status_findings else base_cli.ExitCode.SUCCESS

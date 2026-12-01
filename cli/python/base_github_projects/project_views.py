"""Read-only reconciliation model for Base's standard GitHub Project views."""
from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass
from typing import cast

from .project_config import ProjectConfig
from .project_field_resolution import resolve_project_field
from .project_model import Finding, ProjectField, ProjectView, ProjectViewField, ProjectViewSort

BACKLOG_FILTER = 'is:issue is:open status:"Backlog"'
ISSUE_FIELD_COLUMNS = {"Priority", "Effort", "Risk tier", "Start date", "Target date"}
UNSET_SKIPPED_COLUMNS = {"Risk tier", "Start date", "Target date"}
REST_UNSUPPORTED_VIEW_DATA_TYPES = {"CREATED", "UPDATED", "CLOSED"}


@dataclass(frozen=True)
class ViewSortSpec:
    field: str
    direction: str


@dataclass(frozen=True)
class ProjectViewSpec:
    name: str
    layout: str
    filter: str | None
    columns: tuple[str, ...]
    group_by: tuple[str, ...] = ()
    vertical_group_by: tuple[str, ...] = ()
    sort_by: tuple[ViewSortSpec, ...] = ()
    manual_items: tuple[str, ...] = ()


STANDARD_VIEW_SPECS = (
    ProjectViewSpec(
        "Backlog",
        "TABLE_LAYOUT",
        BACKLOG_FILTER,
        (
            "Title", "Priority", "Risk tier", "Effort", "Created", "Target date", "Milestone",
            "Area", "Initiative", "Updated",
        ),
        group_by=("Effort",),
        sort_by=(ViewSortSpec("Priority", "ASC"),),
    ),
    ProjectViewSpec(
        "By Status",
        "TABLE_LAYOUT",
        None,
        (
            "Title", "Linked pull requests", "Status", "Priority", "Effort", "Risk tier",
            "Milestone", "Labels", "Created", "Closed", "Area", "Initiative", "Assignees",
            "Start date", "Target date", "Updated", "Reviewers", "Parent issue",
            "Sub-issues progress", "Repository",
        ),
        group_by=("Status",),
        sort_by=(ViewSortSpec("Closed", "DESC"),),
    ),
    ProjectViewSpec(
        "Board",
        "BOARD_LAYOUT",
        None,
        ("Title", "Assignees", "Status", "Linked pull requests", "Sub-issues progress"),
        vertical_group_by=("Status",),
    ),
    ProjectViewSpec(
        "Roadmap",
        "ROADMAP_LAYOUT",
        None,
        (),
        group_by=("Priority",),
        sort_by=(ViewSortSpec("Target date", "ASC"),),
        manual_items=(
            "Roadmap date fields Start date and Target date are manual settings; "
            "the API does not expose their configuration.",
            "View column widths are manual settings; the API does not expose them.",
        ),
    ),
)


@dataclass(frozen=True)
class ViewAnalysis:
    findings: tuple[Finding, ...]
    actions: tuple[str, ...]
    manual_steps: tuple[str, ...]
    skipped_columns: tuple[str, ...]
    has_unresolved_required_columns: bool = False


@dataclass(frozen=True)
class ResolvedViewSpec:
    columns: tuple[ProjectViewField, ...]
    skipped_column_names: tuple[str, ...]
    unresolved_required_columns: tuple[str, ...]
    group_by: tuple[ProjectViewField, ...]
    vertical_group_by: tuple[ProjectViewField, ...]
    sort_by: tuple[tuple[ProjectViewField, str], ...]
    skipped_columns: tuple[str, ...]
    skipped_group_by: tuple[str, ...]
    skipped_vertical_group_by: tuple[str, ...]
    skipped_sort: tuple[str, ...]
    manual_group_by: tuple[ProjectViewField, ...]
    manual_vertical_group_by: tuple[ProjectViewField, ...]
    manual_sort: tuple[tuple[ProjectViewField, str], ...]


def analyze_project_views(
    fields: Iterable[ProjectField],
    views: Iterable[ProjectView],
    config: ProjectConfig,
) -> ViewAnalysis:
    """Compare observed views with the declarative spec without making writes."""
    fields = tuple(fields)
    views = tuple(views)
    views_by_name: dict[str, list[ProjectView]] = {}
    for view in views:
        views_by_name.setdefault(view.name, []).append(view)

    findings: list[Finding] = []
    actions: list[str] = []
    manual_steps: list[str] = []
    skipped: list[str] = []
    unresolved_required_columns = False
    expected_names = {spec.name for spec in STANDARD_VIEW_SPECS}

    for view in views:
        if view.name not in expected_names:
            findings.append(
                Finding("view-unmanaged", view.name, "View is outside the Base standard and is left unmanaged.")
            )
            actions.append(f"Leave unmanaged view '{view.name}' unchanged.")

    for spec in STANDARD_VIEW_SPECS:
        view_findings, view_actions, view_manual, view_skipped, view_unresolved = _analyze_standard_view(
            spec, views_by_name.get(spec.name, []), fields, config
        )
        findings.extend(view_findings)
        actions.extend(view_actions)
        manual_steps.extend(view_manual)
        skipped.extend(view_skipped)
        unresolved_required_columns = unresolved_required_columns or view_unresolved

    return ViewAnalysis(
        tuple(findings), tuple(actions), tuple(manual_steps), tuple(skipped), unresolved_required_columns
    )


def _analyze_standard_view(
    spec: ProjectViewSpec,
    matches: list[ProjectView],
    fields: tuple[ProjectField, ...],
    config: ProjectConfig,
) -> tuple[list[Finding], list[str], list[str], list[str], bool]:
    findings: list[Finding] = []
    actions: list[str] = []
    manual_steps: list[str] = []
    view_skipped: list[str] = []
    view = matches[0] if matches else None

    if view is None:
        findings.append(Finding("view-missing", spec.name, "Standard view is missing."))
        actions.append(f"Would create {spec.name} ({spec.layout}); its new view URL would differ.")
    elif len(matches) > 1:
        findings.append(Finding("view-drift", spec.name, f"Found {len(matches)} views with this standard name."))

    resolved = _resolve_view_spec(spec, fields, config)
    manual_findings, discovered_manual_steps, actual_manual = _manual_findings(spec, view, fields, resolved)
    findings.extend(manual_findings)
    manual_steps.extend(discovered_manual_steps)
    view_skipped = list(dict.fromkeys(
        resolved.skipped_columns
        + resolved.skipped_group_by
        + resolved.skipped_vertical_group_by
        + resolved.skipped_sort
    ))
    for message in view_skipped:
        findings.append(Finding("view-skipped", spec.name, message))

    if view is not None:
        visible_drift = _visible_view_drift(spec, view, resolved)
        if visible_drift:
            findings.append(Finding("view-drift", spec.name, visible_drift))
            actions.append(f"Would update {spec.name} in place; its URL stays the same ({visible_drift}).")
        elif view_skipped:
            actions.append(f"No resolvable layout, filter or visible-column changes needed for {spec.name}.")
        else:
            actions.append(f"No layout, filter or visible-column changes needed for {spec.name}.")

        deferred = _deferred_view_settings(view, resolved, actual_manual)
        if deferred:
            message = ", ".join(deferred) + "; changing them requires view recreation."
            findings.append(Finding("view-deferred", spec.name, message))
            actions.append(
                f"Change {spec.name} {', '.join(deferred)} by recreating the view with "
                "`basectl gh project views --write --recreate --journal <path>`; "
                "a replacement would get a new URL."
            )
    elif view_skipped:
        actions.append(f"Skipped unresolved columns for missing {spec.name} view; see findings.")

    return (
        findings,
        actions,
        manual_steps,
        [f"{spec.name}: {item}" for item in view_skipped],
        bool(resolved.unresolved_required_columns),
    )


def _manual_findings(
    spec: ProjectViewSpec,
    view: ProjectView | None,
    fields: tuple[ProjectField, ...],
    resolved: ResolvedViewSpec,
) -> tuple[list[Finding], list[str], tuple[tuple[str, ProjectViewField, str | None], ...]]:
    findings: list[Finding] = []
    steps: list[str] = []
    actual_manual = _manual_view_settings(view, fields) if view is not None else ()
    settings = [
        (key, field.name, direction)
        for key, field, direction in actual_manual
        if not _manual_key_exists(key, field, direction, resolved)
    ]
    settings.extend(("item", item, None) for item in spec.manual_items)
    settings.extend(("group", field.name, None) for field in resolved.manual_group_by)
    settings.extend(("vertical", field.name, None) for field in resolved.manual_vertical_group_by)
    settings.extend(("sort", field.name, direction) for field, direction in resolved.manual_sort)
    for kind, name, direction in settings:
        message = name if kind == "item" else _manual_message(kind, name, direction)
        steps.append(f"{spec.name}: {message}")
        findings.append(Finding("view-manual", spec.name, message))
    return findings, steps, actual_manual


def _resolve_view_spec(
    spec: ProjectViewSpec, fields: tuple[ProjectField, ...], config: ProjectConfig
) -> ResolvedViewSpec:
    columns, skipped_columns, skipped_column_names, unresolved_required_columns = _resolve_names(
        spec.columns, fields, config
    )
    group_by, skipped_group_by, _, _ = _resolve_names(spec.group_by, fields, config)
    manual_group_by = tuple(field for field in group_by if field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES)
    group_by = tuple(field for field in group_by if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES)
    vertical_group_by, skipped_vertical_group_by, _, _ = _resolve_names(spec.vertical_group_by, fields, config)
    manual_vertical_group_by = tuple(
        field for field in vertical_group_by if field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES
    )
    vertical_group_by = tuple(
        field for field in vertical_group_by if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
    )
    sort_by: list[tuple[ProjectViewField, str]] = []
    manual_sort: list[tuple[ProjectViewField, str]] = []
    skipped_sort: list[str] = []
    for item in spec.sort_by:
        field, reason = resolve_view_field(item.field, fields, config)
        if field is None:
            skipped_sort.append(f"{item.field}: {reason}")
        elif field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES:
            manual_sort.append((field, item.direction))
        else:
            sort_by.append((field, item.direction))
    return ResolvedViewSpec(
        columns=columns,
        skipped_column_names=tuple(skipped_column_names),
        unresolved_required_columns=tuple(unresolved_required_columns),
        group_by=group_by,
        vertical_group_by=vertical_group_by,
        sort_by=tuple(sort_by),
        skipped_columns=tuple(skipped_columns),
        skipped_group_by=tuple(skipped_group_by),
        skipped_vertical_group_by=tuple(skipped_vertical_group_by),
        skipped_sort=tuple(skipped_sort),
        manual_group_by=manual_group_by,
        manual_vertical_group_by=manual_vertical_group_by,
        manual_sort=tuple(manual_sort),
    )


def _visible_view_drift(
    spec: ProjectViewSpec,
    view: ProjectView,
    resolved: ResolvedViewSpec,
) -> str | None:
    drift: list[str] = []
    if view.layout != spec.layout:
        drift.append(f"layout is {view.layout}; expected {spec.layout}")
    if view.filter != spec.filter:
        drift.append(f"filter is {view.filter!r}; expected {spec.filter!r}")
    skipped_names = set(resolved.skipped_column_names)
    visible_fields = tuple(field for field in view.visible_fields if field.name not in skipped_names)
    if _field_ids(visible_fields) != _field_ids(resolved.columns):
        drift.append(
            "visible columns differ (expected "
            + _render_names(resolved.columns)
            + "; found "
            + _render_names(visible_fields)
            + ")"
        )
    return "; ".join(drift) if drift else None


def _deferred_view_settings(
    view: ProjectView,
    resolved: ResolvedViewSpec,
    actual_manual: tuple[tuple[str, ProjectViewField, str | None], ...] = (),
) -> list[str]:
    settings: list[str] = []
    manual_group_ids = set(_field_ids(resolved.manual_group_by)) | {
        field.field_id for kind, field, _direction in actual_manual if kind == "group"
    }
    manual_vertical_ids = set(_field_ids(resolved.manual_vertical_group_by)) | {
        field.field_id for kind, field, _direction in actual_manual if kind == "vertical"
    }
    manual_sort_ids = set(_field_ids(tuple(field for field, _direction in resolved.manual_sort))) | {
        field.field_id for kind, field, _direction in actual_manual if kind == "sort"
    }
    observed_group = tuple(field for field in view.group_by_fields if field.field_id not in manual_group_ids)
    observed_vertical = tuple(
        field for field in view.vertical_group_by_fields if field.field_id not in manual_vertical_ids
    )
    observed_sort = tuple(sort for sort in view.sort_by_fields if sort.field.field_id not in manual_sort_ids)
    group_drift = not resolved.skipped_group_by and _field_ids(observed_group) != _field_ids(resolved.group_by)
    vertical_drift = not resolved.skipped_vertical_group_by and _field_ids(observed_vertical) != _field_ids(
        resolved.vertical_group_by
    )
    sort_drift = not resolved.skipped_sort and _sort_values(observed_sort) != tuple(
        (field.field_id, direction) for field, direction in resolved.sort_by
    )
    if group_drift:
        settings.append("grouping")
    if vertical_drift:
        settings.append("board columns")
    if sort_drift:
        settings.append("sort")
    return settings


def _manual_view_settings(
    view: ProjectView, fields: tuple[ProjectField, ...]
) -> tuple[tuple[str, ProjectViewField, str | None], ...]:
    field_types = {
        (field.field_id, field.is_issue_field): field.data_type
        for field in fields
    }
    manual: list[tuple[str, ProjectViewField, str | None]] = []
    for kind, view_fields in (
        ("group", view.group_by_fields),
        ("vertical", view.vertical_group_by_fields),
    ):
        for field in view_fields:
            data_type = field_types.get((field.field_id, field.is_issue_field), field.data_type)
            if data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES:
                manual.append((kind, field, None))
    for sort in view.sort_by_fields:
        field = sort.field
        data_type = field_types.get((field.field_id, field.is_issue_field), field.data_type)
        if data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES:
            manual.append(("sort", field, sort.direction))
    return tuple(manual)


def _manual_key_exists(
    key: str,
    field: ProjectViewField,
    direction: str | None,
    resolved: ResolvedViewSpec,
) -> bool:
    if key == "group":
        return any(item.field_id == field.field_id for item in resolved.manual_group_by)
    if key == "vertical":
        return any(item.field_id == field.field_id for item in resolved.manual_vertical_group_by)
    return any(item.field_id == field.field_id and item_direction == direction
               for item, item_direction in resolved.manual_sort)


def _manual_message(kind: str, name: str, direction: str | None = None) -> str:
    if kind == "group":
        detail = f"Grouping by {name}"
    elif kind == "vertical":
        detail = f"Board grouping by {name}"
    else:
        detail = f"Sort by {name} {direction}"
    return f"{detail} is manual; set it in the UI because the API cannot set it."


def resolve_view_field(
    name: str, fields: tuple[ProjectField, ...], config: ProjectConfig
) -> tuple[ProjectViewField | None, str | None]:
    """Resolve a named view role according to the configured field-source mode."""
    if name in UNSET_SKIPPED_COLUMNS and config.field_source is None:
        return None, "field_source is unset; this column is not read or guessed"
    if name in ISSUE_FIELD_COLUMNS:
        if name in {"Priority", "Effort"} and config.field_source in {None, "project_fields"}:
            project_name = "Priority" if name == "Priority" else "Size"
            resolved = cast(ProjectField | None, resolve_project_field(fields, project_name))
            reason = None if resolved is not None else f"Project field {project_name} is unavailable"
            return _as_view_field(resolved), reason
        issue = next((field for field in fields if field.name == name and field.is_issue_field), None)
        if issue is None:
            return None, f"issue field '{name}' is unavailable"
        return _as_view_field(issue), None

    resolved = cast(ProjectField | None, resolve_project_field(fields, name))
    if resolved is None:
        return None, f"Project field '{name}' is unavailable"
    return _as_view_field(resolved), None


def _resolve_names(
    names: tuple[str, ...], fields: tuple[ProjectField, ...], config: ProjectConfig
) -> tuple[tuple[ProjectViewField, ...], list[str], list[str], list[str]]:
    resolved: list[ProjectViewField] = []
    skipped: list[str] = []
    skipped_names: list[str] = []
    unresolved_required: list[str] = []
    for name in names:
        field, reason = resolve_view_field(name, fields, config)
        if field is None:
            skipped.append(f"{name}: {reason}")
            skipped_names.append(name)
            if not (config.field_source is None and name in UNSET_SKIPPED_COLUMNS):
                unresolved_required.append(name)
        else:
            resolved.append(field)
    return tuple(resolved), skipped, skipped_names, unresolved_required


def _as_view_field(field: ProjectField | None) -> ProjectViewField | None:
    if field is None:
        return None
    return ProjectViewField(
        field_id=field.field_id,
        name=field.name,
        is_issue_field=field.is_issue_field,
        data_type=field.data_type,
    )


def _field_ids(fields: tuple[ProjectViewField, ...]) -> tuple[str, ...]:
    return tuple(field.field_id for field in fields)


def _sort_values(sorts: tuple[ProjectViewSort, ...]) -> tuple[tuple[str, str], ...]:
    return tuple((sort.field.field_id, sort.direction) for sort in sorts)


def _render_names(fields: tuple[ProjectViewField, ...]) -> str:
    return ", ".join(field.name for field in fields) or "(none)"

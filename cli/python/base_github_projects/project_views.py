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
    *,
    specs: tuple[ProjectViewSpec, ...] | None = None,
) -> ViewAnalysis:
    """Compare observed views with the declarative spec without making writes."""
    specs = STANDARD_VIEW_SPECS if specs is None else specs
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
    expected_names = {spec.name for spec in specs}

    for view in views:
        if view.name not in expected_names:
            findings.append(
                Finding("view-unmanaged", view.name, "View is outside the Base standard and is left unmanaged.")
            )
            actions.append(f"Leave unmanaged view '{view.name}' unchanged.")

    for spec in specs:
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
    expected_groups = _ordered_fields(spec.group_by, resolved.group_by, resolved.manual_group_by)
    expected_vertical = _ordered_fields(
        spec.vertical_group_by, resolved.vertical_group_by, resolved.manual_vertical_group_by
    )
    expected_sorts = _ordered_sorts(spec, resolved)

    messages = list(spec.manual_items)
    if resolved.manual_group_by:
        current = view.group_by_fields if view is not None else ()
        messages.append(_manual_state_message("group", expected_groups, current, view))
    if resolved.manual_vertical_group_by:
        current = view.vertical_group_by_fields if view is not None else ()
        messages.append(_manual_state_message("vertical", expected_vertical, current, view))
    if resolved.manual_sort:
        current = view.sort_by_fields if view is not None else ()
        messages.append(_manual_state_message("sort", expected_sorts, current, view))

    spec_names = {
        "group": set(spec.group_by),
        "vertical": set(spec.vertical_group_by),
        "sort": {item.field for item in spec.sort_by},
    }
    spec_has_manual = {
        "group": bool(resolved.manual_group_by),
        "vertical": bool(resolved.manual_vertical_group_by),
        "sort": bool(resolved.manual_sort),
    }
    expected = {
        "group": expected_groups,
        "vertical": expected_vertical,
        "sort": expected_sorts,
    }
    follow_up_by_index = _manual_follow_up_by_index(
        view, actual_manual, expected, spec_names, spec_has_manual
    )

    for index, (kind, field, direction) in enumerate(actual_manual):
        if spec_has_manual[kind] or field.name in spec_names[kind]:
            continue
        message = _remove_manual_message(kind, field.name, direction)
        if index in follow_up_by_index:
            message += " " + follow_up_by_index[index]
        messages.append(message)

    for message in messages:
        steps.append(f"{spec.name}: {message}")
        findings.append(Finding("view-manual", spec.name, message))
    return findings, steps, actual_manual


def _manual_follow_up_by_index(
    view: ProjectView | None,
    actual_manual: tuple[tuple[str, ProjectViewField, str | None], ...],
    expected: dict[str, tuple[ProjectViewField, ...] | tuple[tuple[ProjectViewField, str], ...]],
    spec_names: dict[str, set[str]],
    spec_has_manual: dict[str, bool],
) -> dict[int, str]:
    follow_up_by_index: dict[int, str] = {}
    if view is None:
        return follow_up_by_index
    for kind, expected_entries in expected.items():
        entries = [
            (index, field, direction)
            for index, (entry_kind, field, direction) in enumerate(actual_manual)
            if entry_kind == kind and field.name not in spec_names[kind]
        ]
        if entries and not spec_has_manual[kind]:
            remaining, target = _remaining_manual_setting(view, kind, entries, expected_entries)
            if remaining != target:
                follow_up_by_index[entries[-1][0]] = _manual_follow_up_message(kind, expected_entries)
    return follow_up_by_index


def _remaining_manual_setting(
    view: ProjectView,
    kind: str,
    entries: list[tuple[int, ProjectViewField, str | None]],
    expected_entries: tuple[ProjectViewField, ...] | tuple[tuple[ProjectViewField, str], ...],
) -> tuple[tuple[str, ...] | tuple[tuple[str, str], ...], tuple[str, ...] | tuple[tuple[str, str], ...]]:
    if kind == "sort":
        removed_sorts = {
            (field.field_id, direction) for _index, field, direction in entries
        }
        remaining = tuple(
            (item.field.field_id, item.direction)
            for item in view.sort_by_fields
            if (item.field.field_id, item.direction) not in removed_sorts
        )
        target = tuple((field.field_id, direction) for field, direction in expected_entries)
        return remaining, target

    view_fields = view.group_by_fields if kind == "group" else view.vertical_group_by_fields
    removed_fields = {field.field_id for _index, field, _direction in entries}
    remaining = tuple(field.field_id for field in view_fields if field.field_id not in removed_fields)
    target = tuple(field.field_id for field in expected_entries)
    return remaining, target


def _ordered_fields(
    names: tuple[str, ...],
    configurable: tuple[ProjectViewField, ...],
    manual: tuple[ProjectViewField, ...],
) -> tuple[ProjectViewField, ...]:
    by_name = {field.name: field for field in (*configurable, *manual)}
    return tuple(by_name[name] for name in names if name in by_name)


def _ordered_sorts(
    spec: ProjectViewSpec, resolved: ResolvedViewSpec
) -> tuple[tuple[ProjectViewField, str], ...]:
    by_name = {field.name: (field, direction) for field, direction in (*resolved.sort_by, *resolved.manual_sort)}
    return tuple(by_name[item.field] for item in spec.sort_by if item.field in by_name)


def _manual_state_message(
    kind: str,
    expected: tuple[ProjectViewField, ...] | tuple[tuple[ProjectViewField, str], ...],
    current: tuple[ProjectViewField, ...] | tuple[ProjectViewSort, ...],
    view: ProjectView | None,
) -> str:
    if kind == "sort":
        expected_text = ", ".join(f"{field.name} {direction}" for field, direction in expected)
        current_text = ", ".join(f"{item.field.name} {item.direction}" for item in current)
        matches = tuple((field.field_id, direction) for field, direction in expected) == tuple(
            (item.field.field_id, item.direction) for item in current
        )
        prefix = "Sort by"
        current_verb = "sorts by"
    else:
        expected_text = ", ".join(field.name for field in expected)
        current_text = ", ".join(field.name for field in current)
        matches = tuple(field.field_id for field in expected) == tuple(field.field_id for field in current)
        prefix = "Grouping by" if kind == "group" else "Board grouping by"
        current_verb = "groups by" if kind == "group" else "uses board columns"

    if view is not None and matches:
        return f"{prefix} {expected_text} is a manual setting; the view already has it."
    if kind == "sort":
        if not current_text:
            current_description = "the view has no sort"
        else:
            current_description = f"the view currently sorts by {current_text}"
        return f"Set sort to {expected_text} in the UI; {current_description}."
    if not current_text:
        current_description = "the view has no grouping"
    else:
        current_description = f"the view currently {current_verb} {current_text}"
    setting_name = "grouping" if kind == "group" else "board columns"
    return f"Set {setting_name} to {expected_text} in the UI; {current_description}."


def _remove_manual_message(kind: str, name: str, direction: str | None) -> str:
    if kind == "sort":
        return f"Remove the sort by {name} {direction} in the UI; the spec doesn't include it."
    if kind == "group":
        return f"Remove the grouping by {name} in the UI; the spec doesn't include it."
    return f"Remove {name} from the board columns in the UI; the spec doesn't include it."


def _manual_follow_up_message(
    kind: str,
    expected: tuple[ProjectViewField, ...] | tuple[tuple[ProjectViewField, str], ...],
) -> str:
    if kind == "sort":
        if not expected:
            return "Then remove the remaining sort in the UI."
        setting = ", ".join(f"{field.name} {direction}" for field, direction in expected)
        return f"Then set the sort to {setting} in the UI."
    if not expected:
        setting_name = "grouping" if kind == "group" else "board columns"
        return f"Then remove the remaining {setting_name} in the UI."
    setting = ", ".join(field.name for field in expected)
    if kind == "group":
        return f"Then set the grouping to {setting} in the UI."
    return f"Then set the board columns to {setting} in the UI."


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
    manual_group_setting = bool(resolved.manual_group_by) or any(
        kind == "group" for kind, _field, _direction in actual_manual
    )
    manual_vertical_setting = bool(resolved.manual_vertical_group_by) or any(
        kind == "vertical" for kind, _field, _direction in actual_manual
    )
    manual_sort_setting = bool(resolved.manual_sort) or any(
        kind == "sort" for kind, _field, _direction in actual_manual
    )
    group_drift = not manual_group_setting and not resolved.skipped_group_by and _field_ids(
        view.group_by_fields
    ) != _field_ids(resolved.group_by)
    vertical_drift = not manual_vertical_setting and not resolved.skipped_vertical_group_by and _field_ids(
        view.vertical_group_by_fields
    ) != _field_ids(resolved.vertical_group_by)
    sort_drift = not manual_sort_setting and not resolved.skipped_sort and _sort_values(view.sort_by_fields) != tuple(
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

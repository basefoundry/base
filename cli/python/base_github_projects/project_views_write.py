"""Write and safely recreate Base's standard GitHub Project views."""
# pylint: disable=too-many-lines
from __future__ import annotations

import json
import os
import stat
from dataclasses import dataclass, replace
from functools import partial
from pathlib import Path
from typing import Any

import base_cli

from .project_config import ProjectConfig
from .project_errors import ProjectError
from .project_model import ProjectArguments, ProjectField, ProjectInfo, ProjectView, ProjectViewField, ProjectViewSort
from .project_operations import ProjectOperations
from .project_views import (
    REST_UNSUPPORTED_VIEW_DATA_TYPES,
    STANDARD_VIEW_SPECS,
    ProjectViewSpec,
    ResolvedViewSpec,
    ViewAnalysis,
    ViewSortSpec,
    _resolve_view_spec,
    resolve_view_field,
    _visible_view_drift,
    analyze_project_views,
)

JOURNAL_VERSION = 1
RESERVED_SUFFIX = " (basectl replacement)"


@dataclass(frozen=True)
class ViewTarget:
    name: str
    layout: str
    filter: str | None
    columns: tuple[ProjectViewField, ...]
    group_by: tuple[ProjectViewField, ...]
    vertical_group_by: tuple[ProjectViewField, ...]
    sort_by: tuple[tuple[ProjectViewField, str], ...]
    skipped_columns: tuple[str, ...] = ()
    skipped_group_by: tuple[str, ...] = ()
    skipped_vertical_group_by: tuple[str, ...] = ()
    skipped_sort: tuple[str, ...] = ()
    manual_group_by: tuple[ProjectViewField, ...] = ()
    manual_vertical_group_by: tuple[ProjectViewField, ...] = ()
    manual_sort: tuple[tuple[ProjectViewField, str], ...] = ()


@dataclass(frozen=True)
class RecreationContext:
    project: ProjectInfo
    fields: tuple[ProjectField, ...]
    ops: ProjectOperations
    rest_field_ids: dict[tuple[str, bool], int]


@dataclass
class JournalEntry:
    capture: dict[str, Any]
    events: list[dict[str, Any]]
    capture_line: int

    @property
    def original_id(self) -> str:
        return str(self.capture["original_view_id"])

    @property
    def state(self) -> str:
        return str(self.events[-1]["type"]) if self.events else "capture"

    @property
    def replacement_id(self) -> str | None:
        for event in reversed(self.events):
            value = event.get("replacement_view_id")
            if value:
                return str(value)
        return None


class ViewJournal:
    def __init__(self, path: Path, header: dict[str, Any], records: list[dict[str, Any]]) -> None:
        self.path = path
        self.header = header
        self.records = records

    @classmethod
    def open_existing(
        cls,
        path: Path,
        *,
        owner: str,
        project: ProjectInfo,
        config: ProjectConfig,
    ) -> "ViewJournal | None":
        if not path.exists():
            if path.parent != Path(".") and not path.parent.is_dir():
                raise ProjectError(f"Journal parent directory does not exist: {path.parent}")
            return None
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeError) as exc:
            raise ProjectError(f"Could not read view journal '{path}': {exc}") from exc
        if not lines:
            raise ProjectError(f"View journal '{path}' is empty or invalid.")
        records: list[dict[str, Any]] = []
        for number, line in enumerate(lines, 1):
            try:
                record = json.loads(line)
            except json.JSONDecodeError as exc:
                raise ProjectError(f"View journal '{path}' has invalid JSON on line {number}.") from exc
            if not isinstance(record, dict) or not isinstance(record.get("type"), str):
                raise ProjectError(f"View journal '{path}' has an invalid record on line {number}.")
            records.append(record)
        header = records[0]
        expected = _journal_header(owner, project, config)
        expected.pop("basectl_version", None)
        if header.get("type") != "header" or any(header.get(key) != value for key, value in expected.items()):
            raise ProjectError(
                f"View journal '{path}' belongs to a different owner, Project, field-source mode, or format."
            )
        if any(record.get("type") == "header" for record in records[1:]):
            raise ProjectError(f"View journal '{path}' contains more than one header.")
        return cls(path, header, records)

    @classmethod
    def create(
        cls,
        path: Path,
        *,
        owner: str,
        project: ProjectInfo,
        config: ProjectConfig,
    ) -> "ViewJournal":
        header = _journal_header(owner, project, config)
        if path.parent != Path(".") and not path.parent.is_dir():
            raise ProjectError(f"Journal parent directory does not exist: {path.parent}")
        try:
            descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, stat.S_IRUSR | stat.S_IWUSR)
        except FileExistsError as exc:
            raise ProjectError(f"View journal already exists: {path}") from exc
        except OSError as exc:
            raise ProjectError(f"Could not create view journal '{path}': {exc}") from exc
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            _write_json_line(stream, header)
        return cls(path, header, [header])

    def entries(self) -> dict[str, JournalEntry]:
        entries: dict[str, JournalEntry] = {}
        for line_number, record in enumerate(self.records[1:], 2):
            kind = record.get("type")
            if kind == "capture":
                original_id = str(record.get("original_view_id", ""))
                if not original_id:
                    raise ProjectError(f"View journal '{self.path}' has a capture without an original view id.")
                entries[original_id] = JournalEntry(record, [], line_number)
            elif kind in _JOURNAL_EVENTS:
                original_id = str(record.get("original_view_id", ""))
                if original_id not in entries:
                    raise ProjectError(f"View journal '{self.path}' has {kind} before its capture.")
                entries[original_id].events.append(record)
            else:
                raise ProjectError(f"View journal '{self.path}' has an unknown record type on line {line_number}.")
        return entries

    def append(self, record: dict[str, Any]) -> None:
        try:
            descriptor = os.open(self.path, os.O_WRONLY | os.O_APPEND)
            with os.fdopen(descriptor, "a", encoding="utf-8") as stream:
                _write_json_line(stream, record)
        except OSError as exc:
            raise ProjectError(f"Could not append to view journal '{self.path}': {exc}") from exc
        self.records.append(record)


_JOURNAL_EVENTS = {
    "create_started",
    "replacement_created",
    "replacement_validated",
    "replacement_missing",
    "replacement_deleted",
    "original_deleted",
    "complete",
}


def _journal_header(owner: str, project: ProjectInfo, config: ProjectConfig) -> dict[str, Any]:
    if project.project_number is None:
        raise ProjectError("Project number is required for a recreation journal.")
    return {
        "type": "header",
        "journal_version": JOURNAL_VERSION,
        "owner": owner,
        "project_number": project.project_number,
        "project_id": project.project_id,
        "field_source": config.field_source or "unset",
        "basectl_version": _basectl_version(),
    }


def _basectl_version() -> str:
    root = Path(__file__).resolve().parents[3]
    for filename in ("DEVELOPMENT_VERSION", "VERSION"):
        path = root / filename
        try:
            value = path.read_text(encoding="utf-8").splitlines()[0].strip()
        except (OSError, IndexError):
            continue
        if value:
            return value
    return "unknown"


def _write_json_line(stream: Any, record: dict[str, Any]) -> None:
    stream.write(json.dumps(record, sort_keys=True, separators=(",", ":")) + "\n")
    stream.flush()
    os.fsync(stream.fileno())


def _field_ref(field: ProjectViewField) -> dict[str, Any]:
    return {
        "field_id": field.field_id,
        "name": field.name,
        "is_issue_field": field.is_issue_field,
        "data_type": field.data_type,
    }


def _target_json(target: ViewTarget) -> dict[str, Any]:
    return {
        "name": target.name,
        "layout": target.layout,
        "filter": target.filter,
        "columns": [_field_ref(field) for field in target.columns],
        "group_by": [_field_ref(field) for field in target.group_by],
        "vertical_group_by": [_field_ref(field) for field in target.vertical_group_by],
        "sort_by": [
            {"field": _field_ref(field), "direction": direction}
            for field, direction in target.sort_by
        ],
        "skipped_columns": list(target.skipped_columns),
        "skipped_group_by": list(target.skipped_group_by),
        "skipped_vertical_group_by": list(target.skipped_vertical_group_by),
        "skipped_sort": list(target.skipped_sort),
        "manual_group_by": [_field_ref(field) for field in target.manual_group_by],
        "manual_vertical_group_by": [_field_ref(field) for field in target.manual_vertical_group_by],
        "manual_sort": [
            {"field": _field_ref(field), "direction": direction}
            for field, direction in target.manual_sort
        ],
    }


def _resolve_field_ref(
    raw: dict[str, Any], fields: tuple[ProjectField, ...], *, allow_planned_issue_adds: bool = False,
) -> ProjectViewField:
    field_id = str(raw.get("field_id", ""))
    name = str(raw.get("name", ""))
    is_issue_field = bool(raw.get("is_issue_field", False))
    exact = [field for field in fields if field.field_id == field_id and field.name == name
             and field.is_issue_field == is_issue_field] if field_id else []
    if not field_id:
        exact = [field for field in fields if field.name == name and field.is_issue_field == is_issue_field]
        if not exact and is_issue_field and allow_planned_issue_adds:
            return ProjectViewField("", name, True, str(raw.get("data_type", "")))
    if len(exact) != 1:
        raise ProjectError(f"Journal field '{name}' cannot be resolved uniquely in the Project.")
    field = exact[0]
    if raw.get("data_type") and raw["data_type"] != field.data_type:
        raise ProjectError(f"Journal field '{name}' has an incompatible data type in the Project.")
    return ProjectViewField(field.field_id, field.name, field.is_issue_field, field.data_type)


def _target_from_json(
    raw: dict[str, Any], fields: tuple[ProjectField, ...], *, allow_planned_issue_adds: bool = False,
) -> ViewTarget:
    resolve = partial(_resolve_field_ref, fields=fields, allow_planned_issue_adds=allow_planned_issue_adds)
    group_fields = tuple(resolve(item) for item in raw.get("group_by", []))
    vertical_fields = tuple(resolve(item) for item in raw.get("vertical_group_by", []))
    sort_fields = tuple(
        (resolve(item["field"]), str(item["direction"]))
        for item in raw.get("sort_by", [])
    )
    manual_group = _merge_fields(
        tuple(resolve(item) for item in raw.get("manual_group_by", [])),
        tuple(field for field in group_fields if field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES),
    )
    manual_vertical = _merge_fields(
        tuple(resolve(item) for item in raw.get("manual_vertical_group_by", [])),
        tuple(field for field in vertical_fields if field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES),
    )
    manual_sort = _merge_sorts(
        tuple(
            (resolve(item["field"]), str(item["direction"]))
            for item in raw.get("manual_sort", [])
        ),
        tuple(
            (field, direction)
            for field, direction in sort_fields if field.data_type in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ),
    )
    return ViewTarget(
        name=str(raw["name"]),
        layout=str(raw["layout"]),
        filter=raw.get("filter"),
        columns=tuple(resolve(item) for item in raw.get("columns", [])),
        group_by=tuple(field for field in group_fields if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES),
        vertical_group_by=tuple(
            field for field in vertical_fields if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ),
        sort_by=tuple(
            (field, direction)
            for field, direction in sort_fields if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ),
        skipped_columns=tuple(raw.get("skipped_columns", [])),
        skipped_group_by=tuple(raw.get("skipped_group_by", [])),
        skipped_vertical_group_by=tuple(raw.get("skipped_vertical_group_by", [])),
        skipped_sort=tuple(raw.get("skipped_sort", [])),
        manual_group_by=manual_group,
        manual_vertical_group_by=manual_vertical,
        manual_sort=manual_sort,
    )


def _target_for(
    spec: Any,
    fields: tuple[ProjectField, ...],
    config: ProjectConfig,
    original: ProjectView | None = None,
    planned_issue_adds: frozenset[str] = frozenset(),
) -> ViewTarget:
    resolved = _resolve_view_spec(spec, fields, config)
    actual_manual_group, actual_manual_vertical, actual_manual_sort = _observed_manual_settings(original, fields)
    manual_group = _merge_fields(resolved.manual_group_by, actual_manual_group)
    manual_vertical = _merge_fields(resolved.manual_vertical_group_by, actual_manual_vertical)
    manual_sort = _merge_sorts(resolved.manual_sort, actual_manual_sort)
    current_columns = original.visible_fields if original is not None else ()
    columns: list[ProjectViewField] = []
    skipped_columns: list[str] = []
    for name in spec.columns:
        field, reason = resolve_view_field(name, fields, config)
        if field is not None:
            columns.append(field)
        elif name in planned_issue_adds:
            columns.append(ProjectViewField("", name, True))
        else:
            skipped_columns.append(f"{name}: {reason}")
            preserved = [item for item in current_columns if item.name == name]
            if len(preserved) > 1:
                raise ProjectError(f"Cannot preserve ambiguous skipped column '{name}' in {spec.name}.")
            if preserved:
                columns.append(preserved[0])

    group_by, skipped_group_by = _target_fields(
        tuple(name for name in spec.group_by if name not in {field.name for field in manual_group}),
        resolved.group_by,
        resolved.skipped_group_by,
        planned_issue_adds,
        original.group_by_fields if original else (),
    )
    vertical_group_by, skipped_vertical_group_by = _target_fields(
        tuple(name for name in spec.vertical_group_by if name not in {field.name for field in manual_vertical}),
        resolved.vertical_group_by,
        resolved.skipped_vertical_group_by,
        planned_issue_adds,
        original.vertical_group_by_fields if original else (),
    )
    sort_by, skipped_sort = _target_sort_fields(
        spec.sort_by,
        resolved,
        planned_issue_adds,
        original.sort_by_fields if original else (),
        {field.name for field, _direction in manual_sort},
    )
    return ViewTarget(
        spec.name,
        spec.layout,
        spec.filter,
        tuple(columns),
        group_by,
        vertical_group_by,
        sort_by,
        tuple(skipped_columns),
        skipped_group_by,
        skipped_vertical_group_by,
        skipped_sort,
        manual_group,
        manual_vertical,
        manual_sort,
    )


def _target_fields(
    names: tuple[str, ...],
    resolved_fields: tuple[ProjectViewField, ...],
    skipped_fields: tuple[str, ...],
    planned_issue_adds: frozenset[str],
    current_fields: tuple[ProjectViewField, ...],
) -> tuple[tuple[ProjectViewField, ...], tuple[str, ...]]:
    resolved_by_name = {field.name: field for field in resolved_fields}
    result: list[ProjectViewField] = []
    skipped: list[str] = []
    for name in names:
        field = resolved_by_name.get(name)
        if field is not None:
            result.append(field)
        elif name in planned_issue_adds:
            result.append(ProjectViewField("", name, True))
        else:
            skipped.append(next((item for item in skipped_fields if item.startswith(name + ":")), name))
            preserved = [item for item in current_fields if item.name == name]
            if len(preserved) > 1:
                raise ProjectError(f"Cannot preserve ambiguous skipped grouping field '{name}'.")
            if preserved:
                result.append(preserved[0])
    return (current_fields if skipped else tuple(result)), tuple(skipped)


def _target_sort_fields(
    specs: tuple[Any, ...],
    resolved: ResolvedViewSpec,
    planned_issue_adds: frozenset[str],
    current_sorts: tuple[Any, ...],
    manual_names: set[str],
) -> tuple[tuple[tuple[ProjectViewField, str], ...], tuple[str, ...]]:
    resolved_by_name = {field.name: (field, direction) for field, direction in resolved.sort_by}
    result: list[tuple[ProjectViewField, str]] = []
    skipped: list[str] = []
    for spec in specs:
        if spec.field in manual_names:
            continue
        value = resolved_by_name.get(spec.field)
        if value is not None:
            result.append(value)
        elif spec.field in planned_issue_adds:
            result.append((ProjectViewField("", spec.field, True), spec.direction))
        else:
            skipped.append(
                next((item for item in resolved.skipped_sort if item.startswith(spec.field + ":")), spec.field)
            )
            preserved = next((item for item in current_sorts if item.field.name == spec.field), None)
            if preserved is not None:
                result.append((preserved.field, preserved.direction))
    return (
        tuple((item.field, item.direction) for item in current_sorts) if skipped else tuple(result),
        tuple(skipped),
    )


def _observed_manual_settings(
    view: ProjectView | None,
    fields: tuple[ProjectField, ...],
) -> tuple[
    tuple[ProjectViewField, ...],
    tuple[ProjectViewField, ...],
    tuple[tuple[ProjectViewField, str], ...],
]:
    if view is None:
        return (), (), ()
    field_by_id = {
        (field.field_id, field.is_issue_field): field
        for field in fields
    }

    def manual(field: ProjectViewField) -> ProjectViewField | None:
        source = field_by_id.get((field.field_id, field.is_issue_field))
        data_type = source.data_type if source is not None else field.data_type
        if data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES:
            return None
        return ProjectViewField(field.field_id, field.name, field.is_issue_field, data_type)

    groups = tuple(value for field in view.group_by_fields if (value := manual(field)) is not None)
    vertical = tuple(value for field in view.vertical_group_by_fields if (value := manual(field)) is not None)
    sorts = tuple(
        (value, sort.direction)
        for sort in view.sort_by_fields
        if (value := manual(sort.field)) is not None
    )
    return groups, vertical, sorts


def _merge_fields(*groups: tuple[ProjectViewField, ...]) -> tuple[ProjectViewField, ...]:
    merged: dict[str, ProjectViewField] = {}
    for group in groups:
        merged.update((field.field_id, field) for field in group)
    return tuple(merged.values())


def _merge_sorts(
    *groups: tuple[tuple[ProjectViewField, str], ...],
) -> tuple[tuple[ProjectViewField, str], ...]:
    merged: dict[tuple[str, str], tuple[ProjectViewField, str]] = {}
    for group in groups:
        merged.update(((field.field_id, direction), (field, direction)) for field, direction in group)
    return tuple(merged.values())


def _original_config(view: ProjectView) -> dict[str, Any]:
    return {
        "view_id": view.view_id,
        "number": view.number,
        "name": view.name,
        "url": view.url,
        "layout": view.layout,
        "filter": view.filter,
        "visible_fields": [_field_ref(field) for field in view.visible_fields],
        "group_by": [_field_ref(field) for field in view.group_by_fields],
        "vertical_group_by": [_field_ref(field) for field in view.vertical_group_by_fields],
        "sort_by": [
            {"field": _field_ref(sort.field), "direction": sort.direction}
            for sort in view.sort_by_fields
        ],
    }


def _original_view_from_capture(capture: dict[str, Any]) -> ProjectView:
    raw = capture["original_configuration"]
    return ProjectView(
        name=raw["name"], layout=raw["layout"], filter=raw.get("filter"),
        visible_fields=tuple(ProjectViewField(**field) for field in raw.get("visible_fields", [])),
        group_by_fields=tuple(ProjectViewField(**field) for field in raw.get("group_by", [])),
        vertical_group_by_fields=tuple(ProjectViewField(**field) for field in raw.get("vertical_group_by", [])),
        sort_by_fields=tuple(
            ProjectViewSort(ProjectViewField(**item["field"]), item["direction"])
            for item in raw.get("sort_by", [])
        ),
    )


def _target_from_capture(
    capture: dict[str, Any], fields: tuple[ProjectField, ...], *, allow_planned_issue_adds: bool = False,
) -> ViewTarget:
    return _target_from_json(capture["target"], fields, allow_planned_issue_adds=allow_planned_issue_adds)


def _target_view_matches(view: ProjectView, target: ViewTarget) -> bool:
    return (
        view.layout == target.layout
        and view.filter == target.filter
        and tuple(field.field_id for field in view.visible_fields)
        == tuple(field.field_id for field in target.columns)
        and (
            bool(target.manual_group_by)
            or tuple(field.field_id for field in view.group_by_fields)
            == tuple(field.field_id for field in target.group_by)
        )
        and (
            bool(target.manual_vertical_group_by)
            or tuple(field.field_id for field in view.vertical_group_by_fields)
            == tuple(field.field_id for field in target.vertical_group_by)
        )
        and (
            bool(target.manual_sort)
            or tuple((sort.field.field_id, sort.direction) for sort in view.sort_by_fields)
            == tuple((field.field_id, direction) for field, direction in target.sort_by)
        )
    )


def _target_view_matches_except_columns(view: ProjectView, target: ViewTarget) -> bool:
    without_columns = ViewTarget(
        name=target.name,
        layout=target.layout,
        filter=target.filter,
        columns=tuple(field for field in view.visible_fields),
        group_by=target.group_by,
        vertical_group_by=target.vertical_group_by,
        sort_by=target.sort_by,
        skipped_columns=target.skipped_columns,
        skipped_group_by=target.skipped_group_by,
        skipped_vertical_group_by=target.skipped_vertical_group_by,
        skipped_sort=target.skipped_sort,
        manual_group_by=target.manual_group_by,
        manual_vertical_group_by=target.manual_vertical_group_by,
        manual_sort=target.manual_sort,
    )
    return _target_view_matches(view, without_columns)


def _required_issue_fields(config: ProjectConfig, specs: tuple[ProjectViewSpec, ...]) -> tuple[str, ...]:
    names = {name for spec in specs for name in (*spec.columns, *spec.group_by, *spec.vertical_group_by)}
    names.update(item.field for spec in specs for item in spec.sort_by)
    if config.field_source == "issue_fields":
        candidates = {"Priority", "Effort", "Risk tier", "Start date", "Target date"}
    elif config.field_source == "project_fields":
        candidates = {"Risk tier", "Start date", "Target date"}
    else:
        candidates = set()
    return tuple(sorted(names & candidates))


def _ensure_issue_fields(
    project: ProjectInfo,
    fields: tuple[ProjectField, ...],
    owner: str,
    required: tuple[str, ...],
    ops: ProjectOperations,
) -> tuple[ProjectField, ...]:
    existing = {field.name for field in fields if field.is_issue_field}
    missing = tuple(name for name in required if name not in existing)
    if not missing:
        return fields
    owner_fields = ops.organization_issue_field_node_ids(owner)
    unavailable = [name for name in missing if name not in owner_fields]
    if unavailable:
        raise ProjectError("Organization issue field node ID(s) not found: " + ", ".join(unavailable) + ".")
    for name in missing:
        ops.create_project_issue_field(project.project_id, owner_fields[name])
        print(f"Created Project issue field: {name}")
    return ops.fetch_project_fields(project.project_id)


def _preflight_issue_field_adds(
    owner: str,
    fields: tuple[ProjectField, ...],
    required: tuple[str, ...],
    ops: ProjectOperations,
) -> dict[str, int]:
    existing = {field.name for field in fields if field.is_issue_field}
    missing = tuple(name for name in required if name not in existing)
    if not missing:
        return {}
    available = ops.organization_issue_field_ids(owner)
    unavailable = [name for name in missing if name not in available]
    if unavailable:
        raise ProjectError("Organization issue field(s) not found: " + ", ".join(unavailable) + ".")
    return {name: available[name] for name in missing}


def _rest_field_id_map(
    project: ProjectInfo,
    targets: tuple[ViewTarget, ...],
    ops: ProjectOperations,
) -> dict[tuple[str, bool], int]:
    needed = {
        (field.name, field.is_issue_field)
        for target in targets
        for field in (
            *target.columns,
            *target.group_by,
            *target.vertical_group_by,
            *(item[0] for item in target.sort_by),
        )
        if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
    }
    project_fields = ops.fetch_project_fields(project.project_id)
    result: dict[tuple[str, bool], int] = {}
    for field in project_fields:
        key = (field.name, field.is_issue_field)
        if key not in needed:
            continue
        if key in result:
            raise ProjectError(f"GraphQL Project field '{field.name}' is ambiguous for view creation.")
        if field.database_id is None:
            raise ProjectError(f"GraphQL Project field '{field.name}' did not return its numeric database ID.")
        result[key] = field.database_id
    missing = sorted(name for name, issue in needed if (name, issue) not in result)
    if missing:
        raise ProjectError("GraphQL Project field readback is missing view field(s): " + ", ".join(missing) + ".")
    return result


def _rest_view_payload(
    target: ViewTarget,
    *,
    name: str,
    rest_field_ids: dict[tuple[str, bool], int],
) -> dict[str, object]:
    payload: dict[str, object] = {"name": name, "layout": target.layout.removesuffix("_LAYOUT").lower()}
    if target.filter is not None:
        payload["filter"] = target.filter
    if target.layout != "ROADMAP_LAYOUT":
        payload["visible_fields"] = [
            rest_field_ids[(field.name, field.is_issue_field)]
            for field in target.columns if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ]
    if target.group_by:
        values = [
            rest_field_ids[(field.name, field.is_issue_field)]
            for field in target.group_by if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ]
        if values:
            payload["group_by"] = values
    if target.vertical_group_by:
        values = [
            rest_field_ids[(field.name, field.is_issue_field)]
            for field in target.vertical_group_by if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ]
        if values:
            payload["vertical_group_by"] = values
    if target.sort_by:
        values = [
            [rest_field_ids[(field.name, field.is_issue_field)], direction.lower()]
            for field, direction in target.sort_by if field.data_type not in REST_UNSUPPORTED_VIEW_DATA_TYPES
        ]
        if values:
            payload["sort_by"] = values
    return payload


def _graphql_view_updates(target: ViewTarget) -> dict[str, object]:
    updates: dict[str, object] = {"layout": target.layout, "filter": target.filter}
    if target.layout != "ROADMAP_LAYOUT":
        updates["configuration"] = {"visibleFieldIds": [field.field_id for field in target.columns]}
    return updates


def _duplicate_names(views: tuple[ProjectView, ...]) -> tuple[str, ...]:
    counts: dict[str, int] = {}
    for view in views:
        counts[view.name] = counts.get(view.name, 0) + 1
    standard_names = {spec.name for spec in STANDARD_VIEW_SPECS}
    return tuple(name for name, count in counts.items() if count > 1 and name in standard_names)


def _target_deferred_settings(view: ProjectView, target: ViewTarget) -> tuple[str, ...]:
    settings: list[str] = []
    if not target.manual_group_by and not target.skipped_group_by and tuple(
        field.field_id for field in view.group_by_fields
    ) != tuple(field.field_id for field in target.group_by):
        settings.append("grouping")
    if not target.manual_vertical_group_by and not target.skipped_vertical_group_by and tuple(
        field.field_id for field in view.vertical_group_by_fields
    ) != tuple(field.field_id for field in target.vertical_group_by):
        settings.append("board columns")
    target_sort = tuple((field.field_id, direction) for field, direction in target.sort_by)
    current_sort = tuple((item.field.field_id, item.direction) for item in view.sort_by_fields)
    if not target.manual_sort and not target.skipped_sort and current_sort != target_sort:
        settings.append("sort")
    return tuple(settings)


def _set_created_view_columns(ops: ProjectOperations, view_id: str, target: ViewTarget) -> None:
    if target.layout == "ROADMAP_LAYOUT":
        return
    ops.update_project_view(
        view_id,
        {"configuration": {"visibleFieldIds": [field.field_id for field in target.columns]}},
    )


def _journal_path(args: ProjectArguments) -> Path | None:
    return Path(args.journal_path).expanduser() if args.journal_path else None


def _check_reserved_collisions(views: tuple[ProjectView, ...], journal: ViewJournal | None) -> None:
    entries = tuple(
        entry for entry in journal.entries().values() if entry.state != "complete"
    ) if journal is not None else ()
    for view in views:
        if not view.name.endswith(RESERVED_SUFFIX):
            continue
        matching = next(
            (entry for entry in entries if entry.capture.get("original_name", "") + RESERVED_SUFFIX == view.name),
            None,
        )
        if matching is None:
            raise ProjectError(
                f"Unmanaged reserved-name collision '{view.name}' found; no view writes were attempted."
            )
        if view.view_id == matching.replacement_id:
            continue
        recorded_replacement = _current_by_id(views, matching.replacement_id)
        if matching.state == "complete" or (
            recorded_replacement is not None
            and recorded_replacement.name == view.name
            and matching.replacement_id is not None
        ):
            continue
        raise ProjectError(
            f"Unmanaged reserved-name collision '{view.name}' found; no view writes were attempted."
        )


def _all_deferred_targets(
    fields: tuple[ProjectField, ...],
    views: tuple[ProjectView, ...],
    config: ProjectConfig,
    planned_issue_adds: frozenset[str] = frozenset(),
    resumed_names: frozenset[str] = frozenset(),
) -> dict[str, tuple[ProjectView, ViewTarget]]:
    by_name = {view.name: view for view in views}
    targets: dict[str, tuple[ProjectView, ViewTarget]] = {}
    for spec in STANDARD_VIEW_SPECS:
        if spec.name in resumed_names:
            continue
        view = by_name.get(spec.name)
        if view is None:
            continue
        target = _target_for(spec, fields, config, view, planned_issue_adds)
        if _target_deferred_settings(view, target):
            targets[spec.name] = (view, target)
    return targets


def _append_capture(
    journal: ViewJournal,
    view: ProjectView,
    target: ViewTarget,
) -> None:
    if not view.view_id:
        raise ProjectError(f"Cannot journal {view.name}: the view has no node id.")
    if not view.url:
        raise ProjectError(f"Cannot journal {view.name}: GitHub did not return its view URL.")
    journal.append({
        "type": "capture",
        "original_view_id": view.view_id,
        "original_view_number": view.number,
        "original_name": view.name,
        "original_url": view.url,
        "original_configuration": _original_config(view),
        "target": _target_json(target),
    })


def _record_event(journal: ViewJournal, original_id: str, kind: str, **values: Any) -> None:
    journal.append({"type": kind, "original_view_id": original_id, **values})


def _current_by_id(views: tuple[ProjectView, ...], view_id: str | None) -> ProjectView | None:
    return next((view for view in views if view.view_id == view_id), None)


def _create_replacement(
    journal: ViewJournal,
    entry: JournalEntry,
    target: ViewTarget,
    context: RecreationContext,
) -> ProjectView:
    original_id = entry.original_id
    reserved_name = entry.capture["original_name"] + RESERVED_SUFFIX
    _record_event(journal, original_id, "create_started", reserved_name=reserved_name)
    response = context.ops.create_project_view(
        context.project,
        _rest_view_payload(target, name=reserved_name, rest_field_ids=context.rest_field_ids),
    )
    replacement_id = response.get("node_id")
    if not replacement_id:
        raise ProjectError(f"REST did not return the node id for replacement of {entry.capture['original_name']}.")
    _record_event(
        journal,
        original_id,
        "replacement_created",
        replacement_view_id=str(replacement_id),
        replacement_number=response.get("number"),
        replacement_name=response.get("name", reserved_name),
    )
    _set_created_view_columns(context.ops, str(replacement_id), target)
    refreshed = context.ops.fetch_project_views(context.project.project_id)
    replacement = _current_by_id(refreshed, str(replacement_id))
    if replacement is None:
        raise ProjectError(
            f"Replacement for {entry.capture['original_name']} was created but is not yet visible; "
            "rerun with the same journal to resume."
        )
    if not _target_view_matches(replacement, target):
        context.ops.delete_project_view(str(replacement_id))
        _record_event(
            journal,
            original_id,
            "replacement_deleted",
            reason="replacement did not match its journaled spec",
        )
        raise ProjectError(
            f"Replacement for {entry.capture['original_name']} did not match the journaled spec; "
            "the original view was left untouched."
        )
    _record_event(journal, original_id, "replacement_validated", replacement_view_id=str(replacement_id))
    return replacement


# This state machine mirrors the recovery table; keep each transition together for review.
# pylint: disable=too-many-branches,too-many-statements,too-many-return-statements
def _resume_entry(
    journal: ViewJournal,
    entry: JournalEntry,
    views: tuple[ProjectView, ...],
    context: RecreationContext,
) -> tuple[ProjectView, ...]:
    if entry.state == "complete":
        return views
    original_id = entry.original_id
    original = _current_by_id(views, original_id)
    target = _target_from_capture(entry.capture, context.fields)
    if entry.state == "capture":
        if original is None:
            raise ProjectError(
                f"Original view from journal capture line {entry.capture_line} is gone; "
                "no view writes were attempted."
            )
        if _original_config(original) != entry.capture["original_configuration"]:
            _append_capture(journal, original, target)
            entry = journal.entries()[original_id]
    if entry.state in {"capture", "replacement_deleted", "replacement_missing"}:
        if original is None:
            raise ProjectError(
                f"Original view from journal capture line {entry.capture_line} is gone; "
                "no replacement will be created."
            )
        reserved_name = entry.capture["original_name"] + RESERVED_SUFFIX
        if any(view.name == reserved_name for view in views):
            raise ProjectError(
                f"Unrecorded view '{reserved_name}' blocks journal resumption; it was not adopted."
            )
        _create_replacement(journal, entry, target, context)
        entry = journal.entries()[original_id]
        views = context.ops.fetch_project_views(context.project.project_id)
        original = _current_by_id(views, original_id)

    replacement_id = entry.replacement_id
    replacement = _current_by_id(views, replacement_id)
    if replacement is None:
        if replacement_id is None:
            reserved_name = entry.capture["original_name"] + RESERVED_SUFFIX
            if any(view.name == reserved_name for view in views):
                raise ProjectError(
                    f"Unrecorded view '{reserved_name}' blocks journal resumption; it was not adopted."
                )
        if original is None:
            raise ProjectError(
                f"Original and replacement for journal capture line {entry.capture_line} are both gone; "
                "the original configuration remains in the journal."
            )
        _record_event(journal, original_id, "replacement_missing")
        entry = journal.entries()[original_id]
        _create_replacement(journal, entry, target, context)
        entry = journal.entries()[original_id]
        views = context.ops.fetch_project_views(context.project.project_id)
        replacement_id = journal.entries()[original_id].replacement_id
        replacement = _current_by_id(views, replacement_id)
        original = _current_by_id(views, original_id)
    if replacement is None or replacement_id is None:
        raise ProjectError(f"Replacement for journal capture line {entry.capture_line} is not available.")

    repaired_columns = False
    if not _target_view_matches(replacement, target) and _target_view_matches_except_columns(replacement, target):
        repaired_columns = True
        _set_created_view_columns(context.ops, replacement_id, target)
        views = context.ops.fetch_project_views(context.project.project_id)
        replacement = _current_by_id(views, replacement_id)
        original = _current_by_id(views, original_id)

    if replacement is None or not _target_view_matches(replacement, target):
        if original is None:
            raise ProjectError(
                f"Replacement for {entry.capture['original_name']} failed validation after the original was removed; "
                "the replacement was retained for manual recovery."
            )
        if repaired_columns:
            raise ProjectError(
                f"Replacement for {entry.capture['original_name']} still failed column readback after update; "
                "the replacement and original were retained for journal recovery."
            )
        context.ops.delete_project_view(replacement_id)
        _record_event(
            journal,
            original_id,
            "replacement_deleted",
            reason="replacement failed resumed validation",
        )
        raise ProjectError(
            f"Replacement for {entry.capture['original_name']} failed validation; "
            "the original view was left untouched."
        )
    if entry.state not in {"replacement_validated", "original_deleted"}:
        _record_event(journal, original_id, "replacement_validated", replacement_view_id=replacement_id)

    if original is not None:
        context.ops.delete_project_view(original_id)
        _record_event(journal, original_id, "original_deleted", replacement_view_id=replacement_id)
    elif entry.state != "original_deleted":
        _record_event(
            journal,
            original_id,
            "original_deleted",
            replacement_view_id=replacement_id,
            observed_missing=True,
        )

    if replacement.name != entry.capture["original_name"]:
        context.ops.update_project_view(replacement_id, {"name": entry.capture["original_name"]})
    refreshed = context.ops.fetch_project_views(context.project.project_id)
    renamed = _current_by_id(refreshed, replacement_id)
    if renamed is None or renamed.name != entry.capture["original_name"] or not _target_view_matches(renamed, target):
        raise ProjectError(
            f"Replacement for {entry.capture['original_name']} did not pass final readback; "
            "rerun with the same journal to resume."
        )
    _record_event(
        journal,
        original_id,
        "complete",
        replacement_view_id=replacement_id,
        replacement_url=renamed.url,
    )
    print(
        f"Recreated {entry.capture['original_name']}; URL changed from {entry.capture['original_url']} "
        f"to {renamed.url}."
    )
    return refreshed


def _show_view_readback(views: tuple[ProjectView, ...]) -> None:
    print("Post-write view readback:")
    for view in views:
        columns = ", ".join(field.name for field in view.visible_fields) or "(none)"
        groups = ", ".join(field.name for field in view.group_by_fields) or "(none)"
        board_columns = ", ".join(field.name for field in view.vertical_group_by_fields) or "(none)"
        sorts = ", ".join(f"{sort.field.name} {sort.direction}" for sort in view.sort_by_fields) or "(none)"
        print(
            f"  {view.name}: layout={view.layout}, filter={view.filter!r}, columns=[{columns}], "
            f"group_by=[{groups}], board_columns=[{board_columns}], sort=[{sorts}]"
        )


def _spec_for_recorded_target(target: ViewTarget, spec: ProjectViewSpec) -> ProjectViewSpec:
    """Use the recorded settings for analysis without changing global defaults."""
    # Observed manual extras guard API validation; only declared manual settings
    # belong in the analysis spec and its UI instructions.
    return replace(
        spec,
        layout=target.layout,
        filter=target.filter,
        columns=tuple(field.name for field in target.columns),
        group_by=tuple(field.name for field in target.group_by) + tuple(
            field.name for field in target.manual_group_by if field.name in spec.group_by
        ),
        vertical_group_by=tuple(
            field.name for field in target.vertical_group_by
        ) + tuple(
            field.name for field in target.manual_vertical_group_by if field.name in spec.vertical_group_by
        ),
        sort_by=tuple(
            ViewSortSpec(field.name, direction) for field, direction in target.sort_by
        ) + tuple(
            ViewSortSpec(field.name, direction) for field, direction in target.manual_sort
            if ViewSortSpec(field.name, direction) in spec.sort_by
        ),
    )


def _planned_recorded_issue_fields(targets: dict[str, ViewTarget]) -> set[str]:
    return {
        field.name
        for target in targets.values()
        for field in (
            *target.columns, *target.group_by, *target.vertical_group_by,
            *target.manual_group_by, *target.manual_vertical_group_by,
            *(field for field, _direction in (*target.sort_by, *target.manual_sort)),
        )
        if field.is_issue_field and not field.field_id
    }


def _target_setting_values(target: ViewTarget) -> dict[str, object]:
    return {
        "layout": target.layout,
        "filter": target.filter,
        "columns": tuple(field.name for field in target.columns) + target.skipped_columns,
        "grouping": tuple(field.name for field in (*target.group_by, *target.manual_group_by))
        + target.skipped_group_by,
        "board columns": tuple(field.name for field in (*target.vertical_group_by, *target.manual_vertical_group_by))
        + target.skipped_vertical_group_by,
        "sort": tuple((field.name, direction) for field, direction in (*target.sort_by, *target.manual_sort))
        + target.skipped_sort,
    }


def _report_resumed_spec_differences(
    resumed_targets: dict[str, ViewTarget],
    fields: tuple[ProjectField, ...],
    config: ProjectConfig,
    recorded_originals: dict[str, ProjectView],
) -> bool:
    differs = False
    current_specs = {spec.name: spec for spec in STANDARD_VIEW_SPECS}
    for name, recorded in resumed_targets.items():
        spec = current_specs.get(name)
        if spec is None:
            print(f"{name} recovered to its journaled spec; current spec differs: view is no longer standard.")
            print(f"  view: recorded={name!r}; current=None. Review the view before a later --write run.")
            differs = True
            continue
        # Both targets use the original's first captured observation, from
        # which the pinned target was derived, even after a re-capture.
        # REST cannot reproduce manual extras, so replacement observations
        # are not a spec.
        current = _target_for(spec, fields, config, recorded_originals[name])
        recorded_values = _target_setting_values(recorded)
        current_values = _target_setting_values(current)
        differences = [setting for setting, value in recorded_values.items() if value != current_values[setting]]
        if not differences:
            continue
        differs = True
        print(f"{name} recovered to its journaled spec; current spec differs:")
        for setting in differences:
            print(f"  {setting}: recorded={recorded_values[setting]!r}; current={current_values[setting]!r}")
        if any(setting in {"layout", "filter", "columns"} for setting in differences):
            print("  Follow up with --write to reconcile layout, filter or columns to the current spec.")
        if any(setting in {"grouping", "board columns", "sort"} for setting in differences):
            print("  Follow up with --write --recreate --journal <path> to reconcile grouping, board columns or sort.")
    return differs


# The coordinator keeps preflight, journal, writes, and readback in the issue's required order.
# pylint: disable=too-many-arguments,too-many-positional-arguments,too-many-branches,too-many-statements
def write_project_views(
    args: ProjectArguments,
    owner: str,
    project: ProjectInfo,
    fields: tuple[ProjectField, ...],
    views: tuple[ProjectView, ...],
    config: ProjectConfig,
    ops: ProjectOperations,
) -> tuple[int, tuple[ProjectField, ...], tuple[ProjectView, ...], ViewAnalysis]:
    """Apply S2 writes, then verify every write with a fresh GraphQL readback."""
    duplicates = _duplicate_names(views)
    if duplicates:
        raise ProjectError("Duplicate standard view names prevent safe writes: " + ", ".join(duplicates) + ".")

    if not args.recreate and any(view.name.endswith(RESERVED_SUFFIX) for view in views):
        raise ProjectError(
            "A reserved-name replacement view is present; resume it with "
            "--write --recreate --journal <path>. No writes were attempted."
        )

    if args.recreate and not args.journal_path:
        raise ops.ProjectUsageError("--write --recreate requires --journal <path>.")

    journal: ViewJournal | None = None
    journal_path = _journal_path(args)
    if args.recreate and journal_path is not None:
        journal = ViewJournal.open_existing(journal_path, owner=owner, project=project, config=config)
        _check_reserved_collisions(views, journal)
    elif args.recreate:
        _check_reserved_collisions(views, None)

    # Only entries pending when this invocation starts pin their targets. A
    # completed journal belongs to an ordinary run against the current defaults.
    resumed_captures = tuple(
        entry.capture for entry in journal.entries().values() if entry.state != "complete"
    ) if journal is not None else ()
    first_captures: dict[str, dict[str, Any]] = {}
    if journal is not None:
        for record in journal.records:
            if record["type"] == "capture":
                first_captures.setdefault(str(record["original_view_id"]), record)
    resumed_targets: dict[str, ViewTarget] = {}
    recorded_originals: dict[str, ProjectView] = {}
    for capture in resumed_captures:
        target = _target_from_capture(capture, fields, allow_planned_issue_adds=True)
        resumed_targets[target.name] = target
        recorded_originals[target.name] = _original_view_from_capture(
            first_captures[str(capture["original_view_id"])]
        )
    specs = tuple(
        _spec_for_recorded_target(resumed_targets[spec.name], spec)
        if spec.name in resumed_targets else spec
        for spec in STANDARD_VIEW_SPECS
    )
    current_names = {spec.name for spec in specs}
    specs += tuple(
        _spec_for_recorded_target(target, ProjectViewSpec(name, target.layout, target.filter, ()))
        for name, target in resumed_targets.items() if name not in current_names
    )

    required_issue_fields = tuple(sorted(
        set(_required_issue_fields(config, specs)) | _planned_recorded_issue_fields(resumed_targets)
    ))
    issue_field_ids = _preflight_issue_field_adds(owner, fields, required_issue_fields, ops)
    before_analysis = analyze_project_views(fields, views, config, specs=specs)
    unresolved_required = {
        name
        for spec in specs
        for name in _resolve_view_spec(spec, fields, config).unresolved_required_columns
    }
    if unresolved_required - set(issue_field_ids):
        print("ERROR: required Project view fields could not be resolved; no writes were attempted.")
        for name in sorted(unresolved_required - set(issue_field_ids)):
            print(f"  - {name}")
        return base_cli.ExitCode.FAILURE, fields, views, before_analysis

    planned_issue_adds = frozenset(issue_field_ids)
    if args.recreate and journal_path is not None:
        current_targets = _all_deferred_targets(fields, views, config, planned_issue_adds, frozenset(resumed_targets))
        journal_entries = journal.entries() if journal is not None else {}
        new_targets = [pair for _name, pair in current_targets.items()
                       if pair[0].view_id not in journal_entries]
        if journal is None and new_targets:
            journal = ViewJournal.create(journal_path, owner=owner, project=project, config=config)
        if journal is not None:
            for view, target in new_targets:
                _append_capture(journal, view, target)
            if resumed_targets:
                print(f"Resuming recreation journal: {journal.path}")

    fields = _ensure_issue_fields(project, fields, owner, required_issue_fields, ops)
    # Preflight allowed only recorded empty-ID issue-field placeholders. All
    # references must now resolve to real fields before the first view write.
    for capture in resumed_captures:
        target = _target_from_capture(capture, fields)
        resumed_targets[target.name] = target
    analysis = analyze_project_views(fields, views, config, specs=specs)
    if analysis.has_unresolved_required_columns:
        print("ERROR: required Project view fields remain unresolved after issue-field readback.")
        return base_cli.ExitCode.FAILURE, fields, views, analysis

    if args.recreate and journal is not None:
        entries = journal.entries()
        active_entries = tuple(entry for entry in entries.values() if entry.state != "complete")
        rest_ids = _rest_field_id_map(
            project,
            tuple(_target_from_capture(entry.capture, fields) for entry in active_entries),
            ops,
        ) if active_entries else {}
        recreation_context = RecreationContext(project, fields, ops, rest_ids)
        for entry in list(entries.values()):
            if entry.state == "complete":
                continue
            views = _resume_entry(journal, entry, views, recreation_context)

    # Refresh after journal work before ordinary create/update handling.
    if args.recreate and journal is not None:
        views = ops.fetch_project_views(project.project_id)
    analysis = analyze_project_views(fields, views, config, specs=specs)

    # Add missing issue fields before calculating the final field IDs. These were
    # prevalidated as a set before the first field mutation.
    targets_by_name: dict[str, ViewTarget] = {}
    for spec in specs:
        original = next((view for view in views if view.name == spec.name), None)
        targets_by_name[spec.name] = (
            resumed_targets[spec.name] if spec.name in resumed_targets else _target_for(spec, fields, config, original)
        )

    missing_specs = [spec for spec in specs if not any(view.name == spec.name for view in views)]
    create_targets = tuple(targets_by_name[spec.name] for spec in missing_specs)
    rest_ids = _rest_field_id_map(project, create_targets, ops) if create_targets else {}
    created_names: set[str] = set()
    for spec in missing_specs:
        target = targets_by_name[spec.name]
        print(f"Creating standard view {spec.name}.")
        response = ops.create_project_view(
            project,
            _rest_view_payload(target, name=target.name, rest_field_ids=rest_ids),
        )
        if not response.get("node_id"):
            raise ProjectError(f"REST did not return the created view id for {target.name}.")
        _set_created_view_columns(ops, str(response["node_id"]), target)
        created_names.add(target.name)

    for spec in specs:
        view = next((item for item in views if item.name == spec.name), None)
        if view is None:
            continue
        resolved = _resolve_view_spec(spec, fields, config)
        target = targets_by_name[spec.name]
        visible_drift = _visible_view_drift(spec, view, resolved)
        if visible_drift:
            if not view.view_id:
                raise ProjectError(f"Cannot update {view.name}: the view has no node id.")
            print(f"Updating {view.name} in place; its URL stays the same ({visible_drift}).")
            ops.update_project_view(view.view_id, _graphql_view_updates(target))

    if created_names or any(
        _visible_view_drift(spec, view, _resolve_view_spec(spec, fields, config))
        for spec in specs
        for view in views
        if view.name == spec.name
    ) or (args.recreate and journal is not None) or issue_field_ids:
        fields = ops.fetch_project_fields(project.project_id)
        views = ops.fetch_project_views(project.project_id)

    final_analysis = analyze_project_views(fields, views, config, specs=specs)
    _show_view_readback(views)
    final_by_name = {view.name: view for view in views}
    final_resumed_targets = {
        target.name: target
        for capture in resumed_captures
        for target in (_target_from_capture(capture, fields),)
    }
    recovered_targets = {
        name: target for name, target in final_resumed_targets.items()
        if name in final_by_name and _target_view_matches(final_by_name[name], target)
    }
    # Preserve successful recovery outcomes even when another view fails its
    # final readback. Never claim recovery for a target that failed readback.
    resumed_spec_differs = _report_resumed_spec_differences(
        recovered_targets, fields, config, recorded_originals
    )
    if final_analysis.has_unresolved_required_columns:
        print("ERROR: required Project view fields remain unresolved after write readback.")
        return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    if any(finding.status == "view-missing" for finding in final_analysis.findings):
        print("ERROR: one or more standard views are missing after write readback.")
        return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    if any(finding.status == "view-drift" for finding in final_analysis.findings):
        print("ERROR: one or more standard view writes did not match readback.")
        return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    for target in final_resumed_targets.values():
        view = final_by_name.get(target.name)
        if view is None or not _target_view_matches(view, target):
            print(f"ERROR: recovered view {target.name} did not match its journaled spec on final readback.")
            return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    for name in sorted(created_names):
        view = final_by_name.get(name)
        target = targets_by_name[name]
        if view is None:
            continue
        deferred = _target_deferred_settings(view, target)
        if deferred:
            print(
                f"ERROR: newly created view {name} did not match readback for "
                f"{', '.join(deferred)}."
            )
            return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    for finding in final_analysis.findings:
        if finding.status in {"view-deferred", "view-skipped", "view-manual"}:
            print(f"{finding.status.upper()}: {finding.name}: {finding.message}")
    if args.recreate and any(finding.status == "view-deferred" for finding in final_analysis.findings):
        print("ERROR: view recreation did not converge grouping, board columns or sort.")
        return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    if resumed_spec_differs:
        return base_cli.ExitCode.FAILURE, fields, views, final_analysis
    return base_cli.ExitCode.SUCCESS, fields, views, final_analysis

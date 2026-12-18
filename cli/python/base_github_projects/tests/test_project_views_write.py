"""Stubbed tests for safe Project view creation and journaled recovery."""
# pylint: disable=too-many-lines

from __future__ import annotations

import json
import stat
from dataclasses import replace
from pathlib import Path
from typing import Any

import pytest

from base_github_projects import issue_field_values
from base_github_projects import project_views, project_views_write
from base_github_projects.project_config import ProjectConfig
from base_github_projects.project_errors import ProjectError
from base_github_projects.project_model import (
    ProjectArguments,
    ProjectField,
    ProjectInfo,
    ProjectView,
    ProjectViewField,
    ProjectViewSort,
)
from base_github_projects.project_parser import parse_args
from base_github_projects.project_rest import PROJECT_VIEWS_API_VERSION, RestProjectTransport
from base_github_projects.project_views_command import preview_recreation
from base_github_projects.project_views import STANDARD_VIEW_SPECS, analyze_project_views, resolve_view_field
from base_github_projects.project_views import ViewSortSpec
from base_github_projects.project_views_write import RESERVED_SUFFIX, write_project_views
from base_projects.command_helpers import ProjectUsageError


PROJECT = ProjectInfo("project-node-id", "base", 10, "basefoundry", "Organization", "1001")
ISSUE_FIELDS = ("Priority", "Effort", "Risk tier", "Start date", "Target date")


def test_issue_field_numeric_and_graphql_node_ids_remain_distinct(monkeypatch: pytest.MonkeyPatch) -> None:
    calls: list[str] = []

    def read(path: str) -> list[dict[str, object]]:
        calls.append(path)
        return [{"id": 42, "node_id": "IFSS_kgDOApXT4Q", "name": "Priority"}]

    monkeypatch.setattr(issue_field_values, "run_issue_fields_api", read)

    assert issue_field_values.organization_issue_field_ids("basefoundry") == {"Priority": 42}
    assert issue_field_values.organization_issue_field_node_ids("basefoundry") == {
        "Priority": "IFSS_kgDOApXT4Q"
    }
    assert calls == [
        "orgs/basefoundry/issue-fields?per_page=100",
        "orgs/basefoundry/issue-fields?per_page=100",
    ]


def all_fields() -> tuple[ProjectField, ...]:
    regular = (
        "Title", "Linked pull requests", "Status", "Priority", "Size", "Created", "Milestone",
        "Area", "Initiative", "Updated", "Closed", "Labels", "Assignees", "Sub-issues progress",
        "Reviewers", "Parent issue", "Repository",
    )
    data_types = {"Created": "CREATED", "Updated": "UPDATED", "Closed": "CLOSED"}
    project_fields = [
        ProjectField(f"project-{name}", name, data_types.get(name, "TEXT"), database_id=1000 + index)
        for index, name in enumerate(regular, 1)
    ]
    issue_fields = [
        ProjectField(
            f"issue-{name}", name, "SINGLE_SELECT", is_issue_field=True,
            database_id=2000 + index,
        )
        for index, name in enumerate(ISSUE_FIELDS, 1)
    ]
    return tuple(project_fields + issue_fields)


def view_for_spec(spec: Any, fields: tuple[ProjectField, ...], config: ProjectConfig, *, view_id: str) -> ProjectView:
    columns = tuple(
        resolved
        for name in spec.columns
        if (resolved := resolve_view_field(name, fields, config)[0]) is not None
    )
    group_by = tuple(
        resolved
        for name in spec.group_by
        if (resolved := resolve_view_field(name, fields, config)[0]) is not None
    )
    vertical = tuple(
        resolved
        for name in spec.vertical_group_by
        if (resolved := resolve_view_field(name, fields, config)[0]) is not None
    )
    sorts = tuple(
        ProjectViewSort(resolved, item.direction)
        for item in spec.sort_by
        if (resolved := resolve_view_field(item.field, fields, config)[0]) is not None
    )
    return ProjectView(
        spec.name,
        spec.layout,
        view_id,
        int(view_id.rsplit("-", 1)[-1]) if view_id.rsplit("-", 1)[-1].isdigit() else 1,
        spec.filter,
        columns,
        group_by,
        vertical,
        sorts,
        f"https://github.com/orgs/basefoundry/projects/10/views/{view_id}",
    )


class StubOperations:
    """All Project API effects are held in memory for S2 tests."""

    ProjectError = ProjectError
    ProjectUsageError = ProjectUsageError

    def __init__(
        self,
        fields: tuple[ProjectField, ...],
        views: tuple[ProjectView, ...],
        *,
        issue_fields: dict[str, int] | None = None,
    ) -> None:
        self.fields = list(fields)
        self.views = list(views)
        self.issue_fields = issue_fields or {name: 100 + index for index, name in enumerate(ISSUE_FIELDS)}
        self.issue_field_node_ids = {name: f"IFSS_{name.replace(' ', '')}" for name in self.issue_fields}
        self.mutations: list[tuple[str, Any]] = []
        self.rest_fields: dict[int, ProjectField] = {}
        self.rest_field_list: tuple[ProjectField, ...] = ()
        self.next_view = 20
        self.fail_delete_once = False
        self.fail_create_once = False
        self.fail_issue_field_create_once = False
        self.fail_rename_once = False
        self.lose_create_response_once = False
        self.corrupt_created_view_once = False
        self.ignore_update = False
        self.journal_to_check: Path | None = None
        self.drop_group_and_sort_on_create = False
        self.events: list[tuple[str, Any]] = []

    def organization_issue_field_ids(self, _owner: str) -> dict[str, int]:
        return dict(self.issue_fields)

    def organization_issue_field_node_ids(self, _owner: str) -> dict[str, str]:
        return dict(self.issue_field_node_ids)

    def create_project_issue_field(self, _project_id: str, issue_field_id: str) -> None:
        name = next(key for key, value in self.issue_field_node_ids.items() if value == issue_field_id)
        if self.journal_to_check is not None:
            records = [json.loads(line) for line in self.journal_to_check.read_text(encoding="utf-8").splitlines()]
            assert any(record["type"] == "capture" for record in records)
        if self.fail_issue_field_create_once:
            self.fail_issue_field_create_once = False
            raise ProjectError("injected issue-field create failure")
        self.mutations.append(("create-issue-field", name))
        if not any(field.name == name and field.is_issue_field for field in self.fields):
            index = ISSUE_FIELDS.index(name) + 1
            self.fields.append(ProjectField(
                f"issue-{name}", name, "SINGLE_SELECT", is_issue_field=True, database_id=2000 + index
            ))

    def fetch_project_fields(self, _project_id: str) -> tuple[ProjectField, ...]:
        self.events.append(("fetch-fields", None))
        self.rest_field_list = tuple(
            field for field in self.fields if field.name not in {"Created", "Updated", "Closed"}
        )
        self.rest_fields = {
            field.database_id: field for field in self.rest_field_list if field.database_id is not None
        }
        return tuple(self.fields)

    def fetch_project_views(self, _project_id: str) -> tuple[ProjectView, ...]:
        self.events.append(("fetch-views", None))
        return tuple(self.views)

    def create_project_view(self, _project: ProjectInfo, payload: dict[str, object]) -> dict[str, object]:
        self.mutations.append(("create-view", payload.copy()))
        self.events.append(("create-view", payload.copy()))
        if self.fail_create_once:
            self.fail_create_once = False
            raise ProjectError("injected create failure")
        view_id = f"replacement-node-{self.next_view}"
        self.next_view += 1
        create_payload = payload.copy()
        unsupported_ids: list[int] = []
        for key in ("visible_fields", "group_by", "vertical_group_by"):
            for value in create_payload.get(key, []):
                if int(value) not in self.rest_fields:
                    unsupported_ids.append(int(value))
        for value in create_payload.get("sort_by", []):
            if int(value[0]) not in self.rest_fields:
                unsupported_ids.append(int(value[0]))
        if unsupported_ids:
            message = "GitHub REST Field validation errors (HTTP 400): "
            raise ProjectError(message + f"{{'unsupported_ids': {unsupported_ids}}}")
        create_payload["visible_fields"] = sorted(create_payload.get("visible_fields", []))
        if self.drop_group_and_sort_on_create:
            create_payload.pop("group_by", None)
            create_payload.pop("vertical_group_by", None)
            create_payload.pop("sort_by", None)
        view = self._view_from_rest_payload(create_payload, view_id)
        self.views.append(view)
        if self.corrupt_created_view_once:
            self.corrupt_created_view_once = False
            self.views[-1] = ProjectView(
                view.name,
                "TABLE_LAYOUT" if view.layout != "TABLE_LAYOUT" else "BOARD_LAYOUT",
                view.view_id,
                view.number,
                view.filter,
                view.visible_fields,
                view.group_by_fields,
                view.vertical_group_by_fields,
                view.sort_by_fields,
                view.url,
            )
        response = {"node_id": view_id, "number": self.next_view, "name": view.name}
        if self.lose_create_response_once:
            self.lose_create_response_once = False
            return {}
        return response

    def _view_from_rest_payload(self, payload: dict[str, object], view_id: str) -> ProjectView:
        by_rest_id = self.rest_fields

        def view_field(rest_id: object) -> ProjectViewField:
            field = by_rest_id[int(rest_id)]
            return ProjectViewField(field.field_id, field.name, field.is_issue_field)

        layout = {"table": "TABLE_LAYOUT", "board": "BOARD_LAYOUT", "roadmap": "ROADMAP_LAYOUT"}[
            str(payload["layout"])
        ]
        columns = tuple(view_field(value) for value in payload.get("visible_fields", []))
        group_by = tuple(view_field(value) for value in payload.get("group_by", []))
        vertical = tuple(view_field(value) for value in payload.get("vertical_group_by", []))
        sorts = tuple(
            ProjectViewSort(view_field(value[0]), str(value[1]).upper())
            for value in payload.get("sort_by", [])
        )
        return ProjectView(
            str(payload["name"]),
            layout,
            view_id,
            self.next_view,
            payload.get("filter"),
            columns,
            group_by,
            vertical,
            sorts,
            f"https://github.com/orgs/basefoundry/projects/10/views/{self.next_view}",
        )

    def update_project_view(self, view_id: str, updates: dict[str, object]) -> None:
        self.mutations.append(("update-view", (view_id, updates.copy())))
        self.events.append(("update-view", (view_id, updates.copy())))
        if self.fail_rename_once and "name" in updates:
            self.fail_rename_once = False
            raise ProjectError("injected rename failure")
        if self.ignore_update:
            return
        index = next(index for index, view in enumerate(self.views) if view.view_id == view_id)
        view = self.views[index]
        layout = str(updates.get("layout", view.layout))
        filter_value = updates.get("filter", view.filter)
        name = str(updates.get("name", view.name))
        visible = view.visible_fields
        configuration = updates.get("configuration")
        if isinstance(configuration, dict):
            ids = configuration.get("visibleFieldIds", [])
            by_id = {field.field_id: field for field in self.fields}
            visible = tuple(
                ProjectViewField(
                    by_id[str(field_id)].field_id,
                    by_id[str(field_id)].name,
                    by_id[str(field_id)].is_issue_field,
                )
                for field_id in ids
            )
        self.views[index] = ProjectView(
            name,
            layout,
            view.view_id,
            view.number,
            filter_value,
            visible,
            view.group_by_fields,
            view.vertical_group_by_fields,
            view.sort_by_fields,
            view.url,
        )

    def delete_project_view(self, view_id: str) -> None:
        self.mutations.append(("delete-view", view_id))
        self.events.append(("delete-view", view_id))
        if self.fail_delete_once:
            self.fail_delete_once = False
            raise ProjectError("injected delete failure")
        self.views = [view for view in self.views if view.view_id != view_id]


def ops_for(fields: tuple[ProjectField, ...], views: tuple[ProjectView, ...], **kwargs: Any) -> StubOperations:
    return StubOperations(fields, views, **kwargs)


def args(*, recreate: bool = False, journal: Path | None = None) -> ProjectArguments:
    return ProjectArguments(
        area="project",
        command="views",
        project_title="base",
        owner="basefoundry",
        write=True,
        recreate=recreate,
        journal_path=str(journal) if journal is not None else None,
    )


def standard_views(fields: tuple[ProjectField, ...], config: ProjectConfig) -> tuple[ProjectView, ...]:
    return tuple(view_for_spec(spec, fields, config, view_id=f"view-{index}")
                 for index, spec in enumerate(STANDARD_VIEW_SPECS, 1))


def interrupted_recreation(tmp_path: Path) -> tuple[ProjectConfig, StubOperations, Path, ProjectView]:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    views[0] = replace(views[0], group_by_fields=())
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "upgrade.jsonl"
    with pytest.raises(ProjectError, match="injected delete failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    recorded = next(view for view in ops.views if view.name == "Backlog" + RESERVED_SUFFIX)
    return config, ops, journal, replace(recorded, name="Backlog")


def upgrade_view_specs(monkeypatch: pytest.MonkeyPatch, **changes: Any) -> None:
    specs = (replace(STANDARD_VIEW_SPECS[0], **changes), *STANDARD_VIEW_SPECS[1:])
    monkeypatch.setattr(project_views, "STANDARD_VIEW_SPECS", specs)
    monkeypatch.setattr(project_views_write, "STANDARD_VIEW_SPECS", specs)


def resume_recreation(config: ProjectConfig, ops: StubOperations, journal: Path):
    return write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT,
        tuple(ops.fields), tuple(ops.views), config, ops,
    )


def test_resume_preserves_journaled_spec_after_basectl_upgrade(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    original_bytes = journal.read_bytes()
    upgrade_view_specs(monkeypatch, filter="is:issue is:open label:upgraded")
    capsys.readouterr()
    before = len(ops.mutations)

    status, _fields, views, _analysis = resume_recreation(config, ops, journal)

    assert next(view for view in views if view.name == "Backlog") == recorded
    assert status == 1
    assert ops.mutations[before:] == [
        ("delete-view", "view-1"),
        ("update-view", (recorded.view_id, {"name": "Backlog"})),
    ]
    assert journal.read_bytes().startswith(original_bytes)
    assert [json.loads(line)["type"] for line in journal.read_text().splitlines()][-1] == "complete"
    output = capsys.readouterr().out
    assert "recovered to its journaled spec" in output
    assert "current spec differs" in output


def test_resume_grouping_change_keeps_recorded_target(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(monkeypatch, group_by=("Area",))
    capsys.readouterr()
    before = len(ops.mutations)

    status, _fields, views, analysis = resume_recreation(config, ops, journal)

    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    output = capsys.readouterr().out
    assert "recovered to its journaled spec" in output
    assert "current spec differs" in output
    assert "did not converge" not in output
    assert not any(finding.name == "Backlog" and finding.status == "view-deferred"
                   for finding in analysis.findings)
    assert ops.mutations[before:] == [
        ("delete-view", "view-1"),
        ("update-view", (recorded.view_id, {"name": "Backlog"})),
    ]


@pytest.mark.parametrize("case", [
    ({"filter": "label:upgraded"}, "filter", project_views.BACKLOG_FILTER, "label:upgraded", "--write"),
    ({"layout": "BOARD_LAYOUT"}, "layout", "TABLE_LAYOUT", "BOARD_LAYOUT", "--write"),
    ({"columns": tuple(reversed(STANDARD_VIEW_SPECS[0].columns))},
     "columns", "Title", "Updated", "--write"),
    ({"group_by": ("Area",)}, "grouping", "Effort", "Area", "--write --recreate --journal"),
    ({"vertical_group_by": ("Status",)}, "board columns", "()", "Status", "--write --recreate --journal"),
    ({"sort_by": (ViewSortSpec("Priority", "DESC"),)},
     "sort", "ASC", "DESC", "--write --recreate --journal"),
])
def test_resume_reports_recovered_current_spec_differences(
    tmp_path, monkeypatch, capsys, case
) -> None:
    changes, setting, recorded_value, current_value, follow_up = case
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(monkeypatch, **changes)
    capsys.readouterr()

    status, _fields, views, _analysis = resume_recreation(config, ops, journal)

    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    output = capsys.readouterr().out
    assert "Backlog recovered to its journaled spec; current spec differs" in output
    difference = next(line for line in output.splitlines() if line.strip().startswith(setting + ":"))
    assert "recorded=" in difference and "current=" in difference
    assert recorded_value in difference.split("current=", 1)[0]
    assert current_value in difference.split("current=", 1)[1]
    assert follow_up in output
    if follow_up == "--write":
        assert "--recreate" not in output


def test_resume_returns_zero_when_recorded_and_current_specs_match(tmp_path, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    capsys.readouterr()
    status, _fields, views, _analysis = resume_recreation(config, ops, journal)
    assert status == 0
    assert next(view for view in views if view.name == "Backlog") == recorded
    assert "current spec differs" not in capsys.readouterr().out


@pytest.mark.parametrize("view_name", ["Backlog", "By Status"])
def test_resume_observed_manual_settings_match_uninterrupted_run(tmp_path, capsys, view_name) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    index = next(index for index, view in enumerate(views) if view.name == view_name)
    view = views[index]
    if view_name == "Backlog":
        created, _reason = resolve_view_field("Created", fields, config)
        views[index] = replace(view, group_by_fields=(*view.group_by_fields, created), sort_by_fields=())
    else:
        updated, _reason = resolve_view_field("Updated", fields, config)
        views[index] = replace(
            view, group_by_fields=(),
            sort_by_fields=(*view.sort_by_fields, ProjectViewSort(updated, "DESC")),
        )
    uninterrupted_ops = ops_for(fields, tuple(views))
    assert resume_recreation(config, uninterrupted_ops, tmp_path / "uninterrupted.jsonl")[0] == 0
    uninterrupted_manual = [line for line in capsys.readouterr().out.splitlines() if line.startswith("VIEW-MANUAL:")]
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "manual-resume.jsonl"
    with pytest.raises(ProjectError, match="injected delete failure"):
        resume_recreation(config, ops, journal)
    capsys.readouterr()

    status, _fields, _views, _analysis = resume_recreation(config, ops, journal)

    output = capsys.readouterr().out
    assert status == 0, output
    assert "current spec differs" not in output
    assert [line for line in output.splitlines() if line.startswith("VIEW-MANUAL:")] == uninterrupted_manual


def recaptured_recreation(
    tmp_path, monkeypatch, *, setting="grouping", failure="delete", multiple=False,
) -> tuple[ProjectConfig, StubOperations, Path, StubOperations]:
    config = ProjectConfig(field_source=None if setting == "columns" else "issue_fields")
    fields = all_fields()
    if setting != "columns":
        fields = tuple(field for field in fields if not field.is_issue_field)
    views = list(standard_views(fields, config))
    views[0] = replace(views[0], sort_by_fields=()) if setting == "columns" else replace(
        views[0], group_by_fields=(),
    )
    created = ProjectViewField("project-Created", "Created")
    if multiple:
        views[2] = replace(views[2], group_by_fields=(created,), vertical_group_by_fields=())
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "recapture.jsonl"

    def fail_rest_map(*_args):
        raise ProjectError("injected field-map failure")

    with monkeypatch.context() as patch:
        if setting == "columns":
            patch.setattr(project_views_write, "_rest_field_id_map", fail_rest_map)
        else:
            ops.fail_issue_field_create_once = True
        with pytest.raises(ProjectError, match="injected .* failure"):
            resume_recreation(config, ops, journal)
    first_bytes = journal.read_bytes()
    assert not ops.mutations
    updated = ProjectViewField("project-Updated", "Updated")
    if setting == "grouping":
        ops.views[0] = replace(ops.views[0], group_by_fields=(created,))
    elif setting == "sort":
        ops.views[0] = replace(
            ops.views[0], sort_by_fields=(*ops.views[0].sort_by_fields, ProjectViewSort(updated, "DESC")),
        )
    else:
        risk = ProjectViewField("issue-Risk tier", "Risk tier", True)
        ops.views[0] = replace(ops.views[0], visible_fields=(*ops.views[0].visible_fields, risk))
    if multiple:
        ops.views[2] = replace(ops.views[2], group_by_fields=(updated,))
    control_ops = ops_for(tuple(ops.fields), tuple(ops.views))
    setattr(ops, f"fail_{failure}_once", True)
    with pytest.raises(ProjectError, match=f"injected {failure} failure"):
        resume_recreation(config, ops, journal)
    assert journal.read_bytes().startswith(first_bytes)
    records = [json.loads(line) for line in journal.read_text().splitlines()]
    captures = [record for record in records if record["type"] == "capture"]
    assert sum(capture["original_view_id"] == "view-1" for capture in captures) == 2
    if multiple:
        assert any(capture["original_view_id"] == "view-3" for capture in captures)
    return config, ops, journal, control_ops


@pytest.mark.parametrize("scenario", [
    (setting, failure) for failure in ("delete", "create") for setting in ("grouping", "sort", "columns")
], ids=["delete-grouping", "delete-sort", "delete-columns", "create-grouping", "create-sort", "create-columns"])
@pytest.mark.parametrize("multiple", [False, True], ids=["single", "multiple"])
def test_resume_after_recapture_with_manual_extra_matches_uninterrupted_run(
    tmp_path, monkeypatch, capsys, scenario, multiple,
) -> None:
    setting, failure = scenario
    config, ops, journal, control_ops = recaptured_recreation(
        tmp_path, monkeypatch, setting=setting, failure=failure, multiple=multiple,
    )
    capsys.readouterr()
    assert resume_recreation(config, control_ops, tmp_path / "control.jsonl")[0] == 0
    control_manual = [line for line in capsys.readouterr().out.splitlines() if line.startswith("VIEW-MANUAL:")]
    before = journal.read_bytes()

    status, _fields, _views, _analysis = resume_recreation(config, ops, journal)

    output = capsys.readouterr().out
    assert status == 0, output
    assert "current spec differs" not in output
    assert [line for line in output.splitlines() if line.startswith("VIEW-MANUAL:")] == control_manual
    assert journal.read_bytes().startswith(before)
    assert journal.read_bytes() != before
    assert json.loads(journal.read_text().splitlines()[-1])["type"] == "complete"


def test_resume_after_recapture_reports_real_spec_difference(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, _control_ops = recaptured_recreation(tmp_path, monkeypatch, multiple=True)
    before = journal.read_bytes()
    recorded_filter = STANDARD_VIEW_SPECS[0].filter
    upgrade_view_specs(monkeypatch, filter="is:issue label:upgraded")
    capsys.readouterr()

    status, _fields, views, _analysis = resume_recreation(config, ops, journal)

    output = capsys.readouterr().out
    assert status == 1
    assert f"filter: recorded={recorded_filter!r}; current='is:issue label:upgraded'" in output
    assert "Follow up with --write to reconcile layout, filter or columns" in output
    assert "grouping: recorded=" not in output
    assert "Board recovered to its journaled spec; current spec differs" not in output
    assert next(view for view in views if view.name == "Backlog").filter == recorded_filter
    assert journal.read_bytes().startswith(before)


def test_resume_planned_issue_field_adds_after_capture_failure(tmp_path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = tuple(field for field in all_fields() if not field.is_issue_field)
    views = list(standard_views(fields, config))
    views[0] = replace(views[0], group_by_fields=())
    ops = ops_for(fields, tuple(views))
    ops.fail_issue_field_create_once = True
    journal = tmp_path / "planned-fields.jsonl"
    ops.journal_to_check = journal
    with pytest.raises(ProjectError, match="injected issue-field create failure"):
        resume_recreation(config, ops, journal)
    original_bytes = journal.read_bytes()
    records = [json.loads(line) for line in original_bytes.decode().splitlines()]
    assert records[0]["type"] == "header"
    assert all(record["type"] == "capture" for record in records[1:])
    capture = next(record for record in records[1:] if record["original_name"] == "Backlog")
    assert any(field["is_issue_field"] and not field["field_id"]
               for field in capture["target"]["columns"])
    assert not ops.mutations

    status, final_fields, views, _analysis = resume_recreation(config, ops, journal)

    assert status == 0
    assert {field.name for field in final_fields if field.is_issue_field} == set(ISSUE_FIELDS)
    assert journal.read_bytes().startswith(original_bytes)
    assert json.loads(journal.read_text().splitlines()[-1])["type"] == "complete"
    backlog = next(view for view in views if view.name == "Backlog")
    target = capture["target"]
    assert (backlog.layout, backlog.filter) == (target["layout"], target["filter"])
    assert [field.name for field in backlog.visible_fields] == [field["name"] for field in target["columns"]]
    assert [field.name for field in backlog.group_by_fields] == [field["name"] for field in target["group_by"]]
    assert [(sort.field.name, sort.direction) for sort in backlog.sort_by_fields] == [
        (item["field"]["name"], item["direction"]) for item in target["sort_by"]
    ]
    capsys.readouterr()


def test_resume_reconciles_non_resumed_views_to_current_spec(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgraded = (replace(STANDARD_VIEW_SPECS[0], filter="label:upgraded"),
                replace(STANDARD_VIEW_SPECS[1], filter="is:issue"), *STANDARD_VIEW_SPECS[2:])
    monkeypatch.setattr(project_views, "STANDARD_VIEW_SPECS", upgraded)
    monkeypatch.setattr(project_views_write, "STANDARD_VIEW_SPECS", upgraded)
    capsys.readouterr()
    status, _fields, views, _analysis = resume_recreation(config, ops, journal)
    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    assert next(view for view in views if view.name == "By Status").filter == "is:issue"
    capsys.readouterr()


def test_resume_reports_spec_difference_before_other_view_readback_failure(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgraded = (replace(STANDARD_VIEW_SPECS[0], filter="label:upgraded"),
                replace(STANDARD_VIEW_SPECS[1], filter="is:issue"), *STANDARD_VIEW_SPECS[2:])
    monkeypatch.setattr(project_views, "STANDARD_VIEW_SPECS", upgraded)
    monkeypatch.setattr(project_views_write, "STANDARD_VIEW_SPECS", upgraded)
    update = ops.update_project_view

    def ignore_other_view_update(view_id, updates):
        ops.ignore_update = view_id == "view-2"
        try:
            update(view_id, updates)
        finally:
            ops.ignore_update = False

    monkeypatch.setattr(ops, "update_project_view", ignore_other_view_update)
    capsys.readouterr()

    status, _fields, views, _analysis = resume_recreation(config, ops, journal)

    output = capsys.readouterr().out
    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    assert json.loads(journal.read_text().splitlines()[-1])["type"] == "complete"
    report = "Backlog recovered to its journaled spec; current spec differs"
    failure = "ERROR: one or more standard view writes did not match readback."
    assert report in output, output
    assert "recorded=" in output and "current='label:upgraded'" in output
    assert "Follow up with --write to" in output
    assert output.index(report) < output.index(failure)


@pytest.mark.parametrize("field_change", ["missing", "replaced", "incompatible"])
def test_resume_refuses_unresolvable_recorded_field(tmp_path, capsys, field_change) -> None:
    config, ops, journal, _recorded = interrupted_recreation(tmp_path)
    original_bytes = journal.read_bytes()
    before = len(ops.mutations)
    # This non-captured issue field would need an add if the recorded-ID
    # validation were delayed until after _ensure_issue_fields.
    ops.fields = [field for field in ops.fields if not (field.is_issue_field and field.name == "Start date")]
    if field_change == "missing":
        ops.fields = [field for field in ops.fields if field.name != "Area"]
    else:
        changes = {"field_id": "replaced-Area"} if field_change == "replaced" else {"data_type": "NUMBER"}
        ops.fields = [replace(field, **changes) if field.name == "Area" else field for field in ops.fields]
    with pytest.raises(ProjectError, match="Journal field 'Area'"):
        resume_recreation(config, ops, journal)
    assert not ops.mutations[before:]
    assert journal.read_bytes() == original_bytes
    capsys.readouterr()


def test_resume_reports_every_difference_in_one_run(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(
        monkeypatch, filter="label:upgraded", layout="BOARD_LAYOUT",
        columns=tuple(reversed(STANDARD_VIEW_SPECS[0].columns)), group_by=("Area",),
        vertical_group_by=("Status",), sort_by=(ViewSortSpec("Priority", "DESC"),),
    )
    capsys.readouterr()
    status, _fields, views, _analysis = resume_recreation(config, ops, journal)
    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    output = capsys.readouterr().out
    for setting in ("layout", "filter", "columns", "grouping", "board columns", "sort"):
        assert f"  {setting}: recorded=" in output
    assert "Follow up with --write to" in output
    assert "Follow up with --write --recreate --journal <path>" in output


def test_resume_does_not_preflight_against_new_unresolvable_column(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(monkeypatch, columns=(*STANDARD_VIEW_SPECS[0].columns, "New field"))
    capsys.readouterr()
    status, _fields, views, _analysis = resume_recreation(config, ops, journal)
    assert status == 1
    assert next(view for view in views if view.name == "Backlog") == recorded
    assert json.loads(journal.read_text().splitlines()[-1])["type"] == "complete"
    output = capsys.readouterr().out
    assert "recovered to its journaled spec; current spec differs" in output
    assert "New field" in output


def test_resume_checks_recorded_grouping_again_on_final_readback(tmp_path, monkeypatch, capsys) -> None:
    config, ops, journal, _recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(monkeypatch, group_by=("Area",))
    fetch_fields = ops.fetch_project_fields

    def change_grouping_before_final_readback(project_id):
        fields = fetch_fields(project_id)
        area, _reason = resolve_view_field("Area", fields, config)
        ops.views = [replace(view, group_by_fields=(area,)) if view.name == "Backlog" else view
                     for view in ops.views]
        return fields

    monkeypatch.setattr(ops, "fetch_project_fields", change_grouping_before_final_readback)
    capsys.readouterr()
    status, _fields, _views, _analysis = resume_recreation(config, ops, journal)
    assert status == 1
    output = capsys.readouterr().out
    assert "did not match its journaled spec on final readback" in output
    assert "recovered to its journaled spec; current spec differs" not in output


@pytest.mark.parametrize("new_journal", [False, True])
@pytest.mark.parametrize("changes", [{"filter": "label:upgraded"}, {"group_by": ("Area",)}])
def test_completed_journal_follow_up_converges_to_current_spec(
    tmp_path, monkeypatch, capsys, new_journal, changes
) -> None:
    config, ops, journal, _recorded = interrupted_recreation(tmp_path)
    upgrade_view_specs(monkeypatch, **changes)
    status, *_rest = resume_recreation(config, ops, journal)
    assert status == 1
    completed_bytes = journal.read_bytes()
    follow_up_journal = tmp_path / "follow-up.jsonl" if new_journal else journal
    status, _fields, views, analysis = resume_recreation(config, ops, follow_up_journal)
    assert status == 0
    assert not any(finding.status in {"view-drift", "view-deferred"} for finding in analysis.findings)
    assert journal.read_bytes().startswith(completed_bytes)
    backlog = next(view for view in views if view.name == "Backlog")
    if "filter" in changes:
        assert backlog.filter == changes["filter"]
    else:
        assert [field.name for field in backlog.group_by_fields] == ["Area"]
    before = len(ops.mutations)
    journal_bytes = follow_up_journal.read_bytes() if follow_up_journal.exists() else None
    assert resume_recreation(config, ops, follow_up_journal)[0] == 0
    assert len(ops.mutations) == before
    assert (follow_up_journal.read_bytes() if follow_up_journal.exists() else None) == journal_bytes
    capsys.readouterr()


def test_write_creates_missing_views_with_rest_stub_and_readback(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    ops = ops_for(fields, ())

    status, final_fields, final_views, analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, (), config, ops
    )

    assert status == 0
    assert len(final_fields) == len(fields)
    assert {view.name for view in final_views} == {spec.name for spec in STANDARD_VIEW_SPECS}
    assert not {field.name for field in ops.rest_field_list} & {"Created", "Updated", "Closed"}
    for spec in STANDARD_VIEW_SPECS:
        if spec.layout == "ROADMAP_LAYOUT":
            continue
        view = next(item for item in final_views if item.name == spec.name)
        assert [field.name for field in view.visible_fields] == list(spec.columns)
    assert len([call for call in ops.mutations if call[0] == "create-view"]) == 4
    assert "Post-write view readback:" in capsys.readouterr().out
    assert not any(finding.status == "view-missing" for finding in analysis.findings)


def test_write_updates_columns_in_place_and_keeps_view_url() -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        tuple(reversed(backlog.visible_fields)), backlog.group_by_fields,
        backlog.vertical_group_by_fields, backlog.sort_by_fields, backlog.url,
    )
    ops = ops_for(fields, tuple(views))

    status, _fields, final_views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    updated = next(view for view in final_views if view.name == "Backlog")
    assert updated.view_id == backlog.view_id
    assert updated.url == backlog.url
    assert [field.name for field in updated.visible_fields] == [field.name for field in backlog.visible_fields]
    assert any(call[0] == "update-view" and call[1][0] == backlog.view_id for call in ops.mutations)


@pytest.mark.parametrize(
    ("drift_kind", "expected_drift"),
    [
        (
            "filter",
            "filter is 'milestone:v1.11.0'; expected 'is:issue is:open status:\"Backlog\"'",
        ),
        (
            "columns",
            "visible columns differ (expected Title, Priority, Risk tier, Effort, Created, Target date, "
            "Milestone, Area, Initiative, Updated; found Updated, Initiative, Area, Milestone, Target date, "
            "Created, Effort, Risk tier, Priority, Title)",
        ),
        (
            "both",
            "filter is 'milestone:v1.11.0'; expected 'is:issue is:open status:\"Backlog\"'; "
            "visible columns differ (expected Title, Priority, Risk tier, Effort, Created, Target date, "
            "Milestone, Area, Initiative, Updated; found Updated, Initiative, Area, Milestone, Target date, "
            "Created, Effort, Risk tier, Priority, Title)",
        ),
    ],
)
def test_write_update_message_reports_full_preview_drift(
    capsys, drift_kind: str, expected_drift: str
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    if drift_kind in {"filter", "both"}:
        backlog = replace(backlog, filter="milestone:v1.11.0")
    if drift_kind in {"columns", "both"}:
        backlog = replace(backlog, visible_fields=tuple(reversed(backlog.visible_fields)))
    views[0] = backlog

    preview = analyze_project_views(fields, tuple(views), config)
    preview_line = next(
        action for action in preview.actions if action.startswith("Would update Backlog in place;")
    )
    ops = ops_for(fields, tuple(views))

    status, _fields, _final_views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )
    output = capsys.readouterr().out.splitlines()

    assert status == 0
    assert (
        "Updating Backlog in place; its URL stays the same (" + expected_drift + ")."
    ) in output
    assert len([call for call in ops.mutations if call[0] == "update-view"]) == 1
    if drift_kind == "both":
        assert "Updating" + preview_line[len("Would update"):] in output


def test_write_adds_required_issue_fields_then_creates_views(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = tuple(field for field in all_fields() if not field.is_issue_field)
    ops = ops_for(fields, ())

    status, final_fields, final_views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, (), config, ops
    )

    assert status == 0
    assert {name for kind, name in ops.mutations if kind == "create-issue-field"} == {
        "Priority", "Effort", "Risk tier", "Start date", "Target date"
    }
    assert all(any(field.name == name and field.is_issue_field for field in final_fields)
               for name in ("Priority", "Effort", "Risk tier", "Target date"))
    assert len(final_views) == 4
    assert "Post-write view readback:" in capsys.readouterr().out


def test_write_omits_created_updated_closed_from_rest_and_sets_order_with_graphql(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    ops = ops_for(fields, ())

    status, _fields, _views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, (), config, ops
    )

    assert status == 0
    by_status = next(value for kind, value in ops.mutations if kind == "create-view" and value["name"] == "By Status")
    assert set(by_status["visible_fields"]).isdisjoint({1006, 1011, 1010})
    assert by_status["group_by"] == [1003]  # Status databaseId.
    assert "sort_by" not in by_status  # Closed is a manual setting.
    expected_ids = [
        field.field_id for field in next(view for view in _views if view.name == "By Status").visible_fields
    ]
    assert any(
        kind == "update-view" and value[1].get("configuration", {}).get("visibleFieldIds") == expected_ids
        for kind, value in ops.mutations
    )
    capsys.readouterr()


def test_write_defers_grouping_and_sort_drift_and_returns_success(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))

    status, _fields, final_views, analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert any(finding.status == "view-deferred" and finding.name == "Backlog" for finding in analysis.findings)
    assert not any(call[0] == "update-view" for call in ops.mutations)
    assert next(view for view in final_views if view.name == "Backlog").group_by_fields[0].name == "Status"
    output = capsys.readouterr().out
    assert "VIEW-DEFERRED: Backlog" in output


def test_write_returns_failure_when_readback_does_not_match(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    views[0] = ProjectView(
        backlog.name, "BOARD_LAYOUT", backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, backlog.group_by_fields, backlog.vertical_group_by_fields,
        backlog.sort_by_fields, backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.ignore_update = True

    status, _fields, _views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 1
    assert "did not match readback" in capsys.readouterr().out


def test_write_converges_and_second_run_has_no_mutations(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    ops = ops_for(fields, ())
    first = write_project_views(args(), "basefoundry", PROJECT, fields, (), config, ops)
    calls_after_first = len(ops.mutations)

    second = write_project_views(args(), "basefoundry", PROJECT, first[1], first[2], config, ops)

    assert first[0] == second[0] == 0
    assert len(ops.mutations) == calls_after_first
    assert len(second[2]) == 4
    capsys.readouterr()


def test_recreate_uses_secure_append_only_journal_and_converges(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "recreate.jsonl"

    status, _fields, final_views, analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert not any(finding.status == "view-deferred" for finding in analysis.findings)
    final_backlog = next(view for view in final_views if view.name == "Backlog")
    assert final_backlog.view_id != backlog.view_id
    assert final_backlog.url != backlog.url
    assert stat.S_IMODE(journal.stat().st_mode) == 0o600
    records = [json.loads(line) for line in journal.read_text(encoding="utf-8").splitlines()]
    assert records[0]["type"] == "header"
    assert records[0]["project_id"] == PROJECT.project_id
    assert [record["type"] for record in records[1:]] == [
        "capture", "create_started", "replacement_created", "replacement_validated", "original_deleted", "complete"
    ]
    replacement_id = next(
        record["replacement_view_id"] for record in records if record["type"] == "replacement_created"
    )
    create_index = next(i for i, event in enumerate(ops.events) if event[0] == "create-view")
    update_index = next(
        i for i, event in enumerate(ops.events)
        if event[0] == "update-view" and event[1][0] == replacement_id
        and "configuration" in event[1][1]
    )
    readback_index = next(
        i for i, event in enumerate(ops.events[update_index + 1:], update_index + 1)
        if event[0] == "fetch-views"
    )
    assert create_index < update_index < readback_index
    first_mutation_line = next(index for index, record in enumerate(records) if record["type"] == "capture")
    assert first_mutation_line < len(records) - 1
    original_bytes = journal.read_bytes()

    rerun = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, _fields, final_views, config, ops
    )

    assert rerun[0] == 0
    assert journal.read_bytes() == original_bytes
    capsys.readouterr()


def test_recreation_capture_precedes_issue_field_writes(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = tuple(field for field in all_fields() if not field.is_issue_field)
    views = (view_for_spec(STANDARD_VIEW_SPECS[0], fields, ProjectConfig(), view_id="view-1"),)
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views = (ProjectView(
        views[0].name, views[0].layout, views[0].view_id, views[0].number, views[0].filter,
        views[0].visible_fields, (ProjectViewField(status_field.field_id, status_field.name),), (), (), views[0].url,
    ),)
    ops = ops_for(fields, views)
    journal = tmp_path / "recreate.jsonl"
    ops.journal_to_check = journal

    status, _fields, _views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, views, config, ops
    )

    assert status == 0
    assert any(kind == "create-issue-field" for kind, _value in ops.mutations)
    capsys.readouterr()


def test_interrupted_delete_resumes_by_recorded_id_and_leaves_decoy_untouched(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "resume.jsonl"

    with pytest.raises(ProjectError, match="injected delete failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    replacement = next(view for view in ops.views if view.name == "Backlog" + RESERVED_SUFFIX)
    decoy = ProjectView("Backlog" + RESERVED_SUFFIX, "TABLE_LAYOUT", "decoy-id", 99, url="decoy-url")
    ops.views.append(decoy)
    calls_before_resume = len(ops.mutations)

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    assert status == 0
    assert any(
        kind == "delete-view" and value == backlog.view_id
        for kind, value in ops.mutations[calls_before_resume:]
    )
    assert any(
        kind == "update-view" and value[0] == replacement.view_id
        for kind, value in ops.mutations[calls_before_resume:]
    )
    assert any(view.view_id == "decoy-id" and view.name == "Backlog" + RESERVED_SUFFIX for view in final_views)
    assert any(view.view_id == replacement.view_id and view.name == "Backlog" for view in final_views)
    capsys.readouterr()


def test_create_failure_resumes_without_rewriting_journal(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_create_once = True
    journal = tmp_path / "create-failure.jsonl"

    with pytest.raises(ProjectError, match="injected create failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    original_bytes = journal.read_bytes()
    assert not any(view.name == "Backlog" + RESERVED_SUFFIX for view in ops.views)
    assert [json.loads(line)["type"] for line in original_bytes.decode().splitlines()][-1] == "create_started"

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    assert status == 0
    assert journal.read_bytes().startswith(original_bytes)
    assert next(view for view in final_views if view.name == "Backlog").view_id != backlog.view_id
    assert [kind for kind, _value in ops.mutations].count("create-view") == 2
    capsys.readouterr()


def test_missing_recorded_replacement_is_recreated_by_id(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "replacement-missing.jsonl"

    with pytest.raises(ProjectError, match="injected delete failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    recorded = next(view for view in ops.views if view.name == "Backlog" + RESERVED_SUFFIX)
    ops.views = [view for view in ops.views if view.view_id != recorded.view_id]
    original_bytes = journal.read_bytes()

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    assert status == 0
    assert journal.read_bytes().startswith(original_bytes)
    events = [json.loads(line) for line in journal.read_text(encoding="utf-8").splitlines()]
    assert any(event["type"] == "replacement_missing" for event in events)
    validated = [event for event in events if event["type"] == "replacement_validated"]
    assert len(validated) == 2  # One validation for each replacement ID across the recovery history.
    assert len({event["replacement_view_id"] for event in validated}) == 2
    final_backlog = next(view for view in final_views if view.name == "Backlog")
    assert final_backlog.view_id not in {backlog.view_id, recorded.view_id}
    capsys.readouterr()


@pytest.mark.parametrize("keep_manual_sort", [True, False])
def test_by_status_manual_closed_sort_is_never_recreated(
    tmp_path: Path, capsys, keep_manual_sort: bool
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    if not keep_manual_sort:
        status_view = views[1]
        views[1] = ProjectView(
            status_view.name, status_view.layout, status_view.view_id, status_view.number, status_view.filter,
            status_view.visible_fields, status_view.group_by_fields, status_view.vertical_group_by_fields, (),
            status_view.url,
        )
    analysis = analyze_project_views(fields, tuple(views), config)
    assert any(finding.status == "view-manual" and finding.name == "By Status" for finding in analysis.findings)
    assert not any(finding.status == "view-deferred" and finding.name == "By Status" for finding in analysis.findings)

    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "manual-sort.jsonl"
    status, _fields, _final_views, final_analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert not journal.exists()
    assert not any(kind in {"create-view", "delete-view"} for kind, _value in ops.mutations)
    assert any(finding.status == "view-manual" and finding.name == "By Status" for finding in final_analysis.findings)
    capsys.readouterr()


def test_backlog_manual_date_sort_never_starts_recreation(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    created = next(field for field in fields if field.name == "Created")
    views[0] = replace(backlog, sort_by_fields=(ProjectViewSort(created, "DESC"),))
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "manual-date-sort.jsonl"

    status, _fields, _final_views, analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert not any(
        finding.status == "view-deferred" and finding.name == "Backlog"
        for finding in analysis.findings
    )
    assert not ops.mutations
    assert not journal.exists()
    capsys.readouterr()


def test_by_status_priority_sort_is_manual_and_never_captured_or_written(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    status_view = views[1]
    priority = next(field for field in status_view.visible_fields if field.name == "Priority")
    views[1] = ProjectView(
        status_view.name, status_view.layout, status_view.view_id, status_view.number,
        status_view.filter, status_view.visible_fields, status_view.group_by_fields,
        status_view.vertical_group_by_fields, (ProjectViewSort(priority, "ASC"),), status_view.url,
    )
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "priority-manual-sort.jsonl"

    status, _fields, _final_views, analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert not journal.exists()
    assert not ops.mutations
    assert any(
        finding.status == "view-manual"
        and finding.name == "By Status"
        and "Set sort to Closed DESC in the UI; the view currently sorts by Priority ASC." == finding.message
        for finding in analysis.findings
    )
    assert not any(finding.status == "view-deferred" and finding.name == "By Status" for finding in analysis.findings)
    capsys.readouterr()


@pytest.mark.parametrize(
    ("view_index", "setting"),
    ((1, "group_by_fields"), (2, "vertical_group_by_fields")),
)
def test_manual_grouping_setting_is_never_captured_or_written(
    tmp_path: Path, capsys, view_index: int, setting: str
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    view = views[view_index]
    created = next(field for field in fields if field.name == "Created")
    created_view_field = ProjectViewField(created.field_id, created.name, data_type=created.data_type)
    grouping = (created_view_field,)
    kwargs = {
        "group_by_fields": grouping if setting == "group_by_fields" else view.group_by_fields,
        "vertical_group_by_fields": grouping if setting == "vertical_group_by_fields"
        else view.vertical_group_by_fields,
    }
    views[view_index] = ProjectView(
        view.name, view.layout, view.view_id, view.number, view.filter, view.visible_fields,
        sort_by_fields=view.sort_by_fields, url=view.url, **kwargs,
    )
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / f"manual-{setting}.jsonl"

    status, _fields, _final_views, analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )

    assert status == 0
    assert not journal.exists()
    assert not ops.mutations
    assert not any(finding.status == "view-deferred" for finding in analysis.findings)
    capsys.readouterr()


def test_resumed_replacement_with_only_column_difference_updates_without_deleting_it(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "column-recovery.jsonl"
    with pytest.raises(ProjectError, match="injected delete failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    replacement = next(view for view in ops.views if view.name == "Backlog" + RESERVED_SUFFIX)
    ops.views = [
        ProjectView(
            view.name, view.layout, view.view_id, view.number, view.filter,
            tuple(reversed(view.visible_fields)) if view.view_id == replacement.view_id else view.visible_fields,
            view.group_by_fields, view.vertical_group_by_fields, view.sort_by_fields, view.url,
        )
        for view in ops.views
    ]
    mutations_before_resume = len(ops.mutations)

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    resumed_mutations = ops.mutations[mutations_before_resume:]
    assert status == 0
    assert any(
        kind == "update-view" and value[0] == replacement.view_id and "configuration" in value[1]
        for kind, value in resumed_mutations
    )
    assert not any(kind == "delete-view" and value == replacement.view_id for kind, value in resumed_mutations)
    final_backlog = next(view for view in final_views if view.name == "Backlog")
    assert [field.name for field in final_backlog.visible_fields] == list(STANDARD_VIEW_SPECS[0].columns)
    capsys.readouterr()


def test_failed_column_readback_retains_both_original_and_recorded_replacement(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_delete_once = True
    journal = tmp_path / "column-recovery-failure.jsonl"
    with pytest.raises(ProjectError, match="injected delete failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    replacement = next(view for view in ops.views if view.name == "Backlog" + RESERVED_SUFFIX)
    ops.views = [
        ProjectView(
            view.name, view.layout, view.view_id, view.number, view.filter,
            tuple(reversed(view.visible_fields)) if view.view_id == replacement.view_id else view.visible_fields,
            view.group_by_fields, view.vertical_group_by_fields, view.sort_by_fields, view.url,
        )
        for view in ops.views
    ]
    ops.ignore_update = True
    mutations_before_resume = len(ops.mutations)

    with pytest.raises(ProjectError, match="still failed column readback"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views),
            config, ops,
        )

    resumed_mutations = ops.mutations[mutations_before_resume:]
    assert any(
        kind == "update-view" and value[0] == replacement.view_id and "configuration" in value[1]
        for kind, value in resumed_mutations
    )
    assert not any(kind == "delete-view" and value == replacement.view_id for kind, value in resumed_mutations)
    assert any(view.view_id == backlog.view_id for view in ops.views)
    assert any(view.view_id == replacement.view_id for view in ops.views)
    capsys.readouterr()


def test_lost_create_response_is_not_adopted_on_resume(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.lose_create_response_once = True
    journal = tmp_path / "lost-response.jsonl"

    with pytest.raises(ProjectError, match="did not return the node id"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    call_count = len(ops.mutations)
    with pytest.raises(ProjectError, match="reserved-name collision"):
        write_project_views(
            args(recreate=True, journal=journal),
            "basefoundry",
            PROJECT,
            fields,
            tuple(ops.views),
            config,
            ops,
        )

    assert len(ops.mutations) == call_count
    assert any(view.name == "Backlog" + RESERVED_SUFFIX for view in ops.views)
    capsys.readouterr()


def test_reused_journal_with_completed_entry_stops_after_lost_create_response(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "reused-journal.jsonl"
    first = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )
    assert first[0] == 0
    assert any(
        record["type"] == "complete"
        for record in (json.loads(line) for line in journal.read_text(encoding="utf-8").splitlines())
    )

    board_index = next(index for index, view in enumerate(ops.views) if view.name == "Board")
    board = ops.views[board_index]
    labels = next(field for field in fields if field.name == "Labels")
    ops.views[board_index] = ProjectView(
        board.name, board.layout, board.view_id, board.number, board.filter,
        board.visible_fields, board.group_by_fields,
        (ProjectViewField(labels.field_id, labels.name),), board.sort_by_fields, board.url,
    )
    ops.lose_create_response_once = True
    with pytest.raises(ProjectError, match="did not return the node id"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields),
            tuple(ops.views), config, ops,
        )
    preview_recreation(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, config,
        analyze_project_views(tuple(ops.fields), tuple(ops.views), config),
    )
    preview = capsys.readouterr().out
    assert "Incomplete journal entries" in preview
    assert f"original={board.view_id}" in preview
    assert "replacement=(not recorded)" in preview
    assert "last_step=create_started" in preview
    assert "last_step=complete" not in preview
    writes_before_resume = len(ops.mutations)

    with pytest.raises(ProjectError, match="reserved-name collision"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields),
            tuple(ops.views), config, ops,
        )

    assert len(ops.mutations) == writes_before_resume
    capsys.readouterr()


def test_completed_journal_entry_does_not_authorize_reserved_name_collision(
    tmp_path: Path, capsys
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    journal = tmp_path / "completed-collision.jsonl"
    write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
    )
    ops.views.append(ProjectView("Backlog" + RESERVED_SUFFIX, "TABLE_LAYOUT", "decoy", 99))
    calls_before = len(ops.mutations)

    with pytest.raises(ProjectError, match="reserved-name collision"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT,
            tuple(ops.fields), tuple(ops.views), config, ops,
        )

    assert len(ops.mutations) == calls_before
    capsys.readouterr()


def test_validation_failure_keeps_original_then_rerun_recreates(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.corrupt_created_view_once = True
    journal = tmp_path / "validation.jsonl"

    with pytest.raises(ProjectError, match="did not match the journaled spec"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    assert any(view.view_id == backlog.view_id for view in ops.views)
    assert not any(view.name == "Backlog" + RESERVED_SUFFIX for view in ops.views)

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    assert status == 0
    assert next(view for view in final_views if view.name == "Backlog").view_id != backlog.view_id
    capsys.readouterr()


def test_rename_failure_resumes_after_original_deleted(tmp_path: Path, capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_rename_once = True
    journal = tmp_path / "rename.jsonl"

    with pytest.raises(ProjectError, match="injected rename failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    records = [json.loads(line) for line in journal.read_text(encoding="utf-8").splitlines()]
    assert records[-1]["type"] == "original_deleted"
    assert not any(view.view_id == backlog.view_id for view in ops.views)

    status, _fields, final_views, _analysis = write_project_views(
        args(recreate=True, journal=journal), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
    )

    assert status == 0
    assert next(view for view in final_views if view.name == "Backlog").view_id != backlog.view_id
    capsys.readouterr()


def test_plain_write_after_interrupted_rename_stops_without_writes(tmp_path: Path) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = list(standard_views(fields, config))
    backlog = views[0]
    status_field = next(field for field in fields if field.name == "Status" and not field.is_issue_field)
    views[0] = ProjectView(
        backlog.name, backlog.layout, backlog.view_id, backlog.number, backlog.filter,
        backlog.visible_fields, (ProjectViewField(status_field.field_id, status_field.name),),
        backlog.vertical_group_by_fields, (), backlog.url,
    )
    ops = ops_for(fields, tuple(views))
    ops.fail_rename_once = True
    journal = tmp_path / "plain-write-resume.jsonl"
    with pytest.raises(ProjectError, match="injected rename failure"):
        write_project_views(
            args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, tuple(views), config, ops
        )
    calls_before = len(ops.mutations)

    with pytest.raises(ProjectError, match="--write --recreate --journal <path>"):
        write_project_views(
            args(), "basefoundry", PROJECT, tuple(ops.fields), tuple(ops.views), config, ops
        )

    assert len(ops.mutations) == calls_before


def test_plain_write_fails_when_created_view_drops_grouping_and_sort(capsys) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    ops = ops_for(fields, ())
    ops.drop_group_and_sort_on_create = True

    status, _fields, _views, _analysis = write_project_views(
        args(), "basefoundry", PROJECT, fields, (), config, ops
    )

    assert status == 1
    output = capsys.readouterr().out
    assert "newly created view" in output
    assert "grouping" in output or "sort" in output or "board columns" in output


def test_reserved_name_collision_without_journal_performs_no_writes(tmp_path: Path) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = standard_views(fields, config) + (
        ProjectView("Backlog" + RESERVED_SUFFIX, "TABLE_LAYOUT", "unmanaged-id", 88, url="collision"),
    )
    ops = ops_for(fields, views)
    journal = tmp_path / "collision.jsonl"

    with pytest.raises(ProjectError, match="reserved-name collision"):
        write_project_views(args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, views, config, ops)

    assert not ops.mutations
    assert not journal.exists()


def test_unrecorded_reserved_name_collision_with_journal_performs_no_writes(tmp_path: Path) -> None:
    from base_github_projects.project_views_write import ViewJournal

    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    views = standard_views(fields, config) + (
        ProjectView("Backlog" + RESERVED_SUFFIX, "TABLE_LAYOUT", "unmanaged-id", 88, url="collision"),
    )
    journal = tmp_path / "unrecorded-collision.jsonl"
    ViewJournal.create(journal, owner="basefoundry", project=PROJECT, config=config)
    ops = ops_for(fields, views)

    with pytest.raises(ProjectError, match="reserved-name collision"):
        write_project_views(args(recreate=True, journal=journal), "basefoundry", PROJECT, fields, views, config, ops)

    assert not ops.mutations


@pytest.mark.parametrize("content", ["not-json\n", json.dumps({"type": "header", "project_id": "wrong"}) + "\n"])
def test_invalid_or_wrong_project_journal_is_refused_without_writes(
    tmp_path: Path, content: str
) -> None:
    config = ProjectConfig(field_source="issue_fields")
    fields = all_fields()
    ops = ops_for(fields, standard_views(fields, config))
    journal = tmp_path / "invalid.jsonl"
    journal.write_text(content, encoding="utf-8")

    with pytest.raises(ProjectError):
        write_project_views(
            args(recreate=True, journal=journal),
            "basefoundry",
            PROJECT,
            fields,
            tuple(ops.views),
            config,
            ops,
        )

    assert not ops.mutations


def test_recreate_requires_journal_and_preview_options_are_parsed() -> None:
    with pytest.raises(ProjectUsageError, match="requires --journal"):
        parse_args(("project", "views", "--project", "base", "--write", "--recreate"))
    parsed = parse_args((
        "project", "views", "--project", "base", "--write", "--recreate", "--journal", "state.jsonl"
    ))
    assert parsed.write and parsed.recreate and parsed.journal_path == "state.jsonl"


def test_rest_view_creation_uses_pinned_api_and_owner_route() -> None:
    calls: list[tuple[str, dict[str, Any]]] = []

    def run(path: str, **kwargs: Any) -> dict[str, Any]:
        calls.append((path, kwargs))
        return {"node_id": "PVTV_created", "number": 7, "name": "Backlog"}

    transport = RestProjectTransport(run=run)
    response = transport.create_project_view(PROJECT, {"name": "Backlog", "layout": "table"})

    assert calls == [(
        "orgs/basefoundry/projectsV2/10/views",
        {
            "method": "POST",
            "payload": {"name": "Backlog", "layout": "table"},
            "headers": (f"X-GitHub-Api-Version: {PROJECT_VIEWS_API_VERSION}",),
        },
    )]
    assert response == {"node_id": "PVTV_created", "number": 7, "name": "Backlog"}


def test_rest_view_creation_accepts_legacy_value_wrapper_fallback() -> None:
    transport = RestProjectTransport(
        run=lambda *_args, **_kwargs: {
            "value": {"node_id": "PVTV_fallback", "number": 8, "name": "By Status"}
        }
    )

    assert transport.create_project_view(PROJECT, {"name": "By Status"})["node_id"] == "PVTV_fallback"


def test_graphql_project_view_mutations_are_injected(monkeypatch: pytest.MonkeyPatch) -> None:
    from base_github_projects import engine

    calls: list[tuple[str, dict[str, Any]]] = []

    def run_graphql(query: str, variables: dict[str, Any]) -> dict[str, Any]:
        calls.append((query, variables))
        if "createProjectV2IssueField" in query:
            return {"data": {"createProjectV2IssueField": {"projectV2Field": {"id": "issue-id"}}}}
        if "updateProjectV2View" in query:
            return {"data": {"updateProjectV2View": {"projectV2View": {"id": "view-id"}}}}
        return {"data": {"deleteProjectV2View": {"projectV2View": {"id": "view-id"}}}}

    monkeypatch.setattr(engine, "run_graphql", run_graphql)

    engine.create_project_issue_field("project-id", "org-issue-field-id")
    engine.update_project_view("view-id", {"name": "Backlog"})
    engine.delete_project_view("view-id")

    assert [variables for _query, variables in calls] == [
        {"projectId": "project-id", "issueFieldId": "org-issue-field-id"},
        {"input": {"viewId": "view-id", "name": "Backlog"}},
        {"viewId": "view-id"},
    ]
    assert all("mutation" in query for query, _variables in calls)

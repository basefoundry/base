from __future__ import annotations

from dataclasses import replace
import json
from pathlib import Path

import base_cli
import pytest

from base_github_projects import engine, graphql_queries, project_issue_field_copy_command as copy_command


PROJECT = engine.ProjectInfo(project_id="P1", title="base", project_number=10, owner_login="basefoundry")
FIELDS = (
    engine.ProjectField("legacy-priority", "Legacy priority", "SINGLE_SELECT", tuple(
        engine.SelectOption(name, "BLUE", "", f"p-{name}") for name in ("P0", "P1", "P2", "P3")
    )),
    engine.ProjectField("legacy-size", "Legacy size", "SINGLE_SELECT", tuple(
        engine.SelectOption(name, "BLUE", "", f"s-{name}") for name in ("T", "S", "M", "L")
    )),
)
STANDARD_AND_LEGACY_FIELDS = (
    engine.ProjectField("priority", "Priority", "SINGLE_SELECT", tuple(
        engine.SelectOption(name, "BLUE", "", f"new-p-{name}") for name in ("P0", "P1", "P2", "P3")
    )),
    engine.ProjectField("size", "Size", "SINGLE_SELECT", tuple(
        engine.SelectOption(name, "BLUE", "", f"new-s-{name}") for name in ("T", "S", "M", "L")
    )),
    *FIELDS,
)


def run_copy(*command_args, **kwargs):
    return copy_command.copy_issue_fields_command(*command_args, sleep=lambda _seconds: None, **kwargs)


def project_item(*, issue_values: dict[str, str] | None = None, project_values: dict[str, str] | None = None):
    return engine.ProjectIssueData(
        item_id="item-1",
        issue_id="issue-1",
        repository="basefoundry/base",
        number=42,
        title="test issue",
        project_values=project_values or {},
        issue_values=issue_values or {},
    )


def copy_ops(items: list[engine.ProjectIssueData], events: list[tuple], *, mismatches: set[tuple] | None = None):
    mismatches = mismatches or set()

    def fetch_items(_project_id: str):
        return tuple(items)

    def write_issue(owner: str, repository: str, number: int, values: dict[str, str], **_kwargs: object):
        events.append(("issue", owner, repository, number, dict(values)))
        item = items[0]
        item.issue_values.update(values)
        for field, actual in mismatches:
            if field in values:
                item.issue_values[field] = actual

    def update_item(_project_id: str, item_id: str, update: engine.FieldUpdate):
        events.append(("project", item_id, update.field_name, update.option_name))
        item = items[0]
        item.project_values[update.field_name] = update.option_name
        for field, actual in mismatches:
            if field == update.field_name:
                item.project_values[field] = actual

    return replace(
        engine.project_operations(),
        require_owner=lambda _args: "basefoundry",
        find_owner_and_project=lambda _owner, _title: engine.OwnerInfo("org-1", "basefoundry", PROJECT),
        fetch_project_issue_items=fetch_items,
        fetch_project_fields=lambda _project_id: FIELDS,
        organization_issue_field_ids=lambda _owner: {"Priority": 10, "Effort": 20},
        write_issue_field_values=write_issue,
        update_item_field=update_item,
    )


def args(direction: str, *, write: bool = False, export_path: Path | None = None) -> engine.ProjectArguments:
    return engine.ProjectArguments(
        area="project",
        command="issue-copy-fields",
        project_title="base",
        owner="basefoundry",
        copy_direction=direction,
        write=write,
        export_path=str(export_path) if export_path else None,
    )


def copy_ops_with_readback(items, events, refresh):
    ops = copy_ops(items, events)
    fetch_count = 0

    def fetch_items(_project_id):
        nonlocal fetch_count
        fetch_count += 1
        return tuple(items if fetch_count == 1 else refresh(items))

    return replace(ops, fetch_project_issue_items=fetch_items)


def migration_item(direction, *, current=False):
    return project_item(
        project_values={"Legacy priority": "P1", "Legacy size": "S"}
        if current or direction == "project-to-issue" else {},
        issue_values={"Priority": "High", "Effort": "Small"}
        if current or direction == "issue-to-project" else {},
    )


def test_copy_does_not_verify_success_when_written_item_disappears(tmp_path, capsys):
    events = []
    ops = copy_ops_with_readback([migration_item("project-to-issue")], events, lambda _items: [])

    status = run_copy(args("project-to-issue", write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Items scanned: 1" in output
    assert "Items read back: 0" in output
    assert "Values written: 2" in output
    assert "Unverifiable writes: 2" in output
    assert "basefoundry/base#42 Priority: expected 'High'" in output
    assert "basefoundry/base#42 Effort: expected 'Small'" in output
    assert "item missing from readback" in output
    assert "Drift items: 1" in output
    assert "left population" in output
    assert "Readback verified" not in output
    assert len(events) == 1


def test_issue_to_project_copy_rejects_disappearing_item(tmp_path, capsys):
    events = []
    ops = copy_ops_with_readback([migration_item("issue-to-project")], events, lambda _items: [])

    status = run_copy(args("issue-to-project", write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Unverifiable writes: 2" in output
    assert "basefoundry/base#42 Legacy priority: expected 'P1'" in output
    assert "basefoundry/base#42 Legacy size: expected 'S'" in output
    assert "Readback verified" not in output
    assert len(events) == 2


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
@pytest.mark.parametrize("missing", [False, True])
def test_copy_rejects_mismatched_readback_on_present_item(direction, missing, tmp_path, capsys):
    events = []
    field = "Priority" if direction == "project-to-issue" else "Legacy priority"

    def refresh(items):
        target = items[0].issue_values if direction == "project-to-issue" else items[0].project_values
        if missing:
            target.pop(field)
        else:
            target[field] = "Low" if direction == "project-to-issue" else "P3"
        return items

    ops = copy_ops_with_readback([migration_item(direction)], events, refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert f"basefoundry/base#42 {field}: expected" in output
    assert f"Unverifiable writes: {int(missing)}" in output
    assert f"Readback mismatches: {int(not missing)}" in output
    if missing:
        assert "field unset or not returned in readback" in output
    assert "Drift items: 1" in output
    assert "pending changes" in output
    assert "Readback verified" not in output
    assert len(events) == (1 if direction == "project-to-issue" else 2)


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
def test_copy_uses_target_identity_for_readback(direction, tmp_path, capsys):
    def refresh(items):
        # Keeping the other identity must not certify the original write.
        return [replace(items[0], **({"issue_id": "issue-2"} if direction == "project-to-issue"
                                    else {"item_id": "item-2"}))]

    ops = copy_ops_with_readback([migration_item(direction)], [], refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Unverifiable writes: 2" in output
    assert "Drift items: 2" in output
    joined_item_id = "item-2" if direction == "issue-to-project" else "item-1"
    assert "  basefoundry/base#42 drift [Project item item-1]: left population" in output.splitlines()
    assert f"  basefoundry/base#42 drift [Project item {joined_item_id}]: joined population" in output.splitlines()
    assert "Readback verified" not in output


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
def test_copy_checks_population_separately_from_write_target_identity(direction, tmp_path, capsys):
    def refresh(items):
        return [replace(items[0], **({"item_id": "item-2"} if direction == "project-to-issue"
                                    else {"issue_id": "issue-2"}))]

    ops = copy_ops_with_readback([migration_item(direction)], [], refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Unverifiable writes: 0" in output
    assert "Readback mismatches: 0" in output
    assert "Drift items: 2" in output
    joined_item_id = "item-2" if direction == "project-to-issue" else "item-1"
    assert "  basefoundry/base#42 drift [Project item item-1]: left population" in output.splitlines()
    assert f"  basefoundry/base#42 drift [Project item {joined_item_id}]: joined population" in output.splitlines()
    assert "Readback verified" not in output


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
@pytest.mark.parametrize("source_change", ["different", "cleared", "equivalent", "unmapped"])
def test_copy_keeps_original_write_expectations_after_source_change(
    direction, source_change, tmp_path, capsys,
):
    def refresh(items):
        item = items[0]
        source = item.project_values if direction == "project-to-issue" else item.issue_values
        source_field = "Legacy priority" if direction == "project-to-issue" else "Priority"
        if source_change == "cleared":
            source.pop(source_field)
        elif source_change == "equivalent":
            source[source_field] = "High" if direction == "project-to-issue" else "P1"
        elif source_change == "unmapped":
            source[source_field] = "unknown priority"
        else:
            source[source_field] = "P2" if direction == "project-to-issue" else "Medium"
            target = item.issue_values if direction == "project-to-issue" else item.project_values
            target["Priority" if direction == "project-to-issue" else "Legacy priority"] = (
                "Medium" if direction == "project-to-issue" else "P2"
            )
        return items

    events = []
    ops = copy_ops_with_readback([migration_item(direction)], events, refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Drift items: 1" in output
    assert "source changed" in output
    if source_change == "different":
        expected = "High" if direction == "project-to-issue" else "P1"
        assert f"expected {expected!r}" in output
        assert "Readback mismatches: 1" in output
    if source_change == "unmapped":
        assert "cannot re-plan" in output
        assert "unknown priority" in output
    assert "Readback verified" not in output
    assert len(events) == (1 if direction == "project-to-issue" else 2)


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
@pytest.mark.parametrize("current", [False, True])
def test_copy_reports_joined_item_as_drift(direction, current, tmp_path, capsys):
    def refresh(items):
        return [*items, replace(migration_item(direction, current=current),
                                item_id="item-2", issue_id="issue-2", number=43)]

    events = []
    ops = copy_ops_with_readback([migration_item(direction)], events, refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Items scanned: 1" in output
    assert "Items read back: 2" in output
    assert "Drift items: 1" in output
    assert "basefoundry/base#43" in output
    assert "joined population" in output
    if not current:
        assert "pending changes" in output
    assert "Readback verified" not in output
    assert len(events) == (1 if direction == "project-to-issue" else 2)


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
@pytest.mark.parametrize("change", ["source", "cleared", "departed", "target"])
def test_copy_reports_unwritten_item_source_change_as_drift(direction, change, tmp_path, capsys):
    def refresh(items):
        if change == "departed":
            return []
        if change == "target":
            target = items[0].issue_values if direction == "project-to-issue" else items[0].project_values
            target.clear()
            return items
        source = items[0].project_values if direction == "project-to-issue" else items[0].issue_values
        field = "Legacy priority" if direction == "project-to-issue" else "Priority"
        if change == "cleared":
            source.pop(field)
        else:
            source[field] = "P2" if direction == "project-to-issue" else "Medium"
        return items

    events = []
    ops = copy_ops_with_readback([migration_item(direction, current=True)], events, refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Drift items: 1" in output
    reason = {"departed": "left population", "target": "pending changes"}.get(change, "source changed")
    assert reason in output
    assert "Unverifiable writes: 0" in output
    assert "Readback verified" not in output
    assert not events


@pytest.mark.parametrize("direction", ["project-to-issue", "issue-to-project"])
def test_copy_reports_original_readback_unverifiable_and_drift_counts(direction, tmp_path, capsys):
    original = [migration_item(direction), replace(migration_item(direction, current=True),
                                                 item_id="item-2", issue_id="issue-2", number=43)]

    def refresh(items):
        target = items[0].issue_values if direction == "project-to-issue" else items[0].project_values
        target.pop("Priority" if direction == "project-to-issue" else "Legacy priority")
        target["Effort" if direction == "project-to-issue" else "Legacy size"] = (
            "Large" if direction == "project-to-issue" else "L"
        )
        return items[:1]

    events = []
    ops = copy_ops_with_readback(original, events, refresh)
    status = run_copy(args(direction, write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.FAILURE
    assert "Items scanned: 2" in output
    assert "Items read back: 1" in output
    assert "Values written: 2" in output
    assert "Unverifiable writes: 1" in output
    assert "Readback mismatches: 1" in output
    assert "Drift items: 2" in output
    assert ("Effort: Large=1" if direction == "project-to-issue" else "Legacy size: L=1") in output
    assert len(events) == (1 if direction == "project-to-issue" else 2)


def test_fetch_project_issue_items_uses_issue_field_query(monkeypatch: pytest.MonkeyPatch) -> None:
    response = {
        "data": {
            "node": {
                "items": {
                    "nodes": [
                        {
                            "id": "item-1",
                            "content": {
                                "id": "issue-1",
                                "number": 42,
                                "title": "test issue",
                                "repository": {"nameWithOwner": "basefoundry/base"},
                                "issueFieldValues": {
                                    "nodes": [
                                        {
                                            "__typename": "IssueFieldSingleSelectValue",
                                            "name": "High",
                                            "field": {"name": "Priority"},
                                        },
                                        {
                                            "__typename": "IssueFieldDateValue",
                                            "value": "2026-11-24",
                                            "field": {"name": "Start date"},
                                        },
                                    ]
                                },
                            },
                            "fieldValues": {
                                "nodes": [
                                    {
                                        "__typename": "ProjectV2ItemFieldSingleSelectValue",
                                        "name": "P1",
                                        "field": {"name": "Legacy priority"},
                                    }
                                ]
                            },
                        }
                    ],
                    "pageInfo": {"hasNextPage": False, "endCursor": None},
                }
            }
        }
    }
    calls: list[tuple[str, dict[str, object]]] = []

    def fake_run(query: str, variables: dict[str, object]) -> dict[str, object]:
        calls.append((query, variables))
        return response

    monkeypatch.setattr(engine, "run_graphql", fake_run)

    items = engine.fetch_project_issue_items("project-1")

    assert calls == [
        (
            graphql_queries.FETCH_PROJECT_ISSUE_ITEMS_WITH_ISSUE_FIELDS,
            {"projectId": "project-1", "cursor": None},
        )
    ]
    assert items == (
        engine.ProjectIssueData(
            item_id="item-1",
            issue_id="issue-1",
            repository="basefoundry/base",
            number=42,
            title="test issue",
            project_values={"Legacy priority": "P1"},
            issue_values={"Priority": "High", "Start date": "2026-11-24"},
        ),
    )


def test_project_to_issue_copy_is_dry_run_by_default_and_only_plans_differences(capsys):
    items = [
        project_item(project_values={"Legacy priority": "P1", "Legacy size": "S"}, issue_values={"Priority": "High"}),
        engine.ProjectIssueData("item-2", "issue-2", "basefoundry/base", 43, "already current",
            {"Legacy priority": "P2", "Legacy size": "M"}, {"Priority": "Medium", "Effort": "Medium"}),
    ]
    events: list[tuple] = []
    status = run_copy(args("project-to-issue"), copy_ops(items, events))

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert not events
    assert "Mode: dry run" in output
    assert "Values to change: 1" in output
    assert "Readback mismatches: not checked (dry run)" in output
    assert "Priority: High=1, Medium=1" in output
    assert "Effort: Medium=1, Small=1" in output


def test_project_to_issue_prefers_standard_project_fields_to_legacy_values(capsys):
    item = project_item(
        project_values={"Priority": "P2", "Legacy priority": "P1", "Size": "M", "Legacy size": "S"}
    )
    events: list[tuple] = []

    ops = replace(
        copy_ops([item], events),
        fetch_project_fields=lambda _project_id: STANDARD_AND_LEGACY_FIELDS,
    )
    status = run_copy(args("project-to-issue"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert "Priority: Medium=1" in output
    assert "Effort: Medium=1" in output


def test_project_to_issue_does_not_fall_back_to_legacy_values_when_standard_fields_exist(capsys):
    item = project_item(
        project_values={"Priority": "", "Legacy priority": "P1", "Size": "", "Legacy size": "S"}
    )
    ops = replace(
        copy_ops([item], []),
        fetch_project_fields=lambda _project_id: STANDARD_AND_LEGACY_FIELDS,
    )

    status = run_copy(args("project-to-issue"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert "Values to change: 0" in output
    assert "Priority:" not in output
    assert "Effort:" not in output


def test_project_to_issue_write_exports_before_state_and_reads_back(tmp_path: Path, capsys):
    export_path = tmp_path / "migration" / "before.json"
    items = [project_item(project_values={"Legacy priority": "P1", "Legacy size": "S"})]
    events: list[tuple] = []
    status = run_copy(
        args("project-to-issue", write=True, export_path=export_path), copy_ops(items, events)
    )

    output = capsys.readouterr().out
    snapshot = json.loads(export_path.read_text(encoding="utf-8"))
    assert status == base_cli.ExitCode.SUCCESS
    assert snapshot["items"][0]["issue_values"] == {}
    assert events == [
        ("issue", "basefoundry", "basefoundry/base", 42, {"Priority": "High", "Effort": "Small"})
    ]
    assert "Priority: High=1" in output
    assert "Effort: Small=1" in output
    for line in (
        "Items scanned: 1", "Items read back: 1", "Unverifiable writes: 0",
        "Drift items: 0", "Readback mismatches: 0", "Readback verified with zero mismatches.",
    ):
        assert line in output.splitlines()


def test_project_to_issue_write_refuses_to_overwrite_export(tmp_path: Path):
    export_path = tmp_path / "before.json"
    export_path.write_text("keep", encoding="utf-8")
    items = [project_item(project_values={"Legacy priority": "P1"})]

    with pytest.raises(engine.ProjectUsageError, match="Could not write before-state export"):
        run_copy(
            args("project-to-issue", write=True, export_path=export_path), copy_ops(items, [])
        )
    assert export_path.read_text(encoding="utf-8") == "keep"


def test_project_to_issue_rerun_skips_values_that_already_match(tmp_path: Path, capsys):
    export_path = tmp_path / "before.json"
    items = [project_item(
        project_values={"Legacy priority": "P1", "Legacy size": "S"},
        issue_values={"Priority": "High", "Effort": "Small"},
    )]
    events: list[tuple] = []

    status = run_copy(
        args("project-to-issue", write=True, export_path=export_path), copy_ops(items, events)
    )

    assert status == base_cli.ExitCode.SUCCESS
    assert not events
    assert "Values to change: 0" in capsys.readouterr().out


def test_issue_to_project_copy_writes_only_differences_and_verifies(tmp_path: Path, capsys):
    export_path = tmp_path / "before.json"
    items = [project_item(issue_values={"Priority": "Urgent", "Effort": "Tiny"})]
    events: list[tuple] = []
    status = run_copy(
        args("issue-to-project", write=True, export_path=export_path), copy_ops(items, events)
    )

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert events == [("project", "item-1", "Legacy priority", "P0"), ("project", "item-1", "Legacy size", "T")]
    assert json.loads(export_path.read_text(encoding="utf-8"))["items"][0]["project_values"] == {}
    assert "Legacy priority: P0=1" in output
    assert "Legacy size: T=1" in output
    for line in (
        "Items scanned: 1", "Items read back: 1", "Unverifiable writes: 0",
        "Drift items: 0", "Readback mismatches: 0", "Readback verified with zero mismatches.",
    ):
        assert line in output.splitlines()
    assert "Values written: 2" in output


def test_issue_to_project_prefers_standard_fields_when_legacy_fields_also_exist(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    items = [project_item(issue_values={"Priority": "Urgent", "Effort": "Tiny"})]
    events: list[tuple] = []
    ops = replace(copy_ops(items, events), fetch_project_fields=lambda _project_id: STANDARD_AND_LEGACY_FIELDS)

    status = run_copy(args("issue-to-project", write=True, export_path=tmp_path / "before.json"), ops)

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("project", "item-1", "Priority", "P0"),
        ("project", "item-1", "Size", "T"),
    ]
    assert "Priority: P0=1" in output
    assert "Size: T=1" in output


def test_copy_paces_writes_reports_partial_progress_and_resumes_with_new_export(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    item = project_item(issue_values={"Priority": "Urgent", "Effort": "Tiny"})
    events: list[tuple] = []
    waits: list[float] = []
    ops = copy_ops([item], events)
    original_update = ops.update_item_field
    update_count = 0

    def fail_second_update(project_id: str, item_id: str, update: engine.FieldUpdate) -> None:
        nonlocal update_count
        update_count += 1
        if update_count == 2:
            raise engine.ProjectError("simulated write failure")
        original_update(project_id, item_id, update)

    ops = replace(ops, update_item_field=fail_second_update)
    first_export = tmp_path / "first-before.json"
    with pytest.raises(engine.ProjectError, match="simulated write failure"):
        copy_command.copy_issue_fields_command(
            args("issue-to-project", write=True, export_path=first_export), ops, sleep=waits.append
        )

    assert waits == [copy_command.COPY_WRITE_INTERVAL_SECONDS]
    assert first_export.exists()
    error = capsys.readouterr().err
    assert "Copy stopped after 1 values were written" in error
    assert "rerun with a new --export path" in error

    next_export = tmp_path / "resume-before.json"
    status = run_copy(args("issue-to-project", write=True, export_path=next_export), copy_ops([item], events))
    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert events[-1] == ("project", "item-1", "Legacy size", "T")
    assert "Values written: 1" in output


def test_copy_reports_partial_progress_when_readback_fails(
    tmp_path: Path, capsys: pytest.CaptureFixture[str]
) -> None:
    item = project_item(issue_values={"Priority": "Urgent", "Effort": "Tiny"})
    events: list[tuple] = []
    ops = copy_ops([item], events)
    fetch_count = 0

    def fail_readback(_project_id: str) -> tuple[engine.ProjectIssueData, ...]:
        nonlocal fetch_count
        fetch_count += 1
        if fetch_count == 2:
            raise engine.ProjectError("simulated readback failure")
        return (item,)

    ops = replace(ops, fetch_project_issue_items=fail_readback)
    with pytest.raises(engine.ProjectError, match="simulated readback failure"):
        copy_command.copy_issue_fields_command(
            args("issue-to-project", write=True, export_path=tmp_path / "before.json"),
            ops,
            sleep=lambda _seconds: None,
        )

    error = capsys.readouterr().err
    assert "Copy stopped after 2 values were written" in error
    assert "rerun with a new --export path" in error


def test_issue_to_project_copy_defaults_to_dry_run(capsys):
    items = [project_item(issue_values={"Priority": "Urgent", "Effort": "Tiny"})]
    events: list[tuple] = []

    status = run_copy(args("issue-to-project"), copy_ops(items, events))

    output = capsys.readouterr().out
    assert status == base_cli.ExitCode.SUCCESS
    assert not events
    assert "Mode: dry run" in output
    assert "Legacy priority: P0=1" in output
    assert "Legacy size: T=1" in output
    assert "Readback mismatches: not checked (dry run)" in output


def test_issue_to_project_rerun_skips_already_matching_values(tmp_path: Path, capsys):
    export_path = tmp_path / "before.json"
    items = [project_item(
        issue_values={"Priority": "Low", "Effort": "Large"},
        project_values={"Legacy priority": "P3", "Legacy size": "L"},
    )]
    events: list[tuple] = []
    status = run_copy(
        args("issue-to-project", write=True, export_path=export_path), copy_ops(items, events)
    )

    assert status == base_cli.ExitCode.SUCCESS
    assert not events
    assert "Values to change: 0" in capsys.readouterr().out


@pytest.mark.parametrize(
    ("project_values", "field"),
    [
        ({"Legacy priority": "Tiny"}, "Priority"),
        ({"Legacy size": "High"}, "Effort"),
    ],
)
def test_project_to_issue_rejects_option_from_the_other_field(
    project_values: dict[str, str], field: str,
) -> None:
    item = project_item(project_values=project_values)

    with pytest.raises(engine.ProjectUsageError, match=f"unmapped {field} value"):
        run_copy(args("project-to-issue"), copy_ops([item], []))


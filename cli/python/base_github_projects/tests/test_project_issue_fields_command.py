from __future__ import annotations

from collections.abc import Callable
from dataclasses import replace
from pathlib import Path
from typing import NoReturn

import base_cli
import pytest

from base_github_projects import engine, project_schema
from base_github_projects import project_issue_fields_command
from base_github_projects.project_operations import ProjectOperations


PROJECT = engine.ProjectInfo(project_id="project-id", title="Base Roadmap")
FIELDS = (
    engine.ProjectField(field_id="status-field", name="Status", data_type="SINGLE_SELECT"),
    engine.ProjectField(field_id="priority-field", name="Priority", data_type="SINGLE_SELECT"),
)
UPDATES = (
    engine.FieldUpdate("status-field", "status-in-progress", "Status", "In Progress"),
    engine.FieldUpdate("priority-field", "priority-p2", "Priority", "P2"),
)


def unexpected(operation: str) -> Callable[..., NoReturn]:
    def fail(*_args: object, **_kwargs: object) -> NoReturn:
        pytest.fail(f"{operation} should not run")

    return fail


def issue_arguments(*, dry_run: bool = False, repo: str = "basefoundry/base") -> engine.ProjectArguments:
    return engine.ProjectArguments(
        area="project",
        command="issue-set-fields",
        project_title="Base Roadmap",
        owner="basefoundry",
        repo=repo,
        issue_number=1604,
        field_values={"status": "In Progress", "priority": "P2"},
        dry_run=dry_run,
    )


def base_operations() -> ProjectOperations:
    def find_project(owner: str, title: str) -> engine.OwnerInfo:
        assert owner == "basefoundry"
        assert title == "Base Roadmap"
        return engine.OwnerInfo(owner_id="owner-id", login=owner, project=PROJECT)

    def fetch_fields(project_id: str) -> tuple[engine.ProjectField, ...]:
        assert project_id == "project-id"
        return FIELDS

    def resolve_updates(
        fields: tuple[engine.ProjectField, ...],
        values: dict[str, str],
        *,
        project_title: str,
    ) -> tuple[engine.FieldUpdate, ...]:
        assert fields == FIELDS
        assert values == {"status": "In Progress", "priority": "P2"}
        assert project_title == "Base Roadmap"
        return UPDATES

    def fetch_issue(owner: str, name: str, number: int) -> str:
        assert (owner, name, number) == ("basefoundry", "base", 1604)
        return "issue-id"

    def find_item(project_id: str, issue_id: str) -> str:
        assert (project_id, issue_id) == ("project-id", "issue-id")
        return "item-id"

    def find_item_state(project_id: str, issue_id: str) -> engine.ProjectItemState:
        assert (project_id, issue_id) == ("project-id", "issue-id")
        return engine.ProjectItemState(item_id="item-id", values={})

    return replace(
        engine.project_operations(),
        require_owner=lambda args: args.owner or pytest.fail("owner is required"),
        require_repo=lambda args: args.repo or pytest.fail("repo is required"),
        find_owner_and_project=find_project,
        fetch_project_fields=fetch_fields,
        fetch_project_repository_names=lambda project_id: (
            {"basefoundry/base"} if project_id == "project-id" else set()
        ),
        issue_field_values_for_args=lambda args: args.field_values or {},
        resolve_issue_field_updates=resolve_updates,
        split_repo=engine.split_repo,
        fetch_issue_id=fetch_issue,
        find_project_item_id=find_item,
        find_project_item_state=find_item_state,
        verify_item_fields=lambda *_: None,
        add_project_item=unexpected("add_project_item"),
        update_item_field=unexpected("update_item_field"),
    )


def test_non_numeric_issue_number_exits_usage_before_command_operations(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    tmp_path: Path,
) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.setenv("BASE_CACHE_DIR", str(tmp_path / ".cache" / "base"))
    monkeypatch.setattr(engine, "run_command", unexpected("run_command"))

    status = engine.main(
        [
            "project",
            "issue",
            "set-fields",
            "not-a-number",
            "--project",
            "Base Roadmap",
            "--owner",
            "basefoundry",
            "--repo",
            "basefoundry/base",
        ]
    )

    captured = capsys.readouterr()
    assert status == 2
    assert captured.out == ""
    assert "ERROR: Invalid issue number 'not-a-number'." in captured.err


def test_missing_project_is_a_controlled_error_before_field_lookup() -> None:
    ops = replace(
        base_operations(),
        find_owner_and_project=lambda owner, _title: engine.OwnerInfo(
            owner_id="owner-id",
            login=owner,
            project=None,
        ),
        fetch_project_fields=unexpected("fetch_project_fields"),
    )

    with pytest.raises(engine.ProjectError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert str(excinfo.value) == "Project 'Base Roadmap' was not found for owner 'basefoundry'."


def test_missing_field_updates_is_a_usage_error_before_issue_lookup() -> None:
    ops = replace(
        base_operations(),
        issue_field_values_for_args=lambda _args: {},
        resolve_issue_field_updates=lambda _fields, _values, *, project_title: (),
        fetch_issue_id=unexpected("fetch_issue_id"),
    )

    with pytest.raises(engine.ProjectUsageError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert str(excinfo.value) == "At least one field option must be provided."


@pytest.mark.parametrize(
    ("option", "value"),
    (
        ("--risk-tier", "High"),
        ("--start-date", "2026-12-01"),
        ("--target-date", "2026-12-31"),
    ),
)
@pytest.mark.parametrize("path", ("graphql", "rest"))
def test_unset_field_source_rejects_risk_and_date_options_from_argv(
    tmp_path: Path,
    option: str,
    value: str,
    path: str,
) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text("project: {}\n", encoding="utf-8")
    args = engine.parse_args(
        (
            "project", "issue", "set-fields", "1604", "--project", "Base Roadmap",
            "--owner", "basefoundry", "--repo", "basefoundry/base", "--config", str(config_path),
            option, value,
        )
    )

    with pytest.raises(engine.ProjectUsageError, match="require project.field_source"):
        if path == "graphql":
            ops = replace(
                base_operations(),
                fetch_project_fields=lambda _project_id: (),
                project_config_for_args=project_schema.project_config_for_args,
                issue_field_values_for_args=project_schema.issue_field_values_for_args,
            )
            project_issue_fields_command.issue_set_fields_command(args, ops)
        else:
            engine.rest_issue_set_fields_command(args)


def test_issue_field_options_from_argv_write_risk_and_dates_with_explicit_start_date(
    tmp_path: Path,
) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text("project:\n  field_source: issue_fields\n", encoding="utf-8")
    args = engine.parse_args(
        (
            "project", "issue", "set-fields", "1604", "--project", "Base Roadmap",
            "--owner", "basefoundry", "--repo", "basefoundry/base", "--config", str(config_path),
            "--risk-tier", "High", "--start-date", "2026-12-01",
            "--target-date=2026-12-31", "--start-date-today-if-empty",
        )
    )
    writes: list[dict[str, str]] = []
    ops = replace(
        base_operations(),
        fetch_project_fields=lambda _project_id: (),
        project_config_for_args=project_schema.project_config_for_args,
        issue_field_values_for_args=project_schema.issue_field_values_for_args,
        resolve_issue_field_updates=lambda _fields, _values, *, project_title: (),
        fetch_issue_id=lambda _owner, _repo, _number: "issue-id",
        find_project_item_state=lambda _project_id, _issue_id: engine.ProjectItemState("item-id", {}),
        organization_issue_field_ids=lambda _owner: {
            "Risk tier": 1,
            "Start date": 2,
            "Target date": 3,
        },
        read_issue_field_values=lambda *_args, **_kw: writes[-1] if writes else {},
        write_issue_field_values=lambda _owner, _repo, _number, values, **_kwargs: writes.append(dict(values)),
    )

    status = project_issue_fields_command.issue_set_fields_command(args, ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert writes == [{
        "Risk tier": "High",
        "Start date": "2026-12-01",
        "Target date": "2026-12-31",
    }]


@pytest.mark.parametrize("path", ("graphql", "rest"))
def test_unknown_command_line_issue_field_key_is_a_usage_error(path: str) -> None:
    args = replace(issue_arguments(), field_values={"unknown_field": "value"})

    with pytest.raises(engine.ProjectUsageError, match="Unknown issue field key.*unknown_field"):
        if path == "graphql":
            project_issue_fields_command.issue_set_fields_command(
                args,
                replace(base_operations(), require_owner=unexpected("require_owner")),
            )
        else:
            engine.rest_issue_set_fields_command(args)


def test_assignee_config_default_is_still_ignored(tmp_path: Path) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text(
        "project:\n  field_source: project_fields\n  issue_defaults:\n    assignee: codeforester\n",
        encoding="utf-8",
    )
    args = replace(issue_arguments(), config_path=str(config_path), field_values={"status": "Backlog"})
    ops = replace(
        base_operations(),
        project_config_for_args=project_schema.project_config_for_args,
        issue_field_values_for_args=project_schema.issue_field_values_for_args,
    )
    config = project_schema.project_config_for_args(args)

    project_values, issue_values, _field_ids = project_issue_fields_command.requested_values(
        args, ops, config, "basefoundry", "base"
    )

    assert project_values == {"status": "Backlog"}
    assert issue_values == {}


def test_unlinked_repository_is_rejected_before_field_or_issue_lookup() -> None:
    ops = replace(
        base_operations(),
        fetch_project_repository_names=lambda _project_id: {"basefoundry/base"},
        fetch_project_fields=unexpected("fetch_project_fields"),
        fetch_issue_id=unexpected("fetch_issue_id"),
    )
    args = issue_arguments(repo="basefoundry/base-cli")

    with pytest.raises(engine.ProjectUsageError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(args, ops)

    assert str(excinfo.value) == (
        "Project 'Base Roadmap' is not linked to repository 'basefoundry/base-cli'. "
        "Refusing to add or update an issue across repositories. "
        "Use the repository's linked Project or pass --allow-cross-repo intentionally. "
        "Linked repositories: basefoundry/base."
    )


def test_allow_cross_repo_preserves_explicit_cross_project_behavior(
    capsys: pytest.CaptureFixture[str],
) -> None:
    events: list[tuple[str, ...]] = []

    def find_item(project_id: str, issue_id: str) -> None:
        events.append(("find", project_id, issue_id))

    def add_item(project_id: str, issue_id: str) -> str:
        events.append(("add", project_id, issue_id))
        return "new-item"

    def update_item(project_id: str, item_id: str, update: engine.FieldUpdate) -> None:
        events.append(("update", project_id, item_id, update.field_name, update.option_name))

    ops = replace(
        base_operations(),
        fetch_project_repository_names=lambda _project_id: {"basefoundry/base"},
        fetch_issue_id=lambda owner, name, number: (
            "issue-id"
            if (owner, name, number) == ("basefoundry", "base-cli", 1604)
            else pytest.fail("unexpected issue lookup")
        ),
        find_project_item_state=find_item,
        add_project_item=add_item,
        update_item_field=update_item,
    )
    args = replace(issue_arguments(repo="basefoundry/base-cli"), allow_cross_repo=True)

    status = project_issue_fields_command.issue_set_fields_command(args, ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("find", "project-id", "issue-id"),
        ("add", "project-id", "issue-id"),
        ("update", "project-id", "new-item", "Status", "In Progress"),
        ("update", "project-id", "new-item", "Priority", "P2"),
    ]
    assert "--allow-cross-repo" in capsys.readouterr().err


def test_malformed_repo_is_a_usage_error_before_issue_lookup() -> None:
    ops = replace(base_operations(), fetch_issue_id=unexpected("fetch_issue_id"))

    with pytest.raises(engine.ProjectUsageError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(repo="basefoundry"), ops)

    assert str(excinfo.value) == "Repository must be in owner/name form, got 'basefoundry'."


def test_invalid_field_update_is_a_usage_error_before_issue_lookup() -> None:
    def reject_update(
        _fields: tuple[engine.ProjectField, ...],
        _values: dict[str, str],
        *,
        project_title: str,
    ) -> tuple[engine.FieldUpdate, ...]:
        raise engine.ProjectUsageError(f"Priority option 'P9' was not found in Project '{project_title}'.")

    ops = replace(
        base_operations(),
        resolve_issue_field_updates=reject_update,
        fetch_issue_id=unexpected("fetch_issue_id"),
    )

    with pytest.raises(engine.ProjectUsageError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert str(excinfo.value) == "Priority option 'P9' was not found in Project 'Base Roadmap'."


def test_dry_run_with_missing_item_performs_no_mutations(
    capsys: pytest.CaptureFixture[str],
) -> None:
    ops = replace(
        base_operations(),
        find_project_item_state=lambda _project_id, _issue_id: None,
    )

    status = project_issue_fields_command.issue_set_fields_command(issue_arguments(dry_run=True), ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert capsys.readouterr().out.splitlines() == [
        "[DRY-RUN] Would add issue #1604 to Project 'Base Roadmap' if needed.",
        "[DRY-RUN] Would set Status to In Progress.",
        "[DRY-RUN] Would set Priority to P2.",
    ]


def test_existing_item_receives_multiple_updates_in_resolved_order(
    capsys: pytest.CaptureFixture[str],
) -> None:
    events: list[tuple[str, ...]] = []

    def find_item(project_id: str, issue_id: str) -> engine.ProjectItemState:
        events.append(("find", project_id, issue_id))
        return engine.ProjectItemState(item_id="existing-item", values={})

    def update_item(project_id: str, item_id: str, update: engine.FieldUpdate) -> None:
        events.append(("update", project_id, item_id, update.field_name, update.option_name))

    ops = replace(
        base_operations(),
        find_project_item_state=find_item,
        update_item_field=update_item,
    )

    status = project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("find", "project-id", "issue-id"),
        ("update", "project-id", "existing-item", "Status", "In Progress"),
        ("update", "project-id", "existing-item", "Priority", "P2"),
    ]
    assert capsys.readouterr().out == "✓ Updated Project metadata for issue #1604\n"


def test_missing_item_is_added_before_field_updates() -> None:
    events: list[tuple[str, ...]] = []

    def find_item(project_id: str, issue_id: str) -> None:
        events.append(("find", project_id, issue_id))

    def add_item(project_id: str, issue_id: str) -> str:
        events.append(("add", project_id, issue_id))
        return "new-item"

    def update_item(project_id: str, item_id: str, update: engine.FieldUpdate) -> None:
        events.append(("update", project_id, item_id, update.field_name, update.option_name))

    ops = replace(
        base_operations(),
        find_project_item_state=find_item,
        add_project_item=add_item,
        update_item_field=update_item,
    )

    status = project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("find", "project-id", "issue-id"),
        ("add", "project-id", "issue-id"),
        ("update", "project-id", "new-item", "Status", "In Progress"),
        ("update", "project-id", "new-item", "Priority", "P2"),
    ]


def test_existing_item_with_current_values_skips_field_mutations(
    capsys: pytest.CaptureFixture[str],
) -> None:
    ops = replace(
        base_operations(),
        find_project_item_state=lambda _project_id, _issue_id: engine.ProjectItemState(
            item_id="existing-item",
            values={"Status": "In Progress", "Priority": "P2"},
        ),
    )

    status = project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert capsys.readouterr().out == "✓ Project metadata already current for issue #1604\n"


def test_issue_lookup_failure_propagates_controlled_error_without_mutation() -> None:
    def fail_issue_lookup(_owner: str, _name: str, number: int) -> str:
        raise engine.ProjectError(f"Issue #{number} was not found in basefoundry/base.")

    ops = replace(base_operations(), fetch_issue_id=fail_issue_lookup)

    with pytest.raises(engine.ProjectError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert str(excinfo.value) == "Issue #1604 was not found in basefoundry/base."


def test_add_item_failure_propagates_controlled_error_before_updates() -> None:
    def fail_add(_project_id: str, _issue_id: str) -> str:
        raise engine.ProjectError("Could not add issue to GitHub Project.")

    ops = replace(
        base_operations(),
        find_project_item_state=lambda _project_id, _issue_id: None,
        add_project_item=fail_add,
    )

    with pytest.raises(engine.ProjectError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert "partial" in str(excinfo.value)


def test_partial_field_update_failure_is_deterministic_and_stops_later_updates() -> None:
    events: list[tuple[str, str]] = []
    updates = UPDATES + (engine.FieldUpdate("area-field", "area-ci", "Area", "CI"),)

    def update_item(_project_id: str, _item_id: str, update: engine.FieldUpdate) -> None:
        events.append((update.field_name, update.option_name))
        if update.field_name == "Priority":
            raise engine.ProjectError("Could not update Priority for Project item.")

    ops = replace(
        base_operations(),
        resolve_issue_field_updates=lambda _fields, _values, *, project_title: updates,
        update_item_field=update_item,
    )

    with pytest.raises(engine.ProjectError) as excinfo:
        project_issue_fields_command.issue_set_fields_command(issue_arguments(), ops)

    assert "Priority" in str(excinfo.value) and "partial" in str(excinfo.value)
    assert events == [("Status", "In Progress"), ("Priority", "P2")]


def test_issue_fields_source_writes_priority_and_effort_to_the_issue(tmp_path: Path) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text("project:\n  field_source: issue_fields\n", encoding="utf-8")
    events: list[tuple] = []
    fields = (engine.ProjectField("status", "Status", "SINGLE_SELECT"),)

    ops = replace(
        base_operations(),
        fetch_project_fields=lambda _project_id: fields,
        project_config_for_args=project_schema.project_config_for_args,
        issue_field_values_for_args=project_schema.issue_field_values_for_args,
        resolve_issue_field_updates=project_schema.resolve_issue_field_updates,
        fetch_issue_id=lambda _owner, _repo, _number: "issue-id",
        find_project_item_state=lambda _project_id, _issue_id: None,
        organization_issue_field_ids=lambda owner: (
            events.append(("field-ids", owner)) or {"Priority": 1, "Effort": 2}
        ),
        read_issue_field_values=lambda owner, repo, number, **kw: {"Effort": "Tiny"} if kw else (
            events.append(("read", owner, repo, number)) or {"Priority": "High"}
        ),
        write_issue_field_values=lambda owner, repository, number, values, **_kwargs: events.append(
            ("write", owner, repository, number, dict(values))
        ),
        update_item_field=unexpected("update_item_field"),
        add_project_item=unexpected("add_project_item"),
    )
    args = engine.ProjectArguments(
        area="project",
        command="issue-set-fields",
        project_title="Base Roadmap",
        owner="basefoundry",
        repo="basefoundry/base",
        config_path=str(config_path),
        issue_number=1604,
        field_values={"priority": "High", "effort": "Tiny"},
    )

    status = project_issue_fields_command.issue_set_fields_command(args, ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("field-ids", "basefoundry"),
        ("read", "basefoundry", "base", 1604),
        ("write", "basefoundry", "basefoundry/base", 1604, {"Effort": "Tiny"}),
    ]


def test_project_fields_rollback_keeps_priority_effort_in_legacy_project_fields(
    tmp_path: Path,
) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text("project:\n  field_source: project_fields\n", encoding="utf-8")
    events: list[tuple] = []
    fields = (
        engine.ProjectField(
            "priority",
            "Legacy priority",
            "SINGLE_SELECT",
            (engine.SelectOption("P1", "BLUE", "", "p1"),),
        ),
        engine.ProjectField("size", "Legacy size", "SINGLE_SELECT", (engine.SelectOption("S", "GREEN", "", "s"),)),
    )

    ops = replace(
        base_operations(),
        fetch_project_fields=lambda _project_id: fields,
        project_config_for_args=project_schema.project_config_for_args,
        issue_field_values_for_args=project_schema.issue_field_values_for_args,
        resolve_issue_field_updates=project_schema.resolve_issue_field_updates,
        fetch_issue_id=lambda _owner, _repo, _number: "issue-id",
        find_project_item_state=lambda _project_id, _issue_id: engine.ProjectItemState("item", {}),
        organization_issue_field_ids=lambda owner: events.append(("field-ids", owner)) or {"Risk tier": 3},
        read_issue_field_values=lambda owner, repo, number, **kw: (
            {"Risk tier": "High"} if kw else events.append(("read", owner, repo, number)) or {}
        ),
        write_issue_field_values=lambda owner, repository, number, values, **_kwargs: events.append(
            ("write", owner, repository, number, dict(values))
        ),
        update_item_field=lambda _project_id, _item_id, update: events.append(
            ("project", update.field_name, update.option_name)
        ),
    )
    args = engine.ProjectArguments(
        area="project",
        command="issue-set-fields",
        project_title="Base Roadmap",
        owner="basefoundry",
        repo="basefoundry/base",
        config_path=str(config_path),
        issue_number=1604,
        field_values={"priority": "P1", "effort": "Small", "risk_tier": "High"},
    )

    status = project_issue_fields_command.issue_set_fields_command(args, ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [
        ("field-ids", "basefoundry"),
        ("read", "basefoundry", "base", 1604),
        ("project", "Legacy priority", "P1"),
        ("project", "Legacy size", "S"),
        ("write", "basefoundry", "basefoundry/base", 1604, {"Risk tier": "High"}),
    ]


def test_unset_field_source_preserves_project_priority_and_size_behavior(tmp_path: Path) -> None:
    config_path = tmp_path / "base-project.yml"
    config_path.write_text("project: {}\n", encoding="utf-8")
    events: list[tuple] = []
    fields = (
        engine.ProjectField("priority", "Priority", "SINGLE_SELECT", (engine.SelectOption("P1", "BLUE", "", "p1"),)),
        engine.ProjectField("size", "Size", "SINGLE_SELECT", (engine.SelectOption("S", "GREEN", "", "s"),)),
    )

    ops = replace(
        base_operations(),
        fetch_project_fields=lambda _project_id: fields,
        project_config_for_args=project_schema.project_config_for_args,
        issue_field_values_for_args=project_schema.issue_field_values_for_args,
        resolve_issue_field_updates=project_schema.resolve_issue_field_updates,
        fetch_issue_id=lambda _owner, _repo, _number: "issue-id",
        find_project_item_state=lambda _project_id, _issue_id: engine.ProjectItemState("item", {}),
        update_item_field=lambda _project_id, _item_id, update: events.append(
            (update.field_name, update.option_name)
        ),
        read_issue_field_values=lambda *_args: pytest.fail("unset mode must not read issue fields"),
        write_issue_field_values=lambda *_args, **_kwargs: pytest.fail("unset mode must not write issue fields"),
    )
    args = engine.ProjectArguments(
        area="project",
        command="issue-set-fields",
        project_title="Base Roadmap",
        owner="basefoundry",
        repo="basefoundry/base",
        config_path=str(config_path),
        issue_number=1604,
        field_values={"priority": "P1", "size": "S"},
    )

    status = project_issue_fields_command.issue_set_fields_command(args, ops)

    assert status == base_cli.ExitCode.SUCCESS
    assert events == [("Priority", "P1"), ("Size", "S")]


def test_set_fields_rejects_dropped_native_write(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    config = tmp_path / "project.yml"
    config.write_text("project:\n  field_source: issue_fields\n")
    events = []
    args = replace(issue_arguments(), config_path=str(config), field_values={"priority": "Medium"})
    ops = replace(
        base_operations(),
        resolve_issue_field_updates=lambda *a, **kw: (),
        organization_issue_field_ids=lambda owner: {"Priority": 42},
        read_issue_field_values=lambda *a, **kw: events.append("read") or {},
        write_issue_field_values=lambda *a, **kw: events.append("write"),
    )
    with pytest.raises(engine.ProjectError, match="#1604.*Priority.*partial"):
        project_issue_fields_command.issue_set_fields_command(args, ops)
    assert events == ["read", "write", "read"]
    assert not capsys.readouterr().out


@pytest.mark.parametrize(
    "case", ["ok", "wrong-item", "issue-source", "option", "duplicate", "missing", "transport", "auth", "write-error"]
)
def test_project_update_pins_item_and_option_without_replay(
    case: str, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    events = []

    def read(query, variables):
        assert query == engine.queries.VERIFY_ITEM_FIELDS
        assert variables == {"itemId": "item-id"}
        events.append("readback")
        if case == "transport":
            raise engine.ProjectTransportError("secret raw response")
        row = {
            "field": {"name": "Status", "id": "status-field", "isIssueField": case == "issue-source"},
            "name": "In Progress",
            "optionId": "stale" if case == "option" else "status-in-progress",
        }
        nodes = {"missing": [], "duplicate": [row, row]}.get(case, [row])
        return {"data": {"node": {
            "id": "other" if case == "wrong-item" else "item-id",
            "content": {"id": "issue-id"},
            "project": {"id": "project-id"},
            "fieldValues": {"nodes": nodes, "pageInfo": {"hasNextPage": False}},
        }}}

    def write(*_args):
        events.append("write")
        if case == "auth":
            raise engine.ProjectAuthError("secret")
        if case == "write-error":
            raise engine.ProjectTransportError("secret")

    ops = replace(
        base_operations(),
        resolve_issue_field_updates=lambda *a, **kw: UPDATES[:1],
        update_item_field=write,
        verify_item_fields=engine.verify_item_fields,
    )
    monkeypatch.setattr(engine, "run_graphql", read)
    monkeypatch.setattr(engine, "project_operations", lambda: ops)
    monkeypatch.setattr(engine, "rest_issue_set_fields_command", unexpected("fallback"))
    monkeypatch.setattr(engine, "parse_args", lambda _: issue_arguments())
    status = engine.main(["project"])
    assert events == (["write"] if case in {"auth", "write-error"} else ["write", "readback"])
    captured = capsys.readouterr()
    if case == "auth":
        assert status == 3 and "gh auth refresh" in captured.err
    if case == "ok":
        assert status == 0
        assert "Updated Project" in captured.out
    else:
        assert status != 0 and not captured.out
        assert "secret" not in captured.err
        assert "#1604" in captured.err and "Status" in captured.err and "partial" in captured.err


@pytest.mark.parametrize("case", ["ok", "wrong-id", "duplicate", "stale", "transport", "dry-run", "no-op"])
def test_mixed_update_checks_only_attempted_native_fields(
    case: str, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    from base_github_projects import issue_field_values

    config = tmp_path / "project.yml"
    config.write_text("project:\n  field_source: issue_fields\n")
    args = replace(
        issue_arguments(dry_run=case == "dry-run"),
        config_path=str(config),
        field_values={"priority": "Medium", "status": "In Progress"},
        start_date_today_if_empty=True,
    )
    trace = []

    def api(path, **kwargs):
        assert path == "repos/basefoundry/base/issues/1604/issue-field-values"
        if kwargs.get("method") == "POST":
            assert kwargs["payload"] == {"issue_field_values": [{"field_id": 42, "value": "Medium"}]}
            trace.append("post")
            return {}
        trace.append("get")
        other = {"issue_field_id": 43, "issue_field_name": "Start date", "value": "2026-01-01"}
        if "post" not in trace and case != "no-op":
            return [other]
        if case == "transport":
            raise engine.ProjectTransportError("secret")
        row = {
            "issue_field_id": 11 if case == "wrong-id" else 42,
            "issue_field_name": "Priority",
            "single_select_option": {"name": "High" if case == "stale" else "Medium"},
        }
        return [other, row, row] if case == "duplicate" else [other, row]

    monkeypatch.setattr(issue_field_values, "run_issue_fields_api", api)
    ops = replace(
        base_operations(),
        organization_issue_field_ids=lambda owner: {"Priority": 42, "Start date": 43},
        resolve_issue_field_updates=lambda *a, **kw: UPDATES[:1],
        find_project_item_state=lambda *a: engine.ProjectItemState(
            "item", {"Status": "In Progress"} if case == "no-op" else {}
        ),
        update_item_field=lambda *a: trace.append("project"),
        verify_item_fields=lambda *a: trace.append("verify"),
    )
    if case in {"ok", "dry-run", "no-op"}:
        assert project_issue_fields_command.issue_set_fields_command(args, ops) == 0
    else:
        with pytest.raises(engine.ProjectError, match="#1604.*Priority.*partial") as error:
            project_issue_fields_command.issue_set_fields_command(args, ops)
        assert "secret" not in str(error.value)
    assert trace == (["get", "get"] if case in {"dry-run", "no-op"}
                     else ["get", "get", "project", "verify", "post", "get"])

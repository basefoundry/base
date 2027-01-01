from __future__ import annotations

import copy
import json
from dataclasses import replace
from pathlib import Path
from typing import Any

import pytest

from base_github_projects import engine
from base_github_projects import project_graphql
from base_github_projects import project_rest
from base_github_projects.project_transport_errors import PROJECT_TRANSPORT_ERROR_MARKERS
from base_github_projects.project_errors import ProjectAuthError
from base_github_projects.project_errors import ProjectDuplicateItemError
from base_github_projects.project_errors import ProjectError
from base_github_projects.project_errors import ProjectTransportError
from base_github_projects.project_model import FieldUpdate
from base_github_projects.project_model import ProjectArguments


FIXTURE_PATH = Path(__file__).resolve().parents[4] / "tests" / "fixtures" / "project-transport.json"


@pytest.mark.parametrize("marker", PROJECT_TRANSPORT_ERROR_MARKERS)
def test_graphql_and_rest_share_transport_error_classification(marker: str) -> None:
    message = f"GitHub request failed: {marker.upper()}"

    assert project_graphql.is_project_transport_error(message)
    assert project_rest.is_project_transport_error(message)


def test_transport_error_classification_keeps_auth_and_graphql_specific_cases() -> None:
    for message in ("Bad credentials", "403 Forbidden", "Project scope required"):
        assert not project_graphql.is_project_transport_error(message)
        assert not project_rest.is_project_transport_error(message)

    assert project_graphql.is_project_transport_error("Unknown owner type 'Organization'")
    assert not project_rest.is_project_transport_error("Unknown owner type 'Organization'")
    assert not project_graphql.is_project_transport_error("ordinary validation failure")
    assert not project_rest.is_project_transport_error("ordinary validation failure")


def fixture() -> dict[str, Any]:
    return json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))


def test_engine_routes_classified_graphql_failure_to_rest_issue_recovery(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    calls: list[project_rest.RestIssueFieldRequest] = []

    def fail_transport(_owner: str, _title: str) -> engine.OwnerInfo:
        raise ProjectTransportError("API rate limit already exceeded")

    class FakeRestTransport:
        def reconcile_issue_fields(self, request: project_rest.RestIssueFieldRequest) -> int:
            calls.append(request)
            return 0

    monkeypatch.setattr(engine, "RestProjectTransport", FakeRestTransport)
    args = ProjectArguments(
        area="project",
        command="issue-set-fields",
        project_title="base",
        owner="basefoundry",
        repo="basefoundry/base",
        issue_number=1311,
        field_values={"status": "Backlog"},
    )
    ops = replace(engine.project_operations(), find_owner_and_project=fail_transport)
    monkeypatch.setattr(engine, "project_operations", lambda: ops)

    assert engine.issue_set_fields_command(args) == 0
    assert calls[0].project_title == "base"
    warning = capsys.readouterr().err
    assert "using REST Projects API" in warning and "API rate limit already exceeded" not in warning


def test_rest_transport_reads_the_shared_project_contract_fixture() -> None:
    payload = fixture()

    def run(path: str, **_kwargs: object) -> object:
        if path == "users/basefoundry":
            return payload["owner"]
        if path == "orgs/basefoundry/projectsV2?per_page=100":
            return payload["projects"]
        if path.endswith("projectsV2/1/fields?per_page=100"):
            return payload["fields"]
        raise AssertionError(f"unexpected REST path: {path}")

    transport = project_rest.RestProjectTransport(run=run, sleep=lambda _seconds: None)
    owner = transport.find_owner_and_project("basefoundry", "base")

    assert owner.project is not None
    assert owner.project.project_number == 1
    assert owner.project.owner_type == "Organization"
    assert [field.name for field in transport.fetch_project_fields(owner.project)] == [
        "Status",
        "Priority",
        "Size",
        "Area",
        "Initiative",
    ]


def test_run_rest_keeps_auth_transport_and_duplicate_failures_distinct(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    cases = [
        ("Bad credentials", ProjectAuthError),
        ("API rate limit exceeded", ProjectTransportError),
        ("Content already exists in this project (HTTP 422)", ProjectDuplicateItemError),
    ]
    for message, error_type in cases:
        completed = project_rest.subprocess.CompletedProcess(
            ["gh"], 1, stdout="", stderr=message
        )
        monkeypatch.setattr(
            project_rest.subprocess,
            "run",
            lambda *args, _completed=completed, **kwargs: _completed,
        )
        with pytest.raises(error_type, match=message.split(" ", maxsplit=1)[0]):
            project_rest.run_rest("users/basefoundry")


def test_run_rest_includes_github_validation_response_body(monkeypatch: pytest.MonkeyPatch) -> None:
    completed = project_rest.subprocess.CompletedProcess(
        ["gh"], 1, stdout='{"unsupported_ids":[453656907]}', stderr="gh: Field validation errors (HTTP 400)"
    )
    monkeypatch.setattr(project_rest.subprocess, "run", lambda *_args, **_kwargs: completed)

    with pytest.raises(ProjectError) as exc_info:
        project_rest.run_rest("orgs/basefoundry/projectsV2/10/views", method="POST", payload={"name": "By Status"})
    assert "unsupported_ids" in str(exc_info.value)
    assert "453656907" in str(exc_info.value)


def test_run_rest_passes_json_patch_and_timeout(monkeypatch: pytest.MonkeyPatch) -> None:
    completed = project_rest.subprocess.CompletedProcess(
        ["gh"], 0, stdout="{}", stderr=""
    )
    calls: list[tuple[list[str], dict[str, object]]] = []

    def fake_run(command: list[str], **kwargs: object) -> project_rest.subprocess.CompletedProcess[str]:
        calls.append((command, kwargs))
        return completed

    monkeypatch.setattr(project_rest.subprocess, "run", fake_run)

    assert project_rest.run_rest(
        "orgs/basefoundry/projectsV2/1/items/101",
        method="PATCH",
        payload={"fields": [{"id": 10, "value": "O_backlog"}]},
    ) == {}
    assert calls[0][0] == [
        "gh",
        "api",
        "--method",
        "PATCH",
        "orgs/basefoundry/projectsV2/1/items/101",
        "--input",
        "-",
    ]
    assert calls[0][1]["timeout"] == project_rest.GITHUB_REST_TIMEOUT_SECONDS
    assert json.loads(str(calls[0][1]["input"])) == {
        "fields": [{"id": 10, "value": "O_backlog"}]
    }


def test_run_rest_can_slurp_paginated_responses(monkeypatch: pytest.MonkeyPatch) -> None:
    completed = project_rest.subprocess.CompletedProcess(
        ["gh"], 0, stdout='[{"items":[]},{"items":[{"id":101}]}]', stderr=""
    )
    calls: list[list[str]] = []

    def fake_run(command: list[str], **_kwargs: object) -> project_rest.subprocess.CompletedProcess[str]:
        calls.append(command)
        return completed

    monkeypatch.setattr(project_rest.subprocess, "run", fake_run)

    assert project_rest.run_rest("orgs/basefoundry/projectsV2/1/items", paginate=True) == [
        {"items": []},
        {"items": [{"id": 101}]},
    ]
    assert calls[0] == [
        "gh",
        "api",
        "--paginate",
        "--slurp",
        "orgs/basefoundry/projectsV2/1/items",
    ]


def test_rest_item_lookup_searches_all_paginated_pages() -> None:
    payload = fixture()
    item = copy.deepcopy(payload["item"])
    calls: list[str] = []

    def run(path: str, **_kwargs: object) -> object:
        calls.append(path)
        if "projectsV2/1/items?" in path:
            assert "title%3A" not in path
            return [[], [item]]
        raise AssertionError(f"unexpected REST path: {path}")

    transport = project_rest.RestProjectTransport(run=run, sleep=lambda _seconds: None)
    project = project_rest.ProjectInfo(
        project_id="PVT_kwDOExample",
        title="base",
        project_number=1,
        owner_login="basefoundry",
        owner_type="Organization",
    )

    found = transport.find_project_item(
        project_rest.RestItemLookup(
            project=project,
            issue_id="1311",
            repo="basefoundry/base",
            field_ids=("10",),
        )
    )

    assert found == item
    assert len(calls) == 1


def test_rest_reconcile_recovers_duplicate_add_and_reads_back_fields(  # pylint: disable=too-many-return-statements
    capsys: pytest.CaptureFixture[str],
) -> None:
    payload = fixture()
    item = copy.deepcopy(payload["item"])
    calls: list[tuple[str, str, object]] = []
    search_count = 0

    def run(path: str, *, method: str = "GET", payload: object = None) -> object:
        nonlocal search_count
        calls.append((method, path, payload))
        if path == "users/basefoundry":
            return payload_fixture["owner"]
        if path == "orgs/basefoundry/projectsV2?per_page=100":
            return payload_fixture["projects"]
        if path.endswith("projectsV2/1/fields?per_page=100"):
            return payload_fixture["fields"]
        if path == "repos/basefoundry/base/issues/1311":
            return payload_fixture["issue"]
        if "projectsV2/1/items?" in path:
            search_count += 1
            assert "title%3A" not in path
            return [] if search_count <= 3 else [item]
        if path.endswith("projectsV2/1/items") and method == "POST":
            raise ProjectDuplicateItemError("Content already exists in this project (HTTP 422)")
        if "projectsV2/1/items/101?fields=" in path and method == "GET":
            return item
        if path.endswith("projectsV2/1/items/101") and method == "PATCH":
            assert isinstance(payload, dict)
            for field in payload["fields"]:
                for current in item["fields"]:
                    if current["id"] == field["id"]:
                        current["value"]["id"] = field["value"]
                        current["value"]["name"]["raw"] = {10: "Backlog", 11: "P2"}[field["id"]]
            return item
        raise AssertionError(f"unexpected REST call: {method} {path}")

    payload_fixture = payload
    payload_fixture["issue"]["title"] = 'activate/uninstall: a project literally named "help" can no longer be targeted'
    transport = project_rest.RestProjectTransport(run=run, sleep=lambda _seconds: None)
    updates = (
        FieldUpdate("10", "O_backlog", "Status", "Backlog"),
        FieldUpdate("11", "O_p2", "Priority", "P2"),
    )

    status = transport.reconcile_issue_fields(
        project_rest.RestIssueFieldRequest(
            owner="basefoundry",
            repo_owner="basefoundry",
            repo_name="base",
            issue_number=1311,
            project_title="base",
            field_values={"status": "Backlog", "priority": "P2"},
            resolve_updates=lambda _fields, _values: updates,
            dry_run=False,
            allow_cross_repo=False,
        )
    )

    assert status == 0
    assert sum(method == "POST" for method, _path, _payload in calls) == 1
    patch_calls = [call for call in calls if call[0] == "PATCH"]
    assert len(patch_calls) == 1
    assert patch_calls[0][2] == {
        "fields": [{"id": 10, "value": "O_backlog"}, {"id": 11, "value": "O_p2"}]
    }
    assert "REST fallback" in capsys.readouterr().out


def test_rest_recovery_rejects_cross_owner_repository_without_explicit_consent() -> None:
    payload = fixture()

    def run(path: str, **_kwargs: object) -> object:
        if path == "users/basefoundry":
            return payload["owner"]
        if path == "orgs/basefoundry/projectsV2?per_page=100":
            return payload["projects"]
        raise AssertionError(f"unexpected REST path: {path}")

    transport = project_rest.RestProjectTransport(run=run, sleep=lambda _seconds: None)
    with pytest.raises(project_rest.ProjectUsageError, match="same-owner repositories"):
        transport.reconcile_issue_fields(
            project_rest.RestIssueFieldRequest(
                owner="basefoundry",
                repo_owner="other-owner",
                repo_name="repo",
                issue_number=1311,
                project_title="base",
                field_values={"status": "Backlog"},
                resolve_updates=lambda _fields, _values: (),
                dry_run=False,
                allow_cross_repo=False,
            )
        )


def test_rest_doctor_uses_project_field_schema() -> None:
    payload = fixture()

    def run(path: str, **_kwargs: object) -> object:
        if path == "users/basefoundry":
            return payload["owner"]
        if path == "orgs/basefoundry/projectsV2?per_page=100":
            return payload["projects"]
        if path.endswith("projectsV2/1/fields?per_page=100"):
            return payload["fields"]
        raise AssertionError(f"unexpected REST path: {path}")

    args = ProjectArguments(area="project", command="doctor", project_title="base", owner="basefoundry")
    transport = project_rest.RestProjectTransport(run=run, sleep=lambda _seconds: None)
    assert project_rest.rest_doctor_command(
        args,
        transport=transport,
        compare_schema=lambda fields, _schema: () if len(fields) == 5 else ("missing",),
        schema_for_args=lambda _args: object(),
    ) == 0


def test_rest_set_fields_rejects_dropped_native_write(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    events = []
    monkeypatch.setattr(engine, "organization_issue_field_ids", lambda owner: {"Priority": 42})
    monkeypatch.setattr(engine, "read_issue_field_values", lambda *a, **kw: events.append("read") or {})
    monkeypatch.setattr(engine, "write_issue_field_values", lambda *a, **kw: events.append("write"))
    args = ProjectArguments(area="project", command="issue-set-fields", issue_number=1604)
    with pytest.raises(ProjectError, match="#1604.*Priority.*partial"):
        engine.update_rest_issue_fields(args, "basefoundry", "basefoundry/base", {"Priority": "Medium"})
    assert events == ["read", "write", "read"]
    assert not capsys.readouterr().out


@pytest.mark.parametrize("case", ["wrong-item", "option", "duplicate", "transport", "mixed", "ok", "preflight", "auth"])
def test_rest_mixed_readback_is_bounded(
    case: str, tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    config = tmp_path / "config.yml"
    config.write_text("project:\n  field_source: issue_fields\n")
    args = ProjectArguments(
        area="project", command="issue-set-fields", owner="basefoundry", repo="basefoundry/base",
        project_title="base", issue_number=1311, config_path=str(config),
        field_values={"status": "Backlog", "priority": "Medium"},
    )
    events = []
    payload = fixture()

    def run(path: str, **kwargs) -> object:
        if path == "users/basefoundry":
            return payload["owner"]
        if path.endswith("projectsV2?per_page=100"):
            return payload["projects"]
        if path.endswith("fields?per_page=100"):
            return payload["fields"]
        if path.endswith("issues/1311"):
            return payload["issue"]
        if kwargs.get("method") == "PATCH":
            events.append("patch")
            if case == "auth":
                raise ProjectAuthError("secret")
            return {}
        raise AssertionError(path)

    def find(lookup):
        events.append("lookup")
        item = copy.deepcopy(payload["item"])
        if lookup.item_id is None:
            return item
        assert lookup.item_id == "101"
        if case == "transport":
            raise ProjectTransportError("secret")
        if case == "wrong-item":
            item["id"] = 202
        field = item["fields"][0]
        field["value"] = {"name": {"raw": "Backlog"}, "id": "other" if case == "option" else "O_backlog"}
        if case == "duplicate":
            item["fields"].append(field)
        return item

    def native(*_args, **kwargs):
        events.append("read")
        return {"Priority": "Medium"} if kwargs and case == "ok" else {}

    transport = project_rest.RestProjectTransport(run=run)
    monkeypatch.setattr(transport, "find_project_item", find)
    monkeypatch.setattr(engine, "RestProjectTransport", lambda: transport)
    ids = {} if case == "preflight" else {"Priority": 42}
    monkeypatch.setattr(engine, "organization_issue_field_ids", lambda owner: ids)
    monkeypatch.setattr(engine, "read_issue_field_values", native)
    monkeypatch.setattr(engine, "write_issue_field_values", lambda *a, **kw: events.append("post"))
    _check_rest_result(args, case, events, monkeypatch, capsys)


def _check_rest_result(args, case, events, monkeypatch, capsys):
    if case == "auth":
        monkeypatch.setattr(engine, "parse_args", lambda _: args)
        monkeypatch.setattr(engine, "issue_set_fields_command", engine.rest_issue_set_fields_command)
        assert engine.main(["project"]) == 3
        err = capsys.readouterr().err
        assert "gh auth refresh" in err and "secret" not in err
        assert "#1311" in err and "Status" in err and "partial" in err
        assert events == ["lookup", "patch"]
        return
    if case == "preflight":
        with pytest.raises(ProjectError, match="Project fields verified.*not found: Priority") as error:
            engine.rest_issue_set_fields_command(args)
        assert "Unverified update" not in str(error.value)
    elif case == "ok":
        assert engine.rest_issue_set_fields_command(args) == 0
    else:
        target = "Priority" if case == "mixed" else "Status"
        with pytest.raises(ProjectError, match=f"#1311.*{target}.*partial") as error:
            engine.rest_issue_set_fields_command(args)
        assert "secret" not in str(error.value)
        assert "Updated issue fields" not in capsys.readouterr().out
    suffix = ["read", "post", "read"] if case in {"ok", "mixed"} else []
    assert events == ["lookup", "patch", "lookup", *suffix]


@pytest.mark.parametrize("case", ["dry-run", "missing", "pending"])
def test_native_rest_error_names_only_attempted_fields(
    case: str, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    config = tmp_path / "config.yml"
    config.write_text("project:\n  field_source: issue_fields\n")
    args = ProjectArguments(
        area="project", command="issue-set-fields", owner="basefoundry", repo="basefoundry/base",
        project_title="base", issue_number=1311, config_path=str(config), dry_run=case == "dry-run",
        field_values={"priority": "Medium", "risk_tier": "High"},
    )
    payload = fixture()
    transport = project_rest.RestProjectTransport(
        run=lambda path, **kw: payload["owner"] if path == "users/basefoundry" else payload["projects"]
    )
    monkeypatch.setattr(engine, "RestProjectTransport", lambda: transport)
    ids = {"Risk tier": 41}
    if case == "pending":
        ids["Priority"] = 42
    monkeypatch.setattr(engine, "organization_issue_field_ids", lambda owner: ids)
    monkeypatch.setattr(engine, "read_issue_field_values", lambda *a, **kw: {"Risk tier": "High"})
    writes = []
    monkeypatch.setattr(engine, "write_issue_field_values", lambda *a, **kw: writes.append(a[3]))
    with pytest.raises(ProjectError) as error:
        engine.rest_issue_set_fields_command(args)
    if case == "pending":
        assert writes == [{"Priority": "Medium"}]
        assert "partial" in str(error.value) and "Risk tier" not in str(error.value)
    else:
        assert not writes
        assert "not found: Priority" in str(error.value) and "partial" not in str(error.value)

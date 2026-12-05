from __future__ import annotations

import json
from dataclasses import replace
from pathlib import Path
from types import SimpleNamespace

import pytest

from base_github_projects import engine, project_rest


LINKED_PR_WORKFLOW = "Pull request linked to issue"
SKIPPED_CHECK = "INFO    Workflow check skipped (REST fallback)"
SKIPPED_VIEWS = "INFO    View check skipped (REST fallback)"
FIXTURE = Path(__file__).resolve().parents[4] / "tests" / "fixtures" / "project-workflows.json"


def workflow_response(variant: str = "disabled") -> dict:
    """Project #10 workflow values recorded on 2026-11-28, with explicit test variants."""
    payload = json.loads(FIXTURE.read_text(encoding="utf-8"))
    connection = payload["data"]["node"]["workflows"]
    if variant == "absent":
        connection["nodes"] = [node for node in connection["nodes"] if node["name"] != LINKED_PR_WORKFLOW]
    elif variant == "enabled":
        for node in connection["nodes"]:
            if node["name"] == LINKED_PR_WORKFLOW:
                node["enabled"] = True
    return payload


def schema_fields() -> tuple[engine.ProjectField, ...]:
    return tuple(
        engine.ProjectField(spec.name, spec.name, "SINGLE_SELECT", spec.options)
        for spec in engine.BASE_PROJECT_SCHEMA.fields
    )


def mock_project(monkeypatch: pytest.MonkeyPatch, healthy_schema: bool) -> SimpleNamespace:
    owner = engine.OwnerInfo("owner-id", "basefoundry", engine.ProjectInfo("project-id", "base"))
    fields = schema_fields() if healthy_schema else ()
    monkeypatch.setattr(engine, "find_owner_and_project", lambda *_: owner)
    monkeypatch.setattr(engine, "fetch_project_fields", lambda _: fields)
    return SimpleNamespace(find_owner_and_project=lambda *_: owner, fetch_project_fields=lambda _: fields)


@pytest.mark.parametrize("variant", ["enabled", "disabled", "absent"])
@pytest.mark.parametrize("healthy_schema", [True, False])
def test_graphql_doctor_checks_recorded_workflows(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, capsys: pytest.CaptureFixture[str],
    variant: str, healthy_schema: bool,
) -> None:
    monkeypatch.chdir(tmp_path)
    mock_project(monkeypatch, healthy_schema)
    calls = []

    def run(query: str, variables: dict) -> dict:
        calls.append((query, variables))
        return workflow_response(variant)

    monkeypatch.setattr(engine, "run_graphql", run)
    monkeypatch.setattr(engine, "fetch_project_views", lambda _: ())
    status = engine.doctor_command(engine.ProjectArguments(
        area="project", command="doctor", owner="basefoundry", project_title="base",
    ))
    output = capsys.readouterr().out
    enabled = variant == "enabled"
    assert status == (1 if enabled or not healthy_schema else 0)
    finding = (
        "WORKFLOW Pull request linked to issue  Enabled; it writes Status outside DESIGN §5.2. "
        "Turn it off in the Project's Workflows settings."
    )
    assert (finding in output) is enabled
    if not healthy_schema:
        assert "Status field is missing." in output
    elif not enabled:
        assert output.endswith("OK      Project base\n")
    assert len(calls) == 1
    query, variables = calls[0]
    assert "workflows(first: 100, after: $cursor)" in query
    assert "nodes { name enabled }" in query
    assert "mutation" not in query
    assert variables == {"id": "project-id", "cursor": None}


def test_fetch_project_workflows_paginates(monkeypatch: pytest.MonkeyPatch) -> None:
    first = workflow_response("absent")
    first["data"]["node"]["workflows"]["pageInfo"] = {"hasNextPage": True, "endCursor": "page-2"}
    responses = iter([first, workflow_response("enabled")])
    calls = []

    def run(query: str, variables: dict) -> dict:
        calls.append((query, variables))
        return next(responses)

    monkeypatch.setattr(engine, "run_graphql", run)
    workflows = engine.fetch_project_workflows("project-id")
    assert any(workflow.name == LINKED_PR_WORKFLOW and workflow.enabled for workflow in workflows)
    assert [variables for _, variables in calls] == [
        {"id": "project-id", "cursor": None}, {"id": "project-id", "cursor": "page-2"},
    ]


def test_fetch_project_workflows_reports_missing_project(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(engine, "run_graphql", lambda *_: {"data": {"node": None}})
    with pytest.raises(engine.ProjectError, match="GitHub Project was not found"):
        engine.fetch_project_workflows("missing")


@pytest.mark.parametrize("healthy_schema", [True, False])
def test_rest_doctor_skips_workflows_without_changing_schema_exit(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, capsys: pytest.CaptureFixture[str], healthy_schema: bool,
) -> None:
    monkeypatch.chdir(tmp_path)
    transport = mock_project(monkeypatch, healthy_schema)
    status = project_rest.rest_doctor_command(
        engine.ProjectArguments(area="project", command="doctor", owner="basefoundry", project_title="base"),
        transport=transport, compare_schema=engine.compare_schema,
    )
    output = capsys.readouterr().out
    assert status == (0 if healthy_schema else 1)
    assert SKIPPED_CHECK in output
    assert SKIPPED_VIEWS in output
    assert "WORKFLOW " not in output
    assert ("OK      Project base (REST fallback)" if healthy_schema else "Status field is missing.") in output


@pytest.mark.parametrize("healthy_schema", [True, False])
def test_workflow_transport_failure_uses_rest_skip(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, capsys: pytest.CaptureFixture[str], healthy_schema: bool,
) -> None:
    monkeypatch.chdir(tmp_path)
    transport = mock_project(monkeypatch, healthy_schema)

    def unavailable(*_) -> dict:
        raise engine.ProjectTransportError("GraphQL quota exhausted")

    monkeypatch.setattr(engine, "run_graphql", unavailable)
    monkeypatch.setattr(engine, "RestProjectTransport", lambda: transport)
    status = engine.doctor_command(engine.ProjectArguments(
        area="project", command="doctor", owner="basefoundry", project_title="base",
    ))
    output = capsys.readouterr()
    assert status == (0 if healthy_schema else 1)
    assert SKIPPED_CHECK in output.out
    assert SKIPPED_VIEWS in output.out
    assert "using REST Projects API" in output.err
    assert output.out.count("Config:") == 1


def test_workflow_transport_fallback_reports_legacy_fields_once(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, capsys: pytest.CaptureFixture[str],
) -> None:
    monkeypatch.chdir(tmp_path)
    transport = mock_project(monkeypatch, True)
    fields = tuple(replace(field, name="Legacy priority") if field.name == "Priority" else field
                   for field in schema_fields())
    monkeypatch.setattr(engine, "fetch_project_fields", lambda _: fields)
    transport.fetch_project_fields = lambda _: fields

    def unavailable(*_) -> dict:
        raise engine.ProjectTransportError("GraphQL quota exhausted")

    monkeypatch.setattr(engine, "run_graphql", unavailable)
    monkeypatch.setattr(engine, "RestProjectTransport", lambda: transport)
    assert engine.doctor_command(engine.ProjectArguments(
        area="project", command="doctor", owner="basefoundry", project_title="base",
    )) == 0
    output = capsys.readouterr().out
    assert output.count("Using Legacy priority for Priority") == 1
    assert output.count("Config:") == 1
    assert SKIPPED_CHECK in output


def test_view_transport_fallback_does_not_print_graphql_findings(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, capsys: pytest.CaptureFixture[str],
) -> None:
    monkeypatch.chdir(tmp_path)
    transport = mock_project(monkeypatch, True)
    fields = tuple(
        replace(field, name=f"Legacy {field.name.lower()}")
        if field.name in {"Priority", "Size"} else field
        for field in schema_fields()
    )
    monkeypatch.setattr(engine, "fetch_project_fields", lambda _: fields)
    transport.fetch_project_fields = lambda _: fields

    def run(query: str, variables: dict) -> dict:
        del variables
        if "workflows(first: 100" in query:
            return workflow_response("enabled")
        if "views(first: 100" in query:
            raise engine.ProjectTransportError("GraphQL quota exhausted")
        raise AssertionError(f"Unexpected GraphQL query: {query}")

    monkeypatch.setattr(engine, "run_graphql", run)
    monkeypatch.setattr(engine, "RestProjectTransport", lambda: transport)
    status = engine.doctor_command(engine.ProjectArguments(
        area="project", command="doctor", owner="basefoundry", project_title="base",
    ))
    output = capsys.readouterr()

    assert status == 0
    assert "WORKFLOW " not in output.out
    assert output.out.count("Using Legacy priority for Priority") == 1
    assert output.out.count("Using Legacy size for Size") == 1
    assert output.out.count("Config:") == 1
    assert SKIPPED_CHECK in output.out
    assert SKIPPED_VIEWS in output.out
    assert output.out.endswith("OK      Project base (REST fallback)\n")
    assert "using REST Projects API" in output.err

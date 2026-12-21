from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
from types import SimpleNamespace

import pytest
import yaml

from base_github_projects import engine, project_configure_command, project_model, project_schema


REPO_ROOT = Path(__file__).resolve().parents[4]
ACTIVE_AREAS = (
    "Workspace", "Project Contract", "Provisioning", "Execution Runtime",
    "CLI Experience", "Diagnostics & Observability", "Onboarding & Handoff",
    "Repository Management", "Development Governance", "Security & Trust",
    "Release & Distribution", "Quality Engineering", "Documentation", "Product",
)
RETIRED_AREAS = {"CLI", "Setup", "Manifest", "Runtime", "Shell", "Python", "Docs", "CI", "Packaging", "Security"}


def area_schema():
    return engine.ProjectSchema((engine.BASE_PROJECT_SCHEMA.field_by_name("Area"),))


def consumer_field(*, missing: str | None = None):
    options = tuple(
        engine.SelectOption(option.name, "BLUE", f"Consumer purpose {index}.", f"existing-{index}")
        for index, option in enumerate(area_schema().fields[0].options)
        if option.name != missing
    ) + (
        engine.SelectOption("Shell", "GRAY", "Historical shell purpose.", "historical-shell"),
        engine.SelectOption("Consumer Area", "RED", "Owner-defined purpose.", "consumer-area"),
    )
    return engine.ProjectField("area-field", "Area", "SINGLE_SELECT", options)


def test_active_area_contract_matches_approved_s1_proposal():
    options = area_schema().fields[0].options
    assert tuple(option.name for option in options) == ACTIVE_AREAS
    assert all(option.color == "GRAY" and option.description for option in options)
    # Pin the approved descriptions without introducing another purpose catalog.
    contract = [(option.name, option.color, option.description) for option in options]
    digest = hashlib.sha256(json.dumps(contract, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()
    assert digest == "bb9526ba57cd833db6de151c6e27a63622a3b6fe5d026fa7a0a6e099f3bb752e"


def test_base_effective_areas_and_all_default_producers_are_active_shared_areas():
    config = yaml.safe_load((REPO_ROOT / ".github/base-project.yml").read_text())["project"]
    assert tuple(config["areas"]) == ACTIVE_AREAS
    assert not RETIRED_AREAS.intersection(config["areas"])
    default = config["issue_defaults"]["area"]
    assert default == "Product" and default in ACTIVE_AREAS
    repo_source = (REPO_ROOT / "cli/bash/commands/basectl/subcommands/repo.sh").read_text()
    generated_default = re.search(r"\\n    area: ([^\n\\]+)\\n", repo_source)
    assert generated_default and generated_default.group(1) == default
    baseline = (REPO_ROOT / "docs/repo-baseline.md").read_text()
    assert re.findall(r"^    area: (.+)$", baseline, re.MULTILINE) == [default, default]
    option_line = baseline.split("- `Area`: ", 1)[1].split("\n- `Size`:", 1)[0]
    assert tuple(re.findall(r"`([^`]+)`", option_line)) == ACTIVE_AREAS
    for path in (".github/workflows/project-intake.yml", "templates/project-intake.yml"):
        text = (REPO_ROOT / path).read_text()
        assert f"BASE_PROJECT_DEFAULT_AREA: {default}" in text
        assert f'defaults.fetch("area", "{default}")' in text
        assert re.findall(r'"area":"([^\"]+)"', text) == [default]


def test_existing_area_descriptions_and_extra_options_do_not_trigger_configuration():
    field = consumer_field()
    assert not project_schema.configuration_plan(project_exists=True, fields=(field,), schema=area_schema())
    assert not project_schema.compare_schema((field,), area_schema())
    ops = SimpleNamespace(
        missing_option_names=project_schema.missing_option_names,
        create_single_select_field=lambda *_: pytest.fail("existing field must remain"),
        update_single_select_field=lambda *_: pytest.fail("description drift must not trigger writes"),
    )
    project_configure_command.ensure_schema_fields("project", (field,), area_schema(), ops)


def test_area_update_adds_only_missing_option_and_preserves_complete_existing_payload(monkeypatch):
    missing = "Diagnostics & Observability"
    field = consumer_field(missing=missing)
    plan = project_schema.configuration_plan(project_exists=True, fields=(field,), schema=area_schema())
    assert plan == (engine.ConfigureAction("update-field", "Area", f"Add missing options: {missing}."),)
    calls = []
    monkeypatch.setattr(engine, "run_graphql", lambda query, variables: calls.append((query, variables)))
    engine.update_single_select_field(field, area_schema().fields[0])
    assert len(calls) == 1
    payload = calls[0][1]
    assert payload["fieldId"] == field.field_id
    assert payload["options"][:-1] == [
        {"id": option.option_id, "name": option.name, "color": option.color, "description": option.description}
        for option in field.options
    ]
    added = next(option for option in area_schema().fields[0].options if option.name == missing)
    assert payload["options"][-1] == {"name": missing, "color": "GRAY", "description": added.description}


def test_repository_template_copy_preserves_definitions_and_adds_only_missing_areas(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    config = tmp_path / "base-project.yml"
    config.write_text("project:\n  areas: []\n")
    original = consumer_field(missing="Diagnostics & Observability")
    fields = tuple(
        original if spec.name == "Area" else engine.ProjectField(spec.name, spec.name, "SINGLE_SELECT", spec.options)
        for spec in engine.BASE_PROJECT_SCHEMA.fields
    )
    copied = []
    writes = []

    def find(owner, title):
        project = engine.ProjectInfo("template", title) if title == engine.DEFAULT_TEMPLATE_PROJECT else None
        return engine.OwnerInfo("owner-id", owner, project)

    monkeypatch.setattr(engine, "find_owner_and_project", find)
    def copy_project(source, _owner, title):
        copied.append(source)
        return engine.ProjectInfo("copy", title)

    monkeypatch.setattr(engine, "copy_project", copy_project)
    monkeypatch.setattr(engine, "fetch_project_fields", lambda _: fields)
    monkeypatch.setattr(engine, "fetch_project_views", lambda _: project_model.STANDARD_TEMPLATE_VIEWS)
    monkeypatch.setattr(engine, "run_graphql", lambda query, variables: writes.append(variables))
    monkeypatch.setattr(engine, "link_project_to_repository", lambda *_: None)
    monkeypatch.setattr(engine, "backfill_repository_issues", lambda *_: ())
    monkeypatch.setattr(engine, "apply_missing_project_item_defaults", lambda *_: pytest.fail("no defaults requested"))
    status = engine.configure_command(engine.ProjectArguments(
        area="project", command="configure", owner="example", repo="example/demo",
        project_title="demo", config_path=str(config),
    ))
    assert status == 0 and copied == ["template"]
    assert len(writes) == 1 and writes[0]["fieldId"] == original.field_id
    assert writes[0]["options"] == project_schema.options_payload(
        project_schema.merged_options(original, area_schema().fields[0])
    )

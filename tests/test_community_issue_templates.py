"""Check the planned-work form and its manual handoff without calling GitHub."""
from pathlib import Path
import re

import pytest
import yaml

from base_github_projects.issue_fingerprint import fingerprint
from base_github_projects.issue_structure import structure_errors


ROOT = Path(__file__).parents[1]
TEMPLATE_DIR = ROOT / ".github" / "ISSUE_TEMPLATE"
FORM = yaml.safe_load((TEMPLATE_DIR / "planned_work.yml").read_text())
WORKFLOW = (ROOT / "docs" / "github-workflow.md").read_text()
CHECKLIST = WORKFLOW.split("## Manual Ready checklist\n", 1)[1].split("## Issue Assignment", 1)[0]
SECTIONS = [
    "Problem", "Expected behavior", "Scope and non-goals", "Affected areas",
    "Impact and evidence", "Open questions", "Plan", "Assisted-by",
]


def test_base_work_form_separates_reporter_input_from_triage() -> None:
    assert {path.name for path in TEMPLATE_DIR.glob("*.y*ml")} == {
        "config.yml", "planned_work.yml", "support.yml",
    }
    assert not {"labels", "assignees", "type", "title", "projects"} & FORM.keys()
    fields = [item for item in FORM["body"] if item["type"] != "markdown"]
    assert all(item["type"] == "textarea" for item in fields)
    assert len({item["id"] for item in fields}) == len(fields)
    assert [item["attributes"]["label"] for item in fields] == [
        SECTIONS[i] for i in (0, 1, 2, 5, 7)
    ]
    assert [item["validations"]["required"] for item in fields] == [
        True, False, False, False, False,
    ]
    prompt = fields[0]["attributes"]["description"]
    for detail in ("version or commit", "environment", "reproduction steps",
                   "actual behavior", "expected behavior", "audience", "need", "location"):
        assert detail in prompt
    rendered = "\n".join(item["attributes"].get("value") or
                         item["attributes"]["label"] for item in FORM["body"])
    assert [rendered.index(label) for label in SECTIONS] == sorted(
        rendered.index(label) for label in SECTIONS
    )
    assert "Remove secrets" in rendered


def test_issue_chooser_keeps_blank_support_and_private_reporting() -> None:
    config = yaml.safe_load((TEMPLATE_DIR / "config.yml").read_text())
    assert config["blank_issues_enabled"] is True
    support = yaml.safe_load((TEMPLATE_DIR / "support.yml").read_text())
    assert "assignees" not in support
    assert any(field.get("validations", {}).get("required") for field in support["body"])
    routes = {item["url"] for item in config["contact_links"]}
    assert "https://github.com/orgs/basefoundry/discussions" in routes
    assert "https://github.com/basefoundry/base/security/advisories/new" in routes


def test_form_and_bypass_reports_need_the_same_planner_work() -> None:
    report, planned = re.findall(r"```markdown\n(.*?)```", CHECKLIST, re.DOTALL)
    fields = [item["attributes"]["label"] for item in FORM["body"] if "id" in item]
    assert re.findall("^### (.+)$", report, re.MULTILINE) == fields
    for response in re.split("^### .+\n", report, flags=re.MULTILINE)[1:]:
        assert response.strip() in planned
    assert re.findall("^## (.+)$", planned, re.MULTILINE) == SECTIONS
    assert structure_errors("Task", report)
    assert not structure_errors("Task", planned)
    assert fingerprint("Task", planned).startswith("v1:sha256:")
    with pytest.raises(ValueError):
        fingerprint("Task", report)
    impact = planned.split("## Impact and evidence")[1].split("## Open questions")[0]
    assert re.findall(r"^(\d+)\. ", impact, re.MULTILINE) == [str(n) for n in range(1, 11)]
    for item in ("blank", "CLI", "API", "connector", "exactly one", "Priority", "Effort",
                 "Area", "assignee", "assessed Risk", "unresolved blockers", "Authorship"):
        assert item in CHECKLIST


@pytest.mark.parametrize(("kind", "accept", "hold"), [
    ("Task", "native assignee", "missing Area"),
    ("Bug", "test_install_fragment", "Missing steps"),
    ("Feature", "New contributors", "empty alternative"),
])
def test_examples_teach_complete_and_incomplete_cases(kind, accept, hold):
    row = next(line for line in CHECKLIST.splitlines() if line.startswith(f"| {kind} |"))
    assert accept in row.split("|")[2]
    assert hold in row.split("|")[3]


def test_manual_routing_examples_cover_both_policies() -> None:
    cases = CHECKLIST.split("| PLAN §7 example | Current | After activation |")[1]
    rows = [line.split("|")[1:4] for line in cases.splitlines() if line.startswith("| ")][1:]
    assert len(rows) == 8
    for row, case in zip(rows, ["reversible Medium", "High policy", "Mixed authors",
                                "credentials", "Changed intent", "Stale fingerprint",
                                "urgent patch", "Unrelated base"]):
        assert case in row[0]
        assert row[1].strip() and row[2].strip()
    assert "Self-review" in rows[0][2]
    assert all("Self-review" not in row[2] for row in rows[1:])
    prose = " ".join(CHECKLIST.split())
    for fragment in ("comment-only reviewer", "permanently excluded", "no waiver",
                     "challenge pauses", "Type change", "explicit resumption", "full PR head"):
        assert fragment in prose
    for path in ("github-workflow.md", "command-reference.md"):
        assert "false negative" in (ROOT / "docs" / path).read_text()

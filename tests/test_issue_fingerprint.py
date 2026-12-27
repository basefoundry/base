"""Hand-written v1 byte vectors, hashed independently with openssl dgst -sha256."""
import json
from pathlib import Path
import subprocess
import sys

import pytest

from base_github_projects.issue_fingerprint import _canonical, fingerprint


def _fixture(form):
    path = Path(__file__).parent / "fixtures" / "issue_fingerprint" / f"{form}.json"
    return json.loads(path.read_text(encoding="utf-8"))


COMMON = _fixture("common")["body"]
LEGACY = _fixture("legacy")["body"]


@pytest.mark.parametrize("form", ["common", "legacy"])
def test_golden(form):
    vector = _fixture(form)
    kind, body = vector["expected"]["type"], vector["body"]
    wire = _canonical(kind, body)
    assert json.loads(wire) == vector["expected"]
    assert wire == vector["canonical"].encode("utf-8")
    assert fingerprint(kind, body) == vector["digest"]
    process = subprocess.run(
        [sys.executable, "-c", "import sys; from base_github_projects.issue_fingerprint import fingerprint; "
         "print(fingerprint(sys.argv[1], sys.stdin.buffer.read().decode('utf-8')))", kind],
        input=body.encode("utf-8"), capture_output=True, check=True,
        cwd=Path(__file__).resolve().parents[1] / "cli/python",
    )
    assert process.stdout.decode().strip() == vector["digest"]


@pytest.mark.parametrize("body", [COMMON, LEGACY])
@pytest.mark.parametrize("ending", ["\n", "\r", "\r\n"])
def test_aliases(body, ending):
    bold = "\n".join(line.replace(" ", " **", 1) + "**" if line.startswith("#") else line
                     for line in body.split("\n"))
    assert fingerprint("Task", bold.replace("\n", ending)) == fingerprint("Task", body)


@pytest.mark.parametrize("old", ["Café", "1. Pass", "Only here", "Read", "Wait", "Drift", "First", "Next"])
def test_each_input(old):
    assert fingerprint("Task", COMMON.replace(old, old + " ")) != fingerprint("Task", COMMON)


@pytest.mark.parametrize("old", ["CLI", "Tests", "None", "pytest", "Assisted-by: none"])
def test_unprotected(old):
    assert fingerprint("Task", COMMON.replace(old, "replacement")) == fingerprint("Task", COMMON)


def test_boundaries():
    digest = fingerprint("Task", COMMON)
    assert fingerprint("Bug", COMMON) != digest
    assert fingerprint("Task", COMMON.replace("é", "e\u0301")) != digest
    assert fingerprint("Task", COMMON.replace("Read", "Read<!-- comment -->")) != digest
    assert fingerprint("Task", COMMON.replace("Read", "Read pytest")) != digest
    assert fingerprint("Task", COMMON.rstrip()) == digest
    assert fingerprint("Bug", LEGACY + "\n") != fingerprint("Bug", LEGACY)
    assert fingerprint("Bug", LEGACY.replace("Old", "New").replace("Test", "Doc")) == fingerprint("Bug", LEGACY)


@pytest.mark.parametrize("mark", ["`", "~"])
def test_fences_and_nested_exclusion(mark):
    block = f"   {mark * 4}md\n{mark * 3}\n## Plan\n#### Delivery slices\n{mark * 5}\n"
    text = COMMON.replace("Read\n", "Read\n" + block)
    assert fingerprint("Task", text) != fingerprint("Task", COMMON)
    assert fingerprint("Task", text.replace("md", "txt")) != fingerprint("Task", text)
    hidden = COMMON.replace("pytest", "##### Evidence\n" + block)
    assert fingerprint("Task", hidden) == fingerprint("Task", COMMON)


@pytest.mark.parametrize("label", ["File lists", "Machine-owned metadata", "Validation commands"])
def test_exclusion_stops_at_peer(label):
    plain = COMMON.replace("Café", "Café\n#### Details\nkeep")
    added = plain.replace("#### Details", f"#### {label}\nomit\n##### Child\nomit\n#### Details")
    assert fingerprint("Task", plain) == fingerprint("Task", added)
    assert fingerprint("Task", added.replace("keep", "change")) != fingerprint("Task", plain)


def test_legacy_with_plan_and_slice_only_approach():
    plan = COMMON[COMMON.index("## Plan"):].replace("Read\n", "")
    text = LEGACY + "\n## Project Fields\nold\n## Agent Assignment\nold\n" + plan
    assert fingerprint("Bug", text) == fingerprint("Bug", text.replace("old", "new"))
    assert fingerprint("Bug", text) != fingerprint("Bug", LEGACY)


@pytest.mark.parametrize("old,new", [
    ("## Problem", "preamble\n## Problem"), ("## Problem", "## Problem\n## Problem"),
    ("## Problem", "## Goal"), ("## Problem", " ## Problem"), ("## Problem", "##  Problem"),
    ("## Problem", "## problem"), ("## Plan", "## Plan\nunknown"), ("## Plan", "## Unknown"),
    ("### Risks", "### Other"), ("### Risks", "### Risks\n### Risks"),
    ("## Problem", "## Problem ##"), ("Read", "```language`"),
    ("Café", "#### Delivery slices"), ("Café", "  "),
    ("Café", "#### File lists\nonly evidence"), ("Wait", ""), ("Read", "~~~"),
    ("Read", "```md"), ("S1 — First", ""), ("S2 — Next", "S1 — Again"),
    ("S2 — Next", "S3 — Skip"), ("S1 — First", "S2 — Next"), ("S1 — First", "S1 —  "),
    ("#### Delivery slices", "#### Delivery slices\n#### Delivery slices"),
    ("#### Delivery slices", "#### Wrong"), ("pytest", "##### Delivery slices"),
    ("Tests", "#### Delivery slices"), ("pytest", "#### Validation commands"),
    ("Tests", "\x00"), ("Tests", "\ud800"),
])
def test_invalid_body(old, new):
    with pytest.raises(ValueError):
        fingerprint("Task", COMMON.replace(old, new))


@pytest.mark.parametrize("kind", [None, 1, "", " ", "Task\r", "Task\nBug", "\x00", "\udfff"])
def test_invalid_type(kind):
    with pytest.raises(ValueError, match="type"):
        fingerprint(kind, COMMON)


@pytest.mark.parametrize("body", [None, 0, "", "   ", LEGACY.replace("## Validation", "## Risks")])
def test_missing_or_incomplete(body):
    with pytest.raises(ValueError):
        fingerprint("Task", body)


@pytest.mark.parametrize("hidden", ["S3 — extra", "#### delivery slices", "#### **Delivery slices",
                                     "### Risks", "#### Delivery slices\nS3 — extra"])
def test_cannot_hide_a_contract_record_in_evidence(hidden):
    with pytest.raises(ValueError):
        fingerprint("Task", COMMON.replace("pytest", hidden))


def test_literal_slice_example_is_only_text():
    body = COMMON.replace("pytest", "~~~\nS3 — example\n~~~")
    assert fingerprint("Task", body) == fingerprint("Task", COMMON)
    assert fingerprint("Task", COMMON.replace("Read", "~~~\nS3 — example\n~~~")) != fingerprint("Task", COMMON)


def test_error_does_not_echo_untrusted_text():
    with pytest.raises(ValueError) as error:
        fingerprint("Task", COMMON.replace("## Plan", "## private-content"))
    assert "private-content" not in str(error.value)


def test_retains_unicode_separators_and_literal_line_endings():
    body = LEGACY.replace("UI", "UI\u2028## Goal\u0085second")
    assert json.loads(_canonical("Bug", body))["sections"]["Scope"] == "UI\u2028## Goal\u0085second\n"

from pathlib import Path

import pytest


ROOT = Path(__file__).parents[1]
DOC = ROOT / "docs" / "first-run-troubleshooting.md"
DOCS_README = ROOT / "docs" / "README.md"


def test_first_run_troubleshooting_is_linked_from_the_docs_map() -> None:
    assert "first-run-troubleshooting.md" in DOCS_README.read_text(encoding="utf-8")


def test_first_run_troubleshooting_keeps_the_decision_tree_actionable() -> None:
    text = DOC.read_text(encoding="utf-8")

    for required in (
        "doctor-findings.md",
        "runtime-environment.md",
        "cache-ownership-and-layout.md",
        "community-support.md",
        "../SECURITY.md",
    ):
        assert required in text


@pytest.mark.parametrize(
    ("heading", "command"),
    [
        ("The command is not available", "check"),
        ("`basectl check` reports an error", "doctor"),
        ("Setup is needed or setup failed", "setup --dry-run"),
    ],
)
def test_recovery_commands_by_installation(heading: str, command: str) -> None:
    text = DOC.read_text(encoding="utf-8")
    section = text.split(f"### {heading}\n", 1)[1].split("\n### ", 1)[0]
    lines = {line.strip() for line in section.splitlines()}
    assert f"basectl {command}" in lines
    assert f"./bin/basectl {command}" in lines

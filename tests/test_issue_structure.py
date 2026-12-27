"""Structural readiness checks for common issue bodies."""
from __future__ import annotations

import pytest

from base_github_projects.issue_structure import structure_errors

BODY = """## Problem
Operators need a stable exit status because pipelines cannot detect a failed read.
## Expected behavior
1. Exit nonzero on a failed read.
2. Keep successful output unchanged.
## Scope and non-goals
Only the reader. No retry changes.
## Affected areas
CLI exit status.
## Impact and evidence
1. Product intent — no impact because behavior matches the documented contract.
2. Architecture — update the reader.
3. User guidance — update the troubleshooting guide.
4. CLI/API — document exit status.
5. Safety — avoid leaking filenames.
6. Validation — AC1–2 use pytest fixtures for failure and success.
7. Downstream — update the pipeline example.
8. Governance — no policy changes because existing rules cover this.
9. Decisions — reference the existing error contract.
10. Release — add a changelog entry.
## Open questions
None blocking review.
## Plan
### Approach
#### Delivery slices
S1 — Make the reader return nonzero.
S2 — Publish the compatibility example.

### Rejected alternative
A retry can hide the original failure.
### Risks
Some callers may rely on the old exit status.
## Assisted-by
**Authorship**

Author: Codex:model-a
Assisted-by: Codex:model-a
"""


@pytest.mark.parametrize("kind", ["Task", "Feature"])
def test_common_form(kind):
    assert not structure_errors(kind, BODY)
    human = BODY.replace("Codex:model-a\nAssisted-by: Codex:model-a", "Ada\nAssisted-by: none")
    assert not structure_errors(kind, human.replace("AC1–2", "AC1 and AC2"))


@pytest.mark.parametrize(("original", "replacement", "message"), [
    ("## Affected areas", "## Other", "section"),
    ("CLI exit status.", "<!-- fill me -->", "Affected areas"),
    ("1. Exit", "- Exit", "numbered"),
    ("2. Keep successful output unchanged.", "2. TBD", "numbered"),
    ("6. Validation", "7. Validation", "impact"),
    ("9. Decisions — reference the existing error contract.", "9. Decisions — No impact", "9"),
    ("AC1–2", "AC1", "AC2"),
    ("4. CLI/API — document exit status.", "4. CLI/API", "4"),
    ("AC1–2", "AC1–999999999", "AC"),
    ("AC1–2", "the tests", "AC1"),
    ("None blocking review.", "Which error code?", "questions"),
    ("S2 — Publish", "S3 — Publish", "slice"),
    ("S2 — Publish the compatibility example.", "S2 — TBD", "slice"),
    ("**Authorship**", "", "Authorship"),
    ("Author: Codex:model-a", "Author: A\nAuthor: B", "Author"),
    ("Assisted-by: Codex:model-a", "Assisted-by: none", "Assisted-by"),
    ("Assisted-by: Codex:model-a", "```\nAssisted-by: Codex:model-a\n```", "Assisted-by"),
])
def test_structural_omissions(original, replacement, message):
    errors = structure_errors("Task", BODY.replace(original, replacement))
    assert message.lower() in " ".join(errors).lower()


def test_alternative_depends_on_type():
    body = BODY.replace("A retry can hide the original failure.", "None: existing policy requires this.")
    assert not structure_errors("Task", body)
    assert structure_errors("Feature", body)
    assert structure_errors("Task", body.replace("None: existing policy requires this.", "None"))
    assert structure_errors("Documentation", body)


def test_bug_evidence():
    bug = (BODY.replace("Operators need", "Version: 1.2. Environment: Linux. Steps: read a missing file. "
                        "Actual: exit 0. Expected: exit 1. Operators need")
           .replace("1. Exit", "1. Regression test test_missing_file: Exit")
           .replace("S1 — Make", "S1 — Write the failing test first. Make"))
    assert not structure_errors("Bug", bug)
    assert structure_errors("Bug", bug.replace("read a missing file.", ""))
    for marker in ("Version", "Environment", "Steps", "Actual", "Expected:", "Regression test test_missing_file",
                   "Write the failing test first"):
        assert structure_errors("Bug", bug.replace(marker, "")), marker


def test_impact_table_and_unknown_history():
    lines = []
    for line in BODY.splitlines():
        if " — " in line and line[0].isdigit():
            idx, entry = line.split(". ", 1)
            key, detail = entry.split(" — ", 1)
            line = f"| {idx} | {key} | {detail} |"
        lines.append(line)
    lines.extend(["Assisted-by: ChatGPT", "The historical model and session remain unknown."])
    assert not structure_errors("Feature", "\r\n".join(lines))
    assert structure_errors("Feature", "\n".join(lines[:-1]))


def test_hidden_and_empty_evidence():
    assert structure_errors("Feature", BODY.replace("S1 —", "<!--\nS1 —"))
    assert structure_errors("Feature", BODY.replace("use pytest fixtures for failure and success.", ""))

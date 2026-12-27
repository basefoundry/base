"""Fixtures for the local comparator. No hosted comparison of live workflows."""

from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import sys

import pytest

from tests import generated_artifacts as checker

pytestmark = pytest.mark.skipif(os.name != "posix", reason="POSIX snapshot reader")
ROOT = Path(__file__).resolve().parents[1]
MARKER = Path(checker.MARKER)
SOURCE = Path("templates/issue-branch-policy.yml")
OUTPUT = Path(".github/workflows/issue-branch-policy.yml")


@pytest.fixture(name="candidate")
def make_candidate(tmp_path: Path) -> Path:
    root = tmp_path / "fork"
    for folder in ("governance", "templates", ".github/workflows"):
        (root / folder).mkdir(parents=True)
    (root / MARKER).write_bytes((ROOT / MARKER).read_bytes())
    for name in ("issue-branch-policy", "project-intake"):
        for folder in ("templates", ".github/workflows"):
            (root / folder / f"{name}.yml").write_bytes(f"{name}\n".encode())
    return root


def statuses(root: Path) -> list[str]:
    return [result.status for result in checker.compare_workflows(root)]


def test_raw_copy_and_changed_source(candidate: Path) -> None:
    assert statuses(candidate) == ["match", "match"]
    (candidate / SOURCE).write_bytes(b"issue-branch-policy\r\n")
    assert statuses(candidate) == ["drift", "match"]
    (candidate / OUTPUT).write_bytes((candidate / SOURCE).read_bytes())
    assert statuses(candidate) == ["match", "match"]
    (candidate / ".github/workflows/project-intake.yml").write_bytes(b"edited")
    assert statuses(candidate) == ["match", "drift"]


@pytest.mark.parametrize("raw", [
    b"{}", b"[]", b"\xff", b"{", b"[" * 2000, b" " * (checker.MARKER_LIMIT + 1),
])
def test_bad_marker(candidate: Path, raw: bytes) -> None:
    (candidate / MARKER).write_bytes(raw)
    assert statuses(candidate) == ["incomplete", "incomplete"]


def test_missing_and_duplicate_provenance(candidate: Path) -> None:
    path = candidate / MARKER
    original = path.read_bytes()
    path.unlink()
    assert statuses(candidate) == ["incomplete", "incomplete"]
    path.write_bytes(original.replace(b'"scope":', b'"scope":"whole-file", "scope":', 1))
    assert statuses(candidate) == ["incomplete", "incomplete"]


@pytest.mark.parametrize(("field", "value"), [
    ("source", "../outside"), ("output", "/etc/passwd"), ("procedure", "copy-v2"),
    ("scope", "mixed"), ("writer", "another_writer"), ("command", "touch injected"),
])
def test_untrusted_declarations(candidate: Path, field: str, value: str) -> None:
    path = candidate / MARKER
    data = json.loads(path.read_bytes())
    data["project-intake"][field] = value
    path.write_text(json.dumps(data), encoding="utf-8")
    assert statuses(candidate) == ["incomplete", "incomplete"]


@pytest.mark.parametrize("link", [SOURCE, OUTPUT, Path("templates"), Path(".github"), MARKER])
def test_no_link_traversal(candidate: Path, link: Path) -> None:
    path = candidate / link
    target = candidate.parent / "outside"
    path.rename(target)
    path.symlink_to(target)
    assert statuses(candidate) == ["incomplete", "match" if link in (SOURCE, OUTPUT) else "incomplete"]


def test_unavailable_or_unsafe_input(candidate: Path) -> None:
    path = candidate / SOURCE
    path.unlink()
    assert statuses(candidate) == ["incomplete", "match"]
    os.mkfifo(path)
    assert statuses(candidate) == ["incomplete", "match"]
    path.unlink()
    path.write_bytes(b"")
    assert statuses(candidate) == ["incomplete", "match"]
    path.write_bytes(b"x" * (checker.FILE_LIMIT + 1))
    assert statuses(candidate) == ["incomplete", "match"]
    path.unlink()
    os.link(candidate / OUTPUT, path)
    assert statuses(candidate) == ["incomplete", "match"]


@pytest.mark.parametrize("path", [MARKER, SOURCE, OUTPUT])
def test_changed_read_is_not_a_match(candidate: Path, monkeypatch, path: Path) -> None:
    read = os.read
    target = (candidate / path).stat()
    seen = False

    def unstable(fd, limit):
        nonlocal seen
        data = read(fd, limit)
        if os.path.samestat(os.fstat(fd), target):
            if seen:
                return b"!" + data[1:]
            seen = True
        return data

    monkeypatch.setattr(os, "read", unstable)
    assert statuses(candidate) == ["incomplete", "incomplete" if path == MARKER else "match"]


def test_operator_root(candidate: Path) -> None:
    alias = candidate.parent / "link"
    alias.symlink_to(candidate)
    for unsafe in (alias, ROOT, Path(".")):
        assert statuses(unsafe) == ["incomplete", "incomplete"]


def test_local_fork_warning_only(candidate: Path) -> None:
    # The trusted script is outside the fork. Neither startup files nor workflow data may execute.
    payload = b"open('executed', 'w').close()"
    for name in ("sitecustomize.py", "json.py", "generated_artifacts.py", OUTPUT):
        (candidate / name).write_bytes(payload)

    def files():
        return {p: p.read_bytes() for p in candidate.rglob("*") if p.is_file()}

    before = files()
    run = subprocess.run(
        [sys.executable, "-I", "-S", "-B", checker.__file__, str(candidate)],
        cwd=candidate,
        env={"PYTHONPATH": str(candidate)},
        check=True,
        capture_output=True,
        timeout=10,
    )
    assert files() == before
    assert b"WARNING drift: templates/issue-branch-policy.yml" in run.stderr
    assert b"match: templates/project-intake.yml" in run.stdout
    assert payload not in run.stdout + run.stderr

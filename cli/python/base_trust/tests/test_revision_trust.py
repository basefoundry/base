"""Regression tests for trust across same-path Git worktree refreshes."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import pytest

from base_cli.testing import invoke
from base_projects.workspace_test import WorkspaceTestTarget, execute_workspace_test_target, workspace_test_preflight
from base_setup.manifest import read_manifest
from base_setup.manifest_trust import ManifestCommandTrustStore, compute_trust_identity_for_manifest
from base_trust import engine, revision


def git(root: Path, *args: str) -> str:
    return subprocess.run(
        ["git", "-C", str(root), *args], check=True, capture_output=True, text=True
    ).stdout.strip()


@pytest.fixture(name="primary")
def primary_fixture(tmp_path: Path) -> Path:
    root = tmp_path / "primary"
    root.mkdir()
    git(root, "init", "-b", "main")
    git(root, "config", "user.name", "Base Tests")
    git(root, "config", "user.email", "test@example.invalid")
    (root / "base_manifest.yaml").write_text(
        "project:\n  name: demo\nartifacts: []\ntest:\n  command: sh test.sh\n", encoding="utf-8"
    )
    (root / "test.sh").write_text("echo first\n", encoding="utf-8")
    (root / ".gitignore").write_text("generated\n", encoding="utf-8")
    git(root, "add", ".")
    git(root, "commit", "-m", "Initial")
    return root


@pytest.mark.parametrize("mode", ["linked", "review", "primary"])
def test_refresh_invalidates_revision_approval(tmp_path: Path, primary: Path, mode: str) -> None:
    target = primary
    if mode != "primary":
        target = tmp_path / "linked"
        args = ["--detach"] if mode == "review" else ["-b", "topic"]
        git(primary, "worktree", "add", *args, str(target), "HEAD")
    path = target / "base_manifest.yaml"
    store = ManifestCommandTrustStore(home=tmp_path / "home")
    initial = compute_trust_identity_for_manifest(path)
    store.allow(initial, base_version="test")
    assert store.status(initial).is_allowed
    (primary / "test.sh").write_text("echo second\n", encoding="utf-8")
    git(primary, "commit", "-am", "Only tracked script changed")
    if mode != "primary":
        if mode == "review":
            git(target, "switch", "--detach", "main")
        else:
            git(target, "merge", "--ff-only", "main")
    current = compute_trust_identity_for_manifest(path)
    assert initial.head != current.head
    assert initial.manifest_sha256 == current.manifest_sha256
    assert store.status(current).reason == ("allowed" if mode == "primary" else "head_changed")


@pytest.fixture(name="detached")
def detached_fixture(primary: Path) -> Path:
    git(primary, "switch", "--detach")
    return primary / "base_manifest.yaml"


def test_revision_pin_and_legacy_scope(tmp_path: Path, detached: Path) -> None:
    store = ManifestCommandTrustStore(home=tmp_path / "home")
    identity = compute_trust_identity_for_manifest(detached)
    assert identity.revision.fields["mode"] == "detached"
    args = ["allow", "demo", "--workspace", str(tmp_path)]
    for pin in ([], ["--identity-sha256", "incorrect"]):
        result = invoke(engine.app, args + pin, home=tmp_path / "home")
        assert result.exit_code == 2, result.output
        assert not store.root.exists()
    result = invoke(engine.app, [*args, "--other-commands"], home=tmp_path / "home")
    assert result.exit_code == 0, result.output
    assert store.status(compute_trust_identity_for_manifest(detached, test=False)).is_allowed
    assert store.status(identity).reason == "revision_required"
    result = invoke(engine.app, [*args, "--identity-sha256", identity.identity_key], home=tmp_path / "home")
    assert result.exit_code == 0, result.output
    payload = engine.status_payload(store.status(identity))
    assert payload["record"]["allowed_commands"] == ["test"]
    assert payload["trust_scope"]["git_head_changes_invalidate"] is True
    assert payload["revision"]["identity_sha256"] == identity.identity_key
    for key in ("workspace_identity", "bom_digest", "future_input"):
        record = json.loads(json.dumps(payload["record"]))
        record["revision"]["inputs"][key] = None
        store.record_path(identity).write_text(json.dumps(record), encoding="utf-8")
        assert store.status(identity).reason == "unsupported_input"


@pytest.mark.parametrize("change", ["tracked", "staged", "untracked", "hidden"])
def test_cleanliness(tmp_path: Path, detached: Path, change: str) -> None:
    root = detached.parent
    store = ManifestCommandTrustStore(home=tmp_path)
    identity = compute_trust_identity_for_manifest(detached)
    store.allow(identity, base_version=None)
    (root / "generated").write_text("ignored", encoding="utf-8")
    current = compute_trust_identity_for_manifest(detached)
    assert current.revision.ignored == 1
    assert store.status(current).is_allowed
    filename = "new" if change == "untracked" else "test.sh"
    if change == "hidden":
        git(root, "update-index", "--assume-unchanged", filename)
    (root / filename).write_text("updated", encoding="utf-8")
    if change == "staged":
        git(root, "add", filename)
    dirty = compute_trust_identity_for_manifest(detached)
    assert store.status(dirty).reason == "worktree_dirty"
    with pytest.raises(ValueError, match="worktree_dirty"):
        store.allow(dirty, base_version=None)


def test_gitlink_and_stack_failures(primary: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    path = primary / "base_manifest.yaml"
    monkeypatch.setenv("BASE_TEST_STACK", "1")
    assert compute_trust_identity_for_manifest(path).revision.fields["mode"] == "stack"
    git(primary, "update-index", "--add", "--cacheinfo", "160000", git(primary, "rev-parse", "HEAD"), "sub")
    git(primary, "commit", "-m", "Gitlink")
    assert compute_trust_identity_for_manifest(path).revision.refusal == "submodule_unsupported"
    empty = tmp_path / "empty"
    empty.mkdir()
    missing = empty / path.name
    missing.write_bytes(path.read_bytes())
    assert compute_trust_identity_for_manifest(missing).revision.refusal == "git_unavailable"
    git(empty, "init")
    assert compute_trust_identity_for_manifest(missing).revision.refusal == "head_missing"
    monkeypatch.setenv("PATH", str(empty))
    assert compute_trust_identity_for_manifest(path).revision.refusal == "git_unavailable"


@pytest.mark.parametrize("change,reason", [
    ("activate", "override_changed"), ("requirements", "test_requirements_changed"),
    ("runtime", "runtime_changed"), ("controller", "controller_changed"), ("manifest", "manifest_changed"),
])
def test_bound_input_drift(detached: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch,
                           change: str, reason: str) -> None:
    root = detached.parent
    (root / ".gitignore").write_text("generated\nrequirements.txt\n", encoding="utf-8")
    (root / "generated").write_text("true", encoding="utf-8")
    (root / "requirements.txt").write_text("pytest==8.0.0", encoding="utf-8")
    with detached.open("a", encoding="utf-8") as f:
        f.write("  requirements: requirements.txt\nactivate:\n  source: [generated]\n")
    git(root, "commit", "-am", "Explicit inputs")
    store = ManifestCommandTrustStore(home=tmp_path)
    initial = compute_trust_identity_for_manifest(detached)
    store.allow(initial, base_version=None)
    if change == "runtime":
        monkeypatch.setenv("BASE_PROJECT", "demo")
        monkeypatch.setenv("BASE_PROJECT_VENV_DIR", str(tmp_path / "runtime"))
    elif change == "controller":
        controller = tmp_path / "controller"
        (controller / "bin").mkdir(parents=True)
        (controller / "bin/basectl").write_text("fixture", encoding="utf-8")
        git(controller, "init")
        git(controller, "add", ".")
        git(controller, "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid", "commit", "-m", "New")
        monkeypatch.setattr(revision, "CONTROLLER", controller)
    elif change == "manifest":
        with detached.open("a", encoding="utf-8") as f:
            f.write("# Changed\n")
        git(root, "commit", "-am", "Manifest changed")
    else:
        name = "generated" if change == "activate" else "requirements.txt"
        (root / name).write_text("changed", encoding="utf-8")
    assert store.status(compute_trust_identity_for_manifest(detached)).reason == reason


def test_workspace_rechecks_approved_target_before_spawn(
    detached: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("HOME", str(tmp_path / "home"))
    store = ManifestCommandTrustStore()
    identity = compute_trust_identity_for_manifest(detached)
    store.allow(identity, base_version=None)
    target = WorkspaceTestTarget("demo", detached.parent, detached, "demo", "test", read_manifest(detached))
    before = workspace_test_preflight((target,))["demo"]
    assert before.status == "allowed"
    git(detached.parent, "commit", "--allow-empty", "-m", "New approved revision")
    store.allow(compute_trust_identity_for_manifest(detached), base_version=None)
    ctx = SimpleNamespace(application_home=revision.CONTROLLER)
    with patch("base_projects.workspace_test.run_workspace_subprocess") as spawn:
        result = execute_workspace_test_target(ctx, revision.CONTROLLER / "bin/basectl", tmp_path, target, before)
    spawn.assert_not_called()
    assert result.status == "blocked" and result.detail == "plan_changed"
    monkeypatch.setattr(revision, "CONTROLLER", detached.parent)
    assert compute_trust_identity_for_manifest(detached).revision.refusal == "controller_untrusted"

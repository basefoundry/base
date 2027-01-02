"""Git and controller inputs for revision-bound manifest test approval."""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from base_setup.manifest_model import BaseManifest
from base_setup.project_routing import route_for_manifest

CONTROLLER = Path(__file__).resolve().parents[3]
REVISION_WARNING = (
    "Test approval binds the exact Git HEAD, tree, tracked files, declared inputs and "
    "controller. Staged, tracked and non-ignored untracked changes block tests. "
    "Ignored artifacts are reported separately. Other manifest commands still require "
    "separate manifest and test-requirements approval."
)


def digest(value: object) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


@dataclass(frozen=True)
class Revision:
    fields: dict[str, Any]
    refusal: str | None = None
    ignored: int = 0

    @property
    def key(self) -> str:
        return digest(self.fields)

    def payload(self) -> dict[str, Any]:
        return {**self.fields, "identity_sha256": self.key, "ignored_count": self.ignored}


class InspectionError(Exception):
    """Stable public refusal code, without paths or Git diagnostics."""


def git(root: Path, *args: str) -> str:
    # Inherited repository selectors must never redirect inspection to the caller.
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env.update(GIT_OPTIONAL_LOCKS="0", GIT_NO_REPLACE_OBJECTS="1", GIT_TERMINAL_PROMPT="0")
    result = subprocess.run(
        ["git", "-C", str(root), "-c", "core.fsmonitor=false", *args],
        env=env, capture_output=True, check=False, timeout=30,
    )
    if result.returncode:
        raise InspectionError("git_unavailable")
    return result.stdout.decode("utf-8", errors="surrogateescape").removesuffix("\n")


def _inputs(manifest: BaseManifest, root: Path, sha: str, requirements: str | None) -> dict[str, Any]:
    files = [*manifest.activate.source]
    if manifest.mise:
        files.append(manifest.mise)
    if manifest.test and manifest.test.requirements:
        if not requirements:
            raise InspectionError("test_requirements_changed")
        files.append(manifest.test.requirements)
    bindings = {}
    for name in sorted(set(files)):
        path = (root / name).resolve()
        if not path.is_relative_to(root) or not path.is_file():
            raise InspectionError("override_changed")
        bindings[name] = {"path": str(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
    route = route_for_manifest(manifest)
    return {
        "dependency_bindings": bindings,
        "manifest": sha,
        "runtime": {"venv": str(route.project_venv_dir.resolve()), "uv": route.uses_uv_manager},
        "test_requirements": requirements,
    }


def _controller(repository: Path) -> dict[str, str]:
    launcher = (CONTROLLER / "bin/basectl").resolve()
    if CONTROLLER.is_relative_to(repository) or launcher.is_relative_to(repository):
        raise InspectionError("controller_untrusted")
    if not launcher.is_file() or not launcher.is_relative_to(CONTROLLER):
        raise InspectionError("controller_unavailable")
    try:
        head = git(CONTROLLER, "rev-parse", "--verify", "HEAD^{commit}")
    except InspectionError as exc:
        raise InspectionError("controller_unavailable") from exc
    return {
        "launcher": str(launcher),
        "revision": head,
        "launcher_sha256": hashlib.sha256(launcher.read_bytes()).hexdigest(),
    }


def _clean(root: Path) -> tuple[str | None, int]:
    entries = git(root, "status", "--porcelain=v1", "-z", "--untracked-files=all",
                  "--ignored=matching", "--ignore-submodules=none").split("\0")
    ignored = sum(item.startswith("!! ") for item in entries)
    if any(item and not item.startswith("!! ") for item in entries):
        return "worktree_dirty", ignored
    # Git status can hide local edits behind assume-unchanged or sparse checkout flags.
    flags = git(root, "ls-files", "-v", "-z").split("\0")
    if any(item and not item.startswith("H ") for item in flags):
        return "worktree_dirty", ignored
    return None, ignored


def inspect_revision(
    manifest: BaseManifest, sha: str, requirements: str | None, *, stack: bool
) -> Revision | None:
    path = manifest.path.resolve()
    root = path.parent
    fields: dict[str, Any] = {
        "identity_version": 2, "root": str(root), "manifest": str(path),
        "mode": "stack" if stack else "unknown", "clean": False,
    }
    try:
        if not any((p / ".git").exists() or (p / ".git").is_symlink() for p in (root, *root.parents)):
            return Revision(fields, "git_unavailable") if stack else None
        repository = Path(git(root, "rev-parse", "--show-toplevel")).resolve()
        git_dir = Path(git(root, "rev-parse", "--absolute-git-dir")).resolve()
        common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir")).resolve()
        fields["repository"] = str(common)
        if not root.is_relative_to(repository):
            raise InspectionError("git_unavailable")
        try:
            head = git(root, "rev-parse", "--verify", "HEAD^{commit}")
        except InspectionError as exc:
            raise InspectionError("head_missing") from exc
        if not stack:
            if git_dir != common:
                fields["mode"] = "linked"
            elif git(root, "rev-parse", "--abbrev-ref", "HEAD") == "HEAD":
                fields["mode"] = "detached"
            else:
                return None
        fields.update(head=head, tree=git(root, "rev-parse", "--verify", f"{head}^{{tree}}"))
        if any(item.startswith("160000 ") for item in git(repository, "ls-tree", "-rz", head).split("\0")):
            raise InspectionError("submodule_unsupported")
        reason, ignored = _clean(repository)
        fields["clean"] = reason is None
        fields["inputs"] = _inputs(manifest, root, sha, requirements)
        fields["controller"] = _controller(repository)
        if git(root, "rev-parse", "--verify", "HEAD^{commit}") != head:
            reason = "head_changed"
        return Revision(fields, reason, ignored)
    except InspectionError as exc:
        return Revision(fields, str(exc))
    except FileNotFoundError:
        return Revision(fields, "git_unavailable")
    except (OSError, RuntimeError, subprocess.TimeoutExpired):
        return Revision(fields, "inspection_failed")


def revision_change_reason(current: Revision, previous: object) -> str:
    if not isinstance(previous, dict):
        return "revision_required"
    for key in ("head", "tree", "controller", "mode", "repository"):
        if previous.get(key) != current.fields.get(key):
            return f"{key}_changed"
    inputs = previous.get("inputs")
    if not isinstance(inputs, dict) or inputs.keys() != current.fields["inputs"].keys():
        return "unsupported_input"
    if inputs["runtime"] != current.fields["inputs"]["runtime"]:
        return "runtime_changed"
    return "override_changed"

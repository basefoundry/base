"""Static evidence and explicit execution consent for project inspection."""

from __future__ import annotations

import os
import re
import shlex
import subprocess
from pathlib import Path

from . import process
from .checks import ArtifactCheck
from .manifest_model import BaseManifest

# Same pattern as the Bash venv health check (setup_virtualenv_healthy_path).
_PYVENV_MAJOR_MINOR = re.compile(r"([0-9]+\.[0-9]+)(?:\.|$)")
_RUNNING_MAJOR_MINOR = 'import sys; print("%d.%d" % sys.version_info[:2])'


def runtime_verification_command(manifest_path: Path) -> str:
    return shlex.join([
        "basectl", "check", "--manifest", str(manifest_path.resolve()), "--verify-project-runtime",
    ])


def unverified_runtime_check(
    manifest: BaseManifest, name: str, finding_id: str, *, details: dict[str, object] | None = None,
) -> ArtifactCheck:
    return ArtifactCheck(
        name=name,
        ok=False,
        status="warn",
        message=f"{name} is unverified; static inspection does not execute project runtimes or configuration.",
        fix=f"Review the project runtime and configuration, then run '{runtime_verification_command(manifest.path)}'.",
        finding_id=finding_id,
        details={**(details or {}), "verification": "unverified"},
    )


def executable_interpreter_present(python_bin: Path) -> bool:
    try:
        return python_bin.is_file() and os.access(python_bin, os.X_OK)
    except OSError:
        return False


def project_venv_ready(venv_dir: Path) -> bool:
    python_bin = venv_dir / "bin" / "python"
    if not executable_interpreter_present(python_bin):
        return False
    try:
        if not process.run_check([str(python_bin), "-c", "import sys"], timeout_seconds=5):
            return False
    except (OSError, subprocess.TimeoutExpired):
        return False
    return True


def pyvenv_cfg_value(pyvenv_cfg: Path, key: str) -> str | None:
    prefix = f"{key} = "
    try:
        lines = pyvenv_cfg.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        return None
    for line in lines:
        if line.startswith(prefix):
            return line[len(prefix):]
    return None


def venv_created_major_minor(venv_dir: Path) -> str | None:
    """Return the major.minor recorded in pyvenv.cfg ('version', else uv's 'version_info')."""
    pyvenv_cfg = venv_dir / "pyvenv.cfg"
    value = pyvenv_cfg_value(pyvenv_cfg, "version")
    if value is None:
        value = pyvenv_cfg_value(pyvenv_cfg, "version_info")
    if value is None:
        return None
    match = _PYVENV_MAJOR_MINOR.match(value)
    return match.group(1) if match else None


def project_venv_version_change(venv_dir: Path) -> str | None:
    """Describe a venv whose Python major.minor differs from the one it was created with.

    A minor change means the interpreter reads a different site-packages directory,
    so the venv must be recreated. Patch changes are accepted. Returns None when the
    versions match, pyvenv.cfg records no major.minor, or the interpreter fails to run.
    The interpreter is executed only when pyvenv.cfg records a version.
    """
    created = venv_created_major_minor(venv_dir)
    if created is None:
        return None
    python_bin = venv_dir / "bin" / "python"
    try:
        completed = process.run_capture(
            [str(python_bin), "-I", "-c", _RUNNING_MAJOR_MINOR],
            stderr=subprocess.DEVNULL,
            timeout_seconds=5,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if completed.returncode:
        return None
    current = completed.stdout.strip()
    if current == created:
        return None
    return (
        f"Virtual environment was created with Python {created} "
        f"but '{python_bin}' now runs Python {current or 'unknown'}."
    )


def project_environment_check(
    manifest: BaseManifest, venv_dir: Path, *, verify_project_runtime: bool = False,
) -> ArtifactCheck:
    uses_uv = manifest.python.manager == "uv"
    name = "uv project virtualenv" if uses_uv else "project_virtualenv"
    finding_id = "BASE-P154" if uses_uv else "BASE-P050"
    present = executable_interpreter_present(venv_dir / "bin" / "python")
    ready = present and (not verify_project_runtime or project_venv_ready(venv_dir))
    if not ready:
        return ArtifactCheck(
            name=name,
            ok=False,
            message=f"Project virtual environment is missing or incomplete at '{venv_dir}'.",
            fix=(
                f"Run 'uv sync' from '{manifest.path.parent}'." if uses_uv else
                f"Run 'basectl setup {manifest.project_name} --recreate-venv' "
                "to recreate the project virtual environment."
            ),
            finding_id=finding_id,
            status="warn" if uses_uv and not present else "error",
        )
    if not verify_project_runtime:
        return unverified_runtime_check(manifest, name, finding_id, details={"venv": str(venv_dir)})
    if not uses_uv:
        version_change = project_venv_version_change(venv_dir)
        if version_change is not None:
            return ArtifactCheck(
                name=name,
                ok=False,
                status="error",
                message=version_change,
                fix=(
                    f"Run 'basectl setup {manifest.project_name} --recreate-venv' "
                    "to recreate the project virtual environment."
                ),
                finding_id=finding_id,
            )
    return ArtifactCheck(
        name=name,
        ok=True,
        message=f"Project virtual environment is ready at '{venv_dir}'.",
        fix="",
        finding_id=finding_id,
        details={"verification": "verified"},
    )

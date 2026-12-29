from __future__ import annotations

import os
import subprocess
from pathlib import Path
from subprocess import run

from . import process


# Strip the known selectors before asking Git about any version-specific
# additions. A failed discovery must never restore the caller's checkout.
_LOCAL_GIT_VARIABLES = frozenset({
    "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS",
    "GIT_CONFIG_COUNT", "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE",
    "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE", "GIT_INDEX_FILE",
    "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX",
    "GIT_SHALLOW_FILE", "GIT_COMMON_DIR",
})


def explicit_git_environment() -> dict[str, str]:
    """Keep provider and transport settings, excluding Git's repository-local variables."""
    env = {key: value for key, value in os.environ.items() if key not in _LOCAL_GIT_VARIABLES}
    if not any(key.startswith("GIT_") for key in env):
        return env
    try:
        result = run(
            ["git", "rev-parse", "--local-env-vars"],
            env=env, check=False, capture_output=True, text=True, timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired, UnicodeError):
        return env
    if result.returncode == 0:
        for name in result.stdout.splitlines():
            if name.startswith("GIT_"):
                env.pop(name, None)
    return env


def run_git(
    project_root: Path,
    arguments: list[str],
    timeout_seconds: int | None = None,
) -> subprocess.CompletedProcess[str]:
    return process.run_capture(
        ["git", "-C", str(project_root), *arguments],
        env=explicit_git_environment(),
        timeout_seconds=timeout_seconds,
    )

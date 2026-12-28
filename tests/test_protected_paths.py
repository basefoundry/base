"""The protected paths list names real files and covers the always-Ramesh examples."""
from __future__ import annotations

from pathlib import Path
import subprocess

REPO_ROOT = Path(__file__).resolve().parents[1]
LIST = "governance/protected-paths.txt"


# Paths that Base does not have yet. The first one added must already match.
RESERVED = {".claude/", ".codex/config.toml", ".cursor/mcp.json", ".mcp.json", ".vscode/mcp.json"}


def entries() -> list[tuple[str, str]]:
    lines = (REPO_ROOT / LIST).read_text(encoding="utf-8").splitlines()
    pairs = [line.partition(" ") for line in lines if line and line[0] != "#"]
    return [(area, path) for area, _space, path in pairs]


def tracked() -> list[str]:
    result = subprocess.run(["git", "ls-files"], cwd=REPO_ROOT, check=True, capture_output=True, text=True)
    return result.stdout.splitlines()


def areas(path: str) -> set[str]:
    return {area for area, entry in entries() if path == entry or entry.endswith("/") and path.startswith(entry)}


def test_every_entry_matches_a_tracked_file_and_appears_once() -> None:
    files = tracked()
    for _area, entry in entries():
        found = any(path == entry or entry.endswith("/") and path.startswith(entry) for path in files)
        assert found or entry in RESERVED, entry
    assert len(set(entries())) == len(entries())


def test_list_protects_itself_and_the_gates() -> None:
    assert "gates" in areas(LIST)
    assert "gates" in areas("base_manifest.yaml")
    for name in ("gh_changed_paths.sh", "gh_protected_paths.sh"):
        assert "gates" in areas(f"cli/bash/commands/basectl/subcommands/{name}")


def test_reserved_examples_are_covered() -> None:
    for path, area in {
        ".github/workflows/tests.yml": "workflows", "SECURITY.md": "security",
        "cli/python/base_trust/engine.py": "trust", "install.sh": "installers", "bootstrap.sh": "installers",
        "cli/python/base_release/engine.py": "releases", "docs/governance/DESIGN.md": "governance",
        "governance/rules/pr.md": "governance", "AGENTS.md": "governance", ".mcp.json": "mcp",
        "cli/bash/commands/basectl/subcommands/gh.sh": "credentials",
    }.items():
        assert area in areas(path), path


def test_every_caller_of_a_remote_installer_is_covered() -> None:
    callers = [path for path in tracked() if path.startswith("cli/python/") and path.endswith(".py")
               and "/tests/" not in path
               and "remote_installers" in (REPO_ROOT / path).read_text(encoding="utf-8")]
    assert "cli/python/base_setup/uv.py" in callers
    for path in callers:
        assert "installers" in areas(path), path


def test_ordinary_files_are_not_covered() -> None:
    for path in ("README.md", "CHANGELOG.md", "docs/command-reference.md", "cli/python/base_logs/engine.py"):
        assert not areas(path), path


def test_setup_scripts_are_all_covered() -> None:
    display = {"setup_check_results.sh", "setup_diagnostics_fallback.sh", "setup_doctor_visual.sh"}
    for path in tracked():
        name = Path(path).name
        if path.startswith("cli/bash/commands/basectl/subcommands/setup") and name not in display:
            assert "installers" in areas(path), path

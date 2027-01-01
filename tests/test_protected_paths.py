"""The protected paths list names real files and covers the always-Ramesh examples."""
from __future__ import annotations

from pathlib import Path
import re
import subprocess

REPO_ROOT = Path(__file__).resolve().parents[1]
LIST = "governance/protected-paths.txt"


# Paths that Base does not have yet. The first one added must already match.
RESERVED = {"**/.claude/", "**/.codex/config.toml", "**/.cursor/mcp.json", "**/.mcp.json", "**/.vscode/mcp.json",
            ".github/base-review-policy.yml"}


def entries() -> list[tuple[str, str]]:
    lines = (REPO_ROOT / LIST).read_text(encoding="utf-8").splitlines()
    pairs = [line.partition(" ") for line in lines if line and line[0] != "#"]
    return [(area, path) for area, _space, path in pairs]


def tracked() -> list[str]:
    result = subprocess.run(["git", "ls-files"], cwd=REPO_ROOT, check=True, capture_output=True, text=True)
    return result.stdout.splitlines()


def covers(entry: str, path: str) -> bool:
    if entry.startswith("**/"):
        entry, folders = entry[3:], path.split("/")
        return any(covers(entry, "/".join(folders[index:])) for index in range(len(folders)))
    return path == entry or entry.endswith("/") and path.startswith(entry)


def areas(path: str) -> set[str]:
    return {area for area, entry in entries() if covers(entry, path)}


def shipped_code(*patterns: str) -> list[str]:
    """Return the shipped command files that match any of these patterns."""
    return [path for path in tracked() if path.startswith("cli/") and path.endswith((".py", ".sh"))
            and "/tests/" not in path
            and re.search("|".join(patterns), (REPO_ROOT / path).read_text(encoding="utf-8"))]


def test_every_entry_matches_a_tracked_file_and_appears_once() -> None:
    files = tracked()
    for _area, entry in entries():
        assert any(covers(entry, path) for path in files) or entry in RESERVED, entry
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
        ".github/base-review-policy.yml": "rulesets",
    }.items():
        assert area in areas(path), path


def test_mcp_configuration_is_covered_in_every_folder() -> None:
    for name in (".mcp.json", ".claude/settings.json", ".codex/config.toml", ".cursor/mcp.json", ".vscode/mcp.json"):
        for folder in ("", "sub/", "sub/deeper/"):
            assert areas(folder + name) == {"mcp"}, folder + name
        assert not areas(f"sub/x{name}"), name


def test_every_installer_entry_point_is_covered() -> None:
    callers = shipped_code("remote_installers", '"brew", "install"', '"brew", "bundle"', '"apt-get", "install"',
                           '"pip", "install"', '"--install-extension"', "not allow_project_ide_mutations")
    for name in ("artifacts", "ide_extensions", "ide_installs", "setup_reconcile", "uv"):
        assert f"cli/python/base_setup/{name}.py" in callers
    for path in callers:
        assert "installers" in areas(path), path


def test_every_manifest_trust_gate_is_covered() -> None:
    gates = shipped_code("base_project_require_manifest_command_trust", "base_trust require",
                         r"project_test_trust_status\(", r"project_test_preflight\(")
    assert "cli/bash/commands/basectl/subcommands/project_command_helpers.sh" in gates
    assert "cli/python/base_projects/test_preflight.py" in gates
    for path in gates:
        assert "trust" in areas(path), path


def test_every_consent_to_run_or_change_project_tools_is_covered() -> None:
    handlers = [path for path in shipped_code("verify.project.runtime", "allow.project.ide.mutations")
                if path != "cli/python/base_setup/finding_explanations.py"]  # Text only.
    assert "cli/python/base_setup/runtime_inspection.py" in handlers
    assert "cli/python/base_setup/manifest_checks.py" in handlers
    for path in handlers:
        assert areas(path) & {"trust", "installers"}, path


def test_every_redaction_control_is_covered() -> None:
    controls = shipped_code(r"\bredact\w*\(", r"def \w*redact", "REDACTED", "sensitive_options", '"sensitive"',
                            "sanitized_url=")
    for name in ("base_logs/engine", "base_setup/process", "base_setup/git_remote_parse",
                 "base_projects/workspace_repository_url", "base_projects/workspace_pull",
                 "base_projects/workspace_configure", "base_projects/workspace_setup"):
        assert f"cli/python/{name}.py" in controls
    for path in controls:
        assert areas(path) & {"credentials", "installers"}, path


def test_ordinary_files_are_not_covered() -> None:
    for path in ("README.md", "CHANGELOG.md", "docs/command-reference.md", "cli/python/base_clean/engine.py"):
        assert not areas(path), path


def test_setup_scripts_are_all_covered() -> None:
    display = {"setup_check_results.sh", "setup_diagnostics_fallback.sh", "setup_doctor_visual.sh"}
    for path in tracked():
        name = Path(path).name
        if path.startswith("cli/bash/commands/basectl/subcommands/setup") and name not in display:
            assert "installers" in areas(path), path

from __future__ import annotations

import subprocess
from pathlib import Path
from unittest import mock

import pytest

from base_projects import workspace_report_common
from base_projects import workspace_statuses
from base_setup import runtime_inspection
from base_setup import uv


def test_project_interpreter_static_checks_share_one_nonexecuting_probe(tmp_path: Path) -> None:
    python_bin = tmp_path / "venv" / "bin" / "python"
    python_bin.parent.mkdir(parents=True)
    python_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    python_bin.chmod(0o755)

    with mock.patch(
        "base_setup.runtime_inspection.process.run_check",
        side_effect=AssertionError("static interpreter inspection must not execute it"),
    ) as run:
        assert runtime_inspection.executable_interpreter_present(python_bin)
        assert workspace_statuses.executable_interpreter_present(python_bin)
        assert uv.uv_project_venv_ready(python_bin.parent.parent)
        run.assert_not_called()

    assert workspace_report_common.project_venv_ready is runtime_inspection.project_venv_ready


@pytest.mark.parametrize(
    "failure",
    [
        OSError("cannot execute interpreter"),
        subprocess.TimeoutExpired(["python"], timeout=5),
    ],
)
def test_project_venv_probe_returns_false_for_execution_failures(
    tmp_path: Path, failure: Exception
) -> None:
    python_bin = tmp_path / "venv" / "bin" / "python"
    python_bin.parent.mkdir(parents=True)
    python_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    python_bin.chmod(0o755)

    with mock.patch("base_setup.runtime_inspection.process.run_check", side_effect=failure) as run:
        assert not runtime_inspection.project_venv_ready(python_bin.parent.parent)

    assert run.call_args.kwargs["timeout_seconds"] == 5


def test_project_venv_probe_returns_false_for_nonzero_interpreter(tmp_path: Path) -> None:
    python_bin = tmp_path / "venv" / "bin" / "python"
    python_bin.parent.mkdir(parents=True)
    python_bin.write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
    python_bin.chmod(0o755)
    with mock.patch("base_setup.runtime_inspection.process.run_check", return_value=False):
        assert not runtime_inspection.project_venv_ready(python_bin.parent.parent)


def test_static_interpreter_check_fails_closed_on_filesystem_error(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    python_bin = tmp_path / "venv" / "bin" / "python"

    def denied(_path: Path) -> bool:
        raise OSError("denied")

    monkeypatch.setattr(Path, "is_file", denied)

    assert not runtime_inspection.executable_interpreter_present(python_bin)


def _venv_with_interpreter(tmp_path: Path, pyvenv_cfg: str | None, script: str) -> Path:
    venv_dir = tmp_path / "venv"
    python_bin = venv_dir / "bin" / "python"
    python_bin.parent.mkdir(parents=True)
    python_bin.write_text(script, encoding="utf-8")
    python_bin.chmod(0o755)
    if pyvenv_cfg is not None:
        (venv_dir / "pyvenv.cfg").write_text(pyvenv_cfg, encoding="utf-8")
    return venv_dir


@pytest.mark.parametrize(
    ("pyvenv_cfg", "expected"),
    [
        ("home = /usr/bin\nversion = 3.12.4\n", "3.12"),
        ("version = 3.12\n", "3.12"),
        ("home = /usr/bin\nversion_info = 3.12.4\n", "3.12"),
        ("version = 3.12.4\nversion_info = 3.11.0\n", "3.12"),
        # As in Bash: version_info is only a fallback for a missing version key.
        ("version = unknown\nversion_info = 3.12.4\n", None),
        ("version = 3\n", None),
        ("version = 3.12rc1\n", None),
        (" version = 3.12.4\n", None),
        ("home = /usr/bin\n", None),
        (None, None),
    ],
)
def test_venv_created_major_minor_follows_the_bash_health_rule(
    tmp_path: Path, pyvenv_cfg: str | None, expected: str | None
) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, pyvenv_cfg, "#!/bin/sh\nexit 0\n")

    assert runtime_inspection.venv_created_major_minor(venv_dir) == expected


def test_project_venv_version_change_names_both_versions(tmp_path: Path) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.10.21\n", "#!/bin/sh\nprintf '3.13\\n'\n")

    assert runtime_inspection.project_venv_version_change(venv_dir) == (
        f"Virtual environment was created with Python 3.10 but '{venv_dir / 'bin' / 'python'}' "
        "now runs Python 3.13."
    )


def test_project_venv_version_change_accepts_patch_changes(tmp_path: Path) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.13.1\n", "#!/bin/sh\nprintf '3.13\\n'\n")

    assert runtime_inspection.project_venv_version_change(venv_dir) is None


def test_project_venv_version_change_reports_unknown_for_empty_probe_output(tmp_path: Path) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.10.21\n", "#!/bin/sh\nexit 0\n")

    assert runtime_inspection.project_venv_version_change(venv_dir) == (
        f"Virtual environment was created with Python 3.10 but '{venv_dir / 'bin' / 'python'}' "
        "now runs Python unknown."
    )


def test_project_venv_version_change_runs_an_isolated_probe_with_timeout(tmp_path: Path) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.12.4\n", "#!/bin/sh\nexit 0\n")
    completed = subprocess.CompletedProcess(["python"], 0, stdout="3.12\n")

    with mock.patch("base_setup.runtime_inspection.process.run_capture", return_value=completed) as run:
        assert runtime_inspection.project_venv_version_change(venv_dir) is None

    command = run.call_args.args[0]
    assert command[:3] == [str(venv_dir / "bin" / "python"), "-I", "-c"]
    assert run.call_args.kwargs["timeout_seconds"] == 5


@pytest.mark.parametrize(
    "failure",
    [
        OSError("cannot execute interpreter"),
        subprocess.TimeoutExpired(["python"], timeout=5),
    ],
)
def test_project_venv_version_change_skips_interpreters_that_cannot_run(
    tmp_path: Path, failure: Exception
) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.10.21\n", "#!/bin/sh\nexit 0\n")

    with mock.patch("base_setup.runtime_inspection.process.run_capture", side_effect=failure):
        assert runtime_inspection.project_venv_version_change(venv_dir) is None


def test_project_venv_version_change_skips_failing_interpreter(tmp_path: Path) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, "version = 3.10.21\n", "#!/bin/sh\nprintf '3.13\\n'\nexit 1\n")

    assert runtime_inspection.project_venv_version_change(venv_dir) is None


@pytest.mark.parametrize("pyvenv_cfg", [None, "home = /usr/bin\n", "version = 3\n"])
def test_project_venv_version_change_does_not_execute_without_a_recorded_version(
    tmp_path: Path, pyvenv_cfg: str | None
) -> None:
    venv_dir = _venv_with_interpreter(tmp_path, pyvenv_cfg, "#!/bin/sh\nexit 0\n")

    with mock.patch(
        "base_setup.runtime_inspection.process.run_capture",
        side_effect=AssertionError("no recorded version, so the interpreter must not run"),
    ) as run:
        assert runtime_inspection.project_venv_version_change(venv_dir) is None
    run.assert_not_called()

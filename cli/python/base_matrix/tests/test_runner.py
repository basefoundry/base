from __future__ import annotations

import json
import os
import signal
import stat
import subprocess
import sys
from pathlib import Path
from unittest.mock import MagicMock

import jsonschema
import pytest
from base_matrix.runner import Step
from base_matrix.runner import StepExecution
from base_matrix.runner import RunContext
from base_matrix.runner import TIMEOUT_TERMINATE_GRACE_SECONDS
from base_matrix.runner import MatrixUsageError
from base_matrix.runner import _repo_root
from base_matrix.runner import _run_cell
from base_matrix.runner import _run_step
from base_matrix.runner import load_scenario
from base_matrix.runner import main


REPO_ROOT = Path(__file__).resolve().parents[4]
SCENARIO = REPO_ROOT / "tests/fixtures/macos_matrix/trivial.json"
SCENARIO_SCHEMA = REPO_ROOT / "docs/schemas/macos-matrix-scenario.json"
RESULT_SCHEMA = REPO_ROOT / "docs/schemas/macos-matrix-result.json"


def _environment(stub_dir: Path) -> dict[str, str]:
    environment = os.environ.copy()
    environment["PATH"] = f"{stub_dir}{os.pathsep}{environment['PATH']}"
    environment["PYTHONPATH"] = os.pathsep.join(
        [str(REPO_ROOT / "cli/python"), str(REPO_ROOT / "lib/python"), environment.get("PYTHONPATH", "")]
    )
    return environment


def _write_sudo_stub(directory: Path) -> None:
    script = directory / "sudo"
    script.write_text(
        f"#!{sys.executable}\n" + r'''
import os
import re
import signal
import subprocess
import sys
from pathlib import Path

if os.environ.get("BASE_MATRIX_STUB_MODE") == "blocked":
    sys.exit(1)
arguments = sys.argv[sys.argv.index("--") + 1:]
# sudo -i escapes arguments, then gives one command string to the login shell.
command = " ".join(re.sub(r"([^A-Za-z0-9_$-])", r"\\\1", arg) for arg in arguments)
home = Path(__file__).parent / "home"
home.mkdir(exist_ok=True)
os.chdir(home)
child = subprocess.Popen(["/bin/sh", "-c", command], start_new_session=True)

def forward_signal(signum, _frame):
    try:
        os.killpg(child.pid, signum)
    except ProcessLookupError:
        pass

for signum in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
    signal.signal(signum, forward_signal)
if pid_file := os.environ.get("BASE_MATRIX_STUB_PID_FILE"):
    Path(pid_file).write_text(str(child.pid), encoding="utf-8")
returncode = child.wait()
sys.exit(returncode if returncode >= 0 else 128 - returncode)
''',
        encoding="utf-8",
    )
    script.chmod(script.stat().st_mode | stat.S_IXUSR)


def _run(
    tmp_path: Path, *args: str, mode: str = "pass", cwd: Path = REPO_ROOT
) -> subprocess.CompletedProcess[str]:
    stub_dir = tmp_path / "bin"
    stub_dir.mkdir(exist_ok=True)
    _write_sudo_stub(stub_dir)
    environment = _environment(stub_dir)
    environment["BASE_MATRIX_STUB_MODE"] = mode
    return subprocess.run(
        [sys.executable, "-m", "base_matrix", *args],
        cwd=cwd,
        env=environment,
        check=False,
        capture_output=True,
        text=True,
    )


def test_validate_accepts_trivial_scenario() -> None:
    scenario_schema = json.loads(SCENARIO_SCHEMA.read_text(encoding="utf-8"))
    jsonschema.Draft202012Validator(scenario_schema).validate(json.loads(SCENARIO.read_text(encoding="utf-8")))
    result = subprocess.run(
        [sys.executable, "-m", "base_matrix", "validate", "--scenario", str(SCENARIO)],
        cwd=REPO_ROOT,
        env=_environment(Path("/nonexistent")),
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode == 0
    assert "Scenario valid: trivial v1" in result.stdout


def test_validate_rejects_misspelled_scenario_fields_before_run(tmp_path: Path) -> None:
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["steps"][0]["stdout_contians"] = payload["steps"][0].pop("stdout_contains")
    scenario_path = tmp_path / "misspelled.json"
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")

    validation = subprocess.run(
        [sys.executable, "-m", "base_matrix", "validate", "--scenario", str(scenario_path)],
        cwd=REPO_ROOT,
        env=_environment(Path("/nonexistent")),
        check=False,
        capture_output=True,
        text=True,
    )

    assert validation.returncode == 2
    assert "stdout_contians" in validation.stderr

    output_dir = tmp_path / "results"
    run = _run(
        tmp_path,
        "run",
        "--scenario",
        str(scenario_path),
        "--cells",
        "source-bash",
        "--output-dir",
        str(output_dir),
    )
    assert run.returncode == 2
    assert "stdout_contians" in run.stderr
    assert not output_dir.exists()


def test_validate_rejects_invalid_scenario_name_pattern(tmp_path: Path) -> None:
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["name"] = "Bad Name"
    scenario_path = tmp_path / "bad-name.json"
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")
    result = subprocess.run(
        [sys.executable, "-m", "base_matrix", "validate", "--scenario", str(scenario_path)],
        cwd=REPO_ROOT,
        env=_environment(Path("/nonexistent")),
        check=False,
        capture_output=True,
        text=True,
    )

    assert result.returncode == 2
    assert "does not match" in result.stderr


def test_runner_emits_schema_valid_result_for_all_cells(tmp_path: Path) -> None:
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(SCENARIO),
        "--cells",
        "all",
        "--output-dir",
        str(tmp_path / "results"),
    )

    assert result.returncode == 0, result.stderr
    assert sum(
        line.startswith(f"{cell}: passed")
        for line in result.stdout.splitlines()
        for cell in ("source-bash", "source-zsh", "brew-bash", "brew-zsh")
    ) == 4
    run_dir = next((tmp_path / "results").iterdir())
    schema = json.loads(RESULT_SCHEMA.read_text(encoding="utf-8"))
    for cell in ("source-bash", "source-zsh", "brew-bash", "brew-zsh"):
        payload = json.loads((run_dir / f"{cell}.json").read_text(encoding="utf-8"))
        jsonschema.Draft202012Validator(schema).validate(payload)
        assert payload["status"] == "passed"
        assert payload["account"].endswith(cell.split("-", 1)[1])
        assert (run_dir / cell / payload["steps"][0]["log_path"]).exists()


def test_runner_rejects_redundant_user_override_option(tmp_path: Path) -> None:
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(SCENARIO),
        "--cells",
        "source-bash",
        "--user",
        "outside-matrix",
        "--output-dir",
        str(tmp_path / "results"),
    )

    assert result.returncode == 2
    assert "unrecognized arguments: --user" in result.stderr


@pytest.mark.parametrize("stream,descriptor", [("stdout", 1), ("stderr", 2)])
def test_runner_preserves_non_utf8_output_and_results(tmp_path: Path, stream: str, descriptor: int) -> None:
    scenario_path = tmp_path / "non-utf8.json"
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["preconditions"] = []
    payload["steps"] = [{
        "id": "bad-bytes",
        "command": [sys.executable, "-c", f"import os; os.write({descriptor}, b'ok\\xff\\ncaf\\xc3\\xa9\\n')"],
        "expected_exit": 0,
        f"{stream}_contains": [r"ok\xff", "café"],
    }]
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")
    cells = ("source-bash", "source-zsh")
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(scenario_path),
        "--cells",
        ",".join(cells),
        "--output-dir",
        str(tmp_path / "results"),
    )

    assert result.returncode == 0, result.stderr
    run_dir = next((tmp_path / "results").iterdir())
    schema = json.loads(RESULT_SCHEMA.read_text(encoding="utf-8"))
    for cell in cells:
        cell_result = json.loads((run_dir / f"{cell}.json").read_text(encoding="utf-8"))
        jsonschema.Draft202012Validator(schema).validate(cell_result)
        assert cell_result["status"] == "passed"
        step = cell_result["steps"][0]
        assert step["status"] == "passed"
        assert step["actual_exit"] == 0
        log_text = (run_dir / cell / step["log_path"]).read_text(encoding="utf-8")
        assert f"--- {stream} ---\nok\\xff\ncafé\n" in log_text
    summary = json.loads((run_dir / "summary.json").read_text(encoding="utf-8"))
    assert summary == {
        "schema_version": 1,
        "run_id": run_dir.name,
        "results": [{"cell": cell, "status": "passed", "path": f"{cell}.json"} for cell in cells],
    }


def test_runner_honors_step_cwd_after_login_shell_changes_directory(tmp_path: Path) -> None:
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["preconditions"] = []
    payload["steps"] = [
        {
            "id": "working-directory",
            "command": ["/bin/pwd"],
            "expected_exit": 0,
            "cwd": "tests/fixtures/macos_matrix",
        }
    ]
    scenario_path = tmp_path / "cwd.json"
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(scenario_path),
        "--cells",
        "source-bash",
        "--output-dir",
        str(tmp_path / "results"),
    )

    assert result.returncode == 0, result.stderr
    run_dir = next((tmp_path / "results").iterdir())
    log_path = run_dir / "source-bash" / "logs" / "01-working-directory.log"
    assert f"stdout ---\n{REPO_ROOT / 'tests/fixtures/macos_matrix'}" in log_path.read_text(encoding="utf-8")


@pytest.mark.parametrize("explicit_ref", [False, True], ids=["head", "commit-sha"])
@pytest.mark.parametrize("git_context", ["none", "git-dir", "git-dir-and-work-tree"])
def test_runner_uses_own_checkout_from_another_repository(
    tmp_path: Path, monkeypatch, explicit_ref: bool, git_context: str
) -> None:
    caller_repo = tmp_path / "caller"
    (caller_repo / "docs").mkdir(parents=True)
    subprocess.run(["git", "init", "-q", str(caller_repo)], check=True, capture_output=True)
    for _ in range(2):
        subprocess.run(
            ["git", "-C", str(caller_repo), "-c", "user.name=Matrix Test", "-c", "user.email=matrix@example.com",
             "-c", "commit.gpgsign=false", "commit", "--allow-empty", "-qm", "Caller commit"],
            check=True, capture_output=True,
        )
    expected_commit = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "rev-parse", "HEAD"],
        check=True, capture_output=True, text=True,
    ).stdout.strip()
    base_ref = expected_commit if explicit_ref else "HEAD"
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["preconditions"] = []
    payload["steps"] = [{"id": "working-directory", "command": ["/bin/pwd"], "expected_exit": 0, "cwd": "docs"}]
    scenario_path = tmp_path / "own-checkout.json"
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")
    run_args = [
        "run", "--scenario", str(scenario_path), "--cells", "source-bash",
        "--output-dir", str(tmp_path / "results"),
    ]
    if explicit_ref:
        run_args.extend(["--base-ref", base_ref])
    if git_context != "none":
        monkeypatch.setenv("GIT_DIR", str(caller_repo / ".git"))
    if git_context == "git-dir-and-work-tree":
        monkeypatch.setenv("GIT_WORK_TREE", str(caller_repo))
    result = _run(tmp_path, *run_args, cwd=caller_repo)

    assert result.returncode == 0, result.stderr
    run_dir = next((tmp_path / "results").iterdir())
    cell_result = json.loads((run_dir / "source-bash.json").read_text(encoding="utf-8"))
    schema = json.loads(RESULT_SCHEMA.read_text(encoding="utf-8"))
    jsonschema.Draft202012Validator(schema).validate(cell_result)
    assert cell_result["base"] == {"ref": base_ref, "commit": expected_commit}
    assert str(REPO_ROOT) in cell_result["preconditions"][1]["command"]
    step = cell_result["steps"][0]
    log_text = (run_dir / "source-bash" / step["log_path"]).read_text(encoding="utf-8")
    assert f"--- stdout ---\n{REPO_ROOT / 'docs'}\n" in log_text


@pytest.mark.parametrize("command", ["--help", "run"])
def test_launcher_uses_own_package_from_shadowing_directory(tmp_path: Path, command: str) -> None:
    caller = tmp_path / "caller"
    shadow_package = caller / "base_matrix"
    shadow_package.mkdir(parents=True)
    (shadow_package / "__init__.py").write_text("print('SHADOWED')\n", encoding="utf-8")
    stub_dir = tmp_path / "bin"
    stub_dir.mkdir()
    _write_sudo_stub(stub_dir)
    environment = _environment(stub_dir)
    environment["BASE_MATRIX_PYTHON"] = sys.executable
    args = [str(REPO_ROOT / "bin/base-matrix"), command]
    if command == "run":
        args.extend([
            "--scenario", str(SCENARIO), "--cells", "source-bash",
            "--output-dir", str(tmp_path / "results"),
        ])
    result = subprocess.run(args, cwd=caller, env=environment, check=False, capture_output=True, text=True)

    assert result.returncode == 0, result.stderr
    assert "SHADOWED" not in result.stdout
    if command == "--help":
        assert "usage: base-matrix" in result.stdout
    else:
        expected_commit = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "rev-parse", "HEAD"],
            check=True, capture_output=True, text=True,
        ).stdout.strip()
        run_dir = next((tmp_path / "results").iterdir())
        cell_result = json.loads((run_dir / "source-bash.json").read_text(encoding="utf-8"))
        assert cell_result["status"] == "passed"
        assert cell_result["base"] == {"ref": "HEAD", "commit": expected_commit}
        assert str(REPO_ROOT) in cell_result["preconditions"][1]["command"]


@pytest.mark.parametrize("checkout_kind", ["non-git", "nested", "missing"])
def test_runner_rejects_own_location_outside_checkout_root(
    tmp_path: Path, monkeypatch, capsys, checkout_kind: str
) -> None:
    checkout = tmp_path / "checkout"
    if checkout_kind != "missing":
        checkout.mkdir()
    if checkout_kind == "nested":
        subprocess.run(["git", "init", "-q", str(tmp_path)], check=True, capture_output=True)
    monkeypatch.setattr("base_matrix.runner.RUNNER_CHECKOUT", checkout, raising=False)

    with pytest.raises(MatrixUsageError) as error:
        _repo_root()
    assert str(checkout) in str(error.value)
    output_dir = tmp_path / "results"
    with pytest.raises(SystemExit) as exit_info:
        main(["run", "--scenario", str(SCENARIO), "--output-dir", str(output_dir)])
    assert exit_info.value.code == 2
    assert str(checkout) in capsys.readouterr().err
    assert not output_dir.exists()


def test_runner_rejects_cwd_outside_checkout_before_runas(tmp_path: Path) -> None:
    payload = json.loads(SCENARIO.read_text(encoding="utf-8"))
    payload["steps"][0]["cwd"] = "../"
    scenario_path = tmp_path / "outside-cwd.json"
    scenario_path.write_text(json.dumps(payload), encoding="utf-8")
    output_dir = tmp_path / "results"
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(scenario_path),
        "--cells",
        "source-bash",
        "--output-dir",
        str(output_dir),
    )

    assert result.returncode == 2
    assert "cwd must remain inside the Base checkout" in result.stderr
    assert not output_dir.exists()


def test_runner_blocks_when_passwordless_runas_is_unavailable(tmp_path: Path) -> None:
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(SCENARIO),
        "--cells",
        "source-bash",
        "--output-dir",
        str(tmp_path / "results"),
        mode="blocked",
    )

    assert result.returncode == 1
    assert "source-bash: blocked" in result.stdout
    run_dir = next((tmp_path / "results").iterdir())
    payload = json.loads((run_dir / "source-bash.json").read_text(encoding="utf-8"))
    assert payload["status"] == "blocked"
    assert payload["preconditions"][0]["finding_ids"] == ["matrix.runas.unavailable"]
    assert not payload["steps"]


def test_runner_distinguishes_inaccessible_checkout_from_runas(tmp_path: Path, monkeypatch) -> None:
    stub_dir = tmp_path / "bin"
    stub_dir.mkdir()
    _write_sudo_stub(stub_dir)
    monkeypatch.setenv("PATH", _environment(stub_dir)["PATH"])
    checkout = tmp_path / "inaccessible-checkout"
    checkout.mkdir()
    checkout.chmod(0)
    context = RunContext("HEAD", "a" * 40, "checkout-test", checkout, tmp_path / "results")
    try:
        payload, passed = _run_cell(load_scenario(SCENARIO), "source-bash", context)
    finally:
        checkout.chmod(0o700)

    assert not passed
    assert payload["status"] == "blocked"
    assert payload["preconditions"][0]["status"] == "passed"
    checkout_result = payload["preconditions"][1]
    assert checkout_result["status"] == "blocked"
    assert checkout_result["finding_ids"] == ["matrix.checkout.inaccessible"]
    assert str(checkout) in checkout_result["error"]
    assert not payload["steps"]
    schema = json.loads(RESULT_SCHEMA.read_text(encoding="utf-8"))
    jsonschema.Draft202012Validator(schema).validate(payload)


def test_runner_redacts_step_output_in_persistent_log(tmp_path: Path) -> None:
    scenario = tmp_path / "secret.json"
    scenario.write_text(
        json.dumps(
            {
                "schema_version": 1,
                "name": "redaction",
                "version": "1",
                "preconditions": [],
                "steps": [
                    {
                        "id": "secret-output",
                        "command": ["/usr/bin/printf", "TOKEN=ghp_matrix_secret\\n"],
                        "expected_exit": 0,
                    }
                ],
            }
        ),
        encoding="utf-8",
    )
    result = _run(
        tmp_path,
        "run",
        "--scenario",
        str(scenario),
        "--cells",
        "source-bash",
        "--output-dir",
        str(tmp_path / "results"),
    )

    assert result.returncode == 0, result.stderr
    run_dir = next((tmp_path / "results").iterdir())
    log_path = run_dir / "source-bash" / "logs" / "01-secret-output.log"
    log_text = log_path.read_text(encoding="utf-8")
    assert "ghp_matrix_secret" not in log_text
    assert "TOKEN=[REDACTED]" in log_text


def test_runner_records_os_error_as_failed_step(tmp_path: Path, monkeypatch) -> None:
    def raise_os_error(*_args, **_kwargs):
        raise OSError("runner unavailable")

    monkeypatch.setattr("base_matrix.runner.subprocess.Popen", raise_os_error)
    step = Step("missing-runner", ("/bin/true",), 0, (), (), (), (), (), 1.0, None)

    execution = StepExecution("base-source-bash", REPO_ROOT, tmp_path)
    result, passed = _run_step(step, execution, "logs/01-step.log")

    assert not passed
    assert result["status"] == "failed"
    assert result["error"] == "runner unavailable"
    assert (tmp_path / "logs/01-step.log").exists()


def test_runner_timeout_terminates_matrix_child(tmp_path: Path, monkeypatch) -> None:
    stub_dir = tmp_path / "bin"
    stub_dir.mkdir()
    _write_sudo_stub(stub_dir)
    monkeypatch.setenv("PATH", _environment(stub_dir)["PATH"])
    pid_file = tmp_path / "child.pid"
    monkeypatch.setenv("BASE_MATRIX_STUB_PID_FILE", str(pid_file))
    step = Step("hang", ("/bin/sleep", "30"), 0, (), (), (), (), (), 1.0, None)

    try:
        result, passed = _run_step(
            step, StepExecution("base-source-bash", REPO_ROOT, tmp_path), "logs/01-hang.log"
        )
        assert not passed
        assert result["finding_ids"] == ["matrix.hang.timeout"]
        child_pid = int(pid_file.read_text(encoding="utf-8"))
        assert not _pid_exists(child_pid), f"matrix child {child_pid} survived the timeout"
    finally:
        if pid_file.exists():
            child_pid = int(pid_file.read_text(encoding="utf-8"))
            try:
                os.killpg(child_pid, signal.SIGKILL)
            except ProcessLookupError:
                pass


def _pid_exists(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def test_runner_logs_redacted_partial_output_on_timeout(tmp_path: Path, monkeypatch) -> None:
    stub_dir = tmp_path / "bin"
    stub_dir.mkdir()
    _write_sudo_stub(stub_dir)
    monkeypatch.setenv("PATH", _environment(stub_dir)["PATH"])
    step = Step(
        "partial-output",
        (sys.executable, "-c", "import sys,time; print('TOKEN=stdout_secret', flush=True); "
         "print('PASSWORD=stderr_secret', file=sys.stderr, flush=True); time.sleep(30)"),
        0, (), (), (), (), (), 1.0, None,
    )
    result, passed = _run_step(step, StepExecution("base-source-bash", REPO_ROOT, tmp_path), "logs/timeout.log")

    assert not passed
    assert result["finding_ids"] == ["matrix.partial-output.timeout"]
    log_text = (tmp_path / "logs/timeout.log").read_text(encoding="utf-8")
    assert "--- stdout ---\nTOKEN=[REDACTED]" in log_text
    assert "--- stderr ---\nPASSWORD=[REDACTED]" in log_text
    assert "stdout_secret" not in log_text
    assert "stderr_secret" not in log_text


@pytest.mark.parametrize("pipes_stay_open", [False, True])
def test_runner_reports_sigkill_fallback_and_retains_partial_output(
    tmp_path: Path, monkeypatch, pipes_stay_open: bool
) -> None:
    process = MagicMock()
    process.__enter__.return_value = process
    process.returncode = -9
    process.communicate.side_effect = [
        subprocess.TimeoutExpired("sudo", 1),
        subprocess.TimeoutExpired("sudo", TIMEOUT_TERMINATE_GRACE_SECONDS),
        subprocess.TimeoutExpired(
            "sudo", TIMEOUT_TERMINATE_GRACE_SECONDS, output=b"TOKEN=partial_secret\n", stderr=b"partial stderr\n"
        ) if pipes_stay_open else ("TOKEN=partial_secret\n", "partial stderr\n"),
    ]
    monkeypatch.setattr("base_matrix.runner.subprocess.Popen", lambda *_args, **_kwargs: process)
    step = Step("hang", ("/bin/sleep", "30"), 0, (), (), (), (), (), 1.0, None)
    result, passed = _run_step(step, StepExecution("base-source-bash", REPO_ROOT, tmp_path), "logs/timeout.log")

    assert not passed
    assert result["finding_ids"] == ["matrix.hang.timeout"]
    assert "SIGKILL fallback was needed" in result["error"]
    assert "processes may still be running in the matrix account" in result["error"]
    process.terminate.assert_called_once()
    process.kill.assert_called_once()
    assert process.communicate.call_count == 3
    log_text = (tmp_path / "logs/timeout.log").read_text(encoding="utf-8")
    assert "--- stdout ---\nTOKEN=[REDACTED]" in log_text
    assert "--- stderr ---\npartial stderr" in log_text
    assert "partial_secret" not in log_text


@pytest.mark.parametrize(
    "partial_streams,expected_streams",
    [
        ((b"ok\xff\ncaf\xc3\xa9\n", b"ok\xff\ncaf\xc3\xa9\n"), ("ok\\xff\ncafé\n", "ok\\xff\ncafé\n")),
        ((b"ok\xff\n", None), ("ok\\xff\n", "")),
        ((None, b"ok\xff\n"), ("", "ok\\xff\n")),
        ((None, None), ("", "")),
        (("café\n", "café\n"), ("café\n", "café\n")),
    ],
    ids=["both-streams", "no-stderr", "no-stdout", "no-output", "text-output"],
)
def test_runner_escapes_non_utf8_partial_output_after_sigkill(
    tmp_path: Path, monkeypatch, partial_streams, expected_streams
) -> None:
    process = MagicMock()
    process.__enter__.return_value = process
    process.returncode = -9
    process.communicate.side_effect = [
        subprocess.TimeoutExpired("sudo", 1),
        subprocess.TimeoutExpired("sudo", TIMEOUT_TERMINATE_GRACE_SECONDS),
        subprocess.TimeoutExpired(
            "sudo", TIMEOUT_TERMINATE_GRACE_SECONDS, output=partial_streams[0], stderr=partial_streams[1]
        ),
    ]
    monkeypatch.setattr("base_matrix.runner.subprocess.Popen", lambda *_args, **_kwargs: process)
    step = Step("hang", ("/bin/sleep", "30"), 0, (), (), (), (), (), 1.0, None)
    result, passed = _run_step(step, StepExecution("base-source-bash", REPO_ROOT, tmp_path), "logs/timeout.log")

    assert not passed
    assert result["finding_ids"] == ["matrix.hang.timeout"]
    assert result["actual_exit"] is None
    assert result["error"] == (
        "step timed out after 1 seconds; SIGKILL fallback was needed; "
        "processes may still be running in the matrix account"
    )
    process.terminate.assert_called_once()
    process.kill.assert_called_once()
    assert process.communicate.call_count == 3
    log_text = (tmp_path / "logs/timeout.log").read_text(encoding="utf-8")
    expected_stdout, expected_stderr = expected_streams
    assert f"--- stdout ---\n{expected_stdout}\n--- stderr ---\n{expected_stderr}\n" in log_text
    assert "�" not in log_text


def test_runner_normalizes_signal_exit_code_to_valid_shell_status(tmp_path: Path, monkeypatch) -> None:
    def return_signal(command, **_kwargs):
        process = MagicMock(args=command, returncode=-9)
        process.__enter__.return_value = process
        process.communicate.return_value = ("", "")
        return process

    monkeypatch.setattr("base_matrix.runner.subprocess.Popen", return_signal)
    step = Step("signal-killed", ("/bin/true",), 0, (), (), (), (), (), 1.0, None)

    execution = StepExecution("base-source-bash", REPO_ROOT, tmp_path)
    result, passed = _run_step(step, execution, "logs/01-step.log")

    assert not passed
    assert result["actual_exit"] == 137
    assert result["error"] == "process terminated by signal 9"
    schema = json.loads(RESULT_SCHEMA.read_text(encoding="utf-8"))
    jsonschema.Draft202012Validator(schema["$defs"]["step_result"]).validate(result)

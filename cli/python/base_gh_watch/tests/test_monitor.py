from __future__ import annotations

from dataclasses import replace
import json
import subprocess

import pytest

from base_gh_watch.monitor import monitor
from .test_state import FakeClock, TARGET

RUN = {"id": 1, "repository": {"full_name": TARGET.repo}, "head_sha": TARGET.sha, "workflow_id": 2,
       "event": "push", "head_branch": "main", "run_attempt": 1, "status": "completed", "conclusion": "success"}
JOB = {"id": 3, "run_id": 1, "head_sha": TARGET.sha, "run_attempt": 1, "status": "completed",
       "name": "Ubuntu", "conclusion": "success"}
QUEUED = {**RUN, "status": "queued", "conclusion": None}
FAILED = {**RUN, "conclusion": "failure"}
CANCELLED = {**JOB, "name": "macOS smoke tests", "conclusion": "cancelled", "runner_id": 0,
             "runner_name": "", "steps": [], "check_run_url": "https://api.github.com/repos/owner/repo/check-runs/3"}
NOTES = [{"annotation_level": "failure",
          "message": "The job was not acquired by Runner of type hosted even after multiple attempts"}]
AUTHORIZED = replace(TARGET, authorized_job=3)


def jobs(*items):
    return {"jobs": items, "total_count": len(items)}


class Fixture:
    def __init__(self, root):
        self.root = root
        self.clock = FakeClock()
        self.replies = []
        self.calls = []
        self.deadline = 10060
        self.writes = 0
        self.models = 0

    def invoke(self, args, *, timeout, **_kwargs):
        if args[0] in ("codex", "claude"):
            self.models += 1
        assert args[:2] == ["gh", "api"]
        assert 0 < timeout <= self.deadline - self.clock.now
        self.calls.append(args[-1])
        if "POST" in args:
            assert args[-1] == "repos/owner/repo/actions/jobs/3/rerun"
            self.writes += 1
        reply = self.replies.pop(0)
        if reply == "timeout":
            raise subprocess.TimeoutExpired(args, timeout)
        if reply == "throttle":
            return subprocess.CompletedProcess(args, 1, "HTTP/2.0 429 Limited\nRetry-After: 50\n\n{}")
        code = 201 if "POST" in args else 200
        return subprocess.CompletedProcess(args, 0, f"HTTP/2.0 {code} OK\n\n{json.dumps(reply)}")

    def run(self, *replies, target=TARGET, seconds=60):
        self.replies = list(replies)
        code, report = monitor(target, self.root, seconds, self.clock)
        assert not self.replies and self.models == 0
        return code, json.loads(report)


@pytest.fixture(name="ci")
def ci_fixture(tmp_path, monkeypatch):
    fixture = Fixture(tmp_path)
    monkeypatch.setattr(subprocess, "run", fixture.invoke)
    return fixture


def test_queue_then_success(ci):
    code, report = ci.run(QUEUED, QUEUED, RUN, jobs(JOB), RUN)
    assert code == 0 and report["elapsed_seconds"] == 45
    assert ci.clock.waits == [15, 30] and ci.writes == 0


def test_deadline_and_backoff(ci):
    code, report = ci.run("throttle", QUEUED)
    assert code and ci.clock.waits == [50, 10] and "deadline" in report["reason"]
    assert ci.run(target=replace(TARGET, resume=True))[0] == 1


def test_capped_polls(ci):
    ci.deadline = ci.clock.now + 360
    code, report = ci.run(*([QUEUED] * 6), seconds=360)
    assert code and ci.clock.waits == [15, 30, 60, 120, 120, 15]
    assert report["status"] == "queued" and ci.writes == 0


@pytest.mark.parametrize("run", [{"bad": True}, "timeout", {**RUN, "head_sha": "wrong"},
                                 {**RUN, "status": "unknown"}, {**RUN, "id": 2}])
def test_unknown(ci, run):
    assert ci.run(run, target=AUTHORIZED)[0] == 1 and ci.writes == 0


@pytest.mark.parametrize("status", ["failure", "timed_out", "cancelled"])
def test_terminal(ci, status):
    code, report = ci.run({**RUN, "conclusion": status}, jobs({**JOB, "conclusion": status}))
    assert code and report["status"] == status and ci.writes == 0


def test_scope(ci):
    assert ci.run(RUN, jobs(JOB), target=replace(TARGET, job="other"))[0]
    assert ci.run(RUN, jobs({**JOB, "id": 5}))[1]["reason"] == "conflicting job history"
    assert ci.run(RUN, jobs({**JOB, "conclusion": "skipped"}), target=replace(TARGET, job="Ubuntu"))[0]


def test_denied(ci):
    for target in [TARGET, replace(AUTHORIZED, retries=0), replace(AUTHORIZED, authorized_job=4)]:
        assert ci.run(FAILED, jobs(CANCELLED), target=target)[0]
    assert ci.run(FAILED, jobs({**CANCELLED, "conclusion": "failure"}), target=AUTHORIZED)[0]
    assert ci.run(FAILED, jobs(CANCELLED), [], target=AUTHORIZED)[0]
    assert ci.writes == 0


RETRY = (FAILED, jobs(CANCELLED), NOTES, {"total_count": 1, "workflow_runs": [FAILED]}, FAILED)


def test_transient(ci):
    code, report = ci.run(*RETRY, {}, {**RUN, "run_attempt": 2},
                          jobs({**JOB, "id": 5, "run_attempt": 2}), {**RUN, "run_attempt": 2}, target=AUTHORIZED)
    assert code == 0 and report["attempt"] == 2 and ci.writes == 1


def test_external_retry(ci):
    assert ci.run(FAILED, jobs(CANCELLED), NOTES, {"total_count": 2}, target=AUTHORIZED)[0]
    assert ci.run({**FAILED, "run_attempt": 2}, jobs({**CANCELLED, "run_attempt": 2}), target=AUTHORIZED)[0]
    assert ci.writes == 0


def test_interrupted_post(ci):
    code, report = ci.run(*RETRY, "timeout", target=AUTHORIZED)
    assert code and report["reason"] == "unknown dispatch outcome"
    assert ci.run(FAILED, jobs(CANCELLED), target=AUTHORIZED)[0] and ci.writes == 1


@pytest.mark.parametrize(("flags", "seconds"), [
    ([], 2700), (["--release"], 5400), (["--timeout", "2", "--retries", "0"], 120),
])
def test_cli_limits(tmp_path, monkeypatch, flags, seconds):
    from base_cli.testing import invoke
    from base_gh_watch import __main__ as cli

    calls = []
    def capture(target, root, duration):
        calls.append((target, root, duration))
        return 0, "{}"

    monkeypatch.setattr(cli, "monitor", capture)
    args = ["--repo", "owner/repo", "--run", "1", "--sha", TARGET.sha, *flags]
    result = invoke(cli.app, args, home=tmp_path)
    assert result.exit_code == 0, result.output
    assert len(calls) == 1 and calls[0][2] == seconds
    assert calls[0][0].retries == (0 if "--retries" in flags else 1)
    assert calls[0][0].authorized_job is None


@pytest.mark.parametrize("flags", [
    ["--timeout", "46"], ["--timeout", "0"], ["--retries", "2"], ["--release", "--timeout", "91"],
])
def test_cli_rejects_invalid_limits_before_monitoring(tmp_path, monkeypatch, flags):
    from base_cli.testing import invoke
    from base_gh_watch import __main__ as cli

    def unexpected_monitor(*_args):
        pytest.fail("Invalid limits reached the monitor")

    monkeypatch.setattr(cli, "monitor", unexpected_monitor)
    args = ["--repo", "owner/repo", "--run", "1", "--sha", TARGET.sha, *flags]
    result = invoke(cli.app, args, home=tmp_path)
    assert result.exit_code == 2, result.output
    assert "Invalid repository" in result.output


def test_success_invalidated_during_job_read(ci):
    assert ci.run(RUN, jobs(JOB), {**QUEUED, "run_attempt": 2})[0]


def test_external_retry_during_preflight(ci):
    assert ci.run(*RETRY[:-1], {**QUEUED, "run_attempt": 2}, target=AUTHORIZED)[0]
    assert ci.writes == 0


def test_repeated_failure_after_dispatch(ci):
    code, report = ci.run(*RETRY, {}, {**FAILED, "run_attempt": 2},
                          jobs({**CANCELLED, "id": 8, "run_attempt": 2}), target=AUTHORIZED)
    assert code and report["reason"] == "retry budget consumed" and ci.writes == 1


def test_uncertain_evidence(ci):
    assert ci.run(RUN, {"jobs": [], "total_count": 2})[0]
    assert ci.run(RUN, jobs({**JOB, "run_id": 42}))[0]
    assert ci.run(FAILED, jobs({**CANCELLED, "runner_id": 1}), target=AUTHORIZED)[0]
    assert ci.run(FAILED, jobs({**CANCELLED, "steps": ["started"]}), target=AUTHORIZED)[0]
    assert ci.writes == 0


def test_deadline_after_verification_preserves_success(ci, monkeypatch):
    from base_gh_watch import monitor as watcher

    inspect = watcher.inspect_run

    def finish_at_deadline(api, run, report):
        verified = inspect(api, run, report)
        if verified:
            # Simulate a scheduling delay after the final in-budget read and verification.
            ci.clock.sleep(1)
        return verified

    monkeypatch.setattr(watcher, "inspect_run", finish_at_deadline)
    code, report = ci.run(RUN, jobs(JOB), RUN, seconds=1)
    assert code == 0 and report["reason"] == "verified success"

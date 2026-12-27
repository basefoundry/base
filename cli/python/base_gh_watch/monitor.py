"""One deterministic observation loop; no agent or retry loop around gh."""

from __future__ import annotations

import json

from .github import Backoff, GitHub
from .state import Clock, Stop, journal

WAITING = {"queued", "in_progress", "waiting", "pending", "requested"}
TERMINAL = {"success", "failure", "cancelled", "timed_out", "skipped", "neutral", "stale",
            "action_required", "startup_failure"}


def outcome(item):
    if item["status"] in WAITING and item["conclusion"] is None:
        return item["status"]
    if item["status"] == "completed" and item["conclusion"] in TERMINAL:
        return item["conclusion"]
    raise Stop("ambiguous check state")


def selected_job(items, name):
    matches = [job for job in items if job["name"] == name]
    if len(matches) != 1:
        raise Stop("missing or ambiguous job")
    return matches[0]


def retry_candidate(items, target):
    failed = [job for job in items if outcome(job) not in ("success", "skipped")]
    if len(failed) != 1:
        raise Stop("multiple or ambiguous failures")
    job = failed[0]
    if (job["id"] != target.authorized_job or (target.job and target.job != job["name"])
            or outcome(job) != "cancelled"):
        raise Stop("no authorized runner acquisition failure")
    if job["runner_id"] != 0 or job["runner_id"] is False or job["steps"] != [] or job["runner_name"] != "":
        raise Stop("no authorized runner acquisition failure")
    return job


def inspect_run(api, run, report):
    target = api.target
    attempt = run["run_attempt"]
    status = outcome(run)
    report.update(workflow=run["workflow_id"], attempt=attempt, status=status)
    if status in WAITING:
        return False
    jobs = api.jobs(attempt)
    report["jobs_url"] = f"{target.link}/attempts/{attempt}"
    job = selected_job(jobs, target.job) if target.job else None
    if job:
        report.update(job_id=job["id"], job_status=outcome(job))
    if status == "success":
        if job and outcome(job) != "success":
            raise Stop("selected job did not succeed")
        if any(outcome(item) not in ("success", "skipped") for item in jobs):
            raise Stop("inconsistent job evidence")
        if not any(outcome(item) == "success" for item in jobs):
            raise Stop("no successful job")
        current = api.run()
        if current["run_attempt"] != attempt or outcome(current) != status:
            raise Stop("workflow changed before success")
        return True
    if not target.authorized_job or not target.retries or status not in ("cancelled", "failure"):
        raise Stop(f"workflow {status}")
    if attempt != 1 or api.history.entry["reserved"] is not None:
        raise Stop("retry budget consumed")
    failed = retry_candidate(jobs, target)
    report.update(job_id=failed["id"], job_status=outcome(failed))
    api.confirm_failure(failed)
    api.confirm_history()
    current = api.run()
    if current["run_attempt"] != attempt or outcome(current) != status:
        raise Stop("workflow changed before dispatch")
    api.retry(failed["id"])
    return False


def poll(api, report):
    history = api.history
    delay = 15
    while True:
        left = history.remaining()
        until = history.entry["retry_after"] - history.clock.wall()
        if until > 0:
            history.clock.sleep(min(left, until))
            continue
        try:
            if inspect_run(api, api.run(), report):
                history.remaining()
                return
        except Backoff as exc:
            delay = max(delay, exc.args[0])
        history.entry["retry_after"] = history.clock.wall() + min(delay, history.remaining())
        history.save()
        delay = min(120, delay * 2)


def monitor(target, root, seconds, clock=Clock):
    report = {"run": target.link, "revision": target.sha, "job": target.job, "attempt": None,
              "status": "unverified", "elapsed_seconds": 0, "next": "Inspect run and history before proceeding"}
    try:
        with journal(root, target, seconds, clock) as history:
            try:
                poll(GitHub(history), report)
            finally:
                report.update(elapsed_seconds=int(history.elapsed()), reserved_job=history.entry["reserved"])
    except Stop as exc:
        report["reason"] = str(exc)
    except (ValueError, TypeError, KeyError, IndexError, AttributeError, OSError, OverflowError):
        report["reason"] = "unverified evidence or local state"
    else:
        report.update(reason="verified success", next="Check remaining gates")
        return 0, json.dumps(report)
    return 1, json.dumps(report)

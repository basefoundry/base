"""Read Actions evidence using existing gh authentication. Never replay a POST."""

from __future__ import annotations

import json
import math
import subprocess
from email.parser import Parser

from .state import Stop


class Backoff(Exception):
    """Server-specified minimum time until the next read."""


def positive(value):
    if not isinstance(value, int) or isinstance(value, bool) or value <= 0:
        raise Stop("unverified identifier")
    return value


class GitHub:
    def __init__(self, history):
        self.history = history
        self.target = history.target
        self.run_path = f"actions/runs/{self.target.run}"

    def request(self, route, *, write=False):
        command = ["gh", "api", "--hostname", "github.com", "--include",
                   "--method", "POST" if write else "GET", f"repos/{self.target.repo}/{route}"]
        try:
            result = subprocess.run(command, capture_output=True, text=True, check=False,
                                    timeout=self.history.remaining())
            head, separator, body = result.stdout.partition("\n\n")
            status, _, lines = head.partition("\n")
            code = status.split()[1] if status.startswith("HTTP/") and separator else ""
            if write:
                if result.returncode or code != "201":
                    raise Stop("unknown dispatch outcome")
                return None
            if code in ("403", "429", "503"):
                headers = Parser().parsestr(lines)
                delay = int(headers.get("Retry-After", "0"))
                if headers.get("X-RateLimit-Remaining") == "0":
                    reset = int(headers.get("X-RateLimit-Reset", "0"))
                    delay = max(delay, math.ceil(reset - self.history.clock.wall()))
                if delay > 0:
                    raise Backoff(delay)
            if result.returncode or code != "200":
                raise Stop("GitHub read unavailable")
            self.history.remaining()
            return json.loads(body)
        except (OSError, subprocess.TimeoutExpired, ValueError, IndexError) as exc:
            raise Stop("unknown dispatch outcome" if write else "unverified GitHub read") from exc

    def run(self):
        data = self.request(self.run_path)
        if (positive(data["id"]) != self.target.run or data["head_sha"] != self.target.sha
                or data["repository"]["full_name"].lower() != self.target.repo.lower()):
            raise Stop("stale repository, revision or run")
        scope = [positive(data["workflow_id"]), data["event"], data["head_branch"]]
        if not all(isinstance(value, str) and value for value in scope[1:]):
            raise Stop("unverified event or ref")
        self.history.observe(scope, positive(data["run_attempt"]))
        return data

    def jobs(self, attempt):
        items = []
        while True:
            page = len(items) // 100 + 1
            data = self.request(f"{self.run_path}/attempts/{attempt}/jobs?per_page=100&page={page}")
            total = positive(data["total_count"])
            batch = data["jobs"]
            if len(batch) != min(100, total - len(items)):
                raise Stop("incomplete job history")
            for job in batch:
                positive(job["id"])
                if (positive(job["run_id"]) != self.target.run or positive(job["run_attempt"]) != attempt
                        or job["head_sha"] != self.target.sha or not job["name"]):
                    raise Stop("stale job identity")
            items.extend(batch)
            if len(items) == total:
                break
        if len({item["id"] for item in items}) != total:
            raise Stop("duplicate job identity")
        identities = {str(job["id"]): job["name"] for job in items}
        recorded = self.history.entry["jobs"].setdefault(str(attempt), identities)
        if recorded != identities:
            raise Stop("conflicting job history")
        self.history.save()
        return items

    def confirm_failure(self, job):
        """Require GitHub's runner acquisition diagnostic, not a cancellation alone."""
        check = job["check_run_url"].rsplit("/", 1)[-1]
        if not check.isascii() or not check.isdecimal():
            raise Stop("unverified check")
        if job["check_run_url"].lower() != (
                f"https://api.github.com/repos/{self.target.repo}/check-runs/{check}".lower()):
            raise Stop("foreign check")
        notes = self.request(f"check-runs/{check}/annotations?per_page=100")
        failures = [note["message"] for note in notes if note["annotation_level"] == "failure"]
        expected = "The job was not acquired by Runner of type hosted even after multiple attempts"
        if len(notes) >= 100 or failures != [expected]:
            raise Stop("unconfirmed infrastructure failure")

    def confirm_history(self):
        workflow = self.history.entry["scope"][0]
        runs = self.request(f"actions/workflows/{workflow}/runs?head_sha={self.target.sha}&per_page=100")
        # Ambiguous sibling runs are never authority to dispatch.
        if positive(runs["total_count"]) != 1 or len(runs["workflow_runs"]) != 1:
            raise Stop("incomplete or competing workflow history")
        previous = runs["workflow_runs"][0]
        if positive(previous["id"]) != self.target.run or positive(previous["run_attempt"]) != 1:
            raise Stop("prior or external retry")

    def retry(self, job_id):
        self.history.reserve(job_id)
        self.request(f"actions/jobs/{job_id}/rerun", write=True)

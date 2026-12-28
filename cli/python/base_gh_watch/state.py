"""One local owner per repository/revision. Keep the journal across process restarts."""

from __future__ import annotations

import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import tempfile
import time
from contextlib import contextmanager
from dataclasses import dataclass


class Stop(Exception):
    """Stop monitoring without cancelling or approving the workflow."""


@dataclass(frozen=True)
class Target:
    repo: str
    run: int
    sha: str
    job: str | None = None
    authorized_job: int | None = None
    retries: int = 1
    resume: bool = False

    @property
    def link(self):
        return f"https://github.com/{self.repo}/actions/runs/{self.run}"


class Clock:
    wall = staticmethod(time.time)
    monotonic = staticmethod(time.monotonic)
    sleep = staticmethod(time.sleep)


class Journal:
    def __init__(self, path, target, seconds, clock):
        self.path = path
        self.target = target
        self.clock = clock
        self.origin = clock.monotonic()
        self.now = clock.wall()
        self.data = self._load()
        self.run_key = str(target.run)
        self.runs = self.data["runs"]
        if target.resume and self.run_key not in self.runs:
            raise Stop("missing history on resume")
        self.entry = self.runs.setdefault(self.run_key, {
            "start": self.now, "end": self.now + seconds, "scope": None, "attempt": 0,
            "jobs": {}, "reserved": None, "retry_after": 0,
        })
        self.entry["end"] = min(self.entry["end"], self.entry["start"] + seconds)
        self.save()

    def _load(self):
        if not self.path.exists():
            return {"version": 1, "runs": {}, "last": self.now}
        data = json.loads(self.path.read_text(encoding="utf-8"))
        if data["version"] != 1 or not data["runs"] or not math.isfinite(data["last"]):
            raise Stop("unverified history")
        if data["last"] > self.now:
            raise Stop("clock rollback")
        for entry in data["runs"].values():
            if not (0 < entry["start"] <= data["last"] and 0 < entry["end"] - entry["start"] <= 5400
                    and isinstance(entry["jobs"], dict) and isinstance(entry["attempt"], int)
                    and entry["attempt"] >= 0 and math.isfinite(entry["retry_after"])
                    and (entry["reserved"] is None or isinstance(entry["reserved"], int))
                    and (entry["scope"] is None or isinstance(entry["scope"], list))):
                raise Stop("unverified history")
        return data

    def save(self):
        now = self.clock.wall()
        if now < self.data["last"]:
            raise Stop("clock rollback")
        self.data["last"] = now
        with tempfile.NamedTemporaryFile(dir=self.path.parent, delete=False, mode="w") as out:
            json.dump(self.data, out, allow_nan=False)
            out.flush()
            os.fsync(out.fileno())
        os.replace(out.name, self.path)
        directory = os.open(self.path.parent, os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)

    def observe(self, scope, attempt):
        entry = self.entry
        if entry["scope"] not in (None, scope) or attempt < entry["attempt"]:
            raise Stop("stale run identity or attempt")
        entry.update(scope=scope, attempt=attempt)
        # Share the strictest window across jobs and replacement runs for this workflow.
        for other in self.runs.values():
            if other["scope"] == scope:
                entry["start"] = min(entry["start"], other["start"])
                entry["end"] = min(entry["end"], other["end"])
                entry["retry_after"] = max(entry["retry_after"], other["retry_after"])
        self.save()
        self.remaining()

    def elapsed(self):
        return self.now - self.entry["start"] + self.clock.monotonic() - self.origin

    def remaining(self):
        now = self.clock.wall()
        if now < self.data["last"]:
            raise Stop("clock rollback")
        left = self.entry["end"] - max(now, self.entry["start"] + self.elapsed())
        if left <= 0:
            raise Stop("monitor deadline exhausted")
        return left

    def reserve(self, job_id):
        if any(item["scope"] in (None, self.entry["scope"]) and
               (item is not self.entry or item["attempt"] != 1 or item["reserved"] is not None)
               for item in self.runs.values()):
            raise Stop("prior attempt or uncertain retry ownership")
        self.remaining()
        self.entry["reserved"] = job_id
        self.save()


@contextmanager
def journal(root: Path, target: Target, seconds: int, clock=Clock):
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    key = hashlib.sha256(f"{target.repo.lower()}:{target.sha}".encode()).hexdigest()
    with (root / f"{key}.lock").open("a", encoding="utf-8") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise Stop("another watcher owns this revision") from exc
        yield Journal(root / f"{key}.json", target, seconds, clock)

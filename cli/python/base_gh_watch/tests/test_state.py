from __future__ import annotations

from dataclasses import replace

import pytest

from base_gh_watch.state import Stop, Target, journal

TARGET = Target("owner/repo", 1, "a" * 40)
SCOPE = [2, "push", "main"]


class FakeClock:
    def __init__(self):
        self.now = 10000
        self.waits = []

    def wall(self):
        return self.now

    monotonic = wall

    def sleep(self, delay):
        self.now += delay
        self.waits.append(delay)


def test_lock_and_interrupted_dispatch(tmp_path):
    clock = FakeClock()
    with journal(tmp_path, TARGET, 60, clock) as state:
        state.observe(SCOPE, 1)
        with pytest.raises(Stop, match="another watcher"):
            with journal(tmp_path, TARGET, 60, clock):
                pytest.fail("second watcher entered")
        state.reserve(42)
    clock.sleep(20)
    for run in (1, 2):
        with journal(tmp_path, replace(TARGET, run=run), 5400, clock) as state:
            state.observe(SCOPE, 1)
            assert state.remaining() == 40
            with pytest.raises(Stop, match="prior attempt"):
                state.reserve(42)


def test_untrusted_history(tmp_path):
    clock = FakeClock()
    with pytest.raises(Stop, match="missing history"):
        with journal(tmp_path, replace(TARGET, resume=True), 60, clock):
            pytest.fail()
    with journal(tmp_path, TARGET, 60, clock) as state:
        state.observe(SCOPE, 1)
    clock.now -= 1
    with pytest.raises(Stop, match="clock rollback"):
        with journal(tmp_path, TARGET, 60, clock):
            pytest.fail()
    state.path.write_text("broken", encoding="utf-8")
    with pytest.raises(ValueError):
        with journal(tmp_path, TARGET, 60, clock):
            pytest.fail()

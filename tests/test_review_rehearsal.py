"""Contract and effect boundaries for the offline simulation."""
import builtins
import json
import os
import socket
import subprocess
from pathlib import Path

import pytest

from tests import review_rehearsal as sim


@pytest.mark.parametrize("case,calls,reason", [
    ("issue-success", 2, "complete"),
    ("pr-success", 2, "complete"),
    ("routine", 0, "self-check"),
    ("universal", 2, "complete"),
    ("unsafe-pr", 0, "ineligible"),
], ids=["issue-success", "pr-success", "routine", "universal", "unsafe-pr"])
def test_scenario(case, calls, reason):
    result = sim.run(case)
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == calls
    assert result["real_calls"] == result["cost"] == 0
    assert set(result) == {"fixture", "events", "elapsed", "fake_calls", "real_calls",
                           "cost", "disposition"}
    assert result["fixture"] == case
    if calls:
        assert result["events"] == [
            (1, "simulation-reviewer", "F1", "found"),
            (2, "simulation-author", "F1", "answered"),
            (2, "simulation-reviewer", "F1", "verified"),
        ]


def test_effect_boundary(monkeypatch):
    def forbidden(*_args, **_kwargs):
        pytest.fail("unexpected effect during simulation")

    with monkeypatch.context() as patch:
        for obj, method in ((builtins, "open"), (Path, "open"), (os, "open"),
                            (os, "system"), (socket, "socket"), (subprocess, "Popen"),
                            (type(os.environ), "__getitem__"), (os, "getcwd")):
            patch.setattr(obj, method, forbidden)
        results = [sim.run(case) for case in ("issue-success", "pr-success", "routine",
                                              "universal", "unsafe-pr")]
    assert [r["fake_calls"] for r in results] == [2, 2, 0, 2, 0]


@pytest.mark.parametrize("case", ["../sentinel", "", None, {"path": "sentinel"}])
def test_no_arbitrary_input(case):
    result = sim.run(case)
    assert result["disposition"] == "simulation-unknown"
    assert result["fake_calls"] == 0
    assert "sentinel" not in repr(result)


def test_no_dispatch_at_deadline():
    ticks = iter([0, 30])
    result = sim.run("issue-success", clock=lambda: next(ticks, 30))
    assert result["disposition"] == "simulation-deadline"
    assert not result["fake_calls"]


@pytest.mark.parametrize("bad", [b"\xff", b'{"a":1,"a":2}', b"[", b'{"sentinel":0}'])
def test_bad_reply_stops_immediately(bad, monkeypatch):
    monkeypatch.setattr(sim, "fake", lambda *_: bad)
    result = sim.run("pr-success")
    assert result["disposition"] == "simulation-malformed"
    assert result["fake_calls"] == 1
    assert "sentinel" not in repr(result)


@pytest.fixture(name="data")
def fixture_data(monkeypatch):
    # Mutations exercise the in-memory boundary, never change the trusted files.
    copy = json.loads(json.dumps(sim.SCENARIOS))
    monkeypatch.setattr(sim, "SCENARIOS", copy)
    return copy


@pytest.mark.parametrize("field", ["repo", "issue", "type", "fingerprint", "base",
                                   "rules", "revision", "owner", "pr", "slice", "head"])
@pytest.mark.parametrize("during", [False, True])
def test_evidence_drift(data, field, during, monkeypatch):
    pin = data["snapshots"]["pr"]
    original = sim.fake

    def drift(*args):
        reply = original(*args)
        pin[field] = "sentinel"
        return reply

    if during:
        monkeypatch.setattr(sim, "fake", drift)
    else:
        del pin[field]
    result = sim.run("pr-success")
    assert result["disposition"] == "simulation-stale"
    assert result["fake_calls"] == int(during)
    assert "sentinel" not in repr(result)


@pytest.mark.parametrize("field,value,reason,count", [
    ("route", "routine", "route", 0),
    ("before", "issue", "stale", 0),
    ("prior", "issue", "stale", 0),
    ("after", "issue", "stale", 1),
    ("checkout", "unchecked", "ineligible", 0),
    ("readiness", "blocked", "ineligible", 0),
    ("endpoint", "sentinel", "malformed", 0),
])
def test_reject_unsafe_facts(data, field, value, reason, count):
    data["cases"]["pr-success"][field] = value
    result = sim.run("pr-success")
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == count


@pytest.mark.parametrize("field,value,reason", [
    ("role", "simulation-author", "identity"),
    ("pin", {}, "stale"),
    ("round", True, "stale"),
    ("route", "routine", "stale"),
    ("findings", ["F1", "F1"], "duplicate"),
    ("findings", ["sentinel"], "malformed"),
    ("findings", {}, "malformed"),
    ("verified", ["F1"], "unverified"),
    ("disposition", "complete", "unverified"),
    ("disposition", "dispute", "dispute"),
    ("disposition", "uncertain", "uncertain"),
    ("disposition", "unavailable", "unavailable"),
    ("environment", "sentinel", "malformed"),
])
def test_reply_contract(monkeypatch, field, value, reason, capsys):
    original = sim.fake

    def replace(*args):
        reply = json.loads(original(*args))
        reply[field] = value
        return json.dumps(reply).encode()

    monkeypatch.setattr(sim, "fake", replace)
    result = sim.run("issue-success")
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == 1
    assert "sentinel" not in repr(result)
    assert capsys.readouterr() == ("", "")


@pytest.mark.parametrize("field,value,count,reason", [
    ("answers", [], 1, "unverified"),
    ("verified", [], 2, "unverified"),
    ("verified", ["F2"], 2, "unverified"),
    ("findings", ["F1"], 2, "duplicate"),
])
def test_follow_up_requires_exact_resolution(data, field, value, count, reason):
    data["rounds"][1][field] = value
    result = sim.run("issue-success")
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == count


@pytest.mark.parametrize("last,reason", [([], "complete"), (["F3"], "round-limit")])
def test_three_round_cap(data, last, reason):
    data["rounds"][1].update(findings=["F2"], disposition="changes")
    data["rounds"].append({"verified": ["F2"], "answers": ["F2"], "findings": last,
                           "disposition": "changes" if last else "complete"})
    result = sim.run("pr-success")
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == 3


def test_message_limit_is_on_encoded_bytes(monkeypatch):
    value = "é" * 32767
    wire = sim.encode(value)
    assert len(wire) == 65536 and sim.decode(wire) == value
    with pytest.raises(sim.Stop, match="message-limit"):
        sim.encode(value + "a")
    monkeypatch.setattr(sim, "fake", lambda *_: wire + b" ")
    result = sim.run("pr-success")
    assert result["disposition"] == "simulation-message-limit"
    assert result["fake_calls"] == 1


def test_unavailable_fake(monkeypatch):
    def unavailable(*args):
        raise OSError("sentinel")

    monkeypatch.setattr(sim, "fake", unavailable)
    result = sim.run("issue-success")
    assert result["disposition"] == "simulation-unavailable"
    assert result["fake_calls"] == 1 and "sentinel" not in repr(result)


@pytest.mark.parametrize("elapsed,reason,count", [
    (29.999, "complete", 2), (30, "deadline", 1), (31, "deadline", 1),
])
def test_deadline_after_dispatch(monkeypatch, elapsed, reason, count):
    now = 0
    original = sim.fake

    def timed(*args):
        nonlocal now
        now = elapsed
        return original(*args)

    monkeypatch.setattr(sim, "fake", timed)
    result = sim.run("issue-success", clock=lambda: now)
    assert result["disposition"] == "simulation-" + reason
    assert result["fake_calls"] == count

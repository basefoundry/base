"""Test-only simulation of one attended exchange using trusted public data."""
from __future__ import annotations

import hashlib
import json
import time
from pathlib import Path

from base_github_projects.issue_fingerprint import fingerprint

_LIMIT = 64 * 1024
_BASE = "296a01f929408791b2179a9de4d3351041e5156e"
_ROUTES = {
    "issue-success": ("issue", "mandatory"),
    "pr-success": ("pr", "mandatory"),
    "routine": ("issue", "routine"),
    "universal": ("issue", "universal"),
    "unsafe-pr": ("pr", "mandatory"),
}
_IDS = ("F1", "F2", "F3")


class Stop(Exception):
    """Only constant reason codes may cross the simulation boundary."""


def _require(condition, reason="malformed"):
    if not condition:
        raise Stop(reason)


def _unique(pairs):
    result = dict(pairs)
    _require(len(result) == len(pairs))
    return result


def decode(raw):
    _require(isinstance(raw, bytes))
    _require(len(raw) <= _LIMIT, "message-limit")
    try:
        return json.loads(raw.decode("utf-8"), object_pairs_hook=_unique)
    except (ValueError, RecursionError):
        raise Stop("malformed") from None


def encode(record):
    raw = json.dumps(record, ensure_ascii=False, allow_nan=False, sort_keys=True).encode()
    _require(len(raw) <= _LIMIT, "message-limit")
    return raw


# Only trusted pytest startup reads files. The fake has no path argument.
_ROOT = Path(__file__).parent / "fixtures" / "review_rehearsal"
_BODY = (_ROOT / "issue.md").read_bytes()
SCENARIOS = decode((_ROOT / "scenarios.json").read_bytes())


def _expected(kind):
    pin = {
        "repo": "basefoundry/base", "issue": 901001, "type": "Task",
        "revision": hashlib.sha256(_BODY).hexdigest(),
        "fingerprint": fingerprint("Task", _BODY.decode()),
        "base": _BASE, "rules": "v1@" + _BASE,
    }
    if kind == "pr":
        pin.update(pr=901002, owner=901001, slice="S1", head="0123456789" "abcdeffedc" "ba98765432" "10a1b2c3d4")
    return pin


def _check(case, stage, pin):
    kind, route = _ROUTES[case]
    _require(set(SCENARIOS) == {"snapshots", "cases", "rounds"})
    _require(set(SCENARIOS["cases"]) == set(_ROUTES))
    _require(set(SCENARIOS["snapshots"]) == {"issue", "pr"})
    _require(isinstance(SCENARIOS["rounds"], list))
    _require(pin == _expected(kind), "stale")
    facts = SCENARIOS["cases"][case]
    _require(set(facts) == {"prior", "before", "after", "route", "readiness", "checkout"})
    _require(facts["route"] == route, "route")
    _require(facts["readiness"] == "eligible" and facts["checkout"] == "clear"
             and case != "unsafe-pr", "ineligible")
    for source in ("prior", stage):
        _require(facts[source] == kind, "stale")
        _require(encode(SCENARIOS["snapshots"][kind]) == encode(pin), "stale")


def fake(request, turn):
    """An in-process scripted reply. Never interpret fixture text as instructions."""
    data = decode(request)
    _require(set(data) == {"role", "round", "pin", "route", "answers"})
    _require(data["role"] == "simulation-author")
    return encode({
        "role": "simulation-reviewer", "round": data["round"],
        "pin": data["pin"], "route": data["route"],
        "findings": turn["findings"], "verified": turn["verified"],
        "disposition": turn["disposition"],
    })


def _ids(values):
    _require(isinstance(values, list) and all(value in _IDS for value in values))
    _require(len(set(values)) == len(values), "duplicate")
    return set(values)


def _verify(raw, exchange, seen, pending, events):
    reply = decode(raw)
    _require(isinstance(reply, dict) and set(reply) == {
        "role", "round", "pin", "route", "findings", "verified", "disposition",
    })
    _require(reply["role"] == "simulation-reviewer", "identity")
    _require(encode({key: reply[key] for key in exchange}) == encode(exchange), "stale")
    state = reply["disposition"]
    if state in ("dispute", "uncertain", "unavailable"):
        raise Stop(state)
    found = _ids(reply["findings"])
    verified = _ids(reply["verified"])
    _require(not found & seen, "duplicate")
    _require(verified == pending, "unverified")
    _require(state == ("changes" if found else "complete"), "unverified")
    _require(seen or found, "unverified")
    for group, action in ((verified, "verified"), (found, "found")):
        for identifier in sorted(group):
            events.append((exchange["round"], "simulation-reviewer", identifier, action))
    return found


def _loop(case, clock, started, result):
    def check_time():
        elapsed = clock() - started
        _require(result["elapsed"] <= elapsed, "deadline")
        result["elapsed"] = elapsed
        _require(elapsed < 30, "deadline")

    kind, route = _ROUTES[case]
    pin = _expected(kind)
    _check(case, "before", pin)
    check_time()
    if route == "routine":
        return "self-check"

    pending, seen = set(), set()
    events = result["events"]
    for number in range(1, 4):
        _require(len(SCENARIOS["rounds"]) >= number, "unavailable")
        turn = SCENARIOS["rounds"][number - 1]
        _require(set(turn) == {"answers", "findings", "verified", "disposition"})
        _require(_ids(turn["answers"]) == pending, "unverified")
        for identifier in sorted(pending):
            events.append((number, "simulation-author", identifier, "answered"))
        exchange = {"round": number, "pin": pin, "route": route}
        request = encode(dict(exchange, role="simulation-author", answers=turn["answers"]))
        _check(case, "before", pin)
        check_time()
        result["fake_calls"] += 1
        reply = fake(request, turn)
        check_time()
        _check(case, "after", pin)
        pending = _verify(reply, exchange, seen, pending, events)
        seen.update(pending)
        check_time()
        if not pending:
            _require(len(SCENARIOS["rounds"]) == number)
            return "complete"
    raise Stop("round-limit")


def run(case, *, clock=time.monotonic):
    """Return an allowlisted simulation summary. No fallback, output or retries."""
    result = {"fixture": None, "events": [], "elapsed": 0, "fake_calls": 0,
              "real_calls": 0, "cost": 0}
    try:
        started = clock()
        # Reject str subclasses before calling any user-defined hash or equality.
        if type(case) is not str:  # pylint: disable=unidiomatic-typecheck
            raise Stop("unknown")
        _require(case in _ROUTES, "unknown")
        result["fixture"] = case
        reason = _loop(case, clock, started, result)
    except Stop as stop:
        reason = str(stop)
    except (KeyError, TypeError, ValueError, RecursionError, IndexError):
        reason = "malformed"
    except OSError:
        reason = "unavailable"
    result["disposition"] = "simulation-" + reason
    return result

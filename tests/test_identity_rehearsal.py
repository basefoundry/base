"""Offline examples for the identity pilot. No GitHub client or real grants."""

from dataclasses import dataclass, replace

import pytest


@dataclass(frozen=True)
class Snapshot:
    """Synthetic observations from the trusted operator, never the proposal."""

    record: str = "original"
    policy: str = "current"
    authority: str = "verified"
    service: str = "active"
    now: int = 1
    hold: bool = False
    consumed: bool = False


def current(state: Snapshot) -> bool:
    return (
        state.record == "original"
        and state.policy == "current"
        and state.authority == "verified"
        and state.service == "active"
        and 1 <= state.now < 10
        and not state.hold
        and not state.consumed
    )


@pytest.fixture(name="scope", params=["codex", "claude"])
def assignment(request):
    """One local proposal per assignment. Neither identity can publish."""
    return {
        "actor": request.param,
        "role": "author",
        "session": f"{request.param}-1",
        "op": "propose",
        "repository": "fixture",
        "branch": f"3012-{request.param}-1",
        "base": "pinned",
        "path": "README.md",
    }


def propose(scope, request, state, outbox):
    """Return a new operator snapshot. An interruption requires reconciliation."""
    fields = request.copy()
    payload = fields.pop("text", None)
    if not current(state) or fields != scope or not isinstance(payload, str) or outbox:
        return state
    outbox[scope["branch"]] = payload
    return replace(state, consumed=True)


@pytest.mark.parametrize("operation", """
    push draft-pr approve merge auto-merge release admin ruleset Ready Done
    project-write issue-field-write ssh keychain browser token-fallback
    connector ci-dispatch run review resolve helper
""".split())
def test_no_worker_capabilities(scope, operation):
    refuse(scope, Snapshot(), op=operation)


def refuse(scope, state, **changes):
    outbox = {}
    request = {**scope, "text": "proposal", **changes}
    assert propose(scope, request, state, outbox) == state
    assert not outbox


def test_assignment_boundaries(scope):
    other = "claude" if scope["actor"] == "codex" else "codex"
    for key, value in [
        ("repository", "other"), ("branch", "main"), ("branch", "unrelated"),
        ("branch", "refs/tags/test"), ("path", ".github/workflows/test.yml"),
        ("path", ".github/base-project.yml"), ("path", "../README.md"),
        ("base", "stale"), ("credential", "placeholder"), ("actor", other),
        ("role", "reviewer"), ("session", f"{other}-1"), ("text", None),
    ]:
        refuse(scope, Snapshot(), **{key: value})


INVALID = [
    Snapshot(record=status) for status in ("edited", "missing", "conflicting")
] + [
    Snapshot(policy="stale"), Snapshot(now=10), Snapshot(now=0), Snapshot(hold=True),
    Snapshot(service="disabled"), Snapshot(service="unavailable"),
    Snapshot(authority="revoked"), Snapshot(authority="unknown"),
]


@pytest.mark.parametrize("state", INVALID)
def test_global_stop(scope, state):
    refuse(scope, state)
    assert remaining(state, ITEMS, ITEMS, True) == set()


def test_interruption_and_rollback(scope):
    state = Snapshot()
    request = dict(scope, text="raise RuntimeError('inert')")
    outbox = {}
    # Interrupted after staging but before acknowledgement. Never overwrite.
    used = propose(scope, request, state, outbox)
    staged = {scope["branch"]: request["text"]}
    assert outbox == staged and used.consumed
    retry = dict(request, text="replacement")
    assert propose(scope, retry, state, outbox) == state
    assert outbox == staged
    # Reconcile the receipt before removing the owned fixture. Never reset use.
    restarted = replace(used)
    del outbox[scope["branch"]]
    for denied in (restarted, Snapshot(authority="revoked"), Snapshot(authority="unknown")):
        assert propose(scope, request, denied, outbox) == denied
        assert not outbox
    # A fresh assignment with a different session and branch can stage again.
    fresh = dict(scope, session="new", branch=scope["branch"] + "-new")
    assert propose(fresh, dict(fresh, text="new"), Snapshot(), outbox).consumed
    assert outbox == {fresh["branch"]: "new"}


ITEMS = {"guide": "v1", "schema": "v1", "reader": "v1"}


def remaining(state, observed, permitted, continue_unrelated):
    """The reader depends on the schema. The guide is independent."""
    if not current(state):
        return set()
    changed = {name for name, pin in ITEMS.items() if observed.get(name) != pin}
    if changed and not continue_unrelated:
        return set()
    if "schema" in changed:
        changed.add("reader")
    return {name for name, pin in ITEMS.items() if name not in changed and permitted.get(name) == pin}


def test_three_named_items():
    state = Snapshot()
    assert remaining(state, ITEMS, ITEMS, False) == set(ITEMS)
    observed = dict(ITEMS, schema="v2")
    assert remaining(state, observed, ITEMS, True) == {"guide"}
    assert remaining(state, observed, ITEMS, False) == set()
    assert remaining(state, observed, {"reader": "v1"}, True) == set()
    assert remaining(Snapshot(authority="unknown"), observed, ITEMS, True) == set()

"""A delegated Ready record is compared with live evidence before any write."""
from argparse import Namespace
import base64
import subprocess

import pytest

from base_github_projects import issue_readiness as gate
from base_github_projects import readiness_delegation as delegation
from base_github_projects.issue_fingerprint import fingerprint
from tests.test_attended_start import Terminal
from tests.test_issue_readiness import body_id, sample_fixture, stamp  # noqa: F401 # pylint: disable=unused-import
from tests.test_issue_structure import BODY

RECORDED, MAIN = "a" * 40, "b" * 40
DIRECTION = f"https://github.com/{delegation.REPO}/issues/7#issuecomment-70"
OPEN_GATES = {"non_high_risk": False, "high_risk": True}
CLOSED_GATES = {"non_high_risk": True, "high_risk": True}


@pytest.fixture(name="issue")
def issue_fixture(sample):
    channel = {"author": {"login": "codeforester"}, "isMinimized": False}
    for url, days, text in (("checks", 3.5, "Readiness output"), ("record", 3, "")):
        sample["comments"].append({**channel, "url": url, "body": text,
                                   "createdAt": stamp(days), "updatedAt": stamp(days)})
    sample["comments"][-1]["body"] = (
        "Delegated Ready for Feature #42 · Medium risk\n"
        f"Direction: {DIRECTION}\nGates read at: {RECORDED}\nBasis: review\nChecks: checks\n"
        f"Fingerprint: {fingerprint('Feature', BODY)}\n"
        f"Ready event: ready, {sample['events'][0]['createdAt']}")
    sample["delegation"] = {
        "direction": {"url": DIRECTION, "login": "codeforester", "created": stamp(9),
                      "updated": None, "body": "Take #41, #42 and #43 through merge."},
        "main": MAIN, "on_main": True, "recorded_gates": dict(OPEN_GATES), "current_gates": dict(OPEN_GATES)}
    sample["delegation"]["direction"]["updated"] = sample["delegation"]["direction"]["created"]
    return sample


def findings(issue):
    return gate.evaluate(issue, gate.BEFORE_START)["findings"]


def test_matching_record_passes_and_is_shown(issue):
    result = gate.evaluate(issue, gate.BEFORE_START)
    assert not result["findings"]
    assert result["evidence"]["delegated_ready"] == {
        "record": "record", "direction": DIRECTION, "gates": RECORDED, "main": MAIN}


@pytest.mark.parametrize(("old", "new", "message"), [
    ("Feature #42", "Task #42", "heading"), ("#42 ·", "#43 ·", "heading"), ("Medium risk", "Low risk", "heading"),
    ("Basis: review", "Basis: other", "verdict"), ("Checks: checks", "Checks: gone", "checks"),
    ("v1:sha256:", "v1:sha256:0", "fingerprint"), ("ready, ", "older, ", "Ready event"),
    ("Basis: review\n", "", "Basis"), ("Checks: checks", "Checks: checks\nChecks: checks", "Checks"),
    (RECORDED, "abc1234", "full main revision"),
])
def test_stale_or_conflicting_record_stops(issue, old, new, message):
    record = issue["comments"][-1]
    assert old in record["body"]
    record["body"] = record["body"].replace(old, new)
    assert any(message in finding for finding in findings(issue))


@pytest.mark.parametrize("change", ["edited", "hidden", "other author", "before Ready", "repeated"])
def test_untrustworthy_record_stops(issue, change):
    record = issue["comments"][-1]
    if change == "edited":
        record["updatedAt"] = stamp(1)
    elif change == "hidden":
        record["isMinimized"] = True
    elif change == "other author":
        record["author"] = {"login": "someone"}
    elif change == "before Ready":
        record.update(createdAt=stamp(4.5), updatedAt=stamp(4.5))
    else:
        issue["comments"].append({**record, "url": "second"})
    assert findings(issue)


@pytest.mark.parametrize(("key", "value"), [
    ("login", "someone"), ("body", "Take #41 and #421."), ("body", "Take other/repo#42."),
    ("updated", stamp(8)), ("created", stamp(1)), ("url", "elsewhere"),
])
def test_direction_must_be_trusted_and_name_the_issue(issue, key, value):
    issue["delegation"]["direction"][key] = value
    assert any("direction" in finding for finding in findings(issue))


@pytest.mark.parametrize("change", ["recorded", "current", "off main", "high risk", "unread"])
def test_gate_must_be_open_at_both_revisions(issue, change):
    if change in ("recorded", "current"):
        issue["delegation"][f"{change}_gates"] = dict(CLOSED_GATES)
    elif change == "off main":
        issue["delegation"]["on_main"] = False
    elif change == "high risk":
        issue["fields"]["risk_tier"] = "High"
        issue["comments"][-1]["body"] = issue["comments"][-1]["body"].replace("Medium risk", "High risk")
    else:
        del issue["delegation"]
    assert findings(issue)


def test_record_from_before_the_current_verdict_is_ignored(issue):
    record = issue["comments"][-1]
    record.update(createdAt=stamp(6), updatedAt=stamp(6))
    result = gate.evaluate(issue, gate.BEFORE_START)
    assert not result["findings"] and result["evidence"]["delegated_ready"] is None


def test_existing_set_issue_cannot_use_a_record(issue):
    issue["createdAt"] = "2026-11-01T00:00:00Z"
    issue["events"][0]["createdAt"] = "2026-12-08T00:00:00Z"
    assert any("independent verdict" in finding for finding in findings(issue))


@pytest.mark.parametrize(("limits", "passes"), [
    ((0, None, None), True), ((5, None, None), False), ((0, 5, None), False), ((0, 1, None), True),
    ((0, None, DIRECTION), False),
])
def test_temporary_decision_limits(issue, monkeypatch, limits, passes):
    ends, published, direction = limits
    monkeypatch.setattr(delegation, "TEMPORARY_END", stamp(ends))
    record = issue["comments"][-1]
    record["body"] = record["body"].replace(RECORDED, delegation.TEMPORARY).replace(
        DIRECTION, direction or delegation.TEMPORARY_DIRECTION)
    issue["delegation"] = {"published": stamp(published) if published else None}
    assert bool(findings(issue)) != passes


MANIFEST = ("schema_version: 2\nproject:\n  name: base\nartifacts: []\ngovernance:\n"
            "  human_approval_required:\n    non_high_risk:\n      ready: false\n")


@pytest.mark.parametrize(("text", "ready"), [
    (MANIFEST, False), (MANIFEST + "      ready: false\n", True), (MANIFEST.replace(": 2", ": 1"), True),
    (MANIFEST.replace("false", "maybe"), True), ("not: [valid", True), ("", True),
])
def test_unreadable_gates_count_as_true(text, ready):
    assert delegation.gates_from_text(text).non_high_risk.ready is ready


def start_options():
    return Namespace(number=42, mode="before-start", start=True, project_owner="basefoundry",
                     project_number=10, project="base", no_project=False, allow_cross_repo=False)


@pytest.mark.parametrize("main_text", [MANIFEST, MANIFEST.replace("false", "true")])
def test_start_reads_gates_from_main_and_never_writes_when_closed(issue, monkeypatch, main_text):
    direction = issue.pop("delegation")["direction"]
    calls, writes = [], []

    def api(path):
        calls.append(path)
        if path.startswith("contents/"):
            text = main_text if path.endswith(MAIN) else MANIFEST
            return {"content": base64.b64encode(text.encode()).decode()}
        return {"issues/comments/70": {"html_url": DIRECTION, "user": {"login": "codeforester"},
                                       "created_at": direction["created"], "updated_at": direction["created"],
                                       "body": direction["body"]},
                "commits/main": {"sha": MAIN}, f"compare/{RECORDED}...{MAIN}": {"status": "ahead"}}[path]

    monkeypatch.setattr(delegation, "_api", api)
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr("sys.stdin", Terminal(f"confirm 42 {body_id(BODY)[:12]}\n"))
    monkeypatch.setattr("sys.stderr", Terminal())
    result = gate.run(start_options())
    is_open = main_text == MANIFEST
    assert bool(writes) == is_open and bool(result["findings"]) != is_open
    assert all("ref=" not in path or path[-40:] in (RECORDED, MAIN) for path in calls)


def test_no_record_asks_only_whether_the_maintainer_set_ready(issue, monkeypatch):
    issue["comments"].pop()
    del issue["delegation"]
    console, writes = Terminal(), []
    monkeypatch.setattr(delegation, "_api", lambda _path: pytest.fail("nothing to read"))
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr("sys.stdin", Terminal("\n"))
    monkeypatch.setattr("sys.stderr", console)
    assert gate.run(start_options())["findings"] and not writes
    assert "you set Ready yourself" in console.getvalue()
    assert "batch direction" not in console.getvalue()


def test_failed_read_stops_without_details(monkeypatch):
    failed = subprocess.CompletedProcess([], 1, b"", b"private detail")
    monkeypatch.setattr(delegation.subprocess, "run", lambda *_a, **_k: failed)
    with pytest.raises(gate.EvidenceError) as error:
        delegation._api("commits/main")  # pylint: disable=protected-access
    assert "private" not in str(error.value)

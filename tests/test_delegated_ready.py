"""A delegated Ready record is compared with live evidence before any write."""
from argparse import Namespace
import base64
import subprocess

import pytest

from base_github_projects import issue_readiness as gate
from base_github_projects import readiness_delegation as delegation
from base_github_projects.issue_fingerprint import fingerprint
from base_setup.manifest_model import ApprovalGates, GovernanceConfig
from tests.test_attended_start import Terminal
from tests.test_issue_readiness import body_id, readiness_output, sample_fixture, stamp  # noqa: F401 # pylint: disable=unused-import
from tests.test_issue_structure import BODY

RECORDED, MAIN = "a" * 40, "b" * 40
DIRECTION = f"https://github.com/{delegation.REPO}/issues/7#issuecomment-70"
OPEN_GATES = GovernanceConfig(non_high_risk=ApprovalGates(ready=False))
CLOSED_GATES = GovernanceConfig()


@pytest.fixture(name="issue")
def issue_fixture(sample):
    review = sample["comments"][0]
    review["body"] = review["body"].replace("Feature #42 · High", "Feature #42 · Medium risk")
    channel = {"author": {"login": "codeforester"}, "isMinimized": False}
    for url, days, text in (("checks", 4.5, readiness_output()), ("record", 3, "")):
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
        "main": MAIN, "on_main_at_ready": True, "gates": [OPEN_GATES, OPEN_GATES]}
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


@pytest.mark.parametrize("change", ["first", "last", "off main", "unread"])
def test_gate_must_be_open_at_every_revision(issue, change):
    if change in ("first", "last"):
        issue["delegation"]["gates"][0 if change == "first" else -1] = CLOSED_GATES
    elif change == "off main":
        issue["delegation"]["on_main_at_ready"] = False
    else:
        del issue["delegation"]
    assert any("gate" in finding or "evidence" in finding for finding in findings(issue))


@pytest.mark.parametrize("reviewed", ["High", "Low", "unstated"])
def test_disputed_risk_uses_the_high_gate(issue, reviewed):
    review = issue["comments"][0]
    review["body"] = review["body"].replace("Medium risk", "" if reviewed == "unstated" else f"{reviewed} risk")
    assert any("gate for this risk requires Ramesh" in finding for finding in findings(issue))
    issue["delegation"]["gates"] = [GovernanceConfig(ApprovalGates(False), ApprovalGates(False))]
    assert not findings(issue)


@pytest.mark.parametrize("change", [
    {"status": "error"}, {"readiness": "not_ready"}, {"issue_number": 43}, {"repository": "other/base"},
    {"issue_type": "Task"}, {"fingerprint": "v1:sha256:" + "0" * 64},
    {"project": {"fields": {"risk_tier": "Low"}}}, {"project": None},
])
def test_checks_must_be_a_passing_result_for_this_issue(issue, change):
    issue["comments"][1]["body"] = readiness_output(**change)
    assert any("checks" in finding for finding in findings(issue))


@pytest.mark.parametrize("change", ["unrelated", "broken", "edited", "after Ready", "other author", "verdict"])
def test_checks_comment_must_be_trusted_and_earlier(issue, change):
    checks = issue["comments"][1]
    if change == "unrelated":
        checks["body"] = "Readiness output"
    elif change == "broken":
        checks["body"] = checks["body"][:80]
    elif change == "edited":
        checks["updatedAt"] = stamp(1)
    elif change == "after Ready":
        checks.update(createdAt=stamp(3.5), updatedAt=stamp(3.5))
    elif change == "other author":
        checks["author"] = {"login": "someone"}
    else:
        issue["comments"][-1]["body"] = issue["comments"][-1]["body"].replace("Checks: checks", "Checks: review")
    assert any("checks" in finding for finding in findings(issue))


def test_record_from_before_the_current_verdict_is_ignored(issue):
    record = issue["comments"][-1]
    record.update(createdAt=stamp(6), updatedAt=stamp(6))
    result = gate.evaluate(issue, gate.BEFORE_START)
    assert not result["findings"] and result["evidence"]["delegated_ready"] is None


def test_existing_set_issue_cannot_use_a_record(issue):
    issue["createdAt"] = "2026-11-01T00:00:00Z"
    issue["events"][0]["createdAt"] = "2026-12-08T00:00:00Z"
    assert any("independent verdict" in finding for finding in findings(issue))


@pytest.mark.parametrize(("change", "passes"), [
    ("none", True), ("ended", False), ("published before", False), ("published after", True),
    ("other link", False), ("excluded issue", False), ("Ready before decision", False), ("edited decision", False),
])
def test_temporary_decision_limits(issue, monkeypatch, change, passes):
    monkeypatch.setattr(delegation, "TEMPORARY_END", stamp(5 if change == "ended" else 0))
    if change != "excluded issue":
        monkeypatch.setattr(delegation, "TEMPORARY_ISSUES", {42})
    link = DIRECTION if change == "other link" else delegation.TEMPORARY_DIRECTION
    record = issue["comments"][-1]
    record["body"] = record["body"].replace(RECORDED, delegation.TEMPORARY).replace(DIRECTION, link)
    created = stamp(3.9 if change == "Ready before decision" else 9)
    published = {"published before": stamp(5), "published after": stamp(1)}.get(change)
    issue["delegation"] = {"published": published, "direction": {
        "url": link, "login": "codeforester", "created": created, "body": "",
        "updated": stamp(1) if change == "edited decision" else created}}
    assert bool(findings(issue)) != passes


def test_temporary_issues_are_the_numbered_ones():
    assert delegation.TEMPORARY_ISSUES == {2975, 2976, 2982, 2988, 2990}
    assert not {2573, 2576, 2979, 2925, 2684} & delegation.TEMPORARY_ISSUES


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


AT_READY = "c" * 40


@pytest.mark.parametrize("closed_at", [None, RECORDED, AT_READY, MAIN, "opened later", "failed checks"])
def test_start_reads_gates_from_main_and_never_writes_when_closed(issue, monkeypatch, closed_at):
    direction = issue.pop("delegation")["direction"]
    ready_at = issue["events"][0]["createdAt"]
    if closed_at == "failed checks":
        issue["comments"][1]["body"] = readiness_output(status="error")
    writes, console = [], Terminal()

    def api(path):
        if path.startswith("contents/base_manifest.yaml?ref="):
            text = MANIFEST.replace("false", "true") if path.endswith(str(closed_at)) else MANIFEST
            return {"content": base64.b64encode(text.encode()).decode()}
        # A revision merged after Ready is ahead of main as it was then.
        position = "behind" if closed_at == "opened later" else "ahead"
        return {"issues/comments/70": {"html_url": DIRECTION, "user": {"login": "codeforester"},
                                       "created_at": direction["created"], "updated_at": direction["created"],
                                       "body": direction["body"]},
                "commits/main": {"sha": MAIN},
                f"commits?sha={MAIN}&until={ready_at}&per_page=1": [{"sha": AT_READY}],
                f"compare/{RECORDED}...{AT_READY}": {"status": position}}[path]

    monkeypatch.setattr(delegation, "_api", api)
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr("sys.stdin", Terminal(f"confirm 42 {body_id(BODY)[:12]}\n"))
    monkeypatch.setattr("sys.stderr", console)
    result = gate.run(start_options())
    assert bool(writes) == (closed_at is None) == (not result["findings"])
    if closed_at is None:
        assert "not on the always-Ramesh list" in console.getvalue()
        assert "direction has not ended" in console.getvalue()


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

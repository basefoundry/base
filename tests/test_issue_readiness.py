"""Governed preflight is read-only until an authorized start passes."""
from argparse import Namespace
from copy import deepcopy
from datetime import datetime, timedelta, timezone
import hashlib
import json

import pytest

from base_github_projects import issue_readiness as gate
from base_github_projects import readiness_github as github
from base_github_projects.issue_fingerprint import fingerprint
from tests.test_issue_structure import BODY


def stamp(days):
    return (datetime.now(timezone.utc) - timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")


def body_id(body):
    return hashlib.sha256(body.encode()).hexdigest()


@pytest.fixture(name="sample")
def sample_fixture():
    digest = fingerprint("Feature", BODY)
    text = f"Feature Codex:model-a Claude:model-b session-2\nVerdict: Ready at {digest}"
    issue = {
        "number": 42, "id": "issue", "state": "OPEN", "body": BODY, "issueType": {"name": "Feature"},
        "assignees": ["owner"], "labels": ["enhancement"], "dependencies": [], "createdAt": stamp(12),
        "fields": {"field_source": "issue_fields", "status": "Ready", "priority": "High", "area": "CLI",
                   "effort": "Small", "risk_tier": "Medium", "start_date": "2026-10-01"},
        "edits": [], "events": [{"id": "ready", "__typename": "ProjectV2ItemStatusChangedEvent",
                                 "createdAt": stamp(4), "status": "Ready", "actor": {"login": "codeforester"},
                                 "wasAutomated": False}],
        "comments": [{"url": "review", "body": text, "author": {"login": "codeforester"},
                      "isMinimized": False, "createdAt": stamp(5), "updatedAt": stamp(5)}],
    }
    record = {
        "basis": "independent", "issue_id": "issue", "type": "Feature", "fingerprint": digest,
        "body_sha256": body_id(BODY), "ready_event": "ready", "maintainer": "Ramesh", "verdict": "review",
        "reviewer": "Claude:model-b", "author": "Codex:model-a", "review_session": "session-2",
        "eligible": True, "findings_resolved": True, "risk_source": "assessment", "risk_tier": "Medium",
    }
    return issue, record


def failures(issue, record, mode="before-start"):
    return gate.evaluate(issue, mode, record)["findings"]


def test_triage_needs_neither_ready_nor_verdict(sample):
    issue, _ = sample
    issue["fields"]["status"] = "Triage"
    issue["comments"].clear()
    assert not failures(issue, {}, "before-review")
    assert failures(issue, {})


@pytest.mark.parametrize("key", ["status", "effort", "priority", "area", "risk_tier"])
def test_metadata(sample, key):
    issue, record = sample
    issue["fields"][key] = None
    assert failures(issue, record)


@pytest.mark.parametrize(("key", "value"), [
    ("type", "Task"), ("basis", "urgent"), ("eligible", False), ("verdict", ""),
    ("findings_resolved", False), ("risk_source", "record-only"), ("maintainer", "agent"),
    ("fingerprint", "v2:future"), ("reviewer", "Codex:model-a"), ("ready_event", "old"),
])
def test_unverified_decisions(sample, key, value):
    issue, record = sample
    record[key] = value
    assert failures(issue, record)


def test_dependencies(sample):
    issue, record = sample
    issue["dependencies"] = [{"state": "OPEN", "number": 6, "repository": {"nameWithOwner": github.REPO}}]
    assert failures(issue, record, "before-review")
    for kind in ("implementation", "review"):
        issue["body"] = BODY.replace("CLI exit status.", f"Blocked by #6 ({kind}): contract.")
        assert bool(failures(issue, record, "before-review")) == (kind == "review")
        assert any("prerequisite" in s for s in failures(issue, record))


def test_paginated_blockers(monkeypatch):
    cursors = []

    def request(_number, _selection, cursor):
        cursors.append(cursor)
        return {"blockedBy": {"totalCount": 2, "nodes": [{"id": str(cursor)}],
                              "pageInfo": {"hasNextPage": cursor is None, "endCursor": "next"}}}

    monkeypatch.setattr(github, "_request", request)
    assert len(github.connection_pages(42, "blockedBy", "")) == 2
    assert cursors == [None, "next"]


def test_existing_set_without_retroactive_digest(sample):
    issue, record = sample
    issue["createdAt"] = "2026-11-01T00:00:00Z"
    issue["events"][0]["createdAt"] = "2026-12-08T00:00:00Z"
    issue.update(body="## Goal\nKeep this historical contract.", comments=[])
    record = {**record, "basis": "existing-set", "decision_event": "ready",
              "body_sha256": body_id(issue["body"])}
    del record["fingerprint"]
    assert not failures(issue, record)
    issue["events"].append({**issue["events"][0], "status": "Triage", "createdAt": "2026-12-10T12:00:00Z"})
    assert failures(issue, record)


def test_expiry_and_continuity(sample):
    issue, record = sample
    issue["edits"] = [{"id": "a", "editedAt": stamp(6), "deletedAt": None, "diff": BODY}]
    record["edits"] = []
    for days in (3, 2):
        before = issue["body"]
        after = before.replace("Operators", "Operators ")
        issue["body"] = after
        issue["edits"].append({"id": str(days), "editedAt": stamp(days), "deletedAt": None, "diff": after})
        assert failures(issue, record)
        record["edits"].append({"event": str(days), "effect": "lightweight", "authorization": "decision",
                                "reason": "spacing", "before": body_id(before), "after": body_id(after),
                                "old": fingerprint("Feature", before), "new": fingerprint("Feature", after),
                                "challenged": False})
        assert not failures(issue, record)
    for change in ({"challenged": True}, {"effect": "material"}, {"old": "broken"}):
        invalid = deepcopy(record)
        invalid["edits"][0].update(change)
        assert failures(issue, invalid)
    issue["comments"][0].update(createdAt=stamp(31), updatedAt=stamp(31))
    assert any("expired" in s for s in failures(issue, record))


@pytest.fixture(name="start")
def start_fixture():
    return Namespace(number=42, mode="before-start", start=True, project_owner="basefoundry",
                     project_number=10, project="base", no_project=False, allow_cross_repo=False)


@pytest.mark.parametrize("change", ["no_project", "allow_cross_repo", "project", "project_number",
                                     "missing", "changed", "incomplete"])
def test_stop_before_writes(monkeypatch, sample, start, tmp_path, change):
    monkeypatch.chdir(tmp_path)
    issue, record = sample
    snapshots = iter([issue, {**issue, "body": "replaced"}])
    monkeypatch.setattr(gate, "decisions", lambda _: record if change != "missing" else {})
    monkeypatch.setattr(gate, "collect", lambda *_: next(snapshots))
    monkeypatch.setattr(gate, "_transition", lambda *_: pytest.fail("write attempted"))
    if hasattr(start, change):
        setattr(start, change, True)
    if change == "incomplete":
        issue["body"] = ""
    try:
        assert gate.run(start)["findings"]
    except gate.EvidenceError:
        pass
    assert not list(tmp_path.iterdir())


@pytest.mark.parametrize("fault", ["none", "write", "status", "date", "unavailable"])
def test_guarded_write_and_readback(monkeypatch, sample, start, fault, capsys):
    from base_github_projects import engine
    issue, record = sample
    writes = []

    def collect(_number, history):
        if history:
            return issue
        if fault == "unavailable":
            raise OSError("sensitive details")
        result = deepcopy(issue)
        if fault != "status":
            result["fields"]["status"] = "In Progress"
        if fault == "date":
            result["fields"]["start_date"] = None
        return result

    monkeypatch.setattr(gate, "collect", collect)
    monkeypatch.setattr(gate, "decisions", lambda _: record)
    monkeypatch.setattr(engine, "run_command", lambda args: writes.append(args) or int(fault == "write"))
    if fault == "none":
        assert not gate.run(start)["findings"]
    else:
        with pytest.raises(gate.EvidenceError, match="partial"):
            gate.run(start)
    assert len(writes) == 1 and writes[0].start_date_today_if_empty
    assert not capsys.readouterr().out


def test_json_text_parity(monkeypatch, sample, capsys):
    issue, _ = sample
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
    monkeypatch.setattr(gate, "decisions", lambda _: {})
    args = ["issue_readiness", "42", "--mode", "before-start"]
    monkeypatch.setattr("sys.argv", args)
    assert gate.main() == 1
    text = capsys.readouterr().out
    monkeypatch.setattr("sys.argv", args + ["--format", "json"])
    assert gate.main() == 1
    result = json.loads(capsys.readouterr().out)
    assert result["schema_version"] == 1 and result["status"] == "error"
    assert all(message in text for message in result["data"]["findings"])


@pytest.mark.parametrize("source", [None, "issue_fields", "project_fields"])
def test_field_sources_and_legacy_fallback(source):
    schema = [{"id": key, "name": key, "isIssueField": False}
              for key in ("Status", "Area", "Legacy priority", "Size")]
    schema.append({"id": "foreign", "name": "Priority", "isIssueField": True})
    values = [{"field": {"id": field["id"]}, "name": field["name"]} for field in schema]
    item = {"project": {"owner": {"login": "basefoundry"}, "number": 10, "title": "base",
                        "fields": {"totalCount": 5, "nodes": schema}}, "isArchived": False,
            "fieldValues": {"totalCount": 5, "nodes": values}}
    issue = {"projectItems": {"totalCount": 1, "nodes": [item]}}
    native = {"Priority": "Medium", "Effort": "Small"} if source else {}
    fields = github.project_fields(issue, native, source)
    assert fields["priority"] == ("Medium" if source == "issue_fields" else "Legacy priority")
    assert fields["effort"] == ("Small" if source == "issue_fields" else "Size")
    schema.append({"id": "standard", "name": "Priority", "isIssueField": False})
    item["project"]["fields"]["totalCount"] = 6
    assert github.project_fields(issue, native, source)["priority"] == (
        "Medium" if source == "issue_fields" else None)


def test_transport_failure_redacts_errors(monkeypatch, capsys):
    def offline(*_args):
        raise OSError("token not for output")

    monkeypatch.setattr(gate, "collect", offline)
    monkeypatch.setattr("sys.argv", ["issue_readiness", "42", "--format", "json"])
    assert gate.main() == 1
    output = capsys.readouterr().out
    assert "token" not in output
    assert json.loads(output)["error"]["type"] == "upstream_error"


def test_ignored_fenced_dependency(sample):
    issue, record = sample
    issue["dependencies"] = [{"state": "OPEN", "number": 6, "repository": {"nameWithOwner": github.REPO}}]
    issue["body"] += "\n```\nBlocked by #6 (implementation): just an example\n```\n"
    assert any("Clarify" in s for s in failures(issue, record, "before-review"))


def test_return_to_triage_invalidates_original_approval(sample):
    issue, record = sample
    issue["events"].insert(0, {**issue["events"][0], "status": "Triage", "id": "return"})
    assert any("fresh review" in s for s in failures(issue, record))


def test_in_flight_risk_needs_real_assessment(sample):
    issue, record = sample
    issue["number"] = 2518
    assert failures(issue, {}, "before-review")
    assert not failures(issue, record, "before-review")

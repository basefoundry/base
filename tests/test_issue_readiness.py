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
    text = ("Feature #42 · Medium risk\nAuthor Codex:model-a · 11111111-1111-1111-1111-111111111111.\n"
            "Reviewer Claude:model-b · 22222222-2222-2222-2222-222222222222.\n"
            f"No findings.\nVerdict: Ready at {digest}")
    issue = {
        "number": 42, "id": "issue", "state": "OPEN", "body": BODY, "issueType": {"name": "Feature"},
        "assignees": ["owner"], "labels": ["enhancement"], "dependencies": [], "createdAt": stamp(12),
        "fields": {"field_source": "issue_fields", "status": "Ready", "priority": "High", "area": "CLI",
                   "effort": "Small", "risk_tier": "Medium", "start_date": "2026-10-01"},
        "edits": [], "events": [{"id": "ready", "__typename": "ProjectV2ItemStatusChangedEvent",
                                 "createdAt": stamp(4), "status": "Ready", "actor": {"login": "codeforester"},
                                 "project": {"number": 10, "owner": {"login": "basefoundry"}},
                                 "wasAutomated": False}],
        "comments": [{"url": "review", "body": text, "author": {"login": "codeforester"},
                      "isMinimized": False, "createdAt": stamp(5), "updatedAt": stamp(5)}],
    }
    return issue


def failures(issue, mode="before-start"):
    return gate.evaluate(issue, mode)["findings"]


def test_triage_needs_neither_ready_nor_verdict(sample):
    issue = sample
    issue["fields"]["status"] = "Triage"
    issue["comments"].clear()
    assert not failures(issue, "before-review")
    assert failures(issue)


@pytest.mark.parametrize("key", ["status", "effort", "priority", "area", "risk_tier"])
def test_metadata(sample, key):
    issue = sample
    issue["fields"][key] = None
    assert failures(issue)


@pytest.mark.parametrize(("old", "new"), [
    ("Feature", "Task"), ("#42", "#43"), ("No findings.", "Open finding"),
    ("Verdict:", "Old:"), ("Ready at", "Changes needed at"), ("v1:", "v2:"),
    ("Claude:model-b", "Codex:model-b"), ("Reviewer", "Missing"),
    ("22222222-2222-2222-2222-222222222222", "11111111-1111-1111-1111-111111111111"),
])
def test_unverified_decisions(sample, old, new):
    review = sample["comments"][0]
    review["body"] = review["body"].replace(old, new)
    assert failures(sample)


def test_dependencies(sample):
    issue = sample
    issue["dependencies"] = [{"state": "OPEN", "number": 6, "repository": {"nameWithOwner": github.REPO}}]
    assert failures(issue, "before-review")
    for kind in ("implementation", "review"):
        issue["body"] = BODY.replace("CLI exit status.", f"Blocked by #6 ({kind}): contract.")
        assert bool(failures(issue, "before-review")) == (kind == "review")
        assert any("prerequisite" in s for s in failures(issue))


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
    issue = sample
    issue["createdAt"] = "2026-11-01T00:00:00Z"
    issue["events"][0]["createdAt"] = "2026-12-08T00:00:00Z"
    issue.update(body="## Goal\nKeep this historical contract.", comments=[])
    assert not failures(issue)
    issue["events"].append({**issue["events"][0], "status": "Triage", "createdAt": "2026-12-10T12:00:00Z"})
    assert failures(issue)


def test_expiry_and_continuity(sample):
    issue = sample
    issue["edits"] = [{"id": "a", "editedAt": stamp(6), "deletedAt": None, "diff": BODY}]

    for days in (3, 2):
        before = issue["body"]
        after = before.replace("Operators", "Operators ")
        issue["body"] = after
        issue["edits"].append({"id": str(days), "editedAt": stamp(days), "deletedAt": None, "diff": after})
        assert failures(issue)
        text = (f"Lightweight edit {days}\nReason: spacing\nAuthorization: direct instruction\n"
                f"Before: {body_id(before)}\nAfter: {body_id(after)}\n"
                f"Old: {fingerprint('Feature', before)}\nNew: {fingerprint('Feature', after)}")
        issue["comments"].append({**issue["comments"][0], "createdAt": stamp(days), "updatedAt": stamp(days),
                                  "body": text, "url": f"link{days}"})
        assert not failures(issue)
    for old, new in (("Lightweight", "Material"), ("Authorization:", "Unknown:"), ("Old:", "Old: bad")):
        invalid = deepcopy(issue)
        link = invalid["comments"][1]
        link["body"] = link["body"].replace(old, new)
        assert failures(invalid)
    issue["comments"][0].update(createdAt=stamp(31), updatedAt=stamp(31))
    assert any("expired" in s for s in failures(issue))


@pytest.fixture(name="start")
def start_fixture():
    return Namespace(number=42, mode="before-start", start=True, project_owner="basefoundry",
                     project_number=10, project="base", no_project=False, allow_cross_repo=False)


@pytest.mark.parametrize("change", ["no_project", "allow_cross_repo", "project", "project_number",
                                     "missing", "changed", "incomplete"])
def test_stop_before_writes(monkeypatch, sample, start, tmp_path, change):
    monkeypatch.chdir(tmp_path)
    issue = sample
    snapshots = iter([issue, {**issue, "body": "replaced"}])
    monkeypatch.setattr(gate, "confirm", lambda _: True)
    if change == "missing":
        issue["comments"].clear()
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
    issue = sample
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
    monkeypatch.setattr(gate, "confirm", lambda _: True)
    monkeypatch.setattr(engine, "run_command", lambda args: writes.append(args) or int(fault == "write"))
    if fault == "none":
        assert not gate.run(start)["findings"]
    else:
        with pytest.raises(gate.EvidenceError, match="partial"):
            gate.run(start)
    assert len(writes) == 1 and writes[0].start_date_today_if_empty
    assert not capsys.readouterr().out


def test_json_text_parity(monkeypatch, sample, capsys):
    issue = sample
    issue["fields"]["risk_tier"] = "High"
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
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
    issue = sample
    issue["dependencies"] = [{"state": "OPEN", "number": 6, "repository": {"nameWithOwner": github.REPO}}]
    issue["body"] += "\n```\nBlocked by #6 (implementation): just an example\n```\n"
    assert any("Clarify" in s for s in failures(issue, "before-review"))


def test_return_to_triage_invalidates_original_approval(sample):
    issue = sample
    issue["events"].insert(0, {**issue["events"][0], "status": "Triage", "id": "return",
                               "createdAt": stamp(4.5)})
    assert any("fresh review" in s for s in failures(issue))


def test_in_flight_risk_needs_real_assessment(sample):
    issue = sample
    issue["number"] = 2518
    issue["fields"]["status"] = "Triage"
    assert failures(issue, "before-review")
    issue["body"] += "\nRisk assessment: Medium\n"
    assert not failures(issue, "before-review")


@pytest.mark.parametrize("change", ["body", "type", "project", "dependency", "verdict", "status"])
def test_drift_after_attestation(sample, monkeypatch, start, change):
    changed = deepcopy(sample)
    if change == "body":
        changed["body"] += " "
    elif change == "type":
        changed["issueType"]["name"] = "Task"
    elif change == "project":
        changed["fields"]["priority"] = "Low"
    elif change == "dependency":
        changed["dependencies"].append({"state": "OPEN"})
    elif change == "verdict":
        changed["comments"].clear()
    else:
        changed["events"].clear()
    reads = iter((sample, changed))
    monkeypatch.setattr(gate, "collect", lambda *_: next(reads))
    monkeypatch.setattr(gate, "confirm", lambda _: True)
    monkeypatch.setattr(gate, "_transition", lambda *_: pytest.fail("write despite drift"))
    with pytest.raises(gate.EvidenceError, match="changed before transition"):
        gate.run(start)


@pytest.mark.parametrize("action", ["readiness", "decline", "unattended", "confirm"])
def test_attended_handoff(sample, start, monkeypatch, action):
    from tests.test_attended_start import Terminal
    from io import StringIO
    sample["comments"].append({**sample["comments"][0], "url": "question",
                               "createdAt": stamp(2), "body": "Please check the scope."})
    start.start = action != "readiness"
    answer = f"confirm 42 {body_id(BODY)[:12]}\n" if action != "decline" else "no\n"
    console = Terminal()
    writes = []
    monkeypatch.setattr("sys.stdin", StringIO(answer) if action == "unattended" else Terminal(answer))
    monkeypatch.setattr("sys.stderr", console)
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "_transition", writes.append)
    result = gate.run(start)
    assert bool(result["findings"]) == (action != "confirm")
    assert writes == ([sample] if action == "confirm" else [])
    assert ("Prepared GitHub record" in console.getvalue()) == (action == "confirm")
    assert BODY not in console.getvalue()


@pytest.mark.parametrize("ready_by", ["maintainer", "agent under the temporary direction"])
def test_start_confirms_maintainer_and_delegated_ready(sample, start, monkeypatch, ready_by):
    from tests.test_attended_start import Terminal
    statement = "you set Ready yourself"
    sample["comments"].append({**sample["comments"][0], "url": "readiness",
                               "createdAt": stamp(2), "updatedAt": stamp(2), "body": "checks"})
    if ready_by != "maintainer":
        statement = "named this issue in a batch direction that let an agent set it"
        delegated(sample, start, monkeypatch)
    start.start = True
    console, writes = Terminal(), []
    monkeypatch.setattr("sys.stdin", Terminal(f"confirm {start.number} {body_id(BODY)[:12]}\n"))
    monkeypatch.setattr("sys.stderr", console)
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "_transition", writes.append)
    assert not failures(sample)
    assert not gate.run(start)["findings"]
    assert writes == [sample]
    assert statement in console.getvalue()
    assert "personally set Ready" not in console.getvalue()
    if ready_by != "maintainer":
        assert '"record"' in console.getvalue()


@pytest.mark.parametrize("bad", ["actor", "automated", "verdict", "minimized", "edited", "conflicting"])
def test_no_prompt_without_required_evidence(sample, start, monkeypatch, bad):
    event, comment = sample["events"][0], sample["comments"][0]
    if bad == "actor":
        event["actor"] = None
    elif bad == "automated":
        event["wasAutomated"] = True
    elif bad == "verdict":
        sample["comments"].clear()
    elif bad == "minimized":
        comment["isMinimized"] = True
    elif bad == "edited":
        comment["updatedAt"] = stamp(1)
    else:
        sample["comments"].append({**comment, "url": "next", "body": "Verdict: Changes needed"})
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("invalid evidence reached the prompt"))
    assert gate.run(start)["findings"]


def test_challenge_requires_disposition_and_ack(sample):
    comments = sample["comments"]
    for days, text in [(3, "Challenge: impact changed"),
                       (2, "Continuity restored: c3\nRationale: formatting only"),
                       (1, "Reviewer acknowledgment: c2")]:
        comments.append({**comments[0], "createdAt": stamp(days), "updatedAt": stamp(days),
                         "url": f"c{days}", "body": text})
        assert bool(failures(sample)) == (days != 1)


def test_directed_walkthrough(sample, start, monkeypatch):
    writes = []
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("routine confirmation"))
    monkeypatch.setattr(gate, "_transition", lambda issue: writes.append(issue["number"]))
    for number, risk in [(42, "Medium"), (43, "High"), (44, "Medium")]:
        issue = deepcopy(sample)
        issue["number"] = start.number = number
        issue["fields"]["risk_tier"] = risk
        review = issue["comments"][0]
        review["body"] = review["body"].replace("#42 · Medium", f"#{number} · {risk}")
        if number == 44:
            issue["body"] = BODY.replace("Operators", "Administrators")
        monkeypatch.setattr(gate, "collect", lambda *_, row=issue: row)
        for mode in ("before-review", "before-start"):
            start.start, start.mode = False, mode
            assert bool(gate.run(start)["findings"]) == (number == 44 and mode == "before-start")
        start.start = True
        assert bool(gate.run(start)["findings"]) == (number == 44)
    assert writes == [42, 43]

def delegated(sample, start, monkeypatch):
    from base_github_projects import readiness_approval
    class Clock(datetime):
        @classmethod
        def now(cls, tz=None):
            return cls(2026, 12, 31, tzinfo=tz)

    monkeypatch.setattr(readiness_approval, "datetime", Clock)
    sample["number"] = start.number = 2982
    review, checks = sample["comments"][:2]
    review.update(createdAt="2026-12-28T09:00:00Z", updatedAt="2026-12-28T09:00:00Z",
                  body=review["body"].replace("#42", "#2982"))
    checks.update(createdAt="2026-12-28T09:01:00Z", updatedAt="2026-12-28T09:01:00Z")
    sample["events"][0]["createdAt"] = "2026-12-28T09:02:00Z"
    sample["comments"].append({
        **review, "url": "record", "createdAt": "2026-12-28T09:03:00Z", "updatedAt": "2026-12-28T09:03:00Z",
        "body": "Delegated Ready for Feature #2982 · Medium risk\n"
                "Direction: https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728\n"
                "Gates read at: not used, temporary v1.12.0 decision\nBasis: review\n"
                f"Checks: readiness\nFingerprint: {fingerprint('Feature', BODY)}\n"
                "Ready event: ready 2026-12-28T09:02:00Z",
    })


@pytest.mark.parametrize("fault", ["missing", "duplicate", "stale", "edited", "hold", "risk", "project"])
def test_stop_on_uncertainty(sample, start, monkeypatch, fault):
    sample["comments"].append({**sample["comments"][0], "url": "readiness", "body": "checks"})
    delegated(sample, start, monkeypatch)
    comments = sample["comments"]
    if fault == "missing":
        comments.pop()
    elif fault == "duplicate":
        duplicate = comments[-1]["body"].replace("Delegated Ready", "[Delegated Ready](#approval)")
        comments.append({**comments[-1], "url": "copy", "body": duplicate})
    elif fault == "stale":
        comments[-1]["body"] = comments[-1]["body"].replace("ready ", "old ")
    elif fault == "edited":
        comments[-1]["updatedAt"] = stamp(1)
    elif fault == "hold":
        comments.append({**comments[-1], "url": "hold", "body": "Hold: unresolved objection"})
    elif fault == "risk":
        sample["fields"]["risk_tier"] = "High"
    else:
        sample["events"][0]["project"]["number"] = 11
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "_transition", lambda *_: pytest.fail("write"))
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    start.start = fault != "missing"
    result = gate.run(start)
    assert result["readiness"] == ("needs_confirmation" if fault == "missing" else "not_ready")

def test_ambiguous_ready_time(sample):
    sample["events"].append({**sample["events"][0], "id": "second"})
    assert any("ambiguous" in item for item in failures(sample))


def test_example_cannot_supply_reviewed_risk(sample):
    review = sample["comments"][0]
    review["body"] = "```text\n" + review["body"].replace("risk\n", "risk\n```\n")
    assert failures(sample)


def test_copied_risk_cannot_supply_missing_assessment(sample):
    review = sample["comments"][0]
    review["body"] = review["body"].replace("risk\nAuthor", "risk\r\n\r\nCurrent review\nAuthor")
    assert failures(sample)


def test_readiness_exception_never_reads_terminal(sample, start, monkeypatch):
    sample["comments"].append({**sample["comments"][0], "url": "discussion",
                               "body": "I set Ready myself. There was no delegated Ready for Feature #42."})
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    start.start = False
    assert gate.run(start)["readiness"] == "needs_confirmation"


def test_existing_set_start_without_verdict(sample, start, monkeypatch):
    sample["createdAt"] = "2026-11-01T00:00:00Z"
    sample["events"][0]["createdAt"] = "2026-12-08T00:00:00Z"
    sample.update(body="## Goal\nKeep this historical contract.", comments=[])
    writes = []
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    monkeypatch.setattr(gate, "_transition", writes.append)
    evidence = gate.run(start)["evidence"]
    assert writes == [sample] and "verdict" not in evidence
    assert evidence["start_basis"] == "personal_ready_policy"


@pytest.fixture(name="routine")
def routine_fixture(sample):
    """Prospective, bounded work with separate author and activation records."""
    review = sample["comments"][0]
    rules = "v1@" + "a" * 40
    decision = "https://github.com/basefoundry/base/pull/71#issuecomment-123"
    sample["author"] = {"login": "codeforester"}
    sample["activation"] = {"rules": rules, "decision": decision, "since": stamp(15), "until": stamp(-5)}
    review["url"] = "https://github.com/basefoundry/base/issues/42#issuecomment-456"
    review["body"] = (
        f"Self-review: Feature #42 at {fingerprint('Feature', BODY)}\n"
        "Author: Codex:model-a · 11111111-1111-1111-1111-111111111111\n"
        f"Rules: {rules}\nDate: {stamp(5)[:10]}\n"
        "Risk: Medium — bounded reader change\nScope: CLI read exit status only\n"
        "Reversal: revert the reader change\n"
        "Checks: PASS https://github.com/basefoundry/base/actions/runs/123 — both reader exits tested\n"
        "Independent triggers: none\nFindings: none\nSelf-review result: Ready")
    return sample


def test_directed_routine_start_uses_personal_ready(monkeypatch, routine, start):
    writes = []
    monkeypatch.setattr(gate, "collect", lambda *_: deepcopy(routine))
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("unexpected human prompt"))
    result = gate.run(start)
    assert not result["findings"] and len(writes) == 1
    assert result["evidence"]["self_review"] == routine["comments"][0]["url"]
    assert result["evidence"]["later_comments"] == []
    assert result["evidence"]["confirmation_reasons"] == []
    assert "Reviewer" not in result["evidence"] and "verdict" not in result["evidence"]


@pytest.mark.parametrize("old,new", [
    ("Feature", "Task"), ("#42", "#43"), ("v1:sha256:", "v1:sha256:1"), ("Codex:model-a", "Codex:other"),
    ("Rules: v1@", "Rules: v2@"), ("Date: 20", "Date: 19"), ("Medium", "Low"), ("bounded reader change", "TBD"),
    ("Scope:", "Missing:"), ("Reversal:", "Other:"), ("PASS", "FAIL"), ("github.com/", "example.com/"),
    ("triggers: none", "triggers: policy"), ("Findings: none", "Findings: disputed"), ("result: Ready", "result: no"),
])
def test_incomplete_self_review_cannot_write(monkeypatch, routine, start, old, new):
    review = routine["comments"][0]
    assert old in review["body"]
    review["body"] = review["body"].replace(old, new)
    monkeypatch.setattr(gate, "collect", lambda *_: routine)
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("unexpected confirmation"))
    monkeypatch.setattr(gate, "_transition", lambda _: pytest.fail("unexpected write"))
    assert gate.run(start)["findings"]


@pytest.mark.parametrize("case", ["missing", "expired", "prior", "rules", "high", "policy", "security",
                                  "amendment", "old_ready", "edited", "stale", "delegated"])
def test_stricter_route(routine, case):
    if case == "missing":
        del routine["activation"]
    elif case == "expired":
        routine["activation"]["until"] = stamp(1)
    elif case == "prior":
        routine["activation"]["since"] = stamp(10)
    elif case == "rules":
        routine["activation"]["rules"] = "v1@" + "f" * 40
    elif case == "high":
        routine["fields"]["risk_tier"] = "High"
    elif case == "policy":
        routine["fields"]["area"] = "Development Governance"
    elif case == "security":
        routine["labels"] = ["security"]
    elif case == "amendment":
        routine["lastEditedAt"] = stamp(7)
    elif case == "old_ready":
        routine["events"].insert(0, {**routine["events"][0], "createdAt": stamp(8)})
    elif case == "edited":
        routine["comments"][0]["updatedAt"] = stamp(3)
    elif case == "stale":
        routine["activation"]["since"] = stamp(60)
        routine["createdAt"] = stamp(50)
        routine["comments"][0].update(createdAt=stamp(40), updatedAt=stamp(40))
        routine["comments"][0]["body"] = routine["comments"][0]["body"].replace(stamp(5)[:10], stamp(40)[:10])
    else:
        routine["comments"].append({**routine["comments"][0], "body": "Delegated Ready for Feature #42"})
    assert failures(routine)


@pytest.mark.parametrize("area,label", [
    ("Security", "enhancement"), ("CI", "enhancement"), ("Setup", "enhancement"),
    ("Packaging", "enhancement"), ("CLI", "area: release"), ("CLI", "SECURITY"),
])
def test_routine_rejects_legacy_sensitive_metadata(routine, area, label):
    routine["fields"]["area"] = area
    routine["labels"] = [label]
    assert failures(routine)


def test_independent_route_does_not_need_activation(sample):
    sample["activation"] = None
    evidence = gate.evaluate(sample, "before-start")["evidence"]
    assert evidence["verdict"] == "review"
    assert evidence["start_basis"] == "personal_ready_policy"


@pytest.fixture(name="activation")
def activation_fixture(monkeypatch, routine):
    """Inert trusted-main history. Supply the validated S2a loader result separately."""
    pin = routine["activation"]
    parent, merge, head, main = (c * 40 for c in "bcde")
    before = "schema_version: 2\ngovernance:\n  self_review_enabled: false\n"
    after = before.replace("false", "true")
    actor = {"login": "codeforester"}
    pin.update(merge=merge, head=head, main=main, review=17)
    comment = {"url": pin["decision"], "author": actor, "isMinimized": False, "lastEditedAt": None,
               "createdAt": stamp(16), "updatedAt": stamp(16),
               "body": (f"Base self-review v1: enable basefoundry/base main PR #71 at {head}\n"
                        f"Maintainer: codeforester · scope: eligible issue and PR review · rules: {pin['rules']}\n"
                        f"Independent review: 17 · effective: merge · until: {pin['until']}")}
    review = {"databaseId": 17, "state": "COMMENTED", "commit": {"oid": head}, "lastEditedAt": None,
              "author": actor, "body": "Verdict: Approved at " + head, "submittedAt": stamp(17)}
    pr = {"state": "MERGED", "mergedBy": actor, "mergedAt": pin["since"], "baseRefName": "main",
          "headRefOid": head, "mergeCommit": {"oid": merge}, "changedFiles": 1,
          "files": {"nodes": [{"path": "base_manifest.yaml"}]},
          "comments": {"totalCount": 1, "nodes": [comment]}, "reviews": {"nodes": [review]}}
    change = {"oid": merge, "parents": {"totalCount": 1, "nodes": [{"oid": parent}]},
              "associatedPullRequests": {"totalCount": 1, "nodes": [{"number": 71, "mergeCommit": {"oid": merge}}]}}
    policy = {"nodes": [{"oid": "f" * 40}]}
    snapshot = {"manifest": {"text": after, "isTruncated": False}, "rules": {"oid": pin["rules"][3:]},
                "ref": {"target": {"oid": main, "history": {"nodes": [change]}, "policy": policy}}}
    responses = {20: snapshot, 71: {"pullRequest": pr}, parent + ":base_manifest.yaml": {
        "parent": {"text": before, "isTruncated": False}}, merge: {"merge": {"policy": deepcopy(policy)}}}

    def repository(query, key):
        assert "issue(number:" not in query and "issue-review.activation" not in query
        return deepcopy(responses[key])

    def loader(path):
        text = path.read_text(encoding="utf-8")
        assert text in (before, after)
        return Namespace(schema_version=2, governance=Namespace(self_review_enabled=text == after))

    monkeypatch.setattr(github, "_repository", repository)
    monkeypatch.setattr(github.self_review_activation, "read_manifest", loader)
    return Namespace(snapshot=snapshot, pr=pr, decision=comment, review=review, responses=responses, lookup=repository)


def test_activation_ignores_unrelated_tracker_comments(routine, activation):
    assert github.read_activation() == routine["activation"]
    activation.pr["comments"]["nodes"].append({"body": "Unrelated discussion"})
    activation.pr["comments"]["totalCount"] += 1
    assert github.read_activation() == routine["activation"]


@pytest.mark.parametrize("change", ["rollback", "suspend", "new_decision", "rules", "edit", "hidden", "actor",
                                    "duplicate", "truncated", "conflict", "replay", "review", "expiry",
                                    "policy_revert", "early", "merge_actor", "unmerged", "missing", "main"])
def test_activation_rechecked_before_write(monkeypatch, routine, start, change, activation):
    pin = routine["activation"]
    snapshot, pr, decision = activation.snapshot, activation.pr, activation.decision

    def read(*_):
        observed = {**routine, "activation": github.read_activation()}
        if observed["activation"]:
            change_after_read()
        return observed

    def change_after_read():
        changes = {
            "rollback": (snapshot, "manifest", None),
            "suspend": (snapshot["manifest"], "text", snapshot["manifest"]["text"].replace("true", "false")),
            "new_decision": (decision, "url", "wrong"),
            "rules": (snapshot["rules"], "oid", "b" * 40),
            "edit": (decision, "updatedAt", stamp(1)),
            "hidden": (decision, "isMinimized", True),
            "actor": (decision, "author", None),
            "duplicate": (pr, "comments", {"totalCount": 2, "nodes": [decision, decision]}),
            "truncated": (snapshot["manifest"], "isTruncated", True),
            "replay": (pr, "headRefOid", "1" * 40),
            "review": (activation.review, "state", "DISMISSED"),
            "expiry": (decision, "body", decision["body"].replace(pin["until"], stamp(2))),
            "policy_revert": (snapshot["ref"]["target"]["policy"]["nodes"][0], "oid", "2" * 40),
            "early": (activation.review, "submittedAt", stamp(14)),
            "merge_actor": (pr, "mergedBy", None),
            "unmerged": (pr, "state", "OPEN"),
            "missing": (pr["comments"], "totalCount", 2),
            "main": (snapshot["ref"]["target"], "oid", "9" * 40),
            "conflict": (decision, "body", decision["body"] + "\nStop"),
        }
        target, key, value = changes[change]
        target[key] = value

    monkeypatch.setattr(gate, "collect", read)
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("unexpected prompt"))
    monkeypatch.setattr(gate, "_transition", lambda _: pytest.fail("write after drift"))
    with pytest.raises(gate.EvidenceError, match="changed before transition"):
        gate.run(start)
    if change != "main":
        assert github.read_activation() is None


def test_self_review_inspection_is_read_only(monkeypatch, routine, capsys):
    monkeypatch.setattr(gate, "collect", lambda *_: routine)
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("inspection prompted"))
    monkeypatch.setattr(gate, "_transition", lambda _: pytest.fail("inspection wrote"))
    for mode in ("before-review", "before-start"):
        monkeypatch.setattr("sys.argv", ["readiness", "42", "--mode", mode, "--format", "json"])
        assert gate.main() == 0
        result = json.loads(capsys.readouterr().out)["data"]
        if mode == "before-start":
            assert result["readiness"] == "ready"
            assert result["evidence"]["start_basis"] == "personal_ready_policy"
        else:
            assert result["readiness"] == "ready" and not result["evidence"]


@pytest.mark.parametrize("risk", ["Low", "Medium"])
@pytest.mark.usefixtures("activation")
def test_collect_reads_verified_activation(monkeypatch, routine, risk):
    routine["fields"]["risk_tier"] = risk
    review = routine["comments"][0]
    review["body"] = review["body"].replace("Risk: Medium", f"Risk: {risk}")
    metadata = {**routine, "projectItems": {}, "labels": {"totalCount": 1, "nodes": [{"name": "enhancement"}]},
                "assignees": {"totalCount": 1, "nodes": [{"login": "owner"}]}}
    del metadata["activation"]
    monkeypatch.setattr(github, "_request", lambda *_: deepcopy(metadata))
    monkeypatch.setattr(github, "project_fields", lambda *_: routine["fields"])
    monkeypatch.setattr(github, "read_project_config", lambda *_: Namespace(field_source=None))
    rows = {"blockedBy": [], "timelineItems": routine["events"], "userContentEdits": [], "comments": [review]}
    monkeypatch.setattr(github, "connection_pages", lambda _, key, __: rows[key])
    issue = github.collect(42, True)
    assert issue["activation"] == routine["activation"]
    assert not failures(issue)
    issue["comments"].append({**review, "body": "Challenge: unresolved"})
    assert failures(issue)


def test_self_review_no_tty(monkeypatch, routine, start, capsys):
    writes = []
    monkeypatch.setattr(gate, "collect", lambda *_: deepcopy(routine))
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr("sys.stdin.isatty", lambda: False)
    assert gate.run(start)["readiness"] == "ready"
    assert len(writes) == 1
    evidence = capsys.readouterr().err
    assert "personal Ready" in evidence and "self-review" in evidence
    assert routine["activation"]["decision"] in evidence
    assert "attended confirmation" not in evidence


@pytest.mark.parametrize("actor", [None, {"login": "outside"}])
def test_external_report_needs_independent_review(routine, actor):
    routine["author"] = actor
    assert failures(routine)


def test_discussion_arriving_between_reads_stops_start(monkeypatch, routine, start):
    changed = deepcopy(routine)
    changed["comments"].append({**routine["comments"][0], "body": "Hold", "url": "later"})
    reads = iter([routine, changed])
    monkeypatch.setattr(gate, "collect", lambda *_: next(reads))
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("unexpected prompt"))
    monkeypatch.setattr(gate, "_transition", lambda _: pytest.fail("unexpected write"))
    with pytest.raises(gate.EvidenceError, match="changed before transition"):
        gate.run(start)


def test_self_review_discussion_stops_for_chat(monkeypatch, routine, start):
    routine["comments"].append({**routine["comments"][0], "body": "Is this reversible?",
                                "url": "later", "createdAt": stamp(2), "updatedAt": stamp(2)})
    monkeypatch.setattr(gate, "collect", lambda *_: routine)
    monkeypatch.setattr(gate, "confirm", lambda _: pytest.fail("unexpected prompt"))
    monkeypatch.setattr(gate, "_transition", lambda _: pytest.fail("unexpected write"))
    result = gate.run(start)
    assert result["readiness"] == "not_ready"
    assert "maintainer in chat" in result["findings"][0]
    assert "independent" in result["findings"][0]


def personal_event(sample, start, monkeypatch, when, number=3015):
    """Use a fixed inspection date after both possible expiry times."""
    from base_github_projects import readiness_approval

    class Clock(datetime):
        @classmethod
        def now(cls, tz=None):
            return cls(2026, 12, 31, tzinfo=tz)

    monkeypatch.setattr(readiness_approval, "datetime", Clock)
    sample["number"] = start.number = number
    sample["createdAt"] = "2026-12-26T00:00:00Z"
    review = sample["comments"][0]
    review.update(createdAt="2026-12-27T09:00:00Z", updatedAt="2026-12-27T09:00:00Z",
                  body=review["body"].replace("#42", f"#{number}"))
    sample["events"][0]["createdAt"] = when


def test_personal_ready_after_publication(sample, start, monkeypatch):
    from base_github_projects import engine

    personal_event(sample, start, monkeypatch, "2026-12-29T18:24:27Z")
    calls = []

    def collect(number, history):
        assert number == 3015
        calls.append("check" if history else "readback")
        result = deepcopy(sample)
        if not history:
            result["fields"]["status"] = "In Progress"
        return result

    def write(options):
        assert options.start_date_today_if_empty
        calls.append("write")
        return 0

    monkeypatch.setattr(gate, "collect", collect)
    monkeypatch.setattr(engine, "run_command", write)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    start.start = False
    assert gate.run(start)["readiness"] == "ready"
    assert calls == ["check"]
    calls.clear()
    start.start = True
    assert gate.run(start)["evidence"]["start_basis"] == "personal_ready_policy"
    assert calls == ["check", "check", "write", "readback"]


@pytest.mark.parametrize("case", [
    (2975, "2026-12-28T05:40:07Z", "ready"),
    (2975, "2026-12-28T05:40:08Z", "needs_confirmation"),
    (2975, "2026-12-28T05:40:09Z", "needs_confirmation"),
    (2995, "2026-12-28T14:30:53Z", "ready"),
    (2996, "2026-12-28T14:30:53Z", "needs_confirmation"),
    (2996, "2026-12-28T14:30:54Z", "needs_confirmation"),
    (2996, "2026-12-28T14:30:55Z", "ready"),
    (2988, "2026-12-29T18:29:59Z", "ready"),
    (2988, "2026-12-29T18:30:00Z", "ready"),
    (2988, "2026-12-29T18:30:01Z", "ready"),
])
def test_delegation_boundaries(sample, start, monkeypatch, case):
    number, when, expected = case
    personal_event(sample, start, monkeypatch, when, number)
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    start.start = False
    assert gate.run(start)["readiness"] == expected


@pytest.mark.parametrize("second", [54, 55])
def test_delegation_record_at_publication(sample, start, monkeypatch, second):
    sample["comments"].append({**sample["comments"][0], "url": "readiness", "body": "checks"})
    delegated(sample, start, monkeypatch)
    event = sample["events"][0]
    record = sample["comments"][-1]
    when = f"2026-12-28T14:30:{second}Z"
    record["body"] = record["body"].replace(event["createdAt"], when)
    event["createdAt"] = when
    record.update(createdAt="2026-12-28T14:31:00Z", updatedAt="2026-12-28T14:31:00Z")
    monkeypatch.setattr(gate, "collect", lambda *_: sample)
    monkeypatch.setattr(gate, "confirm", lambda *_: pytest.fail("prompt"))
    monkeypatch.setattr(gate, "_transition", lambda *_: pytest.fail("write"))
    start.start = False
    result = gate.run(start)
    if second == 54:
        assert result["readiness"] == "needs_confirmation"
        assert result["evidence"]["delegation_record"] == "record"
    else:
        assert result["readiness"] == "not_ready"
        assert "unauthorized delegation" in result["findings"][0]


@pytest.mark.parametrize("tool", ["ChatGPT", "cOdEx", "Unlisted"])
def test_reviewer_family_or_unknown(sample, tool):
    review = sample["comments"][0]
    review["body"] = review["body"].replace("Claude:", tool + ":")
    assert failures(sample)


@pytest.mark.parametrize("tool", ["Claude", "Claude Code", "Claude-Code", "Unlisted"])
def test_previous_contributor_survives_transfer(sample, tool):
    previous = BODY.replace("Codex:model-a", tool + ":old")
    sample["edits"] = [{"id": str(day), "editedAt": stamp(day), "deletedAt": None, "diff": text}
                       for day, text in [(9, previous), (8, BODY)]]
    assert failures(sample)


def test_original_signature_order_is_only_for_ownership(sample):
    from base_github_projects.authorship import original_owner

    first = "Assisted-by: ChatGPT:original"
    second = "Assisted-by: Codex:new"
    assert original_owner("") is None
    assert original_owner(f"{first}\n{second}") == "ChatGPT:original"
    assert original_owner(f"{second}\n{first}") == "Codex:new"
    assert original_owner(f"{first}\nAuthor: Claude Code:model\n{second}") == "Claude Code:model"
    sample["edits"] = [
        {"id": "original", "editedAt": sample["createdAt"], "deletedAt": None, "diff": f"{first}\n{second}"},
        {"id": "transfer", "editedAt": stamp(7), "deletedAt": None, "diff": BODY},
    ]
    evidence = gate.evaluate(sample, "before-start")["evidence"]
    assert evidence["original_author"] == "ChatGPT:original"
    assert evidence["Author"].startswith("Codex:model-a")


def test_selection_covers_only_missing_history(sample):
    sample["body"] += "Legacy history: incomplete\n"
    review = sample["comments"][0]
    reviewer = "Claude:model-b · 22222222-2222-2222-2222-222222222222"
    selection = f"Maintainer selection: #42 · {reviewer}\n"
    original = review["body"]
    for invalid in ("", selection.replace("#42", "#41"), selection.replace("model-b", "other"),
                    selection.replace("2222", "3333"), selection * 2):
        review["body"] = invalid + original
        assert failures(sample)
    review["body"] = selection + original
    assert not failures(sample)
    assert gate.evaluate(sample, "before-start")["evidence"]["legacy_history"] == "incomplete"
    for tool in ("Claude-Code", "Unknown"):
        sample["body"] = BODY + f"Legacy history: incomplete\nAssisted-by: {tool}:old\n"
        assert failures(sample)
    sample["body"] = BODY + "Legacy history: incomplete\n"
    review["body"] = review["body"].replace("2222", "1111")
    assert failures(sample)


def test_unknown_original_stays_unknown(sample):
    sample["edits"] = [
        {"id": "original", "editedAt": sample["createdAt"], "deletedAt": None, "diff": "Legacy issue"},
        {"id": "designation", "editedAt": stamp(7), "deletedAt": None, "diff": BODY},
    ]
    assert failures(sample)
    review = sample["comments"][0]
    review["body"] = ("Maintainer selection: #42 · Claude:model-b · 22222222-2222-2222-2222-222222222222\n"
                      + review["body"])
    assert not failures(sample)
    assert "original_author" not in gate.evaluate(sample, "before-start")["evidence"]
    sample["edits"][0]["diff"] += "\nAssisted-by: Claude Code:old"
    assert failures(sample)


def test_spaced_name_and_comment_only_review(sample):
    sample["comments"][0]["body"] = sample["comments"][0]["body"].replace("Claude:", "Claude Code:")
    sample["comments"].insert(0, dict(sample["comments"][0], createdAt=stamp(7), updatedAt=stamp(7),
                                      body="Reviewer suggestion only", url="earlier"))
    assert not failures(sample)


def test_alias_collision_blocks_review(sample, monkeypatch, tmp_path):
    from base_github_projects import authorship

    path = tmp_path / "families.json"
    monkeypatch.setattr(authorship, "ALIASES", path)
    assert failures(sample)
    path.write_text('[["Codex"], ["Claude", "CODEX"]]', encoding="utf-8")
    assert failures(sample)


@pytest.mark.parametrize("text", [
    "schema_version: 1\nproject:\n  name: base\n",
    "schema_version: 1\ngovernance:\n  self_review_enabled: true\n",
    "schema_version: 2\ngovernance:\n  self_review_enabled: 'true'\n",
    "schema_version: 2\ngovernance:\n  self_review_enabled: false\n  self_review_enabled: true\n",
    "schema_version: 9999\ngovernance:\n  self_review_enabled: true\n",
])
def test_ineligible_manifest_never_grants_activation(text):
    def lookup(query, _):
        assert "refs/heads/main" in query
        return {"manifest": {"text": text, "isTruncated": False}}

    assert github.self_review_activation.read_activation(lookup) is None


def test_activation_stops_at_newest_enablement(activation, routine):
    # A revert or reenabling merge cannot inherit the older PR's approval.
    target = activation.snapshot["ref"]["target"]
    changes = target["history"]["nodes"]
    replay = deepcopy(changes[0])
    replay["oid"] = "1" * 40
    changes.insert(0, replay)
    activation.responses[replay["oid"]] = {"merge": {"policy": target["policy"]}}
    assert routine["activation"]["merge"] == changes[1]["oid"]
    assert github.read_activation() is None


def test_activation_rereads_main_before_returning(activation, monkeypatch):
    original = activation.lookup

    def lookup(query, key):
        response = original(query, key)
        if key == 71:
            activation.snapshot["ref"]["target"]["oid"] = "8" * 40
        return response

    monkeypatch.setattr(github, "_repository", lookup)
    assert github.read_activation() is None


def test_switch_only_supports_omission_and_rejects_other_changes(activation, routine, monkeypatch):
    before = "schema_version: 2\ngovernance:\n  human_approval_required: {}\n"
    after = before.replace("governance:\n", "governance:\n  self_review_enabled: true\n")
    activation.responses["b" * 40 + ":base_manifest.yaml"]["parent"]["text"] = before
    activation.snapshot["manifest"]["text"] = after
    monkeypatch.setattr(github.self_review_activation, "read_manifest",
                        lambda path: Namespace(schema_version=2, governance=Namespace(
                            self_review_enabled="self_review_enabled: true" in path.read_text(encoding="utf-8"))))
    assert github.read_activation() == routine["activation"]
    activation.snapshot["manifest"]["text"] += "project: {}\n"
    assert github.read_activation() is None

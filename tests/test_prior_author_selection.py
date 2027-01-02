"""Offline handoff on #2988 with synthetic comments and GitHub authority."""
from copy import deepcopy
import json

import pytest

from base_github_projects import issue_readiness as gate
from base_github_projects import readiness_github as github
from base_github_projects.issue_fingerprint import fingerprint
from tests.test_issue_readiness import body_id, sample_fixture, stamp, start_fixture  # pylint: disable=unused-import


@pytest.fixture(name="handoff")
def handoff_fixture(sample):
    issue = sample
    issue["number"] = 2988
    issue["fields"]["risk_tier"] = "High"
    prior = issue["body"].replace("Codex:model-a", "Claude-Code:prior")
    issue["body"] += "Assisted-by: Claude-Code:prior\n"
    issue["edits"] = [
        {"id": "a", "editedAt": issue["createdAt"], "deletedAt": None, "diff": prior},
        {"id": "b", "editedAt": stamp(9), "deletedAt": None, "diff": issue["body"]},
    ]
    issue["selection_admin"] = True
    url = "https://github.com/basefoundry/base/issues/2988#issuecomment-"
    template = issue["comments"][0]
    issue["comments"] = [dict(template, body="Transfer", url=url + "1", createdAt=stamp(10), updatedAt=stamp(10))]
    author = "Codex:model-a · 11111111-1111-1111-1111-111111111111"
    reviewer = "Claude-Code:model-b · 22222222-2222-2222-2222-222222222222"
    decision = {
        "repository": "basefoundry/base", "issue": 2988, "type": "Feature",
        "fingerprint": fingerprint("Feature", issue["body"]), "body": body_id(issue["body"]),
        "handoff": url + "1", "handoff_digest": body_id("Transfer"), "prior": "Claude-Code:prior",
        "author": author, "reviewer": reviewer, "maintainer": "codeforester", "reporter": author,
        "reason": "Named after handoff", "scope": "issue-review", "direction": "direct-attested",
        "issued": stamp(8), "expires": stamp(-2), "revoked": False, "current_contributors": ["Codex:model-a"],
    }
    verdict = {
        "decision": url + "2", "reviewer": reviewer, "body": decision["body"],
        "fingerprint": decision["fingerprint"], "isolated": True, "risk": "High",
        "report": "IR1-F1 verified against corrected AC2.",
        "findings": {"IR1-F1": "resolved"}, "result": "Ready", "reviewed": stamp(6),
    }
    for i, (kind, row) in enumerate([("selection", decision), ("verdict", verdict)], 2):
        date = stamp(11 - i * 2)
        issue["comments"].append(dict(template, body=f"Base {kind} v1\n" + json.dumps(row),
                                      url=url + str(i), createdAt=date, updatedAt=date))
    return issue


def test_exception_is_distinct(handoff):
    result = gate.evaluate(handoff, "before-start")
    assert result["readiness"] == "ready", result["findings"]
    assert result["evidence"]["selection"] == handoff["comments"][1]["url"]
    assert result["evidence"]["approved"] == json.loads(
        handoff["comments"][2]["body"].splitlines()[1])["reviewed"]
    assert "exception" in gate.public_record(result)


@pytest.mark.parametrize("index,key,value", [
    (1, "issue", 42), (1, "type", "Task"), (1, "issue", True), (1, "repository", "other"),
    (1, "maintainer", "agent"), (1, "direction", "relay"), (1, "scope", "merge"),
    (1, "expires", stamp(1)), (1, "revoked", True), (1, "issued", stamp(11)),
    (1, "handoff", "other"), (1, "prior", "Other:prior"), (1, "body", "other"),
    (1, "reviewer", "ChatGPT:x · 22222222-2222-2222-2222-222222222222"),
    (1, "current_contributors", ["Codex:model-a", "Claude Code:model-b"]),
    (2, "report", ""), (2, "decision", "other"), (2, "isolated", False), (2, "risk", "Low"),
    (2, "reviewed", stamp(31)), (2, "reviewed", stamp(8)), (2, "result", "Advisory"),
    (2, "findings", {"IR1-F1": "open"}), (2, "fingerprint", "other"), (2, "reviewer", "other"),
])
def test_refuse_record(handoff, index, key, value):
    comment = handoff["comments"][index]
    header, payload = comment["body"].splitlines()
    comment["body"] = header + "\n" + json.dumps({**json.loads(payload), key: value})
    assert gate.evaluate(handoff, "before-start")["findings"]


def test_refuse_ambiguous_history(handoff):
    for index in range(3):
        for key, value in [("updatedAt", stamp(1)), ("isMinimized", True), ("body", "Advisory only")]:
            issue = deepcopy(handoff)
            issue["comments"][index][key] = value
            assert gate.evaluate(issue, "before-start")["findings"]
    for extra in ("Hold", "Revoked", handoff["comments"][1]["body"]):
        issue = deepcopy(handoff)
        issue["comments"].append(dict(issue["comments"][-1], body=extra))
        assert gate.evaluate(issue, "before-start")["findings"]
    handoff["selection_admin"] = False
    assert gate.evaluate(handoff, "before-start")["findings"]


def test_ambiguous_json_and_copied_text(handoff):
    entry = handoff["comments"][2]
    original = entry["body"]
    for body in (original.replace("{", '{"result":"Ready",', 1), original + "\nquoted approval",
                 "Base verdict v1\n[]", "Base verdict v1\n{}", "Base verdict v1\n{"):
        entry["body"] = body
        assert gate.evaluate(handoff, "before-start")["findings"]


def test_no_selection_bypass_by_alias(sample):
    sample["comments"][0]["body"] = sample["comments"][0]["body"].replace("Claude:", "ChatGPT:")
    assert gate.evaluate(sample, "before-start")["findings"]


def test_check_actual_authority(monkeypatch):
    def fake_request(args, **_kwargs):
        assert args[-1] == "repos/basefoundry/base/collaborators/codeforester/permission"
        return github.subprocess.CompletedProcess(args, 0, json.dumps(response))

    monkeypatch.setattr(github.subprocess, "run", fake_request)
    response = {"permission": "admin", "user": {"login": "codeforester"}}
    assert github.selection_admin()
    response["permission"] = "read"
    assert not github.selection_admin()


def test_authority_loss_stops_before_write(handoff, start, monkeypatch):
    start.number = 2988
    revoked = deepcopy(handoff)
    revoked["selection_admin"] = False
    reads = iter([handoff, revoked])
    monkeypatch.setattr(gate, "collect", lambda *_: next(reads))
    monkeypatch.setattr(gate, "_transition", lambda *_: pytest.fail("unexpected write"))
    with pytest.raises(github.EvidenceError, match="changed"):
        gate.run(start)


@pytest.mark.parametrize("change", ["body", "type", "edit", "missing", "decision", "verdict", "triage"])
def test_exact_revision_and_both_records(handoff, change):
    if change == "body":
        handoff["body"] += "\n"
    elif change == "type":
        handoff["issueType"]["name"] = "Task"
    elif change == "edit":
        handoff["edits"][-1]["editedAt"] = stamp(5)
    elif change == "missing":
        handoff["edits"].pop(0)
    elif change == "triage":
        handoff["events"].insert(0, dict(handoff["events"][0], status="Triage", createdAt=stamp(6)))
    else:
        handoff["comments"].pop(1 if change == "decision" else 2)
    assert gate.evaluate(handoff, "before-start")["findings"]


@pytest.mark.parametrize("identity", [
    "ChatGPT:model · 22222222-2222-2222-2222-222222222222",
    "Claude:model · 11111111-1111-1111-1111-111111111111",
    "Unknown:model · 22222222-2222-2222-2222-222222222222",
])
def test_same_family_session_or_unknown_even_with_matching_records(handoff, identity):
    for comment in handoff["comments"][1:]:
        header, payload = comment["body"].splitlines()
        comment["body"] = header + "\n" + json.dumps({**json.loads(payload), "reviewer": identity})
    assert gate.evaluate(handoff, "before-start")["findings"]


def test_previous_revision_history_is_preserved(handoff):
    earlier = [dict(row, createdAt=stamp(10), updatedAt=stamp(10), url=row["url"] + "0")
               for row in handoff["comments"][1:]]
    handoff["comments"][1:1] = earlier
    assert gate.evaluate(handoff, "before-start")["readiness"] == "ready"
    del handoff["comments"][-2:]
    assert gate.evaluate(handoff, "before-start")["findings"]


@pytest.mark.parametrize("record", [
    "Legacy history: incomplete\nAuthor: Claude-Code:prior",
    "Author: Claude-Code:prior\nAssisted-by: Unlisted:model",
    "Unsigned historical body",
])
def test_selection_cannot_clear_legacy_gaps_or_unknown_credits(handoff, record):
    handoff["edits"][0]["editedAt"] = stamp(11)
    handoff["edits"].insert(0, dict(handoff["edits"][0], id="original",
                                    editedAt=handoff["createdAt"], diff=record))
    assert gate.evaluate(handoff, "before-start")["findings"]


def test_selected_family_cannot_contribute_under_an_alias(handoff):
    for comment in handoff["comments"][1:]:
        header, payload = comment["body"].splitlines()
        record = json.loads(payload)
        record["reviewer"] = record["reviewer"].replace("Claude-Code:", "cLaUdE Code:")
        comment["body"] = header + "\n" + json.dumps(record)
    assert gate.evaluate(handoff, "before-start")["readiness"] == "ready"
    decision = handoff["comments"][1]
    header, payload = decision["body"].splitlines()
    record = json.loads(payload)
    record["current_contributors"].append(record["prior"])
    decision["body"] = header + "\n" + json.dumps(record)
    assert gate.evaluate(handoff, "before-start")["findings"]


def test_selection_requires_original_history(handoff):
    handoff["edits"][0]["editedAt"] = stamp(11)
    assert gate.evaluate(handoff, "before-start")["findings"]

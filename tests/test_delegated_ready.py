"""A delegated Ready record is compared with live evidence before any write."""
from argparse import Namespace
import base64
import json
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
    for url, days, text in (("checks", 4.5, readiness_output(sample)), ("record", 3, "")):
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
        "record": "record", "direction": DIRECTION, "gates": RECORDED, "checks": "checks", "main": MAIN}


@pytest.mark.parametrize(("old", "new", "message"), [
    ("Feature #42", "Task #42", "heading"), ("#42 ·", "#43 ·", "heading"), ("Medium risk", "Low risk", "heading"),
    ("Basis: review", "Basis: other", "verdict"), ("Checks: checks", "Checks: gone", "checks"),
    ("v1:sha256:", "v1:sha256:0", "fingerprint"), ("ready, ", "older, ", "Ready event"),
    ("Basis: review\n", "", "Basis"), ("Checks: checks", "Checks: checks\nChecks: checks", "exactly as documented"),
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


def edit_output(issue, *path, value=None, remove=False):
    checks = issue["comments"][1]
    start, end = checks["body"].index("{"), checks["body"].rindex("}") + 1
    output = json.loads(checks["body"][start:end])
    target = output
    for key in path[:-1]:
        target = target[key]
    if remove:
        del target[path[-1]]
    else:
        target[path[-1]] = value
    checks["body"] = checks["body"][:start] + json.dumps(output) + checks["body"][end:]


@pytest.mark.parametrize(("path", "value"), [
    (("schema_version",), 2), (("command",), "gh issue list"), (("status",), "error"), (("error",), {"type": "x"}),
    (("extra",), 1), (("data",), None), (("data", "mode"), "before-start"), (("data", "readiness"), "not_ready"),
    (("data", "findings"), ["Set a native assignee."]), (("data", "issue_number"), 43),
    (("data", "repository"), "other/base"), (("data", "issue_type"), "Task"),
    (("data", "fingerprint"), "v1:sha256:" + "0" * 64), (("data", "body", "status"), "error"),
    (("data", "project", "status"), "error"), (("data", "project", "number"), 11),
    (("data", "project", "missing_fields"), ["x"]), (("data", "project", "fields", "risk_tier"), "Low"),
    (("data", "project"), None), (("data", "assignees"), []), (("data", "assignees"), [None]),
    (("data", "labels"), "enhancement"), (("data", "open_dependencies"), ["basefoundry/base#6"]),
    (("data", "evidence"), {"verdict": "x"}), (("data", "project", "requested"), False),
    (("data", "project", "owner"), "other"), (("data", "project", "fields", "status"), "Ready"),
    (("data", "project", "fields", "area"), None), (("data", "project", "fields", "priority"), ""),
    (("data", "project", "fields", "effort"), None), (("data", "project", "fields", "field_source"), None),
    (("data", "project", "fields", "extra"), "x"), (("data", "assignees"), "owner"), (("data", "assignees"), [""]),
    (("data", "assignees"), {"owner": 1}), (("data", "labels"), [1]), (("data", "open_dependencies"), {}),
    (("data", "project", "fields", "area"), {"name": "CLI"}), (("data", "project", "fields", "effort"), ["Small"]),
    (("data", "project", "fields", "priority"), 1), (("data", "project", "fields", "start_date"), 20261001),
    (("schema_version",), True), (("data", "issue_number"), 42.0), (("data", "project", "requested"), 1),
])
def test_checks_must_be_a_passing_result_for_this_issue(issue, path, value):
    edit_output(issue, *path, value=value)
    assert any("checks" in finding for finding in findings(issue))


@pytest.mark.parametrize("path", [
    ("schema_version",), ("error",), ("data", "mode"), ("data", "findings"), ("data", "body"),
    ("data", "project", "missing_fields"), ("data", "assignees"), ("data", "labels"), ("data", "evidence"),
    ("data", "open_dependencies"), ("data", "project", "requested"), ("data", "project", "fields", "effort"),
])
def test_checks_must_be_the_full_output(issue, path):
    edit_output(issue, *path, remove=True)
    assert any("checks" in finding for finding in findings(issue))


@pytest.mark.parametrize("change", ["second result", "text after", "repeated key", "same second as Ready"])
def test_ambiguous_checks_stop(issue, change):
    checks = issue["comments"][1]
    if change == "second result":
        checks["body"] += checks["body"].replace('"status": "ok"', '"status": "error"')
    elif change == "text after":
        checks["body"] += "The second run failed."
    elif change == "repeated key":
        checks["body"] = checks["body"].replace('"findings": []', '"findings": ["Open"], "findings": []')
    else:
        checks.update(createdAt=issue["events"][0]["createdAt"], updatedAt=issue["events"][0]["createdAt"])
    assert any("checks" in finding for finding in findings(issue))


@pytest.mark.parametrize("heading", [
    " · High risk · Medium effort", " · Medium effort · High risk", " Medium risk",
    " · Medium risk\nFeature #42 · High risk", " · Medium risk\n### Feature #42 · High risk",
])
def test_unclear_reviewed_risk_uses_the_high_gate(issue, heading):
    review = issue["comments"][0]
    review["body"] = review["body"].replace(" · Medium risk", heading)
    assert any("gate for this risk requires Ramesh" in finding for finding in findings(issue))


REAL_HIGH = "__Feature #42 · High risk__\n\nPrevious assessment:\n"


@pytest.mark.parametrize("start", [
    REAL_HIGH + "<pre>\nFeature #42 · Medium risk\n</pre>\n", REAL_HIGH + "<pre>\n\nFeature #42 · Medium risk\n",
    REAL_HIGH + "\nFeature #42 · Medium risk\n", "<!--\n\nFeature #42 · Medium risk\n",
    "> Previous assessment:\nFeature #42 · Medium risk\n", "~~~\n\nFeature #42 · Medium risk\n",
    "**Feature #42** · high RISK\n\nFeature #42 · Medium risk\n", "Feature #42 · Medium risk\n\n",
    "Risk assessment: High\n\nFeature #42 · Medium risk\n",
    "Previous: #42\u2028High risk\n\nFeature #42 · Medium risk\n",
    "### Previous assessment\nFeature #42 · Medium risk\nAuthor omitted\nReviewer omitted\n\n"
    "### Current assessment\nFeature #42\nRisk assessment: High\n",
])
def test_only_the_attribution_block_states_the_reviewed_risk(issue, start):
    review = issue["comments"][0]
    review["body"] = start + review["body"].split("\n", 1)[1]
    assert any("gate for this risk requires Ramesh" in finding for finding in findings(issue))


@pytest.mark.parametrize("before", ["# Independent issue review\n", "### Review · round 1\n\nPosted unchanged.\n\n",
                                    "#  Odd   heading ##\n\n"])
@pytest.mark.parametrize("delegated", [True, False])
def test_ordinary_review_headings_do_not_block_a_start(issue, before, delegated):
    issue["comments"][0]["body"] = before + issue["comments"][0]["body"]
    if not delegated:
        issue["comments"].pop()
    assert not findings(issue)


@pytest.mark.parametrize("copy", ["```\n{}\n```", "<!-- {} -->", "> {}"])
def test_a_quoted_heading_is_not_the_reviewed_risk(issue, copy):
    review = issue["comments"][0]
    quoted = copy.format("Feature #42 · Medium risk")
    review["body"] = f"### Feature #42 · High risk\n{quoted}\n" + review["body"].split("\n", 1)[1]
    assert any("requires Ramesh" in finding or "Type" in finding for finding in findings(issue))


def test_planning_fields_can_change_after_ready(issue):
    issue["fields"].update(priority="Low", area="Docs", start_date=None)
    issue["labels"], issue["assignees"] = ["documentation"], ["another"]
    assert not findings(issue)


def close_dependency_after_checks(issue, kind):
    issue["dependencies"] = [{"state": "OPEN", "number": 6, "repository": {"nameWithOwner": delegation.REPO}}]
    issue["body"] = BODY.replace("CLI exit status.", f"Blocked by #6 ({kind}): contract.")
    digest = fingerprint("Feature", issue["body"])
    issue["dependencies"][0]["state"] = "OPEN" if kind == "implementation" else "CLOSED"
    issue["comments"][1]["body"] = readiness_output(issue)
    if kind == "review":  # A result that the command could not have printed as passing.
        edit_output(issue, "data", "open_dependencies", value=["basefoundry/base#6"])
    for comment in issue["comments"]:
        comment["body"] = comment["body"].replace(fingerprint("Feature", BODY), digest)
    issue["dependencies"][0]["state"] = "CLOSED"


@pytest.mark.parametrize("kind", ["implementation", "review"])
def test_a_closed_dependency_is_judged_by_its_state_at_the_checks(issue, kind):
    close_dependency_after_checks(issue, kind)
    assert bool(findings(issue)) == (kind == "review")


@pytest.mark.parametrize("extra", [
    "Delegated Ready for Feature #43 · High risk", "> Delegated Ready for Feature #42 · Medium risk",
    "delegated ready for feature #42", "__Delegated Ready for Feature #43 · High risk__", "Note: checked twice.", "",
])
def test_a_record_has_only_the_documented_lines(issue, extra):
    record = issue["comments"][-1]
    record["body"] = record["body"].replace("\n", f"\n{extra}\n", 1)
    assert any("exactly as documented" in finding for finding in findings(issue))
    record["body"] = record["body"].replace(f"\n{extra}\n", "\n", 1) + f"\n{extra or 'x'}"
    assert any("no other lines" in finding for finding in findings(issue))


PARTLY_BOLD = "**Delegated Ready** for Feature #42 · High risk"


@pytest.mark.parametrize("heading", [
    PARTLY_BOLD, "Delegated&nbsp;Ready for Feature #42", "<b>Delegated</b> _Ready_ for Task #42",
    "Correction: Delegated Ready for Feature #42 · High risk", "D\u200belegated Ready for Feature #42",
])
def test_a_second_record_is_found_in_any_decoration(issue, heading):
    record = issue["comments"][-1]
    second = heading + "\n" + record["body"].split("\n", 1)[1]
    issue["comments"].append({**record, "url": "second", "body": second})
    assert any("repeated delegated Ready records" in finding for finding in findings(issue))


@pytest.mark.parametrize("separator", ["\r", "\u2028", "\u2029", "\x0b", "\x85"])
def test_a_record_has_only_ordinary_line_breaks(issue, separator):
    record = issue["comments"][-1]
    record["body"] = record["body"].replace("\n", f"{separator}__Delegated Ready for Feature #43 · High risk__\n", 1)
    assert any("ordinary line breaks" in finding for finding in findings(issue))


def test_a_record_can_use_windows_line_breaks(issue):
    issue["comments"][-1]["body"] = issue["comments"][-1]["body"].replace("\n", "\r\n")
    assert not findings(issue)


@pytest.mark.parametrize("heading", ["__{}__", "<b>{}</b>", "> **{}**"])
def test_a_decorated_record_is_not_ignored(issue, heading):
    record = issue["comments"][-1]
    first, rest = record["body"].split("\n", 1)
    record["body"] = f"{heading.format(first)}\n{rest}"
    assert any("heading" in finding for finding in findings(issue))


@pytest.mark.parametrize("change", ["decision with a revision", "marker with another direction"])
def test_the_two_authorities_cannot_be_mixed(issue, change):
    record = issue["comments"][-1]
    if change == "decision with a revision":
        record["body"] = record["body"].replace(DIRECTION, delegation.TEMPORARY_DIRECTION)
    else:
        record["body"] = record["body"].replace(RECORDED, delegation.TEMPORARY)
    assert any("temporary v1.12.0 decision" in finding for finding in findings(issue))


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


def spoil_evidence(issue, change):
    review, checks, record = issue["comments"]
    fields = ("data", "project", "fields")
    outputs = {
        "failed checks": [(("data", "findings"), ["Set a native assignee."])],
        "no assignee": [(("data", "assignees"), [])],
        "text assignees": [(("data", "assignees"), "owner"), (("data", "labels"), "enhancement")],
        "mapped area": [((*fields, "area"), {"name": "CLI"})],
    }
    headings = {
        "high risk review": "Feature #42 · High risk · Medium effort",
        "quoted risk": "### Feature #42 · High risk\n```\nFeature #42 · Medium risk\n```",
        "copied block": "### Previous assessment\nFeature #42 · Medium risk\nAuthor omitted\nReviewer omitted\n\n"
                        "### Current assessment\nFeature #42\nRisk assessment: High",
        "copied risk": REAL_HIGH + "<pre>\nFeature #42 · Medium risk\n</pre>",
    }
    second = {"two headings": "Delegated Ready for Feature #43 · High risk",
              "bold heading": "__Delegated Ready for Feature #43 · High risk__"}
    separators = {"carriage return": "\r", "line separator": "\u2028"}
    for path, value in outputs.get(change, []):
        edit_output(issue, *path, value=value)
    if change in headings:
        review["body"] = review["body"].replace("Feature #42 · Medium risk", headings[change])
    elif change in second:
        record["body"] = record["body"].replace("\n", f"\n{second[change]}\n", 1)
    elif change in separators:
        record["body"] = record["body"].replace("\n", f"{separators[change]}{second['bold heading']}\n", 1)
    elif change == "partly bold record":
        issue["comments"].append({**record, "url": "second",
                                  "body": f"{PARTLY_BOLD}\n" + record["body"].split("\n", 1)[1]})
    elif change == "two results":
        checks["body"] *= 2
    elif change == "missing field":
        edit_output(issue, *fields, "area", remove=True)
    elif change == "review dependency":
        close_dependency_after_checks(issue, "review")
    elif change == "temporary decision":
        record["body"] = record["body"].replace(DIRECTION, delegation.TEMPORARY_DIRECTION)


@pytest.mark.parametrize("closed_at", [None, RECORDED, AT_READY, MAIN, "opened later", "failed checks", "two results",
                                       "high risk review", "temporary decision", "no history", "no assignee",
                                       "missing field", "quoted risk", "two headings", "copied risk", "bold heading",
                                       "text assignees", "mapped area", "review dependency", "copied block",
                                       "carriage return", "line separator", "partly bold record"])
def test_start_reads_gates_from_main_and_never_writes_when_closed(issue, monkeypatch, capsys, closed_at):
    direction = issue.pop("delegation")["direction"]
    ready_at = issue["events"][0]["createdAt"]
    spoil_evidence(issue, closed_at)
    writes, console = [], Terminal()

    def api(path):
        if path.startswith("contents/base_manifest.yaml?ref="):
            text = MANIFEST.replace("false", "true") if path.endswith(str(closed_at)) else MANIFEST
            return {"content": base64.b64encode(text.encode()).decode()}
        # A revision merged after Ready is ahead of main as it was then.
        position = "behind" if closed_at == "opened later" else "ahead"
        history = [] if closed_at == "no history" else [{"sha": AT_READY}]
        return {"issues/comments/70": {"html_url": DIRECTION, "user": {"login": "codeforester"},
                                       "created_at": direction["created"], "updated_at": direction["created"],
                                       "body": direction["body"]},
                "commits/main": {"sha": MAIN},
                f"commits?sha={MAIN}&until={ready_at}&per_page=1": history,
                f"compare/{RECORDED}...{AT_READY}": {"status": position}}[path]

    monkeypatch.setattr(delegation, "_api", api)
    monkeypatch.setattr(gate, "collect", lambda *_: issue)
    monkeypatch.setattr(gate, "_transition", writes.append)
    monkeypatch.setattr("sys.stdin", Terminal(f"confirm 42 {body_id(BODY)[:12]}\n"))
    monkeypatch.setattr("sys.stderr", console)
    monkeypatch.setattr("sys.argv", ["issue_readiness", "42", "--mode", "before-start", "--start",
                                     "--format", "json"])
    assert gate.main() == (closed_at is not None)
    output = json.loads(capsys.readouterr().out)
    assert output["status"] == ("ok" if closed_at is None else "error")
    assert bool(writes) == (closed_at is None)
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

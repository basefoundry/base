"""Check the two explicit issue-only records for a selected prior author."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
import hashlib
import json
from pathlib import Path
import re
from uuid import UUID

from .issue_fingerprint import fingerprint
from .issue_structure import visible_prose
from .readiness_github import EvidenceError, REPO, Row

FAMILIES = Path(__file__).resolve().parents[3] / "governance/tool-families.v1.json"
DECISION = """repository issue type fingerprint body handoff handoff_digest prior author reviewer maintainer
reporter reason scope direction issued expires revoked current_contributors"""
VERDICT = "decision reviewer body fingerprint isolated risk findings result reviewed report"


def _require(condition: bool, hint: str) -> None:
    if not condition:
        raise EvidenceError("Prior-author selection: " + hint)


def family_map() -> dict[str, str]:
    """One trusted alias table. Preserve raw credits in the evidence."""
    try:
        groups = json.loads(FAMILIES.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise EvidenceError("Restore the trusted tool family map.") from exc
    _require(isinstance(groups, list) and len(groups) >= 2, "check the tool families.")
    aliases = {}
    for group in groups:
        _require(isinstance(group, list) and bool(group), "check the tool family.")
        for name in group:
            _require(isinstance(name, str) and bool(name.strip()) and name.casefold() not in aliases,
                     "resolve missing or ambiguous tool aliases.")
            aliases[name.casefold()] = group[0]
    return aliases


def _family(credit: str, aliases: dict[str, str]) -> str:
    tool, sep, model = credit.partition(":")
    _require(bool(sep and re.fullmatch(r"[\w.-]+", model)) and tool.casefold() in aliases,
             "resolve the unknown tool or missing model.")
    return aliases[tool.casefold()]


def _identity(value: str) -> tuple[str, str]:
    credit, _, session = value.partition(" · ")
    _require(bool(re.fullmatch(r"[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}", session))
             and UUID(session).int != 0, "supply the actual model and session.")
    return credit, session


def _unique(pairs: list[tuple[str, object]]) -> Row:
    obj = dict(pairs)
    _require(len(obj) == len(pairs), "remove duplicate JSON keys.")
    return obj


def _record(comment: Row, marker: str, schema: str, special: tuple[str, ...]) -> Row:
    header, _, payload = comment["body"].replace("\r\n", "\n").partition("\n")
    _require(header == marker, "require an explicit selection followed by a separate verdict.")
    try:
        record = json.loads(payload, object_pairs_hook=_unique)
    except (ValueError, RecursionError) as exc:
        raise EvidenceError("Malformed prior-author selection or verdict.") from exc
    _require(isinstance(record, dict) and set(record) == set(schema.split()), "check the exact v1 fields.")
    _require(all(isinstance(v, str) and v.strip() for k, v in record.items() if k not in special),
             "complete the required text fields.")
    return record


def _time(value: str) -> datetime:
    try:
        instant = datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    except ValueError as exc:
        raise EvidenceError("Supply UTC selection and review times.") from exc
    _require(instant.strftime("%Y-%m-%dT%H:%M:%SZ") == value, "use canonical UTC timestamps.")
    return instant


def _roles(issue: Row, decision: Row) -> None:
    aliases = family_map()
    author, writer = _identity(decision["author"])
    reviewer, reader = _identity(decision["reviewer"])
    selected = _family(reviewer, aliases)
    _require(writer != reader and selected != _family(author, aliases)
             and selected == _family(decision["prior"], aliases), "require a different prior author family.")
    text = visible_prose(issue["body"])
    _require(re.findall(r"^Author: (.+)$", text, re.M) == [author], "verify the accountable author.")
    signatures = re.findall(r"^Assisted-by: (.+)$", text, re.M)
    current = decision["current_contributors"]
    _require(isinstance(current, list) and all(isinstance(c, str) for c in current)
             and author in current and set(current) <= set(signatures) and decision["prior"] in signatures
             and len(current) == len(set(current)),
             "reconcile the original and current credits.")
    for credit in signatures:
        _family(credit, aliases)
    _require(all(_family(c, aliases) != selected for c in current), "exclude every current contributor.")


def _history(issue: Row, decision: Row, issued: datetime) -> None:
    edits = sorted(issue["edits"], key=lambda edit: edit["editedAt"])
    _require(all(edit["diff"] and not edit["deletedAt"] for edit in edits),
             "restore the entire contribution history.")
    _require(len(edits) >= 2 and edits[-1]["diff"] == issue["body"]
             and _time(edits[-1]["editedAt"]) < issued, "verify prior and current revisions before selection.")
    earlier = [visible_prose(e["diff"]) for e in edits[:-1]]
    prior = decision["prior"]
    _require(any(re.findall(r"^Author: (.+)$", text, re.M) == [prior] for text in earlier),
             "verify earlier authorship in the recorded history.")
    # No newly credited assistant may be silently omitted from the current list.
    history = {credit for text in earlier for credit in re.findall(r"^(?:Author|Assisted-by): (.+)$", text, re.M)}
    retained = set(re.findall(r"^Assisted-by: (.+)$", visible_prose(issue["body"]), re.M))
    _require(retained <= history.union(decision["current_contributors"]),
             "account for all newly credited contributors.")
    _require([e.get("status") for e in issue["events"] if _time(e["createdAt"]) >= issued] == ["Ready"],
             "renew the decision after a lifecycle or Type change.")


def selected_review(issue: Row, ready: Row, days: int) -> Row:
    """Only a complete, ordered exchange can qualify. The caller checks channel provenance."""
    comments = issue["comments"]
    selection, review = comments[-2:]
    decision = _record(selection, "Base selection v1", DECISION, ("issue", "revoked", "current_contributors"))
    verdict = _record(review, "Base verdict v1", VERDICT, ("isolated", "findings"))
    kind = issue["issueType"]["name"]
    digest = hashlib.sha256(issue["body"].encode()).hexdigest()
    pin = fingerprint(kind, issue["body"])
    _require(decision["repository"] == REPO and isinstance(decision["issue"], int)
             and not isinstance(decision["issue"], bool)
             and decision["issue"] == issue["number"] and decision["type"] == kind
             and decision["body"] == verdict["body"] == digest
             and decision["fingerprint"] == verdict["fingerprint"] == pin,
             "require the exact repository, issue, Type, fingerprint and body.")
    _require(issue.get("selection_admin") is True and decision["maintainer"] == "codeforester"
             and decision["reporter"] == decision["author"] and decision["scope"] == "issue-review"
             and decision["direction"] == "direct-attested" and decision["revoked"] is False,
             "verify the maintainer, direct instruction, scope and revocation.")
    _roles(issue, decision)
    issued, reviewed = _time(decision["issued"]), _time(verdict["reviewed"])
    _history(issue, decision, issued)
    links = [c for c in comments[:-2] if c["url"] == decision["handoff"]]
    _require(len(links) == 1 and _time(links[0]["createdAt"]) < issued
             and hashlib.sha256(links[0]["body"].encode()).hexdigest() == decision["handoff_digest"],
             "bind the exact handoff comment before the decision.")
    _require(issued <= _time(selection["createdAt"]) < reviewed <= _time(review["createdAt"])
             < _time(ready["createdAt"]) <= datetime.now(timezone.utc)
             < min(_time(decision["expires"]), reviewed + timedelta(days=days)),
             "check decision, review, Ready ordering and expiry.")
    _require(verdict["decision"] == selection["url"] and verdict["reviewer"] == decision["reviewer"]
             and verdict["isolated"] is True and verdict["risk"] == issue["fields"]["risk_tier"]
             and verdict["result"] == "Ready", "require the selected isolated reviewer's current Ready result.")
    findings = verdict["findings"]
    _require(isinstance(findings, dict) and all(
        re.fullmatch(r"[A-Za-z0-9._-]+", k) and v in ("resolved", "withdrawn") for k, v in findings.items()
    ), "reconcile the finding dispositions.")
    return {"selection": selection["url"], "verdict": review["url"], "approved": verdict["reviewed"],
            "reviewed_risk": verdict["risk"], "fingerprint": pin, "Author": decision["author"],
            "Reviewer": decision["reviewer"], "handoff": decision["handoff"],
            "review_route": "prior_author_exception"}

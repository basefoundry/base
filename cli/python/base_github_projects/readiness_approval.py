"""Compare attributable decisions to current evidence. Never infer approval from a login."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
import hashlib
import re

from .issue_fingerprint import fingerprint
from .readiness_github import EvidenceError, Row

CUTOVER = "2026-12-09T12:10:52Z"
STATUS = "ProjectV2ItemStatusChangedEvent"
# #2704 S3 step 8, issuecomment-7243136346. Later assessments supersede migration values.
IN_FLIGHT = {2518, 2519, 2556, 2557, 2558, 2559, 2564, 2565, 2566, 2567, 2569, 2575,
             2585, 2594, 2600, 2601, 2637, 2638, 2639, 2640, 2641, 2642, 2643, 2644, 2645, 2704}


def _body_id(body: str) -> str:
    return hashlib.sha256(body.encode("utf-8")).hexdigest()


def historical_contract(issue: Row, record: Row) -> bool:
    """The 9 December exception must be proven from issue and Project history."""
    if record.get("basis") != "existing-set" or issue["createdAt"] > CUTOVER:
        return False
    events = issue["events"]
    prior = [e for e in events if e["createdAt"] <= CUTOVER]
    statuses = [e for e in prior if e["__typename"] == STATUS]
    lifecycle = [e for e in prior if e["__typename"] in ("ClosedEvent", "ReopenedEvent")]
    if lifecycle and lifecycle[-1]["__typename"] == "ClosedEvent":
        return False
    if not statuses or statuses[-1]["status"] not in ("Ready", "In Progress", "In Review"):
        return False
    if statuses[-1]["id"] != record.get("decision_event"):
        return False
    return not any(e["createdAt"] > CUTOVER and e.get("status") in ("Triage", "Backlog")
                   for e in events)


def _ready(issue: Row, record: Row) -> Row:
    statuses = [e for e in issue["events"] if e["__typename"] == STATUS]
    if not statuses or statuses[-1]["status"] != "Ready":
        raise EvidenceError("Verify the most recent Project #10 Ready transition.")
    event = statuses[-1]
    if (event["wasAutomated"] is not False or (event["actor"] or {}).get("login") != "codeforester"
            or event["id"] != record.get("ready_event") or record.get("maintainer") != "Ramesh"):
        raise EvidenceError("Confirm the exact maintainer Ready event and attribution.")
    return event


def _verdict(issue: Row, record: Row, ready: Row) -> str:
    url = record.get("verdict")
    comments = [c for c in issue["comments"] if c["url"] == url]
    if len(comments) != 1:
        raise EvidenceError("Supply the independent Ready verdict URL on this issue.")
    comment = comments[0]
    text = comment["body"]
    if (comment["isMinimized"] or comment["updatedAt"] != comment["createdAt"]
            or (comment["author"] or {}).get("login") != "codeforester"):
        raise EvidenceError("Reconcile the changed, hidden or unattributed verdict.")
    stamp = comment["createdAt"]
    approved = datetime.fromisoformat(stamp.replace("Z", "+00:00"))
    now = datetime.now(timezone.utc)
    days = record.get("freshness_days", 30)
    if not isinstance(days, int) or isinstance(days, bool) or days <= 0:
        raise EvidenceError("Require a positive freshness period.")
    if days != 30 and not record.get("override_source"):
        raise EvidenceError("Confirm the repository freshness override.")
    if stamp > ready["createdAt"] or not approved <= now < approved + timedelta(days=days):
        raise EvidenceError("Renew the expired or out-of-order independent verdict before Ready.")
    reviewer = record.get("reviewer", "")
    author = record.get("author", "")
    if (not author or not reviewer or author.split(":")[0].casefold() == reviewer.split(":")[0].casefold()
            or record.get("eligible") is not True or record.get("findings_resolved") is not True):
        raise EvidenceError("Verify reviewer independence, full contribution history and resolved findings.")
    pins = re.findall(r"^Verdict: Ready at (v1:sha256:[0-9a-f]{64})$", text, re.M)
    if len(pins) != 1 or pins[0] != record.get("fingerprint"):
        raise EvidenceError("Verify the original independent Ready verdict and v1 fingerprint.")
    identities = [author, reviewer, record.get("review_session"), record["type"]]
    if any(not token or token not in text for token in identities):
        raise EvidenceError("Reconcile verdict Type, author, reviewer and session provenance.")
    return stamp


def _continuity(issue: Row, record: Row, since: str, historical: bool) -> None:
    if any(e["createdAt"] >= since and e["__typename"] != STATUS for e in issue["events"]):
        raise EvidenceError("Reconcile Type, closure or Project history changes since approval.")
    if any(e["createdAt"] >= since and e.get("status") in ("Triage", "Backlog") for e in issue["events"]):
        raise EvidenceError("Require a fresh review after the return to Triage.")
    edits = sorted(issue["edits"], key=lambda e: e["editedAt"])
    if any(e["deletedAt"] or not e["diff"] for e in edits):
        raise EvidenceError("Restore missing issue edit history.")
    earlier = [e for e in edits if e["editedAt"] < since]
    later = [e for e in edits if e["editedAt"] >= since]
    if later and not earlier:
        raise EvidenceError("Missing original approved body. Reconcile the edit chain.")
    body = earlier[-1]["diff"] if earlier else issue["body"]
    if record.get("body_sha256") != _body_id(body):
        raise EvidenceError("Check the original approved issue body digest.")
    if not historical and fingerprint(record["type"], body) != record["fingerprint"]:
        raise EvidenceError("Recheck the original Type and fingerprint against issue history.")
    links = record.get("edits", [])
    if len(links) != len(later):
        raise EvidenceError("Account for every edit since the original decision.")
    for edit, link in zip(later, links):
        _link(record["type"], body, edit, link, historical)
        body = edit["diff"]
    if body != issue["body"]:
        raise EvidenceError("The edit chain does not reach the live issue body.")


def _link(kind: str, before: str, edit: Row, link: Row, historical: bool) -> None:
    after = edit["diff"]
    if (edit["id"] != link.get("event") or link.get("effect") != "lightweight"
            or not link.get("authorization") or not link.get("reason")):
        raise EvidenceError("Verify lightweight classification, rationale and authorization for every edit.")
    if link.get("challenged") is not False and not (
            link.get("resolution") and link.get("reviewer_acknowledgment")):
        raise EvidenceError("Resolve the challenge with reviewer acknowledgment.")
    if link.get("before") != _body_id(before) or link.get("after") != _body_id(after):
        raise EvidenceError("Reconcile the exact before and after body digests.")
    if not historical and (link.get("old") != fingerprint(kind, before)
                           or link.get("new") != fingerprint(kind, after)):
        raise EvidenceError("Reconcile both v1 fingerprints for the lightweight edit.")


def approval_errors(issue: Row, mode: str, record: Row, digest: str | None, historical: bool) -> list[str]:
    fields = issue["fields"]
    errors = []
    needs_proof = mode == "before-start" or issue["number"] in IN_FLIGHT or "risk_source" in record
    if fields["field_source"] and needs_proof:
        if record.get("risk_source") != "assessment" or fields["risk_tier"] != record.get("risk_tier"):
            errors.append("Confirm a genuine current Risk assessment. Record-only values cannot qualify.")
    if mode != "before-start" and not historical:
        return errors
    if not record or record.get("issue_id") != issue["id"] or record.get("type") != (
            issue["issueType"] or {}).get("name"):
        return errors + ["Reconcile the issue, native Type and attributable maintainer evidence."]
    if not historical and (not digest or record.get("basis") != "independent"):
        return errors + ["Require a current independent verdict for the supported common contract."]
    try:
        event = _ready(issue, record)
        since = CUTOVER if historical else _verdict(issue, record, event)
        _continuity(issue, record, since, historical)
    except EvidenceError as exc:
        errors.append(str(exc))
    return errors


def decisions(_number: int) -> Row:
    """Fail closed until a trusted source for human determinations is configured."""
    return {}

"""Compare attributable decisions to current evidence. Never infer approval from a login."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
import hashlib
import re

from .delegation import verify_start
from .authorship import check_history, original_owner
from .issue_fingerprint import fingerprint
from .issue_structure import visible_prose
from .issue_selection import selected_review
from .readiness_github import EvidenceError, Row, _project

CUTOVER = "2026-12-09T12:10:52Z"
STATUS = "ProjectV2ItemStatusChangedEvent"
# #2704 S3 step 8, issuecomment-7243136346. Later assessments supersede migration values.
IN_FLIGHT = {2518, 2519, 2556, 2557, 2558, 2559, 2564, 2565, 2566, 2567, 2569, 2575,
             2585, 2594, 2600, 2601, 2637, 2638, 2639, 2640, 2641, 2642, 2643, 2644, 2645, 2704}


def _body_id(body: str) -> str:
    return hashlib.sha256(body.encode("utf-8")).hexdigest()


def historical_event(issue: Row) -> Row | None:
    """Require evidence of both open state and a qualifying status at the decision."""
    if issue["createdAt"] > CUTOVER:
        return None
    prior = [e for e in issue["events"] if e["createdAt"] <= CUTOVER]
    statuses = [e for e in prior if e["__typename"] == STATUS]
    lifecycle = [e for e in prior if e["__typename"] in ("ClosedEvent", "ReopenedEvent")]
    if lifecycle and lifecycle[-1]["__typename"] == "ClosedEvent":
        return None
    if not statuses or statuses[-1]["status"] not in ("Ready", "In Progress", "In Review"):
        return None
    if any(e["createdAt"] > CUTOVER and e.get("status") in ("Triage", "Backlog") for e in issue["events"]):
        return None
    return statuses[-1]


def _ready(issue: Row, delegated: bool = False) -> Row:
    statuses = [e for e in issue["events"] if e["__typename"] == STATUS]
    if not statuses or statuses[-1]["status"] != "Ready":
        raise EvidenceError("Verify the most recent Project #10 Ready transition.")
    event = statuses[-1]
    if (not re.fullmatch(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z", event["createdAt"])
            or not event.get("id") or not event.get("project") or not _project(event)
            or any(e["createdAt"] >= event["createdAt"] for e in statuses[:-1])):
        raise EvidenceError("Reconcile ambiguous Ready history on Project #10.")
    if event["wasAutomated"] is not False or (not delegated and (event["actor"] or {}).get("login") != "codeforester"):
        raise EvidenceError("Reconcile the automated or unattributed Ready event.")
    if datetime.fromisoformat(event["createdAt"].replace("Z", "+00:00")) > datetime.now(timezone.utc):
        raise EvidenceError("Reconcile the future Ready timestamp.")
    return event


def _trusted_channel(comment: Row) -> bool:
    # Only a provenance prerequisite. This account is shared.
    return (comment["isMinimized"] is False and comment["updatedAt"] == comment["createdAt"]
            and (comment["author"] or {}).get("login") == "codeforester")


def _single(pattern: str, text: str, name: str) -> str:
    matches = re.findall(pattern, text, re.M)
    if len(matches) != 1:
        raise EvidenceError(f"Reconcile missing or conflicting {name}.")
    return matches[0]


def _roles(text: str, issue: Row) -> Row:
    body = visible_prose(issue["body"])
    identities = {}
    for label in ("Author", "Reviewer"):
        match = _single(rf"^{label}[: ]+([\w. -]+:[\w.-]+ · [0-9a-f-]{{36}})\.?$",
                        text, f"{label} model and session")
        identities[label] = match
    author, reviewer = identities["Author"], identities["Reviewer"]
    if _single(r"^Author: (.+)$", body, "accountable author") != author.split(" · ")[0]:
        raise EvidenceError("Reconcile the reviewed and current author.")
    if author.split()[-1] == reviewer.split()[-1]:
        raise EvidenceError("Require a separate reviewer session.")
    edits = sorted(issue["edits"], key=lambda edit: edit["editedAt"])
    records = [visible_prose(edit["diff"] or "") for edit in edits] + [body]
    selection = re.findall(r"^Maintainer selection: (.*)$", text, re.M)
    if check_history(records, reviewer, selection, f"#{issue['number']}"):
        identities["legacy_history"] = "incomplete"
        identities["maintainer_selection"] = selection[0]
    if edits and edits[0]["editedAt"] == issue["createdAt"]:
        owner = original_owner(records[0])
        if owner and owner != author.split(" · ")[0]:
            identities["original_author"] = owner
    return identities


_SELF_REVIEW = re.compile(
    r"Self-review: (Feature|Task|Bug) #([1-9][0-9]*) at (v1:sha256:[a-f0-9]{64})\n"
    r"Author: ([\w.-]+:[\w.-]+) · ([a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12})\n"
    r"Rules: (v1@[a-f0-9]{40})\nDate: (\d{4}-\d\d-\d\d)\n"
    r"Risk: (Low|Medium) — (\S[^\n]*)\nScope: (\S[^\n]*)\nReversal: (\S[^\n]*)\n"
    r"Checks: PASS (https://github.com/basefoundry/base/\S+) — (\S[^\n]*)\n"
    r"Independent triggers: none\nFindings: none\nSelf-review result: Ready\n?"
)


def _routine_history(issue: Row) -> bool:
    # Never switch an existing loop, a return from Ready or an amended contract.
    if (issue.get("author") or {}).get("login") != "codeforester":
        return False
    if len(issue["comments"]) != 1 or issue.get("lastEditedAt"):
        return False
    if any(e["editedAt"] != issue["createdAt"] or e["deletedAt"] or e["diff"] != issue["body"]
           for e in issue["edits"]):
        return False
    statuses = [e["status"] for e in issue["events"] if e["__typename"] == STATUS]
    return (statuses.count("Ready") == 1 and not set(statuses) & {"In Progress", "In Review", "Done"}
            and all(e["__typename"] in (STATUS, "IssueTypeAddedEvent") for e in issue["events"]))


def _self_review(issue: Row, ready: Row, days: int) -> Row:
    comments = issue["comments"]
    if len(comments) > 1 and any(c["body"].startswith("Self-review: ") for c in comments):
        raise EvidenceError("Additional discussion on a self-review. Surface it to the maintainer in chat "
                            "and obtain independent review before starting.")
    activation = issue.get("activation")
    if not activation or not _routine_history(issue):
        raise EvidenceError("Supply the independent issue verdict on GitHub.")
    comment = issue["comments"][0]
    match = _SELF_REVIEW.fullmatch(comment["body"].replace("\r\n", "\n"))
    if not match or not _trusted_channel(comment):
        raise EvidenceError("Require a complete unedited self-review or independent review.")
    kind, number, digest, author, session, rules, date, risk, rationale, scope, reversal, link, checks = match.groups()
    stamp = comment["createdAt"]
    now = datetime.now(timezone.utc)
    approved = datetime.fromisoformat(stamp.replace("Z", "+00:00"))
    expires = datetime.fromisoformat(activation["until"].replace("Z", "+00:00"))
    since = datetime.fromisoformat(activation["since"].replace("Z", "+00:00"))
    created = datetime.fromisoformat(issue["createdAt"].replace("Z", "+00:00"))
    if not (since < created < approved <= now < min(expires, approved + timedelta(days=days))
            and stamp < ready["createdAt"] and date == stamp[:10]):
        raise EvidenceError("Require current prospective activation and a fresh self-review before Ready.")
    body = issue["body"]
    assistants = re.findall(r"^Assisted-by: (\S+)", body, re.M)
    if (kind != issue["issueType"]["name"] or number != str(issue["number"])
            or digest != fingerprint(kind, body) or rules != activation["rules"]
            or risk != issue["fields"]["risk_tier"]):
        raise EvidenceError("Recheck Type, issue, fingerprint, rule version and assessed risk.")
    if ("Legacy history: incomplete" in body.splitlines()
            or _single(r"^Author: (\S+)$", body, "author") != author
            or assistants != [author] or issue["fields"]["area"] in {
                "Development Governance", "Security & Trust", "Release & Distribution", "Provisioning",
                "CI", "Security", "Setup", "Packaging"}
            or {label.casefold() for label in issue["labels"]} & {
                "ci", "security", "urgent", "breaking", "external", "area: release"}):
        raise EvidenceError("Verify the contract and obtain independent review for stricter or uncertain work.")
    if any(value.strip().casefold() in {"none", "n/a", "unknown", "tbd", "todo", "?"}
           for value in (rationale, scope, reversal, checks)):
        raise EvidenceError("Provide concrete self-review evidence.")
    return {"self_review": comment["url"], "activation": activation, "approved": stamp,
            "Author": f"{author} · {session}", "fingerprint": digest, "reviewed_risk": risk,
            "rationale": rationale, "scope": scope, "reversal": reversal, "checks": link, "coverage": checks}


def _verdict(issue: Row, ready: Row, days: int = 30) -> Row:
    comments = issue["comments"]
    # Preserve superseded records in history. Only the current body can use a selection.
    revision = max((edit["editedAt"] for edit in issue["edits"]), default=issue["createdAt"])
    records = [c for c in comments if c["body"].startswith(("Base selection ", "Base verdict "))
               and c["updatedAt"] >= revision]
    if records:
        if (len(records) != 2 or records != comments[-2:] or not all(map(_trusted_channel, records))
                or any(c["updatedAt"] >= records[0]["createdAt"] for c in comments[:-2])):
            raise EvidenceError("Check for altered, repeated or superseded selection records and later discussion.")
        facts = selected_review(issue, ready, days)
        links = [c for c in comments[:-2] if c["url"] == facts["handoff"]]
        if len(links) != 1 or not _trusted_channel(links[0]):
            raise EvidenceError("Verify the unedited author handoff on this issue.")
        return facts
    candidates = [c for c in comments if re.search(r"^Verdict:", c["body"], re.M | re.I)]
    if not candidates:
        return _self_review(issue, ready, days)
    comment = candidates[-1]
    text = visible_prose(comment["body"])
    if not _trusted_channel(comment):
        raise EvidenceError("Reconcile the changed, hidden or unattributed verdict.")
    stamp = comment["createdAt"]
    approved = datetime.fromisoformat(stamp.replace("Z", "+00:00"))
    now = datetime.now(timezone.utc)
    if stamp >= ready["createdAt"] or not approved <= now < approved + timedelta(days=days):
        raise EvidenceError("Renew the expired or out-of-order independent verdict before Ready.")
    line = _single(r"^Verdict: (.*)$", text, "independent verdict")
    match = re.fullmatch(r"Ready at (v1:sha256:[0-9a-f]{64})", line)
    if not match or not comment["body"].rstrip().endswith("Verdict: " + line):
        raise EvidenceError("Require a final independent Ready verdict at a supported fingerprint.")
    if not re.search(r"^(?:No (?:actionable )?findings|All findings resolved)\.?$", text, re.M | re.I):
        raise EvidenceError("Verify explicit resolution of findings in the final verdict.")
    kind = issue["issueType"]["name"]
    _single(r"^((?:Feature|Task|Bug) #.*)$", text, "review heading")
    roles = _roles(text, issue)
    risk = _single(
        rf"^{kind} #{issue['number']} · (Low|Medium|High) risk\n"
        rf"Author[: ]+{re.escape(roles['Author'])}\.?\n"
        rf"Reviewer[: ]+{re.escape(roles['Reviewer'])}\.?$",
        text, "contiguous review heading, assessed risk and identities")
    if risk != issue["fields"]["risk_tier"]:
        raise EvidenceError("Risk changed. Obtain a current assessment and independent review.")
    return {"reviewed_risk": risk, "verdict": comment["url"], "approved": stamp, "fingerprint": match[1],
            **roles}


def _edit_record(issue: Row, edit: Row, before: str, historical: bool) -> Row:
    marker = f"Lightweight edit {edit['id']}"
    matches = [c for c in issue["comments"] if marker in c["body"].splitlines()]
    if len(matches) != 1 or not _trusted_channel(matches[0]) or matches[0]["createdAt"] < edit["editedAt"]:
        raise EvidenceError("Supply one attributable lightweight decision per edit, including authorization.")
    text = matches[0]["body"]
    for key in ("Reason", "Authorization"):
        _single(rf"^{key}: (\S.*)$", text, key)
    after = edit["diff"]
    facts = {"Before": _body_id(before), "After": _body_id(after)}
    if not historical:
        for name, body in (("Old", before), ("New", after)):
            facts[name] = fingerprint(issue["issueType"]["name"], body)
    for key, value in facts.items():
        if _single(rf"^{key}: (\S+)$", text, key) != value:
            raise EvidenceError("Reconcile the exact body digests and both fingerprints for each edit.")
    return {"event": edit["id"], "decision": matches[0]["url"], **facts}


def _continuity(issue: Row, facts: Row, historical: bool) -> None:
    since = facts["approved"]
    if any(e["createdAt"] >= since and e["__typename"] != STATUS for e in issue["events"]):
        raise EvidenceError("Reconcile Type, closure or Project history changes since approval.")
    if any(e["createdAt"] >= since and e.get("status") in ("Triage", "Backlog") for e in issue["events"]):
        raise EvidenceError("Require a fresh review after the return to Triage.")
    edits = sorted(issue["edits"], key=lambda e: e["editedAt"])
    if len({e["editedAt"] for e in edits}) != len(edits) or any(e["editedAt"] == since for e in edits):
        raise EvidenceError("Reconcile ambiguous edit ordering relative to approval.")
    if any(e["deletedAt"] or not e["diff"] for e in edits):
        raise EvidenceError("Restore missing issue edit history.")
    earlier = [e for e in edits if e["editedAt"] < since]
    later = [e for e in edits if e["editedAt"] >= since]
    if later and not earlier:
        raise EvidenceError("Missing original approved body. Reconcile the edit chain.")
    body = earlier[-1]["diff"] if earlier else issue["body"]
    facts["original_body"] = _body_id(body)
    if not historical and fingerprint(issue["issueType"]["name"], body) != facts["fingerprint"]:
        raise EvidenceError("Recheck the original Type and fingerprint against issue history.")
    facts["edits"] = []
    for edit in later:
        facts["edits"].append(_edit_record(issue, edit, body, historical))
        body = edit["diff"]
    if body != issue["body"]:
        raise EvidenceError("The edit chain does not reach the live issue body.")


def _check_discussion(comments: list[Row]) -> None:
    for comment in comments:
        if re.search(r"^(?:Hold|Material edit|Unresolved finding|Changes needed)\b", comment["body"], re.M | re.I):
            raise EvidenceError("Obtain a fresh review after unresolved findings or material changes.")
        if re.search(r"^Challenge:", comment["body"], re.M | re.I):
            resolution = f"Continuity restored: {comment['url']}"
            decisions = [c for c in comments if resolution in c["body"].splitlines()
                         and _trusted_channel(c) and c["createdAt"] > comment["createdAt"]]
            if len(decisions) != 1:
                raise EvidenceError("Reconcile the challenge with a maintainer disposition.")
            decision = decisions[0]
            _single(r"^Rationale: (\S.*)$", decision["body"], "resolution rationale")
            ack = f"Reviewer acknowledgment: {decision['url']}"
            if not any(ack in c["body"].splitlines() and _trusted_channel(c)
                       and c["createdAt"] > decision["createdAt"] for c in comments):
                raise EvidenceError("Obtain reviewer acknowledgment of restored continuity.")


def approval_evidence(issue: Row, historical: Row | None) -> Row:
    """Return public facts to confirm. These are never sufficient to identify the maintainer."""
    entries = [c for c in issue["comments"] if re.search(
        r"base\s+delegation\s+v|\"kind\"\s*:\s*\"receipt\"", c["body"], re.I)]
    legacy = r"(?im)^.*delegated.{0,24}ready.*#\d+.*$[\s\S]*?^(?:direction|ready event|gates read at):"
    if any(re.search(legacy, c["body"]) and not c["body"].startswith("Delegated Ready for ")
           for c in issue["comments"]):
        raise EvidenceError("Reconcile competing delegated Ready declarations.")
    ready = _ready(issue, bool(entries))
    if entries:
        verified = verify_start(issue, ready, entries)
        issue = {**issue, "comments": [c for c in issue["comments"] if c not in entries]}
        if verified["review"]["route"] == "self" and len(issue["comments"]) != 1:
            raise EvidenceError("Additional discussion requires independent review.")
    facts = ({"approved": CUTOVER, "existing_set": historical["id"]} if historical
             else _verdict(issue, ready))
    _continuity(issue, facts, historical is not None)
    subsequent = [c for c in issue["comments"] if max(c["createdAt"], c["updatedAt"]) >= facts["approved"]
                  and c["url"] != facts.get("verdict", facts.get("self_review"))]
    _check_discussion(subsequent)
    facts.update(start_basis(issue, ready, facts, subsequent))
    if entries:
        review = verified["review"]
        if (historical or "selection" in facts or facts["confirmation_reasons"]
                or facts.get("self_review", facts.get("verdict")) != verified["observed"]["review"]):
            raise EvidenceError("Require a single current delegated review without later discussion.")
        if (facts["approved"] != review["time"] or facts["Author"] != review["author"]
                or facts.get("Reviewer") != review["reviewer"]
                or ("self_review" in facts) != (review["route"] == "self")):
            raise EvidenceError("Reconcile delegated review, risk, provenance and later discussion.")
        if "self_review" in facts:
            own = review["self"]
            if any(own[k] != facts[k] for k in ("rationale", "reversal", "checks")):
                raise EvidenceError("Reconcile the original self-review evidence.")
        facts.update(start_basis="delegated_ready", delegation_record=verified["receipt"], verified=verified)
    if "selection" in facts and facts["confirmation_reasons"]:
        raise EvidenceError("Require personal Ready and unambiguous selection evidence.")
    if "self_review" in facts and facts["confirmation_reasons"]:
        raise EvidenceError("Check uncertain personal Ready with the maintainer in chat. Require independent review.")
    if (issue.get("approval_policy") and not issue["approval_policy"]["settings"].requires_human_approval(
            "ready", issue["fields"]["risk_tier"]) and not facts["delegation_record"]):
        facts["confirmation_reasons"].append("Only confirm a personal Ready. Never repair delegation.")
        facts["start_basis"] = "attended_required"
    return {**facts, "issue": issue["number"], "type": issue["issueType"]["name"],
                    "body": _body_id(issue["body"]), "ready_event": ready["id"], "ready_at": ready["createdAt"],
                    "risk": issue["fields"]["risk_tier"], "later_comments": [c["url"] for c in subsequent]}


def start_basis(issue: Row, ready: Row, facts: Row, subsequent: list[Row]) -> Row:
    """Route exceptions to Ramesh without trying to interpret discussion as consent."""
    # https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728
    # Immutable release 500994948 preceded the deadline. GitHub timestamps
    # cannot order two events within the publication second, so include it.
    # https://github.com/basefoundry/base/releases/tag/v1.12.0
    # The release preparation issue had no number when the decision was made.
    number = issue["number"]
    possible = (number in {2975, 2976, 2982, 2988, 2990} or number > 2995) and (
        "2026-12-28T05:40:08Z" <= ready["createdAt"] <= "2026-12-28T14:30:54Z")
    marker = re.compile(r"^(?:Delegated Ready for (?:Feature|Task|Bug) #|Ready event:|Gates read at:)", re.M | re.I)
    records = [c for c in subsequent if marker.search(visible_prose(c["body"]))]
    reasons = []
    record = None
    if records:
        if len(records) != 1 or not possible:
            raise EvidenceError("Reconcile repeated or unauthorized delegation records.")
        entry = records[0]
        record = entry["url"]
        verify_record(issue, ready, facts, entry)
        reasons.append("Verify delegated Ready, its authority, linked checks and review.")
    elif possible:
        reasons.append("Delegation was possible. Only confirm if you set Ready yourself.")
    decisions = {edit["decision"] for edit in facts["edits"]}
    if any(c["url"] not in decisions and c["url"] != record for c in subsequent):
        reasons.append("Assess later discussion for objections, holds and attribution concerns.")
    return {"delegation_record": record, "confirmation_reasons": reasons,
            "start_basis": "attended_required" if reasons else "personal_ready_policy"}


def verify_record(issue: Row, ready: Row, facts: Row, entry: Row) -> None:
    """Reject inconsistent temporary records. The maintainer checks linked content."""
    text = entry["body"].strip()
    number = issue["number"]
    kind = issue["issueType"]["name"]
    risk = issue["fields"]["risk_tier"]
    checks = _single(r"^Checks: (\S+)$", text, "delegated checks")
    links = [c for c in issue["comments"] if c["url"] == checks]
    if (not _trusted_channel(entry) or entry["createdAt"] <= ready["createdAt"]
            or len(links) != 1 or not _trusted_channel(links[0])
            or not facts["approved"] < links[0]["createdAt"] < ready["createdAt"]):
        raise EvidenceError("Reconcile edited, missing or out-of-order delegated Ready evidence.")
    expected = [
        f"Delegated Ready for {kind} #{number} · {risk} risk",
        "Direction: https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728",
        "Gates read at: not used, temporary v1.12.0 decision",
        f"Basis: {facts.get('verdict')}",
        f"Checks: {checks}",
        f"Fingerprint: {facts.get('fingerprint')}",
        f"Ready event: {ready['id']} {ready['createdAt']}",
    ]
    if text.splitlines() != expected or not facts.get("verdict"):
        raise EvidenceError("Reconcile the delegation record with the current verdict and Ready event.")

"""Compare attributable decisions to current evidence. Never infer approval from a login."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
import hashlib
import re

from .issue_fingerprint import fingerprint
from .readiness_delegation import delegation_evidence, read_sources, trusted_channel
from .readiness_github import EvidenceError, Row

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


def _ready(issue: Row) -> Row:
    statuses = [e for e in issue["events"] if e["__typename"] == STATUS]
    if not statuses or statuses[-1]["status"] != "Ready":
        raise EvidenceError("Verify the most recent Project #10 Ready transition.")
    event = statuses[-1]
    if event["wasAutomated"] is not False or (event["actor"] or {}).get("login") != "codeforester":
        raise EvidenceError("Reconcile the automated or unattributed Ready event.")
    return event


def _single(pattern: str, text: str, name: str) -> str:
    matches = re.findall(pattern, text, re.M)
    if len(matches) != 1:
        raise EvidenceError(f"Reconcile missing or conflicting {name}.")
    return matches[0]


def _role(label: str) -> str:
    return rf"^{label}[: ]+([\w.-]+:[\w.-]+ · [0-9a-f-]{{36}})(?:\.|$)"


def _roles(text: str, body: str) -> Row:
    identities = {}
    for label in ("Author", "Reviewer"):
        identities[label] = _single(_role(label), text, f"{label} model and session")
    author, reviewer = identities["Author"], identities["Reviewer"]
    if _single(r"^Author: (\S+)$", body, "accountable author") != author.split()[0]:
        raise EvidenceError("Reconcile the reviewed and current author.")
    reviewer_tool = reviewer.split(":")[0].casefold()
    contributors = re.findall(r"^(?:Author|Assisted-by): ([\w.-]+)", body, re.M)
    if reviewer_tool in {name.casefold() for name in contributors} or author.split()[-1] == reviewer.split()[-1]:
        raise EvidenceError("Require an independent reviewer outside the contribution history.")
    return identities


def reviewed_risk(text: str, subject: str) -> str | None:
    """Return the tier that the review's own attribution block states, or None when unclear.

    The block is "Feature #123 · High risk", then the same Author and Reviewer lines that
    _roles verifies, with a blank line or a section heading before it. Nothing here interprets
    Markdown. HTML or a code fence before the block leaves the tier unknown. So does another
    tier on any line that names this issue or mentions risk.
    """
    lines = text.replace("\r\n", "\n").split("\n")
    tier = None
    for index, line in enumerate(lines[:-2]):
        match = re.fullmatch(rf"{subject} · (Low|Medium|High)(?: risk)?[ \t]*", line)
        if match and all(
                re.match(_role(label), lines[index + offset]) for offset, label in ((1, "Author"), (2, "Reviewer"))):
            before = lines[:index]
            separate = not before or not before[-1].strip() or re.match(r"#{1,6} ", before[-1])
            if tier or not separate or re.search(r"<|```|~~~", "\n".join(before)):
                return None
            tier = match[1]
    number = subject.split("#")[1]
    relevant = [line for line in text.splitlines() if re.search(rf"#{number}(?!\d)|risk", line, re.I)]
    stated = {word.casefold() for line in relevant
              for word in re.findall(r"(?<![a-z])(?:low|medium|high)(?![a-z])", line, re.I)}
    return tier if tier and stated == {tier.casefold()} else None


def _verdict(issue: Row, ready: Row, days: int = 30) -> Row:
    comments = issue["comments"]
    candidates = [c for c in comments if re.search(r"^Verdict:", c["body"], re.M | re.I)]
    if not candidates:
        raise EvidenceError("Supply the independent issue verdict on GitHub.")
    comment = candidates[-1]
    text = comment["body"]
    if not trusted_channel(comment):
        raise EvidenceError("Reconcile the changed, hidden or unattributed verdict.")
    stamp = comment["createdAt"]
    approved = datetime.fromisoformat(stamp.replace("Z", "+00:00"))
    now = datetime.now(timezone.utc)
    if stamp >= ready["createdAt"] or not approved <= now < approved + timedelta(days=days):
        raise EvidenceError("Renew the expired or out-of-order independent verdict before Ready.")
    line = _single(r"^Verdict: (.*)$", text, "independent verdict")
    match = re.fullmatch(r"Ready at (v1:sha256:[0-9a-f]{64})", line)
    if not match or not text.rstrip().endswith("Verdict: " + line):
        raise EvidenceError("Require a final independent Ready verdict at a supported fingerprint.")
    if not re.search(r"^(?:No (?:actionable )?findings|All findings resolved)\.?$", text, re.M | re.I):
        raise EvidenceError("Verify explicit resolution of findings in the final verdict.")
    kind = issue["issueType"]["name"]
    if not re.search(rf"^{kind} #{issue['number']}\b", text, re.M):
        raise EvidenceError("Reconcile the verdict issue number and native Type.")
    return {"verdict": comment["url"], "approved": stamp, "fingerprint": match[1],
            "reviewed_risk": reviewed_risk(text, f"{kind} #{issue['number']}"),
            **_roles(text, issue["body"])}


def _edit_record(issue: Row, edit: Row, before: str, historical: bool) -> Row:
    marker = f"Lightweight edit {edit['id']}"
    matches = [c for c in issue["comments"] if marker in c["body"].splitlines()]
    if len(matches) != 1 or not trusted_channel(matches[0]) or matches[0]["createdAt"] < edit["editedAt"]:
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
        if re.search(r"^(?:Material edit|Unresolved finding|Changes needed)\b", comment["body"], re.M | re.I):
            raise EvidenceError("Obtain a fresh review after unresolved findings or material changes.")
        if re.search(r"^Challenge:", comment["body"], re.M | re.I):
            resolution = f"Continuity restored: {comment['url']}"
            decisions = [c for c in comments if resolution in c["body"].splitlines()
                         and trusted_channel(c) and c["createdAt"] > comment["createdAt"]]
            if len(decisions) != 1:
                raise EvidenceError("Reconcile the challenge with a maintainer disposition.")
            decision = decisions[0]
            _single(r"^Rationale: (\S.*)$", decision["body"], "resolution rationale")
            ack = f"Reviewer acknowledgment: {decision['url']}"
            if not any(ack in c["body"].splitlines() and trusted_channel(c)
                       and c["createdAt"] > decision["createdAt"] for c in comments):
                raise EvidenceError("Obtain reviewer acknowledgment of restored continuity.")


def with_delegation(issue: Row) -> Row:
    """Attach what a delegated Ready record points to, so that evaluation needs no reads."""
    verdicts = [c["createdAt"] for c in issue["comments"] if re.search(r"^Verdict:", c["body"], re.M | re.I)]
    since = CUTOVER if historical_event(issue) else max(verdicts, default="")
    ready = [e["createdAt"] for e in issue["events"] if e["__typename"] == STATUS]
    sources = read_sources(issue, since, ready[-1]) if ready else None
    return issue if sources is None else {**issue, "delegation": sources}


def approval_evidence(issue: Row, historical: Row | None) -> Row:
    """Return public facts to confirm. These are never sufficient to identify the maintainer."""
    ready = _ready(issue)
    facts = ({"approved": CUTOVER, "existing_set": historical["id"]} if historical
             else _verdict(issue, ready))
    _continuity(issue, facts, historical is not None)
    subsequent = [c for c in issue["comments"] if c["createdAt"] >= facts["approved"]
                  and c["url"] != facts.get("verdict")]
    _check_discussion(subsequent)
    delegation = delegation_evidence(issue, ready, facts)
    return {**facts, "delegated_ready": delegation, "issue": issue["number"], "type": issue["issueType"]["name"],
            "body": _body_id(issue["body"]), "ready_event": ready["id"], "ready_at": ready["createdAt"],
            "risk": issue["fields"]["risk_tier"], "later_comments": [c["url"] for c in subsequent]}

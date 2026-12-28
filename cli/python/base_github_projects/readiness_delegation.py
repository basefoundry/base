"""Compare a delegated Ready record with live evidence before an issue starts.

A record never proves who posted it, because agents share the maintainer account.
The maintainer still confirms the evidence at a terminal.
"""
from __future__ import annotations

import base64
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from typing import Any

from base_setup.manifest_loader import ManifestError
from base_setup.manifest_model import GovernanceConfig
from base_setup.manifest import read_manifest

from .issue_fingerprint import fingerprint
from .readiness_github import OWNER, PROJECT, REPO, EvidenceError, Row

TEMPORARY = "not used, temporary v1.12.0 decision"
TEMPORARY_DIRECTION = f"https://github.com/{REPO}/issues/2925#issuecomment-8140517728"
TEMPORARY_END = "2026-12-29T18:29:00Z"  # 23:59 IST
TEMPORARY_RELEASE = "v1.12.0"
# The issues that the decision names. #2990 is its scope change issue. It gives no
# number for the release preparation issue, so Ramesh sets that Ready himself.
TEMPORARY_ISSUES = {2975, 2976, 2982, 2988, 2990}
_COMMENT_URL = re.compile(rf"https://github\.com/{re.escape(REPO)}/(?:issues|pull)/\d+#issuecomment-(\d+)")
# What a passing check before Ready says, whatever the issue. See issue_readiness.evaluate.
_PASSED = {"repository": REPO, "mode": "before-review", "readiness": "ready", "findings": [],
           "body": {"status": "ok", "missing_sections": []},
           "issue_number": None, "issue_type": None, "fingerprint": None}
_FIELDS = ("Direction", "Gates read at", "Basis", "Checks", "Fingerprint", "Ready event")


def find_record(issue: Row, since: str) -> Row | None:
    """Return the only record since the verdict. Earlier ones belong to an earlier review."""
    records = [c for c in issue["comments"] if c["createdAt"] >= since
               and re.search(r"^\W*Delegated Ready for\b", c["body"], re.M | re.I)]
    if len(records) > 1:
        raise EvidenceError("Reconcile repeated delegated Ready records.")
    return records[0] if records else None


def parse_record(comment: Row) -> Row:
    values = {}
    for name in _FIELDS:
        found = re.findall(rf"^{name}: (\S.*?)\s*$", comment["body"], re.M)
        if len(found) != 1:
            raise EvidenceError(f"Reconcile the missing or repeated {name} line in the delegated Ready record.")
        values[name] = found[0]
    if values["Gates read at"] != TEMPORARY and not re.fullmatch(r"[0-9a-f]{40}", values["Gates read at"]):
        raise EvidenceError("Name the full main revision that the delegated Ready record used.")
    if (values["Gates read at"] == TEMPORARY) != (values["Direction"] == TEMPORARY_DIRECTION):
        raise EvidenceError("Use the temporary v1.12.0 decision together with its own gates line.")
    return values


def _api(path: str) -> Any:
    result = subprocess.run(["gh", "api", "--hostname", "github.com", f"repos/{REPO}/{path}"],
                            capture_output=True, check=False, timeout=60)
    if result.returncode:
        raise EvidenceError("Cannot read the direction, the gates or main for the delegated Ready record.")
    return json.loads(result.stdout)


def gates_from_text(text: str) -> GovernanceConfig:
    """A manifest that Base cannot read leaves every gate with the maintainer."""
    with TemporaryDirectory() as folder:
        path = Path(folder) / "base_manifest.yaml"
        path.write_text(text, encoding="utf-8")
        try:
            return read_manifest(path).governance
        except ManifestError:
            return GovernanceConfig()


def _gates_at(revision: str) -> GovernanceConfig:
    content = _api(f"contents/base_manifest.yaml?ref={revision}")
    return gates_from_text(base64.b64decode(content["content"]).decode("utf-8"))


def read_sources(issue: Row, since: str, ready_at: str) -> Row | None:
    """Fetch what the record points to. The comparison itself stays free of network reads."""
    record = find_record(issue, since)
    if record is None:
        return None
    values = parse_record(record)
    revision = values["Gates read at"]
    link = _COMMENT_URL.fullmatch(values["Direction"])
    if not link:
        raise EvidenceError("Link the exact comment in which Ramesh named this issue.")
    comment = _api(f"issues/comments/{link[1]}")
    direction = {"url": comment["html_url"], "login": (comment["user"] or {}).get("login"),
                 "created": comment["created_at"], "updated": comment["updated_at"], "body": comment["body"]}
    if revision == TEMPORARY:
        published = [r["published_at"] for r in _api("releases?per_page=100")
                     if r["tag_name"] == TEMPORARY_RELEASE and not r["draft"]]
        return {"direction": direction, "published": published[0] if published else None}
    main = _api("commits/main")["sha"]
    # Main only moves by squash merges on GitHub, so commit times give its tip at Ready.
    history = _api(f"commits?sha={main}&until={ready_at}&per_page=1")
    if not history:
        raise EvidenceError("Cannot establish which revision was on main when Ready was set.")
    tip = history[0]["sha"]
    position = _api(f"compare/{revision}...{tip}")["status"]
    return {"direction": direction, "main": main, "on_main_at_ready": position in ("ahead", "identical"),
            "gates": [_gates_at(sha) for sha in dict.fromkeys((revision, tip, main))]}


def _unique(pairs: list[tuple[str, Any]]) -> Row:
    if len(dict(pairs)) != len(pairs):
        raise ValueError("Repeated key")
    return dict(pairs)


def _readiness_output(body: str) -> Row:
    """Read the one full result that `basectl gh issue readiness --format json` prints.

    Text may come before it. Only a closing code fence may follow it.
    """
    start = body.find("{")
    try:
        output, end = json.JSONDecoder(object_pairs_hook=_unique).raw_decode(body, max(start, 0))
    except ValueError:
        return {}
    return output if isinstance(output, dict) and body[end:].strip() in ("", "```") else {}


def trusted_channel(comment: Row) -> bool:
    """Only a provenance prerequisite. This account is shared."""
    return (comment["isMinimized"] is False and comment["updatedAt"] == comment["createdAt"]
            and (comment["author"] or {}).get("login") == "codeforester")


def _checks_passed(issue: Row, ready: Row, url: str, digest: str) -> bool:
    found = [c for c in issue["comments"] if c["url"] == url]
    if len(found) != 1 or not trusted_channel(found[0]) or found[0]["createdAt"] >= ready["createdAt"]:
        return False
    output = _readiness_output(found[0]["body"])
    try:
        data, project = output["data"], output["data"]["project"]
        return (output == {"schema_version": 1, "command": "gh issue readiness", "status": "ok",
                           "data": data, "error": None}
                and {key: value for key, value in data.items() if key in _PASSED} == {
                    **_PASSED, "issue_number": issue["number"], "issue_type": issue["issueType"]["name"],
                    "fingerprint": digest}
                and (project["owner"], project["number"], project["status"], project["missing_fields"])
                == (OWNER, PROJECT, "ok", [])
                and project["fields"]["risk_tier"] == issue["fields"]["risk_tier"])
    except (KeyError, TypeError, AttributeError):
        return False


def _body_at_ready(issue: Row, ready: Row) -> str:
    earlier = [e for e in issue["edits"] if e["editedAt"] <= ready["createdAt"]]
    return max(earlier, key=lambda e: e["editedAt"])["diff"] if earlier else issue["body"]


def _check_direction(ready: Row, values: Row, direction: Row) -> None:
    if (direction["url"] != values["Direction"] or direction["login"] != "codeforester"
            or direction["created"] != direction["updated"] or direction["created"] >= ready["createdAt"]):
        raise EvidenceError("Reconcile the changed, late or unattributed direction in the delegated Ready record.")


def _check_gates(issue: Row, verdict: Row, sources: Row) -> None:
    if not re.search(rf"(?<![\w/])#{issue['number']}\b", sources["direction"]["body"]):
        raise EvidenceError("The linked direction does not name this issue.")
    if not sources["on_main_at_ready"]:
        raise EvidenceError("The delegated Ready record read the gates from a revision that was not on main at Ready.")
    # A tier that differs from the reviewed one is disputed, so it counts as High.
    tier = issue["fields"]["risk_tier"]
    risk = tier if tier == verdict["reviewed_risk"] else None
    if any(gates.gates_for(risk).ready is not False for gates in sources["gates"]):
        raise EvidenceError("The Ready gate for this risk requires Ramesh, now or when Ready was set. "
                            "He must set Ready himself.")


def _check_temporary(issue: Row, ready: Row, sources: Row) -> None:
    if issue["number"] not in TEMPORARY_ISSUES:
        raise EvidenceError("The temporary v1.12.0 decision does not name this issue. Ramesh must set Ready himself.")
    ends = min(TEMPORARY_END, sources["published"] or TEMPORARY_END)
    if ready["createdAt"] >= ends:
        raise EvidenceError("The temporary v1.12.0 decision ended before this Ready.")


def delegation_evidence(issue: Row, ready: Row, verdict: Row) -> Row | None:
    """Return public facts about the record, or None when no agent recorded this Ready."""
    record = find_record(issue, verdict["approved"])
    if record is None:
        return None
    if "verdict" not in verdict:
        raise EvidenceError("An agent cannot set Ready without a current independent verdict.")
    if not trusted_channel(record):
        raise EvidenceError("Reconcile the changed, hidden or unattributed delegated Ready record.")
    values = parse_record(record)
    kind = issue["issueType"]["name"]
    heading = f"Delegated Ready for {kind} #{issue['number']} · {issue['fields']['risk_tier']} risk"
    digest = fingerprint(kind, _body_at_ready(issue, ready))
    expected = {"heading": record["body"].splitlines()[0].rstrip() == heading,
                "verdict": values["Basis"] == verdict["verdict"],
                "fingerprint": values["Fingerprint"] == digest,
                "Ready event": values["Ready event"] == f"{ready['id']}, {ready['createdAt']}",
                "time": record["createdAt"] >= ready["createdAt"],
                "checks": _checks_passed(issue, ready, values["Checks"], digest)}
    wrong = [name for name, matches in expected.items() if not matches]
    if wrong:
        raise EvidenceError("The delegated Ready record is stale or conflicts with live evidence: "
                            + ", ".join(wrong) + ".")
    sources = issue.get("delegation")
    if not sources:
        raise EvidenceError("Refresh the evidence behind the delegated Ready record.")
    _check_direction(ready, values, sources["direction"])
    if values["Gates read at"] == TEMPORARY:
        _check_temporary(issue, ready, sources)
    else:
        _check_gates(issue, verdict, sources)
    return {"record": record["url"], "direction": values["Direction"], "gates": values["Gates read at"],
            "main": sources.get("main")}

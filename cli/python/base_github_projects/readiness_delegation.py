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

from base_setup.manifest_governance import RISK_SETS
from base_setup.manifest_loader import ManifestError
from base_setup.manifest_model import GovernanceConfig
from base_setup.manifest import read_manifest

from .issue_fingerprint import fingerprint
from .readiness_github import REPO, EvidenceError, Row

TEMPORARY = "not used, temporary v1.12.0 decision"
TEMPORARY_DIRECTION = f"https://github.com/{REPO}/issues/2925#issuecomment-8140517728"
TEMPORARY_END = "2026-12-29T18:29:00Z"  # 23:59 IST
TEMPORARY_RELEASE = "v1.12.0"
_COMMENT_URL = re.compile(rf"https://github\.com/{re.escape(REPO)}/(?:issues|pull)/\d+#issuecomment-(\d+)")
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


def _ready_gates(revision: str) -> Row:
    content = _api(f"contents/base_manifest.yaml?ref={revision}")
    gates = gates_from_text(base64.b64decode(content["content"]).decode("utf-8"))
    return {name: getattr(gates, name).ready for name in RISK_SETS}


def read_sources(issue: Row, since: str) -> Row | None:
    """Fetch what the record points to. The comparison itself stays free of network reads."""
    record = find_record(issue, since)
    if record is None:
        return None
    values = parse_record(record)
    revision = values["Gates read at"]
    if revision == TEMPORARY:
        published = [r["published_at"] for r in _api("releases?per_page=100")
                     if r["tag_name"] == TEMPORARY_RELEASE and not r["draft"]]
        return {"published": published[0] if published else None}
    link = _COMMENT_URL.fullmatch(values["Direction"])
    if not link:
        raise EvidenceError("Link the exact comment in which Ramesh named this issue.")
    comment = _api(f"issues/comments/{link[1]}")
    direction = {"url": comment["html_url"], "login": (comment["user"] or {}).get("login"),
                 "created": comment["created_at"], "updated": comment["updated_at"], "body": comment["body"]}
    main = _api("commits/main")["sha"]
    position = _api(f"compare/{revision}...{main}")["status"]
    return {"direction": direction, "main": main, "on_main": position in ("ahead", "identical"),
            "recorded_gates": _ready_gates(revision), "current_gates": _ready_gates(main)}


def _body_at_ready(issue: Row, ready: Row) -> str:
    earlier = [e for e in issue["edits"] if e["editedAt"] <= ready["createdAt"]]
    return max(earlier, key=lambda e: e["editedAt"])["diff"] if earlier else issue["body"]


def _check_gates(issue: Row, ready: Row, values: Row, sources: Row) -> None:
    direction = sources["direction"]
    if (direction["url"] != values["Direction"] or direction["login"] != "codeforester"
            or direction["created"] != direction["updated"] or direction["created"] >= ready["createdAt"]):
        raise EvidenceError("Reconcile the changed, late or unattributed direction in the delegated Ready record.")
    if not re.search(rf"(?<![\w/])#{issue['number']}\b", direction["body"]):
        raise EvidenceError("The linked direction does not name this issue.")
    if not sources["on_main"]:
        raise EvidenceError("The delegated Ready record read the gates from a revision that is not on main.")
    risk_set = "non_high_risk" if issue["fields"]["risk_tier"] in ("Low", "Medium") else "high_risk"
    if sources["recorded_gates"][risk_set] is not False or sources["current_gates"][risk_set] is not False:
        raise EvidenceError(f"The {risk_set} Ready gate requires Ramesh. He must set Ready himself.")


def _check_temporary(ready: Row, values: Row, sources: Row) -> None:
    if values["Direction"] != TEMPORARY_DIRECTION:
        raise EvidenceError("Link the temporary v1.12.0 decision, or name the gates revision.")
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
    if (record["isMinimized"] is not False or record["updatedAt"] != record["createdAt"]
            or (record["author"] or {}).get("login") != "codeforester"):
        raise EvidenceError("Reconcile the changed, hidden or unattributed delegated Ready record.")
    values = parse_record(record)
    kind = issue["issueType"]["name"]
    heading = f"Delegated Ready for {kind} #{issue['number']} · {issue['fields']['risk_tier']} risk"
    checks = [c for c in issue["comments"] if c["url"] == values["Checks"]
              and c["createdAt"] <= record["createdAt"]]
    expected = {"heading": record["body"].splitlines()[0].rstrip() == heading,
                "verdict": values["Basis"] == verdict["verdict"],
                "fingerprint": values["Fingerprint"] == fingerprint(kind, _body_at_ready(issue, ready)),
                "Ready event": values["Ready event"] == f"{ready['id']}, {ready['createdAt']}",
                "time": record["createdAt"] >= ready["createdAt"],
                "checks": len(checks) == 1}
    wrong = [name for name, matches in expected.items() if not matches]
    if wrong:
        raise EvidenceError("The delegated Ready record is stale or conflicts with live evidence: "
                            + ", ".join(wrong) + ".")
    sources = issue.get("delegation")
    if not sources:
        raise EvidenceError("Refresh the evidence behind the delegated Ready record.")
    if values["Gates read at"] == TEMPORARY:
        _check_temporary(ready, values, sources)
    else:
        _check_gates(issue, ready, values, sources)
    return {"record": record["url"], "direction": values["Direction"], "gates": values["Gates read at"],
            "main": sources.get("main")}

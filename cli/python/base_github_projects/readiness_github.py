"""Read the Base issue and its supporting evidence without running issue content."""
from __future__ import annotations

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from types import SimpleNamespace
from typing import Any

from base_setup.manifest import read_manifest

from . import self_review_activation
from .issue_field_values import issue_field_value_map
from .project_config import read_project_config
from .project_field_resolution import resolve_project_field

CONFIG = Path(__file__).resolve().parents[3] / ".github/base-project.yml"
REPO = "basefoundry/base"
PROJECT = 10
OWNER = "basefoundry"
Row = dict[str, Any]


class EvidenceError(RuntimeError):
    """A fixed, public-safe correction for an incomplete or ambiguous read."""


_METADATA = """
id number state createdAt updatedAt lastEditedAt body issueType { name } author { login }
assignees(first:100){totalCount nodes{login}} labels(first:100){totalCount nodes{name}}
projectItems(first:20){
  totalCount nodes{
    isArchived project{number title owner{... on Organization{login}}
      fields(first:100){totalCount nodes{... on ProjectV2FieldCommon{id name isIssueField}}}}
    fieldValues(first:100){totalCount nodes{
      ... on ProjectV2ItemFieldSingleSelectValue{name field{... on ProjectV2FieldCommon{id}}}
    }}
  }
}
"""
_HISTORY = """
timelineItems(first:100,after:$cursor,itemTypes:[
  PROJECT_V2_ITEM_STATUS_CHANGED_EVENT ISSUE_TYPE_CHANGED_EVENT ISSUE_TYPE_ADDED_EVENT
  ISSUE_TYPE_REMOVED_EVENT CLOSED_EVENT REOPENED_EVENT REMOVED_FROM_PROJECT_V2_EVENT
]){
  totalCount pageInfo{hasNextPage endCursor} nodes{
    __typename
    ... on ProjectV2ItemStatusChangedEvent {
      id createdAt actor{login} project{number owner{... on Organization{login}}}
      status previousStatus wasAutomated
    }
    ... on RemovedFromProjectV2Event {id createdAt}
    ... on IssueTypeChangedEvent {id createdAt}
    ... on IssueTypeAddedEvent {id createdAt}
    ... on IssueTypeRemovedEvent {id createdAt}
    ... on ClosedEvent {id createdAt}
    ... on ReopenedEvent {id createdAt}
  }
}
"""


def _request(number: int, selection: str, cursor: str | None = None) -> Row:
    params = "$n:Int!" + (",$cursor:String" if "$cursor" in selection else "")
    query = ('query(' + params + '){repository(owner:"basefoundry",name:"base"){'
             'issue(number:$n){' + selection + '}}}')
    issue = _repository(query, number, cursor)["issue"]
    if not issue:
        raise EvidenceError("Check issue identity and GitHub history permissions.")
    return issue


def _repository(query: str, number: int | str, cursor: str | None = None) -> Row:
    args = ["gh", "api", "graphql", "--hostname", "github.com", "-f", "query=" + query,
            "-F", f"n={number}"]
    if cursor:
        args.extend(["-f", "cursor=" + cursor])
    result = subprocess.run(args, capture_output=True, check=False, timeout=60)
    if result.returncode:
        raise EvidenceError("Cannot read GitHub evidence. Check issue and Project read access.")
    data = json.loads(result.stdout)
    if data.get("errors") or not data["data"]["repository"]:
        raise EvidenceError("Check issue identity and GitHub history permissions.")
    return data["data"]["repository"]


def read_activation() -> Row | None:
    """Use current trusted main and its reviewed activation merge."""
    return self_review_activation.read_activation(_repository)


def _complete(connection: Row) -> list[Row]:
    nodes = connection["nodes"]
    if len(nodes) != connection["totalCount"] or not all(isinstance(x, dict) for x in nodes):
        raise EvidenceError("Resolve incomplete GitHub field or item evidence.")
    return nodes


def connection_pages(number: int, key: str, selection: str) -> list[Row]:
    cursor = None
    nodes: list[Row] = []
    seen: set[str] = set()
    while True:
        page = _request(number, selection, cursor)[key]
        nodes.extend(page["nodes"])
        if not page["pageInfo"]["hasNextPage"]:
            break
        cursor = page["pageInfo"]["endCursor"]
        if not cursor or cursor in seen:
            raise EvidenceError("Refresh incomplete GitHub pagination.")
        seen.add(cursor)
    if len({node["id"] for node in nodes}) != len(nodes):
        raise EvidenceError("Refresh overlapping GitHub pages.")
    return _complete({"nodes": nodes, "totalCount": page["totalCount"]})


def _project(item: Row) -> bool:
    project = item["project"]
    return project["number"] == PROJECT and project["owner"].get("login") == OWNER


def project_fields(issue: Row, native: Row, source: str | None) -> Row:
    items = [x for x in _complete(issue["projectItems"]) if _project(x)]
    if len(items) != 1 or items[0]["isArchived"] or items[0]["project"]["title"] != "base":
        raise EvidenceError("Restore one active issue item in basefoundry/base Project #10.")
    item = items[0]
    schema = [SimpleNamespace(name=f["name"], id=f["id"], is_issue_field=f["isIssueField"])
              for f in _complete(item["project"]["fields"])]
    values = _complete(item["fieldValues"])

    def field(name: str) -> str | None:
        match = resolve_project_field(schema, name)
        if not match:
            return None
        found = [v["name"] for v in values if v and v["field"]["id"] == match.id]
        if len(found) > 1 or sum(f.name == match.name and not f.is_issue_field for f in schema) != 1:
            raise EvidenceError("Reconcile conflicting Project fields.")
        return found[0] if found else None

    size = field("Size")
    return {"field_source": source, "status": field("Status"), "area": field("Area"),
                "initiative": field("Initiative"), "size": size,
                "priority": native.get("Priority") if source == "issue_fields" else field("Priority"),
                "effort": native.get("Effort") if source == "issue_fields" else size,
                "risk_tier": native.get("Risk tier"), "start_date": native.get("Start date")}


def selection_admin() -> bool:
    """Check the configured maintainer against live repository permissions."""
    result = subprocess.run(["gh", "api", "--hostname", "github.com",
                             f"repos/{REPO}/collaborators/codeforester/permission"],
                            capture_output=True, check=False, timeout=60)
    if result.returncode:
        raise EvidenceError("Verify repository authority for the selected-review decision.")
    data = json.loads(result.stdout)
    return data.get("user", {}).get("login") == "codeforester" and data.get("permission") == "admin"



def approval_policy() -> Row:
    """Read the manifest inside a single immutable main commit. Never use local settings."""
    query = """
    query($n:Int!) {
      repository(owner:"basefoundry", name:"base") {
        issue(number:$n) { number }
        ref(qualifiedName:"refs/heads/main") {
          target { ... on Commit { oid tree { entries { name
            object { ... on Blob { text isTruncated } }
          } } } }
        }
      }
    }"""
    try:
        main = _repository(query, 2988)["ref"]["target"]
        blob, = [e["object"] for e in main["tree"]["entries"] if e["name"] == "base_manifest.yaml"]
        if (not re.fullmatch("[0-9a-f]{40}", main["oid"]) or blob["isTruncated"] is not False
                or not blob["text"]):
            raise EvidenceError("Verify the complete approval manifest on current main.")
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "base_manifest.yaml"
            path.write_text(blob["text"], encoding="utf-8")
            manifest = read_manifest(path)
            if manifest.project_name != "base":
                raise EvidenceError("Require Base settings on current main.")
            return {"oid": main["oid"], "settings": manifest.governance}
    except (KeyError, TypeError, ValueError, OSError) as exc:
        raise EvidenceError("Cannot verify approval settings on main. Require personal approval.") from exc


def collect(number: int, history: bool) -> Row:
    if os.environ.get("GH_HOST", "github.com").lower() != "github.com":
        raise EvidenceError("Resolve the governed repository on github.com.")
    source = read_project_config(CONFIG).field_source
    issue = _request(number, _METADATA)
    native = {}
    if source:
        result = subprocess.run(["gh", "api", "--hostname", "github.com", "--paginate", "--slurp",
                                 f"repos/{REPO}/issues/{number}/issue-field-values"],
                                capture_output=True, check=False, timeout=60)
        if result.returncode:
            raise EvidenceError("Check access to native issue fields.")
        rows = [row for page in json.loads(result.stdout) for row in page]
        native = issue_field_value_map(rows)
        if len({row["issue_field_name"] for row in rows}) != len(rows):
            raise EvidenceError("Reconcile conflicting native issue fields.")
    issue["fields"] = project_fields(issue, native, source)
    issue["assignees"] = [a["login"] for a in _complete(issue["assignees"])]
    issue["labels"] = [a["name"] for a in _complete(issue["labels"])]
    del issue["projectItems"]
    issue["dependencies"] = connection_pages(number, "blockedBy", """
        blockedBy(first:100,after:$cursor){totalCount pageInfo{hasNextPage endCursor}
        nodes{id number state repository{nameWithOwner}}}""")
    if history:
        issue["events"] = [e for e in connection_pages(number, "timelineItems", _HISTORY)
                           if "project" not in e or _project(e)]
        issue["edits"] = connection_pages(number, "userContentEdits", """
            userContentEdits(first:100,after:$cursor){totalCount pageInfo{hasNextPage endCursor}
            nodes{id editedAt deletedAt diff}}""")
        issue["comments"] = connection_pages(number, "comments", """
            comments(first:100,after:$cursor){totalCount pageInfo{hasNextPage endCursor}
            nodes{id url createdAt updatedAt body author{login} isMinimized}}""")
        if issue["fields"]["status"] == "Ready":
            issue["approval_policy"] = approval_policy()
        if any(c["body"].startswith("Base selection ") for c in issue["comments"]):
            issue["selection_admin"] = selection_admin()
        single = len(issue["comments"]) == 1 and issue["comments"][0]["body"].startswith("Self-review: ")
        receipt = any(c["body"].startswith("Base delegation v1 ") for c in issue["comments"])
        if (single or receipt) and issue["fields"]["status"] == "Ready":
            issue["activation"] = read_activation()
    return issue

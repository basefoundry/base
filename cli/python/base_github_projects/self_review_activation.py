"""Resolve a prospective self-review grant from the enabling merge on trusted main."""
from __future__ import annotations

from collections.abc import Callable
from datetime import datetime, timezone
from pathlib import Path
import re
from tempfile import TemporaryDirectory
from typing import Any

from base_setup.manifest import read_manifest

Row = dict[str, Any]
Lookup = Callable[[str, int | str], Row]
_SHA = r"[0-9a-f]{40}"
_MAIN = """
query($n:Int!) {
  repository(owner:"basefoundry",name:"base") {
    ref(qualifiedName:"refs/heads/main") { target { ... on Commit {
      oid policy:history(first:1,path:"governance/rules") { nodes { oid } }
      history(first:$n,path:"base_manifest.yaml") {
        nodes { oid parents(first:2) { totalCount nodes { oid } }
          associatedPullRequests(first:2) { totalCount nodes { number mergeCommit { oid } } }
        }
      }
    } } }
    manifest:object(expression:"refs/heads/main:base_manifest.yaml") { ... on Blob { text isTruncated } }
    rules:object(expression:"refs/heads/main:governance/rules") { ... on Tree { oid } }
  }
}
"""
_PR = """
query($n:Int!) {
  repository(owner:"basefoundry",name:"base") {
    pullRequest(number:$n) {
      state baseRefName headRefOid mergedAt mergedBy { login } mergeCommit { oid }
      changedFiles files(first:1) { nodes { path } }
      comments(first:100) { totalCount nodes {
        author { login } body url createdAt updatedAt lastEditedAt isMinimized
      } }
      reviews(last:1) { nodes {
        databaseId author { login } body state lastEditedAt submittedAt commit { oid }
      } }
    }
  }
}
"""
_DECISION = re.compile(
    rf"Base self-review v1: enable basefoundry/base main PR #([1-9][0-9]*) at ({_SHA})\n"
    rf"Maintainer: codeforester · scope: eligible issue and PR review · rules: (v1@{_SHA})\n"
    r"Independent review: ([1-9][0-9]*) · effective: merge · until: (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)"
)


def _text(blob: Row) -> str:
    if not blob or blob["isTruncated"] is not False or not isinstance(blob["text"], str):
        raise ValueError("Incomplete trusted manifest.")
    return blob["text"]


def _enabled(text: str) -> bool:
    """Use only the shared schema reader, never a second YAML interpretation."""
    with TemporaryDirectory() as directory:
        path = Path(directory) / "base_manifest.yaml"
        path.write_text(text, encoding="utf-8")
        manifest = read_manifest(path)
    return (manifest.schema_version == 2 and
            getattr(getattr(manifest, "governance", None), "self_review_enabled", False) is True)


def _one(connection: Row) -> Row:
    if connection["totalCount"] != 1 or len(connection["nodes"]) != 1:
        raise ValueError("Ambiguous merge lineage.")
    return connection["nodes"][0]


def _prior(lookup: Lookup, parent: str) -> str:
    if not re.fullmatch(_SHA, parent):
        raise ValueError("Missing first parent.")
    query = """
    query($n:String!) {
      repository(owner:"basefoundry",name:"base") {
        parent:object(expression:$n) { ... on Blob { text isTruncated } }
      }
    }
    """
    return _text(lookup(query, parent + ":base_manifest.yaml")["parent"])


def _switch_only(before: str, after: str) -> bool:
    enabled = "  self_review_enabled: true\n"
    lines = after.splitlines(keepends=True)
    if lines.count(enabled) != 1:
        return False
    index = lines.index(enabled)
    return any(lines[:index] + prior + lines[index + 1:] == before.splitlines(keepends=True)
               for prior in ([], ["  self_review_enabled: false\n"]))


def _grant(pr: Row, number: int, rules: str) -> Row | None:
    comments = pr["comments"]
    records = [c for c in comments["nodes"] if c["body"].startswith("Base self-review v1:")]
    if comments["totalCount"] != len(comments["nodes"]) or len(records) != 1:
        return None
    decision = records[0]
    match = _DECISION.fullmatch(decision["body"].replace("\r\n", "\n"))
    url = rf"https://github.com/basefoundry/base/pull/{number}#issuecomment-[1-9][0-9]*"
    if (not match or match.groups()[:3] != (str(number), pr["headRefOid"], rules)
            or not re.fullmatch(url, decision["url"])):
        return None
    if (decision["isMinimized"] is not False
            or decision["lastEditedAt"] or decision["createdAt"] != decision["updatedAt"]
            or (decision["author"] or {}).get("login") != "codeforester"):
        return None
    return _reviewed(pr, match, decision)


def _reviewed(pr: Row, match: re.Match[str], decision: Row) -> Row | None:
    reviews = pr["reviews"]["nodes"]
    if len(reviews) != 1:
        return None
    review = reviews[0]
    verdict = "Verdict: Approved at " + pr["headRefOid"]
    if (str(review["databaseId"]) != match[4] or review["state"] != "COMMENTED"
            or review["commit"]["oid"] != pr["headRefOid"] or review["lastEditedAt"]
            or (review["author"] or {}).get("login") != "codeforester"):
        return None
    if (re.findall(r"^Verdict:.*$", review["body"].replace("\r\n", "\n"), re.M) != [verdict]
            or not review["body"].rstrip().endswith(verdict)
            or not review["submittedAt"] < decision["createdAt"] < pr["mergedAt"]):
        return None
    now = datetime.now(timezone.utc)
    if not datetime.fromisoformat(pr["mergedAt"].replace("Z", "+00:00")) <= now < datetime.fromisoformat(
            match[5].replace("Z", "+00:00")):
        return None
    return {"rules": match[3], "since": pr["mergedAt"], "until": match[5], "decision": decision["url"],
            "merge": pr["mergeCommit"]["oid"], "head": pr["headRefOid"], "review": review["databaseId"]}


def _activation(lookup: Lookup) -> Row | None:
    repo = lookup(_MAIN, 20)
    current = _text(repo["manifest"])
    if not _enabled(current):
        return None
    target = repo["ref"]["target"]
    rules = "v1@" + repo["rules"]["oid"]
    for change in target["history"]["nodes"]:
        prior = _prior(lookup, _one(change["parents"])["oid"])
        if _enabled(prior):
            current = prior
            continue
        # Only an off-to-on switch can start a new grant. Never search past it.
        if not _switch_only(prior, current) or not re.fullmatch(_SHA, change["oid"]):
            return None
        policy = lookup("""
        query($n:String!) {
          repository(owner:"basefoundry",name:"base") {
            merge:object(expression:$n) { ... on Commit {
              policy:history(first:1,path:"governance/rules") { nodes { oid } }
            } }
          }
        }""", change["oid"])["merge"]["policy"]
        if not policy["nodes"] or policy != target["policy"]:
            raise ValueError("Rules history changed.")
        linked = _one(change["associatedPullRequests"])
        number = linked["number"]
        pr = lookup(_PR, number)["pullRequest"]
        if (pr["state"] != "MERGED" or pr["baseRefName"] != "main"
                or pr["mergeCommit"]["oid"] != change["oid"] or linked["mergeCommit"] != pr["mergeCommit"]
                or (pr["mergedBy"] or {}).get("login") != "codeforester"):
            raise ValueError("Require a verified maintainer merge.")
        if (pr["changedFiles"] != 1
                or pr["files"]["nodes"] != [{"path": "base_manifest.yaml"}]):
            return None
        result = _grant(pr, number, rules)
        if result and lookup(_MAIN, 20) == repo:
            return {**result, "main": target["oid"]}
        return None
    return None


def read_activation(lookup: Lookup) -> Row | None:
    """Never infer eligibility from incomplete, malformed or ambiguous history."""
    try:
        return _activation(lookup)
    except (KeyError, TypeError, ValueError, AttributeError, OverflowError):
        return None

"""Read-only P3 comparison for an attended, independently authenticated Base record."""
from __future__ import annotations

import argparse
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from .issue_fingerprint import fingerprint
from .issue_structure import visible_prose
from .project_graphql import run_graphql
from .readiness_github import REPO, EvidenceError, Row

_QUERY = """
query($pr:Int!, $issue:Int!) {
  repository(owner:"basefoundry", name:"base") {
    nameWithOwner
    issue(number:$issue) { number state body issueType { name } updatedAt }
    pullRequest(number:$pr) {
      number state isDraft body updatedAt baseRefName baseRefOid headRefOid mergeable reviewDecision
      reviews(last:1) { nodes { databaseId author { login } lastEditedAt state body commit { oid } } }
      reviewThreads(first:100) { totalCount nodes { isResolved } }
      potentialMergeCommit { oid parents(first:2) { totalCount nodes { oid } } statusCheckRollup { state } }
    }
  }
}
"""
_GIT_ERRORS = (OSError, subprocess.SubprocessError, EvidenceError)
_OID = r"[0-9a-f]{40}"
_FIELDS = {"repository", "pr", "issue", "slice", "fingerprint", "base", "head", "review", "updated_at", "disposition"}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise EvidenceError(message)


def unique_keys(pairs: list[tuple[str, object]]) -> Row:
    require(len(dict(pairs)) == len(pairs), "Duplicate trusted record key.")
    return dict(pairs)


def positive(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and value > 0


def parse_record(number: int, text: str) -> Row:
    require(len(text) < 65537, "Record too large.")
    row = json.loads(text, object_pairs_hook=unique_keys)
    require(isinstance(row, dict) and row.keys() == _FIELDS, "Supply exactly the documented trusted record fields.")
    require(row["repository"] == REPO and positive(row["pr"]) and row["pr"] == number,
            "Wrong repository or pull request.")
    require(positive(row["issue"]) and re.fullmatch(r"S[1-9][0-9]*", row["slice"]) is not None,
            "Invalid issue or slice.")
    require(row["disposition"] in ("reviewed", "hold", "none") and bool(row["updated_at"]),
            "Confirm the current discussion and hold status.")
    if row["disposition"] == "reviewed":
        require(positive(row["review"]) and
                all(re.fullmatch(_OID, row[key]) for key in ("base", "head")), "Missing review or prior revisions.")
    else:
        require(all(row[k] is None for k in ("review", "base", "head")), "Omit disputed review evidence with nulls.")
    return row


def snapshot(record: Row) -> Row:
    require(os.environ.get("GH_HOST", "github.com") == "github.com", "Use github.com.")
    return run_graphql(_QUERY, {"pr": record["pr"], "issue": record["issue"]})["data"]["repository"]


def check_contract(record: Row, live: Row) -> None:
    issue, pr = live["issue"], live["pullRequest"]
    require(live["nameWithOwner"] == REPO and issue["number"] == record["issue"] and
            pr["number"] == record["pr"] and pr["state"] == issue["state"] == "OPEN" and
            pr["baseRefName"] == "main", "Expected the open Base PR and issue targeting main.")
    require(pr["updatedAt"] == record["updated_at"], "Refresh the discussion and confirm holds again.")
    require(all(re.fullmatch(_OID, pr[key]) for key in ("baseRefOid", "headRefOid")), "Invalid live revisions.")
    require(fingerprint(issue["issueType"]["name"], issue["body"]) == record["fingerprint"],
            "Check the current contract and any continuity evidence manually.")
    prose = visible_prose(pr["body"])
    sections = re.findall(r"^## Issue\n(.*?)(?=^## |\Z)", prose, re.M | re.S)
    owners = re.findall(r"\b(?:fixes|closes|resolves|part of)\s+#(\d+)\b", prose, re.I)
    require(len(sections) == 1 and owners == [str(issue["number"])] and
            re.match(r"(?i)(?:Fixes|Part of) #\d+\b", sections[0].strip()) is not None and
            re.findall(r"\bS\d+\b", sections[0]) == [record["slice"]], "Check the sole owner and slice in ## Issue.")
    slices = visible_prose(issue["body"]).split("#### Delivery slices\n")
    require(len(slices) == 2 and len(re.findall(rf"^{record['slice']} — .+", slices[1].split("\n#")[0], re.M)) == 1,
            "Check the planned delivery slice.")



def verify_checkpoint(review: Row, revision: str, risk: str, activation: Row | None, result: str) -> None:
    """Check independently observed structured facts, separate from P3 history comparison."""
    now = datetime.now(timezone.utc)
    when = datetime.strptime(review["time"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    require(review["revision"] == revision and review["risk"] == risk and risk in ("Low", "Medium", "High")
            and review["result"] == result and review["eligible"] is True and review["current"] is True
            and review["checks"] and review["author"] and review["publisher"]
            and when <= now < when + timedelta(days=30), "Verify current review, exact revision and eligibility.")
    if activation is not None:
        until = datetime.strptime(activation["until"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        since = datetime.strptime(activation["since"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        own = review["self"]
        require(since < when <= now < until and activation["rules"] and activation["decision"]
                and own["activation"] == activation and own["author"] == review["author"]
                and own["revision"] == revision and own["checks"] == review["checks"]
                and own["rationale"] and own["reversal"] and own["result"] == "pass",
                "Require current activation and the author's exact passing self-review.")
    if review["route"] == "independent":
        require(review["reviewer"] and review["reviewer"] != review["author"]
                and review["independence_verified"] is True, "Verify independent reviewer provenance.")
        return
    require(activation is not None and review["route"] == "self" and review["triggers"] == []
            and review["reviewer"] is None and review["discussion"] == []
            and (risk == "Low" or (risk == "Medium" and review["bounded_reversible"] is True)),
            "Obtain independent review for this checkpoint.")


def matches_review(record: Row, pr: Row) -> bool:
    """The operator establishes provenance and holds. Never infer them from a GitHub login."""
    reviews = pr["reviews"]["nodes"]
    if len(reviews) != 1:
        return False
    review = reviews[0]
    body = visible_prose(review["body"])
    return (all(re.search(rf"\b{re.escape(record[k])}\b", body) for k in ("base", "fingerprint")) and
            re.search(rf"#{record['issue']}\b", body) is not None and
            re.search(rf"\b{record['slice']}\b", body) is not None and
            review["databaseId"] == record["review"] and review["author"]["login"] == "codeforester" and
            review["state"] == "COMMENTED" and review["lastEditedAt"] is None and
            review["commit"]["oid"] == record["head"] and
            re.findall(r"^Verdict:.*$", body, re.M)
            == ["Verdict: Approved at " + record["head"]])


def git(env: dict[str, str], *args: str) -> bytes:
    result = subprocess.run(["git", "--no-replace-objects", *args], env=env, capture_output=True,
                            stdin=subprocess.DEVNULL, check=False, timeout=30)
    require(result.returncode == 0 and not result.stderr, "Git comparison failed or issued a warning.")
    return result.stdout


def isolated_git(directory: str) -> dict[str, str]:
    """Read objects only. Keep repository config, attributes in the checkout and helpers out."""
    env = {"PATH": os.environ["PATH"], "LC_ALL": "C", "GIT_CONFIG_NOSYSTEM": "1",
           "GIT_CONFIG_GLOBAL": os.devnull, "GIT_ATTR_NOSYSTEM": "1", "GIT_NO_LAZY_FETCH": "1"}
    require(git(env, "rev-parse", "--is-shallow-repository") == b"false\n", "Shallow history.")
    objects = Path(os.fsdecode(git(env, "rev-parse", "--path-format=absolute", "--git-path", "objects")[:-1]))
    require(objects.is_absolute() and os.pathsep not in str(objects) and not (objects / "info/alternates").exists()
            and not any((objects / "pack").glob("*.promisor")), "Unsupported object store.")
    git(env, "init", "--quiet", "--bare", "--template=", directory)
    return dict(env, GIT_DIR=directory, GIT_ALTERNATE_OBJECT_DIRECTORIES=str(objects))


def compare_ranges(env: dict[str, str], old: str, new: str) -> int:
    commits = git(env, "rev-list", "--no-merges", "--reverse", old).splitlines()
    require(bool(commits) and commits == git(env, "rev-list", "--no-merges", "--reverse", new).splitlines(),
            "Non-merge commits changed or missing.")
    lines = git(env, "range-diff", "--no-color", "--abbrev=40", "--no-ext-diff", "--no-textconv",
                old, new).splitlines()
    require(len(lines) == len(commits), "Incomplete range comparison.")
    for index, (oid, line) in enumerate(zip(commits, lines), 1):
        require(line.split(maxsplit=5)[:5] == [f"{index}:".encode(), oid, b"=", f"{index}:".encode(), oid],
                "Changed or ambiguous range comparison.")
    return len(commits)


def check_merges(env: dict[str, str], data: Row) -> None:
    previous = data["head"]
    base = data["base"]
    rows = git(env, "rev-list", "--first-parent", "--reverse", "--parents",
               f"{previous}..{data['live_head']}").decode("ascii").splitlines()
    for row in rows:
        fields = row.split()
        require(len(fields) == 3 and fields[1] == previous, "Expected a two-parent first-parent base update.")
        commit, _, parent = fields
        git(env, "merge-base", "--is-ancestor", parent, data["live_base"])
        git(env, "merge-base", "--is-ancestor", base, parent)
        require(parent not in (base, previous), "Redundant or ambiguous base update.")
        require(not git(env, "show", "--format=", "--remerge-diff", "--no-ext-diff", "--no-textconv", commit),
                "Nonempty remerge patch.")
        require(git(env, "merge-tree", "--write-tree", previous, parent) ==
                git(env, "rev-parse", commit + "^{tree}"), "Merge tree differs.")
        data["merges"].append({"commit": commit, "second_parent": parent, "remerge": "empty", "tree": "matched"})
        previous, base = commit, parent
    require(previous == data["live_head"], "Missing first-parent updates.")


def history(data: Row) -> str:
    with tempfile.TemporaryDirectory() as directory:
        env = isolated_git(directory)
        for key in ("base", "head", "live_base", "live_head"):
            require(git(env, "cat-file", "-t", data[key]) == b"commit\n", "Missing commit.")
        git(env, "merge-base", "--is-ancestor", data["base"], data["live_base"])
        require(len(git(env, "merge-base", "--all", data["live_base"], data["live_head"]).splitlines()) == 1,
                "Ambiguous live comparison base.")
        old = f"{data['base']}..{data['head']}"
        new = f"{data['live_base']}..{data['live_head']}"
        require(len(git(env, "merge-base", "--all", data["base"], data["head"]).splitlines()) == 1,
                "Ambiguous comparison base.")
        data["non_merge_count"] = compare_ranges(env, old, new)
        data["range_diff"] = "unchanged"
        if data["head"] == data["live_head"]:
            return "unchanged_head"
        check_merges(env, data)
        return "pending_reverification"


def integration(pr: Row) -> Row:
    threads = pr["reviewThreads"]
    nodes = threads["nodes"]
    complete = len(nodes) == threads["totalCount"] and all(isinstance(t["isResolved"], bool) for t in nodes)
    facts = {"mergeable": pr["mergeable"], "merge_result": None, "validation": "unavailable",
             "required_check_freshness": "unverified",
             "unresolved_threads": sum(not t["isResolved"] for t in nodes) if complete else None}
    merge = pr["potentialMergeCommit"]
    if merge and re.fullmatch(_OID, merge["oid"]) and merge["parents"]["totalCount"] == 2 and [
            n["oid"] for n in merge["parents"]["nodes"]] == [pr["baseRefOid"], pr["headRefOid"]]:
        facts["merge_result"] = merge["oid"]
        facts["validation"] = (merge["statusCheckRollup"] or {}).get("state", "unavailable")
    return facts


def classify(record: Row, live: Row) -> Row:
    check_contract(record, live)
    pr = live["pullRequest"]
    data = dict(record, live_base=pr["baseRefOid"], live_head=pr["headRefOid"], integration=integration(pr),
                range_diff="not_verified", merges=[], result="no_usable_approval")
    if record["disposition"] == "hold" or pr["isDraft"] or pr["reviewDecision"] == "CHANGES_REQUESTED":
        data["result"] = "hold"
    elif record["disposition"] == "reviewed" and matches_review(record, pr):
        try:
            data["result"] = history(data)
        except _GIT_ERRORS as exc:
            data["result"] = "full_review_required"
            data["reason"] = str(exc) if isinstance(exc, EvidenceError) else "Git unavailable."
    data["needs_full_head_evidence"] = data["result"] != "unchanged_head"
    return data


def inspect(record: Row) -> Row:
    live = snapshot(record)
    data = classify(record, live)
    require(snapshot(record) == live, "Evidence changed during inspection. Recheck all inputs.")
    return data


def summary(data: Row) -> str:
    gates = data["integration"]
    threads = gates["unresolved_threads"]
    merge = gates["merge_result"] or "unavailable"
    return (f"#{data['pr']} {data['result']} (advisory only) {data.get('reason', '')}\n"
            f"Base {data['base'] or '(no prior)'} -> {data['live_base']}\n"
            f"Head {data['head'] or '(no prior)'} -> {data['live_head']}\n"
            f"Range {data['range_diff']}, {len(data['merges'])} verified base updates. "
            f"{gates['mergeable']}, merge result {merge}, validation {gates['validation']}, "
            f"unresolved threads {threads if threads is not None else 'unavailable'}, required checks unverified.")


class Parser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        raise ValueError("Invalid arguments.")


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    parser = Parser(prog="basectl gh pr review-evidence", allow_abbrev=False,
                    description="Check P3 against trusted JSON on stdin. Never approves a PR.")
    parser.add_argument("number", type=int)
    parser.add_argument("--trusted-record", action="store_true", required=True,
                        help="Confirm independently verified provenance, revisions and current holds on stdin.")
    parser.add_argument("--format", choices=("text", "json"), default="text")
    data, error = {}, None
    try:
        options = parser.parse_args(args)
        record = parse_record(options.number, sys.stdin.read(65537))
        data = inspect(record)
        code = 0 if data["result"] == "unchanged_head" else 3
    except (ValueError, TypeError, OSError, AttributeError, KeyError, RuntimeError) as exc:
        code = 2 if isinstance(exc, ValueError) else 1
        error = {"type": "usage_error" if code == 2 else "upstream_error", "details": {},
                 "message": str(exc) if isinstance(exc, EvidenceError) else "Check inputs and GitHub evidence."}
    if "json" in args or "--format=json" in args:
        print(json.dumps({"schema_version": 1, "command": "gh pr review-evidence", "data": data,
                          "status": "error" if error else "warn" if code else "ok", "error": error}))
    elif error:
        print(error["message"], file=sys.stderr)
    else:
        print(summary(data))
    return code


if __name__ == "__main__":
    raise SystemExit(main())

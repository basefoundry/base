"""Bind a single delegation receipt to separately observed current authority."""
from __future__ import annotations

import argparse
import hashlib
from datetime import datetime, timezone
import json
import re
import sys

import base_cli

from .issue_fingerprint import fingerprint
from .readiness_github import approval_policy, EvidenceError, REPO, Row
from .review_evidence import positive, require, unique_keys, verify_checkpoint

PREFIX = "Base delegation v1 "
OID = r"[0-9a-f]{40}"
LINK = r"https://github\.com/basefoundry/base/(issues|pull)/[1-9][0-9]*#issuecomment-[1-9][0-9]*"


def fields(row: Row, names: str) -> None:
    """Reject extensions, empty values and partial records."""
    require(isinstance(row, dict) and row.keys() == set(names.split())
            and all(isinstance(v, str) and v.strip() for v in row.values()),
            f"Supply exactly these nonempty text fields: {names}.")


def instant(value: str) -> datetime:
    require(bool(re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", value)), "Require UTC seconds.")
    return datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)


def direction(row: Row) -> None:
    """Syntax only. An agent cannot authenticate the origin of a human instruction."""
    items = row["items"]
    fields({k: v for k, v in row.items() if k != "items"},
           "kind repository batch person tool model session receiver channel origin issued expires revocation")
    require(row["kind"] == "direction" and row["repository"] == REPO and row["person"] == "codeforester"
            and row["channel"] in ("direct-voice", "direct-text")
            and row["origin"] == "agent-attested-human-origin-unproved"
            and instant(row["issued"]) < instant(row["expires"]), "Require bounded direct maintainer direction.")
    require(isinstance(items, dict) and bool(items), "Freeze the named items.")
    for number, actions in items.items():
        require(bool(re.fullmatch("[1-9][0-9]*", number)) and isinstance(actions, list)
                and actions in (["ready"], ["pr_merge"], ["ready", "pr_merge"]),
                "Name each issue and its exact actions once.")


def receipt(row: Row) -> None:
    fields(row, "kind repository action batch direction policy target issue type fingerprint digest risk "
           "person operator tool model session role permissions revocation review checks event performed "
           + ("head merge audit" if row["action"] == "pr_merge" else ""))
    require(row["kind"] == "receipt" and row["repository"] == REPO and row["action"] in ("ready", "pr_merge")
            and row["role"] == "operator" and row["risk"] in ("Low", "Medium", "High")
            and row["type"] in ("Bug", "Task", "Feature") and re.fullmatch("[1-9][0-9]*", row["issue"])
            and re.fullmatch("v1:sha256:[0-9a-f]{64}", row["fingerprint"])
            and re.fullmatch("[0-9a-f]{64}", row["digest"])
            and all(re.fullmatch(OID, row[k]) for k in ("policy", "head", "merge") if k in row)
            and re.fullmatch(LINK, row["direction"]), "Invalid receipt identity or revision.")
    instant(row["performed"])


def render(row: Row) -> str:
    """Produce canonical bytes. No rendering operation establishes authority."""
    if row["kind"] == "direction":
        direction(row)
    else:
        receipt(row)
    line = PREFIX + json.dumps(row, sort_keys=True, separators=(",", ":"), allow_nan=False)
    require(len(line) <= 65536, "Oversize delegation record.")
    return line


def original(comment: Row, publisher: str) -> Row:
    text = comment["body"]
    require(comment["updatedAt"] == comment["createdAt"] and comment["isMinimized"] is False
            and comment["author"]["login"] == publisher and re.fullmatch(LINK, comment["url"])
            and text.startswith(PREFIX) and len(text) <= 65536, "Require original unedited delegation evidence.")
    try:
        row = json.loads(text[len(PREFIX):], object_pairs_hook=unique_keys)
    except (ValueError, RecursionError) as exc:
        raise EvidenceError("Reject malformed or mixed delegation evidence.") from exc
    require(text == render(row), "Use a single canonical delegation record without surrounding text.")
    return row


def check_merge(live: Row, claim: Row) -> None:
    pr = live["pr"]
    require(isinstance(pr["escalated"], bool) and pr["review"]["time"] > live["issue"]["time"]
            and re.fullmatch(LINK, claim["audit"]) and pr["accepted_decisions"] is True
            and pr["actual_scope_verified"] is True, "Require verified scope, issue review and acceptance.")
    require(positive(pr["number"]) and claim["target"] == f"pull/{pr['number']}/main"
            and pr["internal"] is True and pr["association"] == "Part of"
            and all(pr[k] == [] for k in ("body_closures", "commit_closures", "linked_closures", "open_threads"))
            and pr["parents"] == [claim["policy"], claim["head"]] and pr["merge"] == claim["merge"]
            and pr["head"] == claim["head"] and pr["required_passed_at"] == claim["merge"]
            and pr["branch_passed_at"] == claim["head"]
            and pr["paths_at"] == [claim["policy"], claim["head"], claim["merge"]]
            and pr["paths"] in (["clean", "governance"] if live["scope"] == "governance" else ["clean"])
            and pr["audit"] == claim["audit"] and pr["audit_state"] in ("pending", "passed"),
            "Stop merge. Check protected paths, scope, checks, closures, holds and audit on the current result.")
    require(isinstance(pr["threads"], dict) and sorted(pr["threads"]) == sorted(pr["thread_ids"])
            and pr["audit_threads"] == pr["threads"], "Reconcile the complete thread inventory.")
    for thread in pr["threads"].values():
        require(thread["disposition"] in ("confirmed", "withdrawn") and thread["by_reviewer"] is True
                and instant(thread["decision"]) < instant(thread["resolved"]),
                "Verify reviewer disposition before resolution.")
    verify_checkpoint(pr["review"], claim["head"], claim["risk"], live["activation"], "Approved")


def authorize(live: Row, policy: Row) -> Row:
    """Validate trusted observations before action and again at readback. Never accept stdin here."""
    activation = live["activation"]
    if activation is not None:
        require(policy["settings"].self_review_enabled is True and activation["main"] == policy["oid"],
                "Recheck activation against the same trusted main revision.")
    claim = live["observed"]
    require(claim["repository"] == REPO and re.fullmatch(OID, policy["oid"])
            and claim["person"] == "codeforester" and claim["operator"]
            and all(re.fullmatch(LINK, claim[k]) for k in ("permissions", "review", "checks", "revocation"))
            and all(claim[k] == live["binding"][k] for k in ("operator", "tool", "model", "session", "role"))
            and live["contract"] == [claim[k] for k in ("issue", "type", "fingerprint", "digest")]
            and live["fresh"] is True and live["consumed"] is False,
            "Recheck exact contract, actor binding, freshness and prior use.")
    action = claim["action"]
    merge = action == "pr_merge"
    require(action in ("ready", "pr_merge") and claim["policy"] == policy["oid"]
            and not policy["settings"].requires_human_approval(action, claim["risk"]),
            "Current trusted main requires personal approval.")
    grant = original(live["direction"], live["receiver"])
    direction(grant)
    require(grant == live["frozen"] and claim["direction"] == live["direction"]["url"]
            and claim["batch"] == grant["batch"] and action in grant["items"].get(claim["issue"], [])
            and grant["receiver"] == live["receiver"] and claim["person"] == grant["person"]
            and claim["revocation"] == grant["revocation"], "Reconcile the original named direction.")
    now = datetime.now(timezone.utc)
    require(instant(grant["issued"]) <= instant(live["direction"]["createdAt"]) <= now < instant(grant["expires"])
            and live["authority"] == "current" and live["holds"] == [] and live["findings"] == []
            and live["decisions"] == [] and live["scope"] in ("ordinary", "governance")
            and (live["scope"] != "governance" or live["exception_current"] is True),
            "Stop on expiry, revoked or uncertain authority, mixed protected effects or open decisions.")
    require(claim["operator"] != claim["person"] and claim["role"] == "operator"
            and live["rights"] == {actor: [action, claim["target"], claim["permissions"]]
                                   for actor in (claim["person"], claim["operator"])},
            "Verify effective permissions for both actors on this Project or repository and branch.")
    issue = live["issue"]
    require(claim["review"] == live["review_link"] and claim["checks"] == live["checks_link"]
            and live["checks_passed"] is True and (merge or claim["target"] == "basefoundry/projects/10")
            and (merge or issue["risk"] == claim["risk"]), "Verify target, review and checks.")
    verify_checkpoint(issue, claim["fingerprint"], issue["risk"], live["activation"], "Ready")
    if merge:
        check_merge(live, claim)
        if live["pr"]["escalated"] is True or issue["risk"] != claim["risk"]:
            require(issue["route"] == "independent" and instant(issue["time"]) < instant(live["pr"]["review"]["time"]),
                    "Reassess scope and obtain independent issue review before PR review.")
    return claim


def observe(_action: str, _number: int) -> Row:
    """No production identity observer is installed. Never substitute a caller-supplied snapshot."""
    raise EvidenceError("Stop delegation. Cannot verify current permissions and revocation for both actors.")



def verify_start(issue: Row, event: Row, entries: list[Row]) -> Row:
    """Match exactly one Ready receipt before each start attempt, including the final refresh."""
    require(len(entries) == 1, "Reconcile repeated or malformed delegation records.")
    try:
        entry = entries[0]
        claim = original(entry, event["actor"]["login"])
        receipt(claim)
        live = observe("ready", issue["number"])
        require(live["activation"] == issue.get("activation"), "Recheck trusted activation on current main.")
        require(claim == authorize(live, issue["approval_policy"]) and claim["action"] == "ready"
                and claim["issue"] == str(issue["number"]) and claim["type"] == issue["issueType"]["name"]
                and claim["digest"] == hashlib.sha256(issue["body"].encode()).hexdigest()
                and claim["fingerprint"] == fingerprint(claim["type"], issue["body"])
                and claim["risk"] == issue["fields"]["risk_tier"]
                and claim["event"] == event["id"] and claim["performed"] == event["createdAt"]
                and claim["operator"] == event["actor"]["login"] and entry["url"] == live["receipt_url"]
                and live["direction"]["createdAt"] < event["createdAt"] < entry["createdAt"]
                and instant(entry["createdAt"]) <= datetime.now(timezone.utc)
                and live["issue"]["time"] < event["createdAt"], "Reconcile delegated Ready event and contract.")
        return {"receipt": entry["url"], "observed": claim, "review": live["issue"],
                "direction": live["direction"], "activation": live["activation"]}
    except (KeyError, TypeError, ValueError, RecursionError, AttributeError) as exc:
        raise EvidenceError("Incomplete delegated Ready evidence. Stop before start.") from exc


def main() -> int:
    parser = argparse.ArgumentParser(prog="basectl gh delegation",
                                     description="Format a proposal or check live authority. No writes.")
    parser.add_argument("operation", choices=("format", "ready", "pr_merge"))
    parser.add_argument("number", nargs="?", type=int)
    args = parser.parse_args()
    try:
        if args.operation == "format" and args.number is None:
            text = sys.stdin.read(65537)
            require(len(text) <= 65536, "Oversize delegation proposal.")
            print(render(json.loads(text, object_pairs_hook=unique_keys)))
        else:
            require(args.operation != "format" and positive(args.number), "Specify the target number.")
            live = observe(args.operation, args.number)
            require(live["observed"]["action"] == args.operation, "Unexpected action.")
            claim = authorize(live, approval_policy())
            number = live["pr"]["number"] if args.operation == "pr_merge" else int(claim["issue"])
            require(number == args.number, "Unexpected target.")
            print("Evidence checked. Recheck immediately before acting and verify the resulting event.")
    except (ValueError, TypeError, KeyError, AttributeError, RecursionError, EvidenceError, OSError) as exc:
        print(str(exc) if isinstance(exc, EvidenceError) else "Invalid delegation evidence. Stop.", file=sys.stderr)
        return base_cli.ExitCode.FAILURE
    return base_cli.ExitCode.SUCCESS


if __name__ == "__main__":
    sys.exit(main())

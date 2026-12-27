"""Shared read-only issue checks and the guarded Base start handoff."""
from __future__ import annotations

import argparse
from contextlib import redirect_stderr, redirect_stdout
from datetime import date
from io import StringIO
import json
import re
import subprocess
import sys

from .issue_fingerprint import fingerprint
from .issue_structure import structure_errors, visible_prose
from .readiness_github import CONFIG, OWNER, PROJECT, REPO, EvidenceError, Row, collect
from .readiness_approval import approval_errors, decisions, historical_contract

BEFORE_START = "before-start"
READ_ERRORS = (OSError, ValueError, OverflowError, RuntimeError, KeyError, TypeError,
               AttributeError, subprocess.SubprocessError)


def dependency_checks(issue: Row, mode: str) -> tuple[list[str], list[str]]:
    failures, pending = [], []
    prose = visible_prose(issue["body"] or "") if issue["dependencies"] else ""
    for item in issue["dependencies"]:
        key = f'{item["repository"]["nameWithOwner"]}#{item["number"]}'
        if item["state"] == "CLOSED":
            continue
        if item["state"] != "OPEN":
            raise EvidenceError("Refresh missing dependency state.")
        pending.append(key)
        short = f'#{item["number"]}' if item["repository"]["nameWithOwner"] == REPO else key
        kinds = re.findall(rf"^Blocked by {re.escape(short)} \((review|implementation)\): .+",
                           prose, re.MULTILINE)
        if len(kinds) != 1:
            failures.append(f"Clarify {key} as a review or implementation dependency.")
        elif mode == BEFORE_START or kinds[0] == "review":
            failures.append(f"Resolve {kinds[0]} prerequisite {key}.")
    return failures, pending


def metadata_errors(issue: Row, mode: str) -> list[str]:
    fields = issue["fields"]
    errors = []
    allowed = ("Ready",) if mode == BEFORE_START else ("Triage", "Ready")
    if fields["status"] not in allowed:
        errors.append("Require Project Status " + " or ".join(allowed) + ".")
    for key in ("area", "priority", "effort"):
        if not fields.get(key):
            errors.append(f"Set {key} at its configured source.")
    if fields["field_source"]:
        tier = fields.get("risk_tier")
        if tier not in ("Low", "Medium", "High"):
            errors.append("Provide a current Risk tier assessment.")
        if fields.get("start_date"):
            date.fromisoformat(fields["start_date"])
    return errors


def evaluate(issue: Row, mode: str, record: Row) -> Row:
    """Reusable by intake. Do not fetch, write, classify intent or grant approval."""
    kind = (issue["issueType"] or {}).get("name")
    body = issue["body"] or ""
    fields = issue["fields"]
    missing = metadata_errors(issue, mode)
    errors, pending = dependency_checks(issue, mode)
    if issue["state"] != "OPEN":
        errors.append("Use an open issue.")
    if not issue["assignees"]:
        errors.append("Set a native assignee.")
    if mode not in ("before-review", BEFORE_START):
        raise EvidenceError("Select before-review or before-start.")
    if kind not in ("Bug", "Task", "Feature"):
        errors.append("Set native Type to Bug, Feature or Task.")
    historical = historical_contract(issue, record)
    digest = None
    if historical:
        sections = []
    else:
        sections = structure_errors(kind or "", body)
        try:
            digest = fingerprint(kind, body)
        except ValueError:
            sections.append("Correct the contract for the supported v1 fingerprint.")
    errors.extend(approval_errors(issue, mode, record, digest, historical))
    errors = list(dict.fromkeys(sections + missing + errors))
    return {"issue_number": issue["number"], "repository": REPO, "mode": mode, "issue_type": kind,
                "readiness": "not_ready" if errors else "ready", "fingerprint": digest,
                "body": {"status": "error" if sections else "ok", "missing_sections": sections},
                "project": {"requested": True, "owner": OWNER, "number": PROJECT, "fields": fields,
                             "status": "error" if missing else "ok", "missing_fields": missing},
                "labels": issue["labels"], "assignees": issue["assignees"],
                "open_dependencies": pending, "findings": errors}


def _transition(issue: Row) -> None:
    # Reuse the same project writer and its conditional Start date update.
    from .engine import run_command
    from .project_parser import parse_args

    number, fields = issue["number"], issue["fields"]
    args = ("project", "issue", "set-fields", str(number), "--project", "base", "--owner", OWNER,
            "--repo", REPO, "--status", "In Progress", "--no-defaults", "--config", str(CONFIG))
    expected = fields.get("start_date") or date.today().isoformat()
    if fields["field_source"]:
        args += ("--start-date-today-if-empty",)
    try:
        with redirect_stdout(StringIO()), redirect_stderr(StringIO()):
            result = run_command(parse_args(args))
        current = collect(number, False)
        after = current["fields"]
        changed = any(current[k] != issue[k] for k in
                      ("id", "body", "issueType", "state", "dependencies", "assignees"))
        changed |= any(fields.get(key) != after.get(key)
                       for key in ("area", "priority", "effort", "risk_tier", "field_source"))
        bad_date = fields["field_source"] and after["start_date"] != expected
        if result or after["status"] != "In Progress" or changed or bad_date:
            raise EvidenceError("Readback differs.")
    except READ_ERRORS + (SystemExit,) as exc:
        raise EvidenceError("Start may be partial. Reconcile Status and Start date on Project #10 "
                            "and recheck the contract before continuing.") from exc


def run(options: argparse.Namespace) -> Row:
    if (options.no_project or options.allow_cross_repo or options.project_owner.lower() != OWNER
            or options.project_number != PROJECT or options.project != "base"):
        raise EvidenceError("Use the linked basefoundry/base Project #10 without bypass flags.")
    if options.start and options.mode != BEFORE_START:
        raise EvidenceError("Start requires before-start checks.")
    record = decisions(options.number)
    history = options.mode == BEFORE_START or bool(record)
    issue = collect(options.number, history)
    data = evaluate(issue, options.mode, record)
    if options.start and not data["findings"]:
        if collect(options.number, True) != issue or decisions(options.number) != record:
            raise EvidenceError("Evidence changed during preflight. Refresh and reconcile before starting.")
        _transition(issue)
    return data


def main() -> int:
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("number", type=int)
    parser.add_argument("--mode", choices=("before-review", BEFORE_START), default="before-review")
    parser.add_argument("--format", choices=("text", "json"), default="text")
    parser.add_argument("--project-owner", default=OWNER)
    parser.add_argument("--project-number", default=PROJECT, type=int)
    parser.add_argument("--project", default="base")
    for flag in ("start", "no-project", "allow-cross-repo"):
        parser.add_argument("--" + flag, action="store_true")
    options = parser.parse_args()
    error = None
    data = None
    try:
        data = run(options)
        findings = data["findings"]
    except READ_ERRORS as exc:
        message = (str(exc) if isinstance(exc, EvidenceError) else
                   "Cannot verify required evidence. Check Base policy, issue history and Project access.")
        findings = [message]
        error = {"type": "upstream_error", "message": f"{options.mode}: {message}"}
    status = "error" if findings else "ok"
    if options.format == "json":
        print(json.dumps({"schema_version": 1, "command": "gh issue readiness", "status": status,
                              "data": data, "error": error}))
    elif not options.start or findings:
        stream = sys.stderr if options.start else sys.stdout
        print(f"#{options.number} {options.mode}: {status}", file=stream)
        for item in (data or {}).get("open_dependencies", []):
            print(f"Open dependency: {item}", file=stream)
        for finding in findings:
            print(f"- {finding}", file=stream)
        print("Mechanical checks do not authorize implementation.", file=stream)
    return int(bool(findings))


if __name__ == "__main__":
    raise SystemExit(main())

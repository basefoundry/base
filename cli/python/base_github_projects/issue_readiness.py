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
from .readiness_delegation import body_at_ready, readiness_output, trusted_channel
from .readiness_approval import IN_FLIGHT, approval_evidence, historical_event, with_delegation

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


def evaluate(issue: Row, mode: str) -> Row:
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
    historical = historical_event(issue) if fields["status"] == "Ready" else None
    digest = None
    if historical:
        sections = []
    else:
        sections = structure_errors(kind or "", body)
        try:
            digest = fingerprint(kind, body)
        except ValueError:
            sections.append("Correct the contract for the supported v1 fingerprint.")
    evidence = {}
    if fields["field_source"] and issue["number"] in IN_FLIGHT:
        marker = f"Risk assessment: {fields['risk_tier']}"
        if marker not in visible_prose(body).splitlines():
            errors.append("Document a current Risk assessment. Record-only values cannot qualify.")
    if (mode == BEFORE_START or historical) and kind and not sections:
        try:
            evidence = approval_evidence(issue, historical)
            evidence["current_fingerprint"] = digest
            if evidence["delegated_ready"] and not recorded_checks_passed(issue, evidence):
                errors.append("The checks comment in the delegated Ready record is stale, incomplete or did not pass.")
        except EvidenceError as exc:
            errors.append(str(exc))
    errors = list(dict.fromkeys(sections + missing + errors))
    return {"issue_number": issue["number"], "repository": REPO, "mode": mode, "issue_type": kind,
                "readiness": "not_ready" if errors else "ready", "fingerprint": digest,
                "body": {"status": "error" if sections else "ok", "missing_sections": sections},
                "project": {"requested": True, "owner": OWNER, "number": PROJECT, "fields": fields,
                             "status": "error" if missing else "ok", "missing_fields": missing},
                "labels": issue["labels"], "assignees": issue["assignees"],
                "open_dependencies": pending, "findings": errors, "evidence": evidence}


def _recorded_types_match(data: Row) -> bool:
    """The command prints lists of names, and text or null for each Project field."""
    lists = [data[key] for key in ("assignees", "labels", "open_dependencies")]
    return (all(isinstance(names, list) for names in lists)
            and all(isinstance(name, str) and name.strip() for names in lists for name in names)
            and all(value is None or isinstance(value, str) for value in data["project"]["fields"].values()))


def recorded_checks_passed(issue: Row, evidence: Row) -> bool:
    """Judge the recorded result by the rules that produce it.

    Labels, assignees and planning fields can change after Ready, so take them from the
    record. The issue, Type, contract, risk and dependencies come from live evidence.
    """
    comments = [c for c in issue["comments"] if c["url"] == evidence["delegated_ready"]["checks"]]
    if (len(comments) != 1 or not trusted_channel(comments[0])
            or comments[0]["createdAt"] >= evidence["ready_at"]):
        return False
    output = readiness_output(comments[0]["body"])
    try:
        data = output["data"]
        fields, pending = data["project"]["fields"], data["open_dependencies"]
        if (not _recorded_types_match(data) or fields.keys() != issue["fields"].keys() or fields["status"] != "Triage"
                or any(fields[key] != issue["fields"][key] for key in ("field_source", "risk_tier"))):
            return False
        # A dependency that was open then can be closed now, so judge it by its state then.
        dependencies = [{**d, "state": "OPEN" if f'{d["repository"]["nameWithOwner"]}#{d["number"]}' in pending
                         else "CLOSED"} for d in issue["dependencies"]]
        earlier = {**issue, "body": body_at_ready(issue, evidence["ready_at"]), "fields": fields,
                   "assignees": data["assignees"], "labels": data["labels"], "dependencies": dependencies}
        expected = evaluate(earlier, "before-review")
        # Compare as text, because Python treats true, 1 and 1.0 as equal.
        return not expected["findings"] and (json.dumps(output, sort_keys=True)
                                             == json.dumps(json.loads(json_output(expected, [])), sort_keys=True))
    except (KeyError, TypeError, AttributeError, ValueError, EvidenceError):
        return False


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


def _collect(options: argparse.Namespace) -> Row:
    issue = collect(options.number, True)
    return with_delegation(issue) if options.mode == BEFORE_START else issue


def run(options: argparse.Namespace) -> Row:
    if (options.no_project or options.allow_cross_repo or options.project_owner.lower() != OWNER
            or options.project_number != PROJECT or options.project != "base"):
        raise EvidenceError("Use the linked basefoundry/base Project #10 without bypass flags.")
    if options.start and options.mode != BEFORE_START:
        raise EvidenceError("Start requires before-start checks.")
    issue = _collect(options)
    data = evaluate(issue, options.mode)
    if data["findings"] or not data["evidence"]:
        return data
    if not confirm(data):
        data["findings"].append("Direct maintainer confirmation required in an attended terminal.")
        data["readiness"] = "not_ready"
        return data
    refreshed = _collect(options)
    if refreshed != issue or evaluate(refreshed, options.mode) != data:
        raise EvidenceError("Evidence changed during confirmation. Reconcile before starting.")
    if options.start:
        _transition(issue)
        print("Prepared GitHub record (review before posting):", public_record(data), file=sys.stderr)
    return data


def public_record(data: Row) -> str:
    facts = json.dumps(data["evidence"], sort_keys=True, ensure_ascii=True)
    return (f"Base #{data['issue_number']} · attended confirmation of Ready attribution, risk, "
            "applicable reviewer independence, resolved findings and edit continuity. "
            "Separate implementation direction required.\n" + facts)


def confirm(data: Row) -> bool:
    """No flag, redirected input or GitHub identity can stand in for this step."""
    if not sys.stdin.isatty() or not sys.stderr.isatty():
        return False
    phrase = f"confirm {data['issue_number']} {data['evidence']['body'][:12]}"
    print("Maintainer only. Agents must not answer. Review the exact GitHub evidence:", file=sys.stderr)
    print(json.dumps(data["evidence"], sort_keys=True, indent=2, ensure_ascii=True), file=sys.stderr)
    if data["evidence"].get("delegated_ready"):
        print("An agent recorded this Ready. Confirm you named this issue in a batch direction that let an "
              "agent set it, that the direction has not ended and that you have not stopped it. Confirm the planned "
              "work is not on the always-Ramesh list, or is governance work that the exception covers. "
              "See docs/governance/BASE-PROFILE.md#human-approval-gates.", file=sys.stderr)
    else:
        print("No agent recorded this Ready. Confirm you set Ready yourself. Decline if an agent set it.",
              file=sys.stderr)
    print("Confirm the risk is a current assessment, all applicable "
          "reviewers are independent, all findings are resolved and all listed edits were authorized "
          "and meaning-preserving. Verify later comments and reviewer acknowledgment of any disputes. "
          "Decline on missing or conflicting evidence. This does not authorize work.", file=sys.stderr)
    print(f"Type {phrase} to attest, or press Enter to stop: ", end="", file=sys.stderr, flush=True)
    return sys.stdin.readline().rstrip("\r\n") == phrase


def json_output(data: Row | None, findings: list[str], error: Row | None = None) -> str:
    """The full result. A delegated Ready record links a comment that holds it."""
    return json.dumps({"schema_version": 1, "command": "gh issue readiness",
                       "status": "error" if findings else "ok", "data": data, "error": error})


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
        print(json_output(data, findings, error))
    elif not options.start or findings:
        stream = sys.stderr if options.start else sys.stdout
        print(f"#{options.number} {options.mode}: {status}", file=stream)
        if data and data["evidence"]:
            print(json.dumps(data["evidence"], sort_keys=True), file=stream)
        for item in (data or {}).get("open_dependencies", []):
            print(f"Open dependency: {item}", file=stream)
        for finding in findings:
            print(f"- {finding}", file=stream)
        print("Mechanical checks do not authorize implementation.", file=stream)
    return int(bool(findings))


if __name__ == "__main__":
    raise SystemExit(main())

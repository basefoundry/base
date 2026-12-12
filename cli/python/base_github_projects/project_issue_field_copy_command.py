from __future__ import annotations

from collections import Counter
from collections.abc import Callable
from dataclasses import dataclass, field as dataclass_field
from datetime import datetime, timezone
import json
from pathlib import Path
import sys
import time
from typing import Any

import base_cli

from .project_field_resolution import clash_message, has_issue_field_clash, resolve_project_field
from .project_model import FieldUpdate, ProjectArguments, ProjectField, ProjectIssueData
from .project_operations import ProjectOperations


PRIORITY_FORWARD = {"P0": "Urgent", "P1": "High", "P2": "Medium", "P3": "Low"}
EFFORT_FORWARD = {"T": "Tiny", "S": "Small", "M": "Medium", "L": "Large"}
PRIORITY_REVERSE = {value: key for key, value in PRIORITY_FORWARD.items()}
EFFORT_REVERSE = {value: key for key, value in EFFORT_FORWARD.items()}
COPY_WRITE_INTERVAL_SECONDS = 8.0


@dataclass
class CopyWriteProgress:
    values_written: int = 0
    requests: int = 0


@dataclass
class CopyReadback:
    items: tuple[ProjectIssueData, ...]
    mismatches: list[tuple[ProjectIssueData, str, str, str]] = dataclass_field(default_factory=list)
    unverifiable: list[tuple[ProjectIssueData, str, str, str]] = dataclass_field(default_factory=list)
    drift: list[tuple[ProjectIssueData, list[str]]] = dataclass_field(default_factory=list)

    @property
    def failed(self) -> bool:
        return bool(self.mismatches or self.unverifiable or self.drift)


@dataclass
class CopyWriter:
    ops: ProjectOperations
    pause: Callable[[float], None]
    progress: CopyWriteProgress = dataclass_field(default_factory=CopyWriteProgress)
    field_ids_by_owner: dict[str, dict[str, int]] = dataclass_field(default_factory=dict)

    def write_issue_fields(self, row: dict[str, Any], item: ProjectIssueData) -> None:
        repo_owner = item.repository.split("/", 1)[0]
        if repo_owner not in self.field_ids_by_owner:
            self.field_ids_by_owner[repo_owner] = self.ops.organization_issue_field_ids(repo_owner)
        if self.progress.requests:
            self.pause(COPY_WRITE_INTERVAL_SECONDS)
        self.ops.write_issue_field_values(
            repo_owner,
            item.repository,
            item.number,
            row["changes"],
            field_ids=self.field_ids_by_owner[repo_owner],
        )
        self.progress.requests += 1
        self.progress.values_written += len(row["changes"])

    def write_project_fields(self, row: dict[str, Any], project_id: str, item: ProjectIssueData) -> None:
        for update in row["changes"]:
            if self.progress.requests:
                self.pause(COPY_WRITE_INTERVAL_SECONDS)
            self.ops.update_item_field(project_id, item.item_id, update)
            self.progress.requests += 1
            self.progress.values_written += 1


def copy_issue_fields_command(
    args: ProjectArguments,
    ops: ProjectOperations,
    *,
    sleep: Callable[[float], None] | None = None,
) -> int:
    owner = ops.require_owner(args)
    owner_info = ops.find_owner_and_project(owner, args.project_title or "")
    if owner_info.project is None:
        raise ops.ProjectError(f"Project '{args.project_title}' was not found for owner '{owner}'.")
    project = owner_info.project
    items = ops.fetch_project_issue_items(project.project_id)
    fields = ops.fetch_project_fields(project.project_id)
    direction = args.copy_direction or ""
    pause = sleep or time.sleep
    if direction not in {"project-to-issue", "issue-to-project"}:
        raise ops.ProjectUsageError("Copy direction must be project-to-issue or issue-to-project.")

    try:
        plan = make_copy_plan(items, fields, direction, project_title=project.title)
    except ValueError as exc:
        raise ops.ProjectUsageError(str(exc)) from exc
    readback = None
    if args.write:
        if not args.export_path:
            raise ops.ProjectUsageError("--write requires --export <path> for the before-state snapshot.")
        try:
            write_before_state(Path(args.export_path), project, direction, items)
        except OSError as exc:
            raise ops.ProjectUsageError(f"Could not write before-state export '{args.export_path}': {exc}.") from exc
        readback, values_written = write_copy_plan(
            project,
            fields,
            plan,
            direction,
            CopyWriter(ops, pause),
        )
    else:
        values_written = 0

    report(plan, direction, dry_run=not args.write, values_written=values_written, readback=readback)
    return base_cli.ExitCode.FAILURE if readback is not None and readback.failed else base_cli.ExitCode.SUCCESS


def write_copy_plan(
    project: Any,
    fields: tuple[ProjectField, ...],
    plan: list[dict[str, Any]],
    direction: str,
    writer: CopyWriter,
) -> tuple[CopyReadback, int]:
    try:
        for row in plan:
            if not row["changes"]:
                continue
            item = row["item"]
            if direction == "project-to-issue":
                writer.write_issue_fields(row, item)
            else:
                writer.write_project_fields(row, project.project_id, item)
        refreshed_items = writer.ops.fetch_project_issue_items(project.project_id)
        readback = verify_copy_plan(plan, refreshed_items, fields, direction, project_title=project.title)
    except ValueError as exc:
        report_copy_failure(writer.progress.values_written)
        raise writer.ops.ProjectUsageError(str(exc)) from exc
    except Exception:
        report_copy_failure(writer.progress.values_written)
        raise
    return readback, writer.progress.values_written


def copy_item_identity(item: ProjectIssueData, direction: str) -> str:
    return item.issue_id if direction == "project-to-issue" else item.item_id


def target_values(item: ProjectIssueData, direction: str) -> dict[str, str]:
    return item.issue_values if direction == "project-to-issue" else item.project_values


def source_values(
    item: ProjectIssueData, direction: str, priority_field: str, size_field: str,
) -> dict[str, str]:
    if direction == "project-to-issue":
        return {
            "Priority": item.project_values.get(priority_field, ""),
            "Effort": item.project_values.get(size_field, ""),
        }
    return {
        "Priority": item.issue_values.get("Priority", ""),
        "Effort": item.issue_values.get("Effort", ""),
    }


def verify_attempted_writes(
    plan: list[dict[str, Any]],
    items: tuple[ProjectIssueData, ...],
    direction: str,
) -> CopyReadback:
    readback = CopyReadback(items)
    refreshed = {copy_item_identity(item, direction): item for item in items}

    # Verify only the attempted fields, against the values captured before writes.
    for row in plan:
        item = row["item"]
        current = refreshed.get(copy_item_identity(item, direction))
        actual = target_values(current, direction) if current is not None else {}
        written_fields = (row["changes"] if direction == "project-to-issue"
                          else [update.field_name for update in row["changes"]])
        for name in written_fields:
            expected = row["expected"][name]
            if current is None or name not in actual:
                reason = "item missing from readback" if current is None else "field missing from readback"
                readback.unverifiable.append((item, name, expected, reason))
            elif actual[name] != expected:
                readback.mismatches.append((item, name, expected, actual[name]))
    return readback


def verify_copy_plan(
    plan: list[dict[str, Any]],
    items: tuple[ProjectIssueData, ...],
    fields: tuple[ProjectField, ...],
    direction: str,
    *,
    project_title: str,
) -> CopyReadback:
    readback = verify_attempted_writes(plan, items, direction)
    priority_field = project_field_name(fields, "Priority", "Legacy priority", project_title)
    size_field = project_field_name(fields, "Size", "Legacy size", project_title)
    # A complete migration must also match the current population and sources.
    original_population = {(row["item"].item_id, row["item"].issue_id): row for row in plan}
    refreshed_population = {(item.item_id, item.issue_id): item for item in items}
    for identity, row in original_population.items():
        if identity not in refreshed_population:
            readback.drift.append((row["item"], ["left population"]))
    for identity, item in refreshed_population.items():
        reasons = []
        original = original_population.get(identity)
        if original is None:
            reasons.append("joined population")
        elif original["source"] != source_values(item, direction, priority_field, size_field):
            reasons.append("source changed")
        try:
            current_plan = make_copy_plan((item,), fields, direction, project_title=project_title)
        except ValueError as exc:
            reasons.append(f"cannot re-plan: {exc}")
        else:
            if current_plan[0]["changes"]:
                reasons.append("pending changes")
        if reasons:
            readback.drift.append((item, reasons))
    return readback


def report_copy_failure(values_written: int) -> None:
    print(
        f"Copy stopped after {values_written} values were written. Keep the before-state export; "
        "to resume, rerun with a new --export path. The command writes only differing values.",
        file=sys.stderr,
    )


def make_copy_plan(
    items: tuple[ProjectIssueData, ...],
    fields: tuple[ProjectField, ...],
    direction: str,
    *,
    project_title: str,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    priority_field = project_field_name(fields, "Priority", "Legacy priority", project_title)
    size_field = project_field_name(fields, "Size", "Legacy size", project_title)
    for item in items:
        source = source_values(item, direction, priority_field, size_field)
        if direction == "project-to-issue":
            expected = {
                name: mapped_value(value, PRIORITY_FORWARD if name == "Priority" else EFFORT_FORWARD, item, name)
                for name, value in source.items()
                if value
            }
            changes = {
                name: value for name, value in expected.items()
                if item.issue_values.get(name) != value
            }
            actual = dict(item.issue_values)
            actual.update(changes if direction == "project-to-issue" else {})
            mismatches = [
                {"field": name, "expected": value, "actual": item.issue_values.get(name, "")}
                for name, value in expected.items()
                if item.issue_values.get(name) != value
            ]
        else:
            target_names = {
                "Priority": priority_field,
                "Effort": size_field,
            }
            expected = {
                target_names[name]: mapped_value(
                    value, PRIORITY_REVERSE if name == "Priority" else EFFORT_REVERSE, item, name
                )
                for name, value in source.items()
                if value
            }
            changes: list[FieldUpdate] = []
            mismatches = []
            for name, value in expected.items():
                field = resolve_project_field(fields, name)
                option = next((option for option in field.options if option.name == value), None)
                if option is None or option.option_id is None:
                    raise ValueError(f"Project field '{name}' has no option '{value}'.")
                actual_value = item.project_values.get(name, "")
                if actual_value != value:
                    changes.append(FieldUpdate(field.field_id, option.option_id, name, value))
                    mismatches.append({"field": name, "expected": value, "actual": actual_value})
            actual = dict(item.project_values)
            for update in changes:
                actual[update.field_name] = update.option_name
        rows.append(
            {
                "item": item,
                "source": source,
                "expected": expected,
                "actual": actual,
                "changes": changes,
                "mismatches": mismatches,
            }
        )
    return rows


def project_field_name(fields: tuple[ProjectField, ...], preferred: str, fallback: str, title: str) -> str:
    field = resolve_project_field(fields, preferred)
    if field is not None:
        return field.name
    if has_issue_field_clash(fields, preferred):
        raise ValueError(clash_message(preferred))
    raise ValueError(f"Project '{title}' is missing '{preferred}' and '{fallback}' fields.")


def mapped_value(value: str, mapping: dict[str, str], item: ProjectIssueData, field: str) -> str:
    if value in mapping:
        return mapping[value]
    # A repeated copy can encounter already-migrated values on either side.
    if value in set(mapping.values()):
        return value
    raise ValueError(f"{item.repository}#{item.number} has unmapped {field} value '{value}'.")


def write_before_state(path: Path, project: Any, direction: str, items: tuple[ProjectIssueData, ...]) -> None:
    snapshot = {
        "format": 1,
        "captured_at": datetime.now(timezone.utc).isoformat(),
        "project": {"title": project.title, "id": project.project_id},
        "direction": direction,
        "items": [
            {
                "repository": item.repository,
                "issue_number": item.number,
                "issue_id": item.issue_id,
                "project_item_id": item.item_id,
                "title": item.title,
                "project_values": item.project_values,
                "issue_values": item.issue_values,
            }
            for item in items
        ],
    }
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x", encoding="utf-8") as stream:
        json.dump(snapshot, stream, indent=2, sort_keys=True)
        stream.write("\n")


def report(
    rows: list[dict[str, Any]], direction: str, *, dry_run: bool, values_written: int = 0,
    readback: CopyReadback | None = None,
) -> None:
    target_fields = (
        ("Priority", "Effort")
        if direction == "project-to-issue"
        else ("Priority", "Size", "Legacy priority", "Legacy size")
    )
    pending = sum(len(row["changes"]) for row in rows)
    print(f"Direction: {direction}")
    print(f"Mode: {'dry run' if dry_run else 'write'}")
    print(f"Items scanned: {len(rows)}")
    if readback is not None:
        print(f"Items read back: {len(readback.items)}")
    print(f"Values to change: {pending if dry_run else 0}")
    if not dry_run:
        print(f"Values written: {values_written}")
    print("Per-value counts:")
    values = ([target_values(item, direction) for item in readback.items]
              if readback is not None else [row["actual"] for row in rows])
    for field in target_fields:
        counts = Counter(
            actual[field] for actual in values if field in actual and actual[field]
        )
        if counts:
            print(f"  {field}: " + ", ".join(f"{name}={count}" for name, count in sorted(counts.items())))
    if dry_run:
        print("Readback mismatches: not checked (dry run)")
        print("No values were written. Pass --write --export <path> to save the before-state and apply differences.")
    elif readback is not None:
        print(f"Readback mismatches: {len(readback.mismatches)}")
        print(f"Unverifiable writes: {len(readback.unverifiable)}")
        print(f"Drift items: {len(readback.drift)}")
        for item, name, expected, actual in readback.mismatches:
            print(f"  {item.repository}#{item.number} {name}: expected {expected!r}, read {actual!r}")
        for item, name, expected, reason in readback.unverifiable:
            print(f"  {item.repository}#{item.number} {name}: expected {expected!r}, unverifiable ({reason})")
        for item, reasons in readback.drift:
            print(f"  {item.repository}#{item.number} drift: {', '.join(reasons)}")
        if not readback.failed:
            print("Readback verified with zero mismatches.")
        else:
            print("Keep the before-state export and investigate before cutover.", file=sys.stderr)

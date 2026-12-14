"""Enforce Base's separate Python coverage ratchets from coverage.py JSON."""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any


METRICS = (
    ("statements", "Statements", "percent_statements_covered", 85.0),
    ("branches", "Branches", "percent_branches_covered", 76.0),
    ("combined", "Combined", "percent_covered", 84.0),
)
CHECKER_PATH = "tools/release_train_check.py"
CHECKER_METRICS = (
    ("statements", "Statements", "percent_statements_covered", 72.0),
    ("branches", "Branches", "percent_branches_covered", 57.0),
    ("combined", "Combined", "percent_covered", 67.0),
)
RATCHETS = (("total", METRICS), (CHECKER_PATH, CHECKER_METRICS))


class CoverageReportError(ValueError):
    """Raised when a coverage report cannot provide the required metrics."""


def load_percentages(report_path: Path) -> dict[str, dict[str, float]]:
    """Load required whole-suite and release-train checker percentages."""
    try:
        payload: Any = json.loads(report_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise CoverageReportError(f"cannot read coverage report {report_path}: {exc}") from exc

    totals = payload.get("totals") if isinstance(payload, dict) else None
    if not isinstance(totals, dict):
        raise CoverageReportError("coverage report is missing numeric totals")

    files = payload.get("files")
    checker = files.get(CHECKER_PATH) if isinstance(files, dict) else None
    summaries = {
        "total": totals,
        CHECKER_PATH: checker.get("summary") if isinstance(checker, dict) else None,
    }
    percentages: dict[str, dict[str, float]] = {}
    for source, metrics in RATCHETS:
        summary = summaries[source]
        if not isinstance(summary, dict):
            raise CoverageReportError(f"coverage report is missing {source} summary")
        percentages[source] = {}
        missing: list[str] = []
        for metric, _label, json_key, _floor in metrics:
            value = summary.get(json_key)
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
                missing.append(json_key)
                continue
            percentages[source][metric] = float(value)

        if missing:
            raise CoverageReportError(
                f"coverage report is missing numeric {source} metrics: " + ", ".join(missing)
            )
    return percentages


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, help="coverage.py JSON report")
    options = parser.parse_args(argv)

    try:
        percentages = load_percentages(options.report)
    except CoverageReportError as exc:
        print(f"Coverage report error: {exc}", file=sys.stderr)
        return 2

    failed: list[str] = []
    for source, metrics in RATCHETS:
        prefix = "" if source == "total" else f"{source} "
        for metric, label, _json_key, floor in metrics:
            percentage = percentages[source][metric]
            passed = percentage >= floor
            result = "PASS" if passed else "FAIL"
            print(f"{prefix}{label}: {percentage:.2f}% (minimum {floor:.2f}%) {result}")
            if not passed:
                failed.append(f"{prefix}{metric}")

    if failed:
        print(
            "Coverage ratchet failed for: " + ", ".join(failed),
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

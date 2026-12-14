from __future__ import annotations

import json

import pytest

from tests import coverage_gate


def write_report(tmp_path, *, statements: float, branches: float, combined: float):
    report_path = tmp_path / "coverage.json"
    report_path.write_text(
        json.dumps(
            {
                "totals": {
                    "percent_statements_covered": statements,
                    "percent_branches_covered": branches,
                    "percent_covered": combined,
                },
                "files": {
                    "tools/release_train_check.py": {
                        "summary": {
                            "percent_statements_covered": 72.12,
                            "percent_branches_covered": 57.63,
                            "percent_covered": 67.70,
                        }
                    }
                },
            }
        ),
        encoding="utf-8",
    )
    return report_path


def test_coverage_gate_reports_each_metric_separately(tmp_path, capsys) -> None:
    report_path = write_report(
        tmp_path,
        statements=87.51,
        branches=76.99,
        combined=84.94,
    )

    assert coverage_gate.main([str(report_path)]) == 0

    output = capsys.readouterr().out
    assert "Statements: 87.51% (minimum 85.00%) PASS" in output
    assert "Branches: 76.99% (minimum 76.00%) PASS" in output
    assert "Combined: 84.94% (minimum 84.00%) PASS" in output
    assert "tools/release_train_check.py Statements: 72.12% (minimum 72.00%) PASS" in output
    assert "tools/release_train_check.py Branches: 57.63% (minimum 57.00%) PASS" in output
    assert "tools/release_train_check.py Combined: 67.70% (minimum 67.00%) PASS" in output


def test_coverage_gate_fails_with_actionable_metric_output(tmp_path, capsys) -> None:
    report_path = write_report(
        tmp_path,
        statements=84.99,
        branches=75.99,
        combined=83.99,
    )

    assert coverage_gate.main([str(report_path)]) == 1

    captured = capsys.readouterr()
    assert "Statements: 84.99% (minimum 85.00%) FAIL" in captured.out
    assert "Branches: 75.99% (minimum 76.00%) FAIL" in captured.out
    assert "Combined: 83.99% (minimum 84.00%) FAIL" in captured.out
    assert "Coverage ratchet failed for: statements, branches, combined" in captured.err


def test_coverage_gate_rejects_incomplete_coverage_json(tmp_path, capsys) -> None:
    report_path = tmp_path / "coverage.json"
    report_path.write_text('{"totals": {}}', encoding="utf-8")

    assert coverage_gate.main([str(report_path)]) == 2

    assert "missing numeric total metrics" in capsys.readouterr().err


@pytest.mark.parametrize(
    ("metric", "value", "label"),
    [
        ("percent_statements_covered", 71.99, "Statements"),
        ("percent_branches_covered", 56.99, "Branches"),
        ("percent_covered", 66.99, "Combined"),
    ],
)
def test_checker_floor_fails_even_when_whole_suite_passes(tmp_path, capsys, metric, value, label) -> None:
    report_path = write_report(tmp_path, statements=100, branches=100, combined=100)
    payload = json.loads(report_path.read_text(encoding="utf-8"))
    payload["files"]["tools/release_train_check.py"]["summary"][metric] = value
    report_path.write_text(json.dumps(payload), encoding="utf-8")

    assert coverage_gate.main([str(report_path)]) == 1

    captured = capsys.readouterr()
    assert f"tools/release_train_check.py {label}: {value:.2f}%" in captured.out
    assert "Coverage ratchet failed for: tools/release_train_check.py" in captured.err


@pytest.mark.parametrize("checker", [None, {}, {"summary": {"percent_covered": 100}}])
def test_checker_measurement_is_required(tmp_path, capsys, checker) -> None:
    report_path = write_report(tmp_path, statements=100, branches=100, combined=100)
    payload = json.loads(report_path.read_text(encoding="utf-8"))
    payload["files"] = {} if checker is None else {"tools/release_train_check.py": checker}
    report_path.write_text(json.dumps(payload), encoding="utf-8")

    assert coverage_gate.main([str(report_path)]) == 2

    assert "tools/release_train_check.py" in capsys.readouterr().err


@pytest.mark.parametrize("value", [float("nan"), float("inf"), float("-inf")])
@pytest.mark.parametrize("source", ["total", "tools/release_train_check.py"])
def test_coverage_gate_rejects_non_finite_metrics(tmp_path, capsys, source, value) -> None:
    report_path = write_report(tmp_path, statements=100, branches=100, combined=100)
    payload = json.loads(report_path.read_text(encoding="utf-8"))
    summary = payload["totals"] if source == "total" else payload["files"][source]["summary"]
    summary["percent_statements_covered"] = value
    report_path.write_text(json.dumps(payload), encoding="utf-8")

    assert coverage_gate.main([str(report_path)]) == 2

    assert f"missing numeric {source} metrics: percent_statements_covered" in capsys.readouterr().err

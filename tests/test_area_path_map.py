from __future__ import annotations

from collections import defaultdict
from pathlib import Path
import re
import subprocess

from base_github_projects.project_model import BASE_PROJECT_SCHEMA


ROOT = Path(__file__).resolve().parents[1]
ARCHITECTURE = ROOT / "docs/design/development-governance.md"


def section_rows(marker: str) -> list[list[str]]:
    text = ARCHITECTURE.read_text(encoding="utf-8")
    section = text.split(f"<!-- {marker}:start -->", 1)[1].split(f"<!-- {marker}:end -->", 1)[0]
    lines = [line for line in section.splitlines() if line.startswith("| ")]
    return [[cell.strip().strip("`") for cell in line.strip("| ").split(" | ")] for line in lines[2:]]


def tracked_paths() -> list[str]:
    result = subprocess.run(
        ["git", "ls-files", "-z"], cwd=ROOT, check=True, capture_output=True,
    )
    return result.stdout.decode("utf-8").rstrip("\0").split("\0")


def resolve(path: str, rows: list[list[str]]) -> list[str]:
    matches = [row for row in rows if path.startswith(row[0])]
    assert matches, f"No Area row for {path}"
    return max(matches, key=lambda row: len(row[0]))


def test_area_section_matches_effective_shared_vocabulary_without_a_second_purpose_catalog():
    rows = section_rows("area-vocabulary")
    assert [row[0] for row in rows] == [option.name for option in BASE_PROJECT_SCHEMA.field_by_name("Area").options]
    assert all(row[1] == "Shared" for row in rows)
    assert "Their one-line purposes are recorded once" in ARCHITECTURE.read_text(encoding="utf-8")


def test_every_tracked_path_resolves_and_every_area_prefix_is_used_and_active():
    rows = section_rows("area-path-map")
    paths = tracked_paths()
    active = {option.name for option in BASE_PROJECT_SCHEMA.field_by_name("Area").options}
    assert len(rows) == len({row[0] for row in rows})
    for prefix, area, reason in rows:
        assert prefix and not prefix.startswith("/") and "*" not in prefix
        assert any(path.startswith(prefix) for path in paths), f"Unused prefix: {prefix}"
        assert area in active | {"Unmapped"}, f"Inactive target: {area}"
        assert reason
    resolved = {path: resolve(path, rows) for path in paths}
    assert [path for path, row in resolved.items() if row[1] == "Unmapped"] == ["LICENSE"]
    assert "Legal license grant" in resolved["LICENSE"][2]


def test_every_mixed_directory_has_a_row_and_exception_examples_for_each_area():
    rows = section_rows("area-path-map")
    paths = tracked_paths()
    by_prefix = {row[0]: row for row in rows}
    examples = section_rows("area-path-examples")
    directories: dict[str, set[str]] = defaultdict(set)
    for path in paths:
        area = resolve(path, rows)[1]
        for parent in Path(path).parents:
            if parent != Path("."):
                directories[parent.as_posix() + "/"].add(area)
    for directory, areas in directories.items():
        if len(areas) < 2:
            continue
        assert directory in by_prefix, f"Missing mixed row: {directory}"
        assert by_prefix[directory][2].startswith("Mixed;")
        for area in areas:
            matches = [example for example in examples if example[:2] == [directory, area]]
            assert matches, f"Missing mixed example: {directory} / {area}"
            for _, _, path, winning_prefix in matches:
                assert path in paths and path.startswith(directory)
                row = resolve(path, rows)
                assert row[:2] == [winning_prefix, area]
                assert len(winning_prefix) > len(directory)


def test_approved_remap_has_all_150_unique_eligible_rows_and_no_retired_destination():
    text = (ROOT / "docs/governance/reconciliations/2832-s1.md").read_text(encoding="utf-8")
    section = text.split("## Approved affected open items", 1)[1].split("## Unchanged and excluded items", 1)[0]
    rows = [line.strip("| ").split(" | ") for line in section.splitlines() if line.startswith("| basefoundry/")]
    assert len(rows) == 150
    assert len({row[1] for row in rows}) == 150
    assert sum(row[0].startswith("basefoundry/base#") for row in rows) == 148
    assert sum(row[0].startswith("basefoundry/homebrew-base#") for row in rows) == 2
    active = {option.name for option in BASE_PROJECT_SCHEMA.field_by_name("Area").options}
    assert all(row[4] == "E" and row[5] in active for row in rows)
    assert all(re.fullmatch(r"`[0-9a-f]{8}`", row[3]) for row in rows)

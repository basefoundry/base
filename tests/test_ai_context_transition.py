"""Compatibility and decoupling evidence for Base's legacy-context transition."""
from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

import pytest

from base_export_context import engine as exporter
from base_pr_policy.engine import PrPolicyInputs, render_pr_body, required_section_names
from base_prompt import engine as prompts
from base_setup.manifest import read_manifest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "66d5fc532166f43250a233a1dcb59f6ce817877b"
ORDER = (
    "PROJECT.md", "STATUS.md", "ARCHITECTURE.md", "COMMANDS.md", "WORKFLOWS.md",
    "DECISIONS.md", "README.md", "prompts/product-self-review.md", "INDEX.md",
)
EXPECTED_NOTICES = {
    'PROJECT.md': (
        'frozen historical snapshot',
        (
            '../README.md',
            '../docs/product-requirements.md',
            '../docs/why-base.md',
        ),
    ),
    'STATUS.md': (
        'frozen historical snapshot',
        (
            '../CHANGELOG.md',
            '../docs/governance/IMPLEMENTATION-PLAN.md',
            'https://github.com/basefoundry/base/releases',
        ),
    ),
    'ARCHITECTURE.md': (
        'frozen historical snapshot',
        (
            '../docs/architecture.md',
            '../docs/execution-model.md',
            '../docs/runtime-environment.md',
            '../docs/tool-boundaries.md',
        ),
    ),
    'COMMANDS.md': (
        'frozen historical snapshot',
        (
            'basectl --help',
            '../docs/command-reference.md',
            '../docs/execution-model.md',
            '../STANDARDS.md',
        ),
    ),
    'DECISIONS.md': (
        'live decision register',
        (
            '../docs/governance/DESIGN.md#115-existing-decision-material--decided',
            '../docs/governance/DESIGN.md#129-ai-context--decided',
            'https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108',
        ),
    ),
    'README.md': (
        'live navigation',
        (
        ),
    ),
    'INDEX.md': (
        'live navigation',
        (
        ),
    ),
    'WORKFLOWS.md': (
        'live navigation with a frozen portion',
        (
        ),
    ),
    'prompts/product-self-review.md': (
        'live operational prompt',
        (
        ),
    ),
}
# Immutable source-body digests after the two approved historical release labels.
# These protect unique prose and unchanged historical links without requiring Git
# objects to be present in source archives or shallow checkouts.
FROZEN_DIGESTS = {
    "PROJECT.md": "dc9b22e96f22be98088c300358069d59216d37f993ec51739b6d3fb46da97c8e",
    "STATUS.md": "dda4e8d0d6dacec570d19707c58192ee1c3766faa85c7e74cf36f40518208461",
    "ARCHITECTURE.md": "4e182042d109a97b712606fb5c2aae9508b12f12d693245688135bd68893f8e7",
    "COMMANDS.md": "744ba96685033f0457f2d6099379a80d6058bc00713489ff57e030d611088aeb",
    "WORKFLOWS.md": "e106f8439cdafea304f11b6093bfe7bba539781e445aca84ab4d423115c5f730",
}


README_HISTORICAL_DIGEST = "218978eeb5213066a01a21de0e515df76e8c68c6c11bc64535b38d01ccfe42f3"

def assert_notice(name: str, content: str) -> None:
    notice = content.split("\n\n", maxsplit=2)[1]
    for required in ("Legacy AI-context transition", "23 December 2026", SOURCE,
                     "Canonical sources win", "VERSION", "docs/README.md"):
        assert required in notice, required
    classification, canonical_routes = EXPECTED_NOTICES[name]
    assert classification in notice, classification
    for route in canonical_routes:
        assert route in notice, route


def test_each_asset_has_notice_and_preserves_frozen_source() -> None:
    paths = {path.relative_to(ROOT / ".ai-context").as_posix()
             for path in (ROOT / ".ai-context").rglob("*") if path.is_file()}
    assert paths == set(ORDER)
    for name in ORDER:
        content = (ROOT / ".ai-context" / name).read_text(encoding="utf-8")
        assert_notice(name, content)
        if name in FROZEN_DIGESTS:
            frozen = content.split("<!-- frozen-summary:start -->\n", 1)[1].split(
                "<!-- frozen-summary:end -->", 1)[0]
            assert hashlib.sha256(frozen.encode()).hexdigest() == FROZEN_DIGESTS[name]
    content = (ROOT / ".ai-context" / "PROJECT.md").read_text(encoding="utf-8")
    with pytest.raises(AssertionError, match="Legacy AI-context transition"):
        title, _, body = content.split("\n\n", maxsplit=2)
        assert_notice("PROJECT.md", f"{title}\n\n{body}")


@pytest.mark.parametrize("name", ["PROJECT.md", "DECISIONS.md"])
def test_misclassified_notices_fail(name: str) -> None:
    content = (ROOT / ".ai-context" / name).read_text(encoding="utf-8")
    classification, _ = EXPECTED_NOTICES[name]
    wrong = "live decision register" if name == "PROJECT.md" else "frozen historical snapshot"
    with pytest.raises(AssertionError, match=classification):
        assert_notice(name, content.replace(classification, wrong, 1))


@pytest.mark.parametrize("name", ["PROJECT.md", "STATUS.md", "ARCHITECTURE.md", "COMMANDS.md", "DECISIONS.md"])
def test_missing_file_specific_route_fails(name: str) -> None:
    content = (ROOT / ".ai-context" / name).read_text(encoding="utf-8")
    _, routes = EXPECTED_NOTICES[name]
    # Remove a required route from the notice only; duplicate frozen links do
    # not satisfy the notice's independent-reading contract.
    title, notice, body = content.split("\n\n", maxsplit=2)
    with pytest.raises(AssertionError):
        assert_notice(name, "\n\n".join((title, notice.replace(routes[0], "missing-route"), body)))


def test_live_workflow_navigation_keeps_canonical_targets() -> None:
    live = (ROOT / ".ai-context/WORKFLOWS.md").read_text(encoding="utf-8").split(
        "<!-- frozen-summary:start -->", 1)[0]
    for target in (
        "../docs/github-workflow.md#superseded-pull-requests",
        "../docs/governance/DESIGN.md", "../docs/governance/BASE-PROFILE.md",
        "../docs/governance/IMPLEMENTATION-PLAN.md", "../docs/testing.md",
        "../docs/release-process.md", "../docs/design/development-governance.md#area-path-map",
        "../docs/documentation-inventory.md",
    ):
        assert target in live


@pytest.mark.parametrize("output_format", ["markdown", "zip"])
def test_actual_assets_export_in_compatible_order_with_notices(
    tmp_path: Path, monkeypatch, capsys, output_format: str,
) -> None:
    monkeypatch.setenv("BASE_CACHE_DIR", str(tmp_path / "cache"))
    monkeypatch.setenv("HOME", str(tmp_path / "home"))
    monkeypatch.setenv("BASE_HOME", str(ROOT))
    args = ["--project-name", "base", "--project-root", str(ROOT), "--format", output_format]
    assert exporter.main([*args, "--list-files"]) == 0
    assert capsys.readouterr().out.splitlines() == [f".ai-context/{name}" for name in ORDER]
    destination = tmp_path / f"bundle.{output_format}"
    assert exporter.main([*args, "--output", str(destination)]) == 0
    capsys.readouterr()
    if output_format == "zip":
        with zipfile.ZipFile(destination) as archive:
            assert archive.namelist() == list(ORDER)
            for name in ORDER:
                data = archive.read(name)
                assert data == (ROOT / ".ai-context" / name).read_bytes()
                assert_notice(name, data.decode())
    else:
        bundle = destination.read_text(encoding="utf-8")
        assert exporter.main([*args, "--print"]) == 0
        assert capsys.readouterr().out == bundle
        positions = [bundle.index(f"## `.ai-context/{name}`") for name in ORDER]
        assert positions == sorted(positions)
        for name in ORDER:
            assert (ROOT / ".ai-context" / name).read_text(encoding="utf-8").rstrip() in bundle


@pytest.mark.parametrize("unsafe_reference", ["`DECISIONS.md`", "[Readme](README.md)", "`README.md`"])
def test_index_notice_references_can_reorder_exports(tmp_path: Path, unsafe_reference: str) -> None:
    shutil.copytree(ROOT / ".ai-context", tmp_path / ".ai-context")
    def names():
        return [file.relative_path.as_posix()
                for file in exporter.ordered_context_files("base", tmp_path, include_all=True)]
    assert names() == list(ORDER)
    index = tmp_path / ".ai-context" / "INDEX.md"
    index.write_text(f"> {unsafe_reference}\n\n" + index.read_text(encoding="utf-8"), encoding="utf-8")
    assert names() != list(ORDER)
    assert names()[0] in {"DECISIONS.md", "README.md"}


def test_live_product_prompt_uses_current_version_and_canonical_evidence(tmp_path: Path) -> None:
    shutil.copytree(ROOT / ".ai-context", tmp_path / ".ai-context")
    (tmp_path / "VERSION").write_text("9.9.9\n", encoding="utf-8")
    prompt = prompts.render_prompt(tmp_path, prompts.prompt_definition("product-self-review"))
    assert_notice("prompts/product-self-review.md", prompt)
    assert "Version: 9.9.9" in prompt
    evidence = prompt.split("## Evidence To Read", 1)[1].split("## Review Questions", 1)[0]
    for source in ("VERSION", "README.md", "docs/product-requirements.md", "docs/README.md"):
        assert source in evidence
    assert ".ai-context/PROJECT.md" not in evidence
    assert ".ai-context/STATUS.md" not in evidence


def test_governance_only_pr_needs_no_context_assessment() -> None:
    policy = read_manifest(ROOT / "base_manifest.yaml").github.pr
    assert required_section_names(policy) == ("Summary", "Issue", "Validation")
    inputs = PrPolicyInputs(issue_number=2860, paths=("docs/github-workflow.md",), project_root=ROOT)
    assert required_section_names(policy, paths=inputs.paths) == ("Summary", "Issue", "Validation", "Docs Impact")
    body = render_pr_body(policy, inputs)
    assert "AI Context Impact" not in body
    assert "AI context" not in body
    assert "AI Context Impact" in required_section_names(policy, paths=(".ai-context/README.md",))
    assert required_section_names(policy, labels=("security", "needs-demo"), paths=("migrations/001.sql",)) == (
        "Summary", "Issue", "Validation", "Demo Impact", "Security Notes", "Migration Plan", "Rollback Plan")


def test_current_coverage_change_needs_no_frozen_edits(tmp_path: Path) -> None:
    # Execute the real retargeted contract check against a changed current rule.
    # Reintroducing a WORKFLOWS floor assertion makes this scenario fail.
    paths = ("tests/test_contract_hardening.py", "tests/coverage_gate.py", "tests/__init__.py",
             "requirements-dev.txt", ".github/workflows/tests.yml", ".coveragerc", "docs/testing.md")
    for relative_path in paths:
        destination = tmp_path / relative_path
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / relative_path, destination)
    shutil.copytree(ROOT / ".ai-context", tmp_path / ".ai-context")
    frozen = {path: path.read_bytes() for path in (tmp_path / ".ai-context").rglob("*") if path.is_file()}
    gate = tmp_path / "tests/coverage_gate.py"
    original_gate = gate.read_text(encoding="utf-8")
    changed_gate = original_gate.replace(
        '"percent_statements_covered", 72.0', '"percent_statements_covered", 73.0')
    assert changed_gate != original_gate
    gate.write_text(changed_gate, encoding="utf-8")
    doc = tmp_path / "docs/testing.md"
    doc.write_text(doc.read_text(encoding="utf-8").replace("72% statements", "73% statements"), encoding="utf-8")
    command = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider",
               "tests/test_contract_hardening.py::test_python_coverage_policy_is_wired_and_documented"]
    env = {**os.environ, "PYTHONPATH": str(tmp_path), "PYTEST_ADDOPTS": ""}
    result = subprocess.run(command, cwd=tmp_path, env=env, capture_output=True, text=True, check=False)
    assert result.returncode == 0, result.stdout + result.stderr
    # An unrelated operational CI invariant must still be enforced.
    workflow = tmp_path / ".github/workflows/tests.yml"
    workflow.write_text(workflow.read_text(encoding="utf-8").replace("--cov=tools", "--cov=missing"), encoding="utf-8")
    result = subprocess.run(command, cwd=tmp_path, env=env, capture_output=True, text=True, check=False)
    assert result.returncode == 1
    assert "--cov=tools" in result.stdout
    assert all(path.read_bytes() == content for path, content in frozen.items())


def assert_readme_history(content: str) -> None:
    historical = content.split("<!-- historical-introduction:start -->\n", 1)[1].split(
        "<!-- historical-introduction:end -->", 1)[0]
    assert hashlib.sha256(historical.encode()).hexdigest() == README_HISTORICAL_DIGEST


def test_readme_historical_introduction_is_preserved() -> None:
    assert_readme_history((ROOT / ".ai-context/README.md").read_text(encoding="utf-8"))


def test_readme_historical_paraphrase_is_rejected() -> None:
    content = (ROOT / ".ai-context/README.md").read_text(encoding="utf-8")
    paraphrased = content.replace("assistants such as Claude, Codex, ChatGPT, and future AI tools",
                                  "AI assistants from multiple providers", 1)
    assert paraphrased != content
    with pytest.raises(AssertionError):
        assert_readme_history(paraphrased)

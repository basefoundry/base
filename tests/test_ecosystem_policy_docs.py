import json
import re
from pathlib import Path

import pytest


REPO_ROOT = Path(__file__).resolve().parents[1]
POLICY = REPO_ROOT / "docs" / "ecosystem-policy.md"
README = REPO_ROOT / "README.md"
DOCS_README = REPO_ROOT / "docs" / "README.md"
RELEASE_PROCESS = REPO_ROOT / "docs" / "release-process.md"
STABILIZATION_POLICY = REPO_ROOT / "docs" / "release-stabilization-policy.md"
TESTING_GUIDE = REPO_ROOT / "docs" / "testing.md"
DECISIONS_CONTEXT = REPO_ROOT / ".ai-context" / "DECISIONS.md"
BOOTSTRAP = REPO_ROOT / "docs" / "bootstrap.md"
CONTRIBUTOR_GUIDE = REPO_ROOT / "docs" / "contributor-first-change.md"
ECOSYSTEM_MAP = REPO_ROOT / "docs" / "ecosystem-map.md"
DOWNSTREAM_SMOKE_TEST = REPO_ROOT / "docs" / "downstream-release-smoke-test.md"


def test_ecosystem_policy_is_canonical_and_covers_required_boundaries() -> None:
    text = POLICY.read_text(encoding="utf-8")

    for required in (
        "Ownership and dependency direction",
        "Platform boundaries",
        "License history",
        "Release and artifact immutability",
        "`ubuntu-24.04`",
        "`macos-14`",
        "`macos-15`",
        "Base is Apache-2.0 starting with `v1.9.0`",
        "base-demo` remains MIT",
        "must fail closed",
        "moving source",
    ):
        assert required in text


def test_public_base_docs_link_to_the_canonical_ecosystem_policy() -> None:
    assert "docs/ecosystem-policy.md" in README.read_text(encoding="utf-8")
    assert "ecosystem-policy.md" in DOCS_README.read_text(encoding="utf-8")
    assert "ecosystem-policy.md" in RELEASE_PROCESS.read_text(encoding="utf-8")


def test_release_process_links_to_the_stabilization_policy() -> None:
    policy = STABILIZATION_POLICY.read_text(encoding="utf-8")
    release_process = RELEASE_PROCESS.read_text(encoding="utf-8")

    for required in (
        "Release classes",
        "High-impact change checklist",
        "Review and waiver rules",
        "Urgent security or availability patch",
        "candidate",
        "independent review",
    ):
        assert required in policy
    assert "release-stabilization-policy.md" in release_process


def test_base_license_and_platform_summary_are_version_qualified() -> None:
    readme = README.read_text(encoding="utf-8")

    assert "Windows is out of scope for Base." in readme
    assert "read-only/development guidance" in readme
    assert "Apache-2.0 starting with v1.9.0" in readme
    assert "Earlier releases retain" in readme


def test_release_and_platform_guidance_matches_current_baselines() -> None:
    train = json.loads((REPO_ROOT / ".release" / "release-train.json").read_text(encoding="utf-8"))
    requirements = (REPO_ROOT / "requirements-dev.txt").read_text(encoding="utf-8")
    ownership = (REPO_ROOT / "docs" / "python-package-ownership.md").read_text(encoding="utf-8")
    decisions = DECISIONS_CONTEXT.read_text(encoding="utf-8")
    bootstrap = BOOTSTRAP.read_text(encoding="utf-8")
    contributor = CONTRIBUTOR_GUIDE.read_text(encoding="utf-8")
    ecosystem_map = ECOSYSTEM_MAP.read_text(encoding="utf-8")
    downstream = DOWNSTREAM_SMOKE_TEST.read_text(encoding="utf-8")

    base_cli = next(item for item in train["participants"] if item["repository"] == "basefoundry/base-cli")
    assert f"base-cli=={base_cli['version']}" in requirements
    testing = " ".join(TESTING_GUIDE.read_text(encoding="utf-8").split())
    assert f"release-pinned `base-cli` v{base_cli['version']}" in testing
    assert "release-pinned `base-cli` v0.4.3" not in testing
    assert "framework is maintained in the standalone `base-cli` repository" in " ".join(ownership.split())
    development_version = (REPO_ROOT / "DEVELOPMENT_VERSION").read_text(encoding="utf-8").strip()
    assert re.findall(r"([0-9.]+)-dev\+g<short-sha>", bootstrap) == [development_version]
    for document in (decisions, contributor, ecosystem_map):
        assert "deferred with no scheduled release" in document
    assert "release_tag=v1.10.0" in downstream
    assert "expected_commit=167947add351b8d609b5ab17342425e9a337acbb" in downstream


def test_stale_testing_provider_pin_is_rejected(tmp_path: Path, monkeypatch) -> None:
    train = json.loads((REPO_ROOT / ".release/release-train.json").read_text(encoding="utf-8"))
    version = next(item["version"] for item in train["participants"]
                   if item["repository"] == "basefoundry/base-cli")
    stale = tmp_path / "testing.md"
    stale.write_text(TESTING_GUIDE.read_text(encoding="utf-8").replace(
        f"release-pinned `base-cli` v{version}", "release-pinned `base-cli` v0.4.3"), encoding="utf-8")
    monkeypatch.setitem(globals(), "TESTING_GUIDE", stale)
    with pytest.raises(AssertionError):
        test_release_and_platform_guidance_matches_current_baselines()

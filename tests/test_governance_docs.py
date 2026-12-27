from pathlib import Path
import re

import yaml


REPO_ROOT = Path(__file__).resolve().parents[1]


def test_maintainer_continuity_doc_is_explicit_and_linked() -> None:
    governance = (REPO_ROOT / "docs" / "governance.md").read_text(encoding="utf-8")
    readme = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
    assessment = (REPO_ROOT / "docs" / "product-assessment.md").read_text(encoding="utf-8")

    for required in (
        "one primary maintainer",
        "four consecutive weeks",
        "shadow a bounded release",
        "two successful review cycles",
        "not a claim that a second maintainer",
    ):
        assert required in governance
    assert "docs/governance.md" in readme
    assert "governance.md" in assessment


def test_review_governance_points_to_the_executable_follow_up() -> None:
    text = (REPO_ROOT / "docs" / "review-governance.md").read_text(encoding="utf-8")

    assert "#2107" in text
    assert "must never silently lower" in text


def test_pr_policy_label_triggers_are_managed_or_documented() -> None:
    manifest = yaml.safe_load((REPO_ROOT / "base_manifest.yaml").read_text(encoding="utf-8"))
    configured = set(
        manifest["github"]["pr"]["required_sections"].get("labels", {})
    )
    workflow = (REPO_ROOT / "docs" / "github-workflow.md").read_text(encoding="utf-8")
    labels_section = workflow.split("## Starter Issues", 1)[0]
    documented = set(re.findall(r"^- `([^`]+)`", labels_section, flags=re.MULTILINE))
    managed = {"bug", "enhancement", "documentation", "ci", "security", "needs-demo"}

    unknown = configured - (managed | documented)
    assert not unknown, f"PR-policy labels are neither managed nor documented: {sorted(unknown)}"


def test_shared_pull_request_contract() -> None:
    policy = yaml.safe_load((REPO_ROOT / "base_manifest.yaml").read_text(encoding="utf-8"))["github"]["pr"]
    assert policy["template"] == ".github/pull_request_template.md"
    template = (REPO_ROOT / policy["template"]).read_text(encoding="utf-8")
    assert re.findall(r"^## (.*)$", template, re.MULTILINE) == policy["required_sections"]["default"]
    design = (REPO_ROOT / "docs/governance/DESIGN.md").read_text(encoding="utf-8")
    impact = design.split("### 12.10 ", 1)[1].split("### 12.11 ", 1)[0]
    names = re.findall(r"^([0-9]+)\. \*\*([^:]+):\*\*", impact, re.MULTILINE)
    assert len(names) == 10
    assert re.findall(r"^([0-9]+)\. \*\*([^*]+)\*\*", template, re.MULTILINE) == names
    for prompt in ("No impact", "Part of #N", "Fixes #N", "after-merge acceptance",
                   "Author review evidence", "Not verified: nothing", "Breaking / action required:",
                   "Author: NAME", "Assisted-by: none", "Assisted-by: AGENT_NAME:MODEL_VERSION",
                   "before merge", "After activation", "docs/decisions/README.md"):
        assert prompt in template
    for absent in ("## Validation", "## Demo Impact", "Agent Assignment", "AI Context Impact",
                   "Session:", "Verdict:", "Reviewer:", "Round:"):
        assert absent not in template


def test_shared_pr_authoring_guidance_records_review_cases() -> None:
    workflow = (REPO_ROOT / "docs/github-workflow.md").read_text(encoding="utf-8")
    guidance = workflow.split("### PR Body Sections", 1)[1].split("### Base-Managed Project Policy", 1)[0]
    for case in (
        "A reviewer suggests changes in comments", "Exclusion on the authored artifact is permanent",
        "No waiver", "Authorized lightweight correction", "A dispute pauses work",
        "Material issue amendment, even at an unchanged approved head",
        "renewed Ready and explicit resumption", "restart the loop", "Retain threads and both ledgers",
        "Restore independent review on drift", "issue number, contract fingerprint, slice and full PR head",
        "Docs-only guide correction", "Runtime change",
    ):
        assert case.lower() in " ".join(guidance.lower().split())

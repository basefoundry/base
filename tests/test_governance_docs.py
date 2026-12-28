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




# Guidance must not return to the rules that ADR-0003 replaced: that only the
# maintainer can ever set Ready, or that no agent may ever merge. Reviewers,
# repair agents and pull requests that change a gate keep their own limits.
_MAINTAINER = r"(?:ramesh|(?:the |a )?(?:human |primary )?maintainer)"
_REPLACED_RULES = tuple(re.compile(pattern, re.IGNORECASE) for pattern in (
    rf"\bonly {_MAINTAINER} (?:\w+ )?(?:sets?|marks?|moves?|decides?|merges?)\b[^.;|]*?\b(?:ready|merges?)\b",
    rf"\bonly {_MAINTAINER} (?:\w+ )?merges?\b",
    rf"\b{_MAINTAINER} alone (?:\w+ )?(?:sets? ready|merges?)\b",
    rf"\b{_MAINTAINER} sets ready (?:for|on) every\b",
    rf"\b{_MAINTAINER} (?:retains|owns|keeps)[^.;|]*\bready\b[^.;|]*\bmerge\b",
    rf"\b{_MAINTAINER} owns every ready\b",
    rf"\ba human maintainer (?:merges|must merge)\b",
    r"\bmaintainer-only (?:merge|ready)\b",
    r"\bmaintainer ready/done/merge authority\b",
    r"(?<!repair )(?<!fix )\bno agents? (?:(?:may|can|must|should|ever) )*(?:merges?|sets? ready)\b",
    r"(?<!repair )(?<!fix )\bagents? (?:(?:may|can|must|do|does|should|will) )?(?:never|not|cannot) "
    r"(?:ever )?(?:[^.;:|]*?[ ,])?(?:merge|set ready)\b",
    r"\bthey do not set ready\b",
    r"\buntil o13 is decided\b",
))
# Dated evidence and records of earlier decisions keep their original wording.
_HISTORICAL_GUIDANCE = (
    ".ai-context/", "CHANGELOG.md", "docs/decisions/", "docs/documentation-inventory.md",
    "docs/governance/ISSUE-MAP.md", "docs/governance/PRE-PILOT-BASELINE.md",
    "docs/governance/reconciliations/",
)


def _replaced_rule_claims(text: str) -> list[str]:
    # Join wrapped prose, but keep table cells, list items and paragraphs apart.
    prose = re.sub(r"\n(?=\s*(?:\n|[-*|#>]|[0-9]+\. ))", " ; ", text)
    prose = re.sub(r"\s+", " ", re.sub(r"[*`]", "", prose))
    return [match.group(0) for pattern in _REPLACED_RULES for match in pattern.finditer(prose)]


def _current_guidance() -> dict[str, str]:
    paths = [path for path in REPO_ROOT.rglob("*.md")
             if not any(part in {".git", ".venv", "node_modules"} for part in path.parts)]
    paths.append(REPO_ROOT / "cli/python/base_github_projects/issue_readiness.py")
    names = {path.relative_to(REPO_ROOT).as_posix(): path for path in paths}
    return {name: path.read_text(encoding="utf-8") for name, path in names.items()
            if not name.startswith(_HISTORICAL_GUIDANCE)}


def test_current_guidance_does_not_restore_the_replaced_ready_and_merge_rules() -> None:
    restored = {name: claims for name, text in _current_guidance().items()
                if (claims := _replaced_rule_claims(text))}
    assert not restored, f"Guidance restores a rule that ADR-0003 replaced: {restored}"


def test_replaced_rule_check_recognizes_the_old_rules_and_allows_the_new_ones() -> None:
    for old in (
        "Only Ramesh sets Ready.", "Only the human maintainer may merge.",
        "Ramesh alone\nsets Ready.", "**Ramesh** retains Ready, Done and merge.",
        "Agents must never set Ready.", "An agent may never merge a pull request.",
        "No agent may ever merge.", "A human maintainer merges every PR.",
    ):
        assert _replaced_rule_claims(old), old
    for allowed in (
        "A reviewer must never set Ready or merge.",
        "The repair agent must never approve its PR, resolve its own threads or merge.",
        "An agent may merge only when all of these are true:",
        "The maintainer separately approves that revision and merges it.",
        "| **Maintainer only** | Reserved for the maintainer. |",
    ):
        assert not _replaced_rule_claims(allowed), allowed


def test_guidance_states_the_gate_rule_once_and_links_to_it() -> None:
    design = (REPO_ROOT / "docs/governance/DESIGN.md").read_text(encoding="utf-8")
    section = " ".join(design.split("### 14.7 ", 1)[1].split("\n## ", 1)[0].split())
    for rule in (
        "missing, invalid, repeated or unreadable counts as `true`",
        "It gives no authority without a named batch",
        "never from the PR under review",
        "A recorded self-review does not qualify",
        "Until the list and the check exist, no gate may be set to `false`",
    ):
        assert rule in section, rule
    for path in ("AGENTS.md", "docs/github-workflow.md", "docs/governance/BASE-PROFILE.md",
                 "governance/rules/README.md"):
        assert "DESIGN.md#147-human-approval-gates" in (REPO_ROOT / path).read_text(encoding="utf-8"), path

from pathlib import Path


ROOT = Path(__file__).parents[1]


def test_triage_policy_names_starter_queue_and_review_cadence() -> None:
    text = (ROOT / "docs" / "community-triage.md").read_text()

    for issue in ("#2278", "#2279", "#2280", "#344", "#345", "#346", "#491", "#492"):
        assert issue in text
    assert "2026-10-01" in text
    assert "good first issue" in text
    assert "Do not auto-close an issue" in text
    assert "solely because it is" in text


def test_contribution_entry_uses_canonical_base_lifecycle_instead_of_a_claim_table() -> None:
    text = (ROOT / "docs/community-triage.md").read_text()
    compact = " ".join(text.split())

    assert "# Community Support and Contributions" in text
    assert "governance/DESIGN.md#5-lifecycle" in text
    assert "Lifecycle, readiness and start requirements below apply to Base." in compact
    assert "Other repositories follow their own contribution guidance" in compact
    assert "Backlog → Triage → Ready → In Progress → In Review → Done" in compact
    assert "Base's author agent records **Triage** when planning begins" in compact
    assert "| State | Entry bar | Exit evidence |" not in text
    assert "A contributor or maintainer claims the next action" not in text


def test_fork_start_direction_is_observable_and_claims_only_coordinate() -> None:
    text = (ROOT / "docs/community-triage.md").read_text()
    compact = " ".join(text.split())

    assert "`good first issue` or `help wanted`" in compact
    assert "standing direction for any outside contributor while it remains Ready" in compact
    assert "maintainer comment or assignment on the issue directing that contributor's stated scope" in compact
    assert "a claim comment alone, is not direction" in compact
    assert "coordination, not authorization" in compact
    assert "Do not proceed merely because no acknowledgement arrives." in compact
    assert "If no acknowledgement arrives, keep the claim" not in compact
    assert "need no `basectl`, local worktree or particular AI vendor/two-tool ownership" in compact
    assert "same validation, independent-review, security and human-merge gates apply" in compact


def test_base_starter_advertising_and_code_promotion_require_ready() -> None:
    compact = " ".join((ROOT / "docs/community-triage.md").read_text().split())

    assert "advertise either `good first issue` or `help wanted` only while the issue is at **Ready**" in compact
    assert "Maintainers remove advertising labels when an issue returns to **Triage**" in compact
    assert "Promote a Base code issue to `good first issue` only when it is at **Ready**" in compact
    assert "not current advertisements, assignments or Ready evidence" in compact


def test_retitled_page_preserves_existing_heading_anchors() -> None:
    text = (ROOT / "docs/community-triage.md").read_text()

    assert '<a id="community-triage"></a>' in text
    assert {
        "## Response target",
        "## Labels",
        "## Issue lifecycle",
        "### Claiming work",
        "## Starter queue baseline",
        "## Monthly review",
        "## Discussion handoff",
    } <= set(text.splitlines())
    assert "community-support.md#from-discussion-to-issue" in text

from __future__ import annotations

from pathlib import Path
import re
from unittest import mock

import pytest

from base_cli_adapters.history import build_finished_record
from base_cli.testing import invoke
from base_pr_policy import engine
from base_pr_policy.engine import PrPolicyInputs, render_pr_body
from base_setup.github_manifest import GithubPrConfig, GithubPrRequiredSectionsConfig


def test_explicit_manifest_populates_history_project_metadata(tmp_path, manifest_factory) -> None:
    project_root = tmp_path / "demo"
    manifest_path = manifest_factory.write_pr_policy(project_root)
    outside = tmp_path / "outside"
    outside.mkdir()
    captured = []

    with mock.patch(
        "base_cli_profile.write_finished_record",
        side_effect=lambda *args: captured.append(args),
    ):
        result = invoke(
            engine.app,
            ["body", "--manifest", str(manifest_path)],
            home=tmp_path / "home",
            cwd=outside,
            env={"BASE_HOME": str(project_root)},
        )

    assert result.exit_code == 0, result.output
    assert len(captured) == 1
    record = build_finished_record(*captured[0])
    assert record["project"] == "demo"
    assert record["project_root"] == str(project_root.resolve())
    assert record["manifest"] == str(manifest_path.resolve())


def test_main_accepts_equals_form_options(capsys, monkeypatch, tmp_path) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.setenv("BASE_CACHE_DIR", str(tmp_path / ".cache" / "base"))

    status = engine.main(["body", "--issue=403"])

    captured = capsys.readouterr()
    assert status == 0
    assert "Fixes #403" in captured.out


def test_render_pr_body_uses_default_label_and_path_sections() -> None:
    policy = GithubPrConfig(
        template=None,
        required_sections=GithubPrRequiredSectionsConfig(
            default=("Summary", "Issue", "Validation"),
            labels={
                "needs-demo": ("Demo Impact",),
                "security": ("Security Notes",),
            },
            paths={
                "docs/**": ("Docs Impact",),
                "migrations/**": ("Migration Plan", "Rollback Plan"),
            },
        ),
    )

    body = render_pr_body(
        policy,
        PrPolicyInputs(
            issue_number=403,
            labels=("Needs-Demo",),
            paths=("docs/github-workflow.md", "migrations/001.sql"),
        ),
    )

    assert body == (
        "## Summary\n\n"
        "## Issue\n\n"
        "Fixes #403\n\n"
        "## Validation\n\n"
        "## Demo Impact\n\n"
        "## Docs Impact\n\n"
        "## Migration Plan\n\n"
        "## Rollback Plan\n"
    )


def test_render_pr_body_keeps_existing_template_sections_and_issue_link() -> None:
    policy = GithubPrConfig(
        template=".github/pull_request_template.md",
        required_sections=GithubPrRequiredSectionsConfig(
            default=("Summary", "Issue", "Validation"),
            labels={},
            paths={},
        ),
    )

    body = render_pr_body(
        policy,
        PrPolicyInputs(issue_number=403, template_body="## Summary\n\nDone.\n"),
    )

    assert body == "## Summary\n\nDone.\n\n## Issue\n\nFixes #403\n\n## Validation\n"


def test_render_pr_body_appends_issue_link_without_issue_section() -> None:
    policy = GithubPrConfig(
        template=None,
        required_sections=GithubPrRequiredSectionsConfig(
            default=("Summary",),
            labels={},
            paths={},
        ),
    )

    body = render_pr_body(policy, PrPolicyInputs(issue_number=403))

    assert body == "## Summary\n\nFixes #403\n"


def test_render_pr_body_deduplicates_triggered_sections() -> None:
    policy = GithubPrConfig(
        template=None,
        required_sections=GithubPrRequiredSectionsConfig(
            default=("Summary", "Validation"),
            labels={"needs-demo": ("Validation", "Demo Impact")},
            paths={"demo/**": ("Demo Impact",)},
        ),
    )

    body = render_pr_body(
        policy,
        PrPolicyInputs(labels=("needs-demo",), paths=("demo/run.sh",)),
    )

    assert body == "## Summary\n\n## Validation\n\n## Demo Impact\n"


def test_template_body_from_policy_reads_relative_template(tmp_path: Path) -> None:
    template_path = tmp_path / ".github" / "pull_request_template.md"
    template_path.parent.mkdir()
    template_path.write_text("## Summary\n\nSeeded.\n", encoding="utf-8")
    policy = GithubPrConfig(
        template=".github/pull_request_template.md",
        required_sections=GithubPrRequiredSectionsConfig(default=(), labels={}, paths={}),
    )

    body = render_pr_body(policy, PrPolicyInputs(project_root=tmp_path))

    assert body == "## Summary\n\nSeeded.\n"


@pytest.mark.parametrize(
    "association",
    ["Part of #403 — S2", "Part of #403 — S1 after merge", "Fixes #403", "Closes #403", "Resolves #403"],
)
@pytest.mark.parametrize("heading", ["## Issue\n\n", ""])
def test_author_association_survives_required_issue_section(association, heading) -> None:
    policy = GithubPrConfig(required_sections=GithubPrRequiredSectionsConfig(default=("Issue",)))
    body = render_pr_body(policy, PrPolicyInputs(issue_number=403, template_body=heading + association))
    assert body.count("## Issue") == 1
    assert body.count("#403") == 1
    assert association in body


@pytest.mark.parametrize(
    "prompt",
    ["<!-- Part of #403 -->", "<!-- Choose\nFixes #403 -->", "Fixes #N or Part of #N", "Refs #403", "Fixes #4030"],
)
def test_example_or_trace_is_not_an_owning_link(prompt) -> None:
    body = render_pr_body(GithubPrConfig(), PrPolicyInputs(issue_number=403, template_body="## Issue\n" + prompt))
    assert body.startswith("## Issue\n\nFixes #403\n")
    assert prompt in body


def test_template_symlink_may_not_escape_root(tmp_path: Path) -> None:
    root = tmp_path / "repo"
    root.mkdir()
    secret = tmp_path / "outside"
    secret.write_text("outside", encoding="utf-8")
    (root / "template.md").symlink_to(secret)
    with pytest.raises(engine.PrPolicyError, match="stay inside the project root"):
        render_pr_body(GithubPrConfig(template="template.md"), PrPolicyInputs(project_root=root))


@pytest.mark.parametrize(
    "paths",
    [("docs/README.md",), ("cli/python/module.py",), (".ai-context/DECISIONS.md", ".ai-context/INDEX.md")],
)
def test_base_cli_uses_github_template_for_each_change(paths) -> None:
    root = Path(__file__).resolve().parents[4]
    template = (root / ".github/pull_request_template.md").read_text(encoding="utf-8")
    body = engine.body_from_manifest(
        root / "base_manifest.yaml", issue_number=403, paths=paths, labels=("needs-demo", "security")
    )
    expected = template.replace("## Issue\n", "## Issue\n\nFixes #403\n")
    if paths[0].startswith(".ai-context/"):
        expected += "\n## AI Context Impact\n"
    assert body == expected
    assert re.findall(r"^Fixes #\d+$", body, re.MULTILINE) == ["Fixes #403"]
    assert body.index("Fixes #403") < body.index("## Plan and acceptance trace")


def test_hidden_issue_section_cannot_capture_the_default_association() -> None:
    prompt = "<!-- Example:\n## Issue\nPart of #403\n-->"
    policy = GithubPrConfig(required_sections=GithubPrRequiredSectionsConfig(default=("Issue",)))
    body = render_pr_body(policy, PrPolicyInputs(issue_number=403, template_body=prompt))
    assert body == prompt + "\n\n## Issue\n\nFixes #403\n"


@pytest.mark.parametrize("fence", ["```", "~~~", "````", "~~~~"])
def test_render_pr_body_ignores_fenced_examples(fence: str) -> None:
    policy = GithubPrConfig(required_sections=GithubPrRequiredSectionsConfig(default=("Validation",)))
    nested = f"{fence[:3]}\n" if len(fence) > 3 else ""
    example = f"{fence}markdown\n{nested}## Validation\nFixes #42\n{fence}"
    body = render_pr_body(policy, PrPolicyInputs(issue_number=42, template_body=example))
    assert body == example + "\n\n## Validation\n\nFixes #42\n"

    actual = example + "\n\n##  VaLiDaTiOn ###\nPart   OF #42"
    assert render_pr_body(policy, PrPolicyInputs(issue_number=42, template_body=actual)) == actual + "\n"
    assert render_pr_body(GithubPrConfig(), PrPolicyInputs(template_body=example)) == example + "\n"


def test_render_pr_body_skips_fenced_issue_heading() -> None:
    policy = GithubPrConfig(required_sections=GithubPrRequiredSectionsConfig(default=("Issue",)))
    example = "   ~~~md\n```\n~~~ trailing text\n## Issue\n  ~~~~"
    body = render_pr_body(policy, PrPolicyInputs(issue_number=42, template_body=example))
    assert body == example + "\n\n## Issue\n\nFixes #42\n"


def test_render_pr_body_preserves_active_issue_offset_after_examples() -> None:
    template = "<!--\n~~~\n-->\n```md\n## Issue\n<!--\n```\n## Issue\n<!-- prompt -->"
    body = render_pr_body(GithubPrConfig(), PrPolicyInputs(issue_number=42, template_body=template))
    assert body == template.replace("\n<!-- prompt -->", "\n\nFixes #42\n<!-- prompt -->") + "\n"


@pytest.mark.parametrize("example", ["```inline```", "    ~~~"])
def test_non_fences_keep_active_text(example: str) -> None:
    template = example + "\n## Validation\nFixes #42"
    policy = GithubPrConfig(required_sections=GithubPrRequiredSectionsConfig(default=("Validation",)))
    assert render_pr_body(policy, PrPolicyInputs(issue_number=42, template_body=template)) == template + "\n"


def test_issue_reference_cannot_span_a_fenced_example() -> None:
    template = "Fixes\n```\nexample\n```\n#42"
    body = render_pr_body(GithubPrConfig(), PrPolicyInputs(issue_number=42, template_body=template))
    assert body == template + "\n\nFixes #42\n"

import json
from pathlib import Path

import pytest


REPO_ROOT = Path(__file__).resolve().parents[1]
README = REPO_ROOT / "README.md"
BOOTSTRAP_DOC = REPO_ROOT / "docs" / "bootstrap.md"


def section(text: str, start_marker: str, end_marker: str) -> str:
    start = text.index(start_marker)
    end = text.index(end_marker, start)
    return text[start:end]


def test_readme_first_mile_section_surfaces_verified_homebrew_installer_path() -> None:
    text = README.read_text(encoding="utf-8")
    first_mile = section(text, "### First-Mile Bootstrap", "### Homebrew")

    assert "curl -fsSL https://raw.githubusercontent.com/basefoundry/base/HEAD/bootstrap.sh | bash" in first_mile
    assert "--ensure-bash --dry-run" in first_mile
    assert "--ensure-bash --yes" in first_mile
    assert "BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL" in first_mile
    assert "BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256" in first_mile
    assert "BASE_HOMEBREW_INSTALLER_URL" in first_mile
    assert "BASE_HOMEBREW_INSTALLER_SHA256" in first_mile


def test_bootstrap_quick_start_surfaces_verified_homebrew_installer_path() -> None:
    text = BOOTSTRAP_DOC.read_text(encoding="utf-8")
    quick_start = section(text, "## Quick Start", "## Install Mode")

    assert "curl -fsSL https://raw.githubusercontent.com/basefoundry/base/HEAD/bootstrap.sh | bash" in quick_start
    assert "--ensure-bash --dry-run" in quick_start
    assert "--ensure-bash --yes" in quick_start
    assert "BASE_BOOTSTRAP_HOMEBREW_INSTALLER_URL" in quick_start
    assert "BASE_BOOTSTRAP_HOMEBREW_INSTALLER_SHA256" in quick_start
    assert "BASE_HOMEBREW_INSTALLER_URL" in quick_start
    assert "BASE_HOMEBREW_INSTALLER_SHA256" in quick_start


def test_bootstrap_docs_explain_mutable_homebrew_default_rationale() -> None:
    text = BOOTSTRAP_DOC.read_text(encoding="utf-8")
    quick_start = section(text, "## Quick Start", "## Install Mode")
    normalized = " ".join(quick_start.split())

    assert "mutable Homebrew installer default" in normalized
    assert "become stale" in normalized
    assert "availability and trust trade-off" in normalized
    assert "BASE_HOMEBREW_INSTALLER_URL" in normalized
    assert "BASE_HOMEBREW_INSTALLER_SHA256" in normalized


def test_migrated_macos_recovery_uses_canonical_recipe_after_safe_selection() -> None:
    text = BOOTSTRAP_DOC.read_text(encoding="utf-8")
    recovery = section(text, "## Inherited Or Migrated macOS Accounts", "## Install Mode")

    assert "[canonical Homebrew install recipe](#homebrew-install-recipe)" in recovery
    assert "brew trust basefoundry/base" not in recovery
    assert "brew install basefoundry/base/base" not in recovery
    assert "basectl setup --dry-run" not in recovery
    path_export = 'export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"'
    assert recovery.index(path_export) < recovery.index('brew_prefix="$(brew --prefix')
    assert recovery.index(path_export) < recovery.index("brew --config")


def test_readme_trust_conscious_proof_reviews_manifest_trust_before_demo() -> None:
    text = README.read_text(encoding="utf-8")
    proof = section(text, "### Trust-Conscious Proof, No Dotfile Changes", "## How Base Fits")
    normalized_proof = " ".join(proof.split())

    base_status = proof.index("basectl trust status base")
    base_demo = proof.index("basectl demo base")
    demo_status = proof.index("basectl trust status base-demo")
    demo_demo = proof.index("basectl demo base-demo")

    assert base_status < base_demo
    assert demo_status < demo_demo
    assert "exact `basectl trust allow" in proof
    assert "replace its leading `basectl` with `~/work/base/bin/basectl`" in normalized_proof


@pytest.mark.parametrize(
    ("document", "heading", "end", "first_base_command"),
    [
        (BOOTSTRAP_DOC, "## Quick Start", "## Inherited", "~/work/base/bin/basectl setup"),
        (BOOTSTRAP_DOC, "### Stable Source Install Recipe", "### Source Checkout", "git clone --branch v1.12.0"),
        (BOOTSTRAP_DOC, "### Source Checkout Install Recipe", "## Relationship", "git clone --branch main"),
        (BOOTSTRAP_DOC, "## Relationship To Other Install Paths", "## Boundaries", "curl -fsSL"),
        (README, "### Source Checkout", "### After Installation", "curl -fsSL"),
    ],
)
def test_source_recipe_pins_libraries_before_base(
    document: Path, heading: str, end: str, first_base_command: str
) -> None:
    train = json.loads((REPO_ROOT / ".release/release-train.json").read_text(encoding="utf-8"))
    pin = next(
        entry["resolved_ref"] for entry in train["participants"] if entry["repository"] == "basefoundry/base-bash-libs"
    )
    recipe = section(document.read_text(encoding="utf-8"), heading, end)
    blocks = (block.split("```", 1)[0] for block in recipe.split("```bash\n")[1:])
    commands = next(block for block in blocks if first_base_command in block)
    clone = "git clone --no-checkout https://github.com/basefoundry/base-bash-libs.git ~/work/base-bash-libs"
    checkout = f"git -C ~/work/base-bash-libs checkout --detach {pin}"
    assert commands.startswith(clone)
    assert commands.index(checkout) < commands.index(first_base_command)
    if first_base_command.startswith("git clone"):
        assert commands.index(first_base_command) < commands.index("~/work/base/bin/basectl setup")

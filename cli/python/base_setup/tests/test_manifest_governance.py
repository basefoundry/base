"""The human approval gates fail closed: anything unclear stays with the maintainer."""
from __future__ import annotations

from itertools import product
from pathlib import Path

import pytest

from base_setup.manifest import read_manifest
from base_setup.manifest_loader import ManifestError
from base_setup.manifest_loader import read_manifest_mapping
from base_setup.manifest_trust import compute_trust_identity_for_manifest

HEAD = "schema_version: 2\nproject:\n  name: demo\nartifacts: []\n"


def write(tmp_path: Path, text: str) -> Path:
    path = tmp_path / "base_manifest.yaml"
    path.write_text(text, encoding="utf-8")
    return path


def governance(non_high: tuple[bool, bool], high: tuple[bool, bool]) -> str:
    def gates(name: str, values: tuple[bool, bool]) -> str:
        ready, merge = (str(value).lower() for value in values)
        return f"    {name}:\n      ready: {ready}\n      pr_merge: {merge}\n"

    return ("governance:\n  human_approval_required:\n" + gates("non_high_risk", non_high)
            + gates("high_risk", high))


@pytest.mark.parametrize("values", list(product((True, False), repeat=4)))
def test_every_combination_of_the_four_gates(tmp_path: Path, values: tuple[bool, ...]) -> None:
    non_high, high = values[:2], values[2:]
    path = write(tmp_path, HEAD + governance(non_high, high))
    if any(routine and not risky for routine, risky in zip(non_high, high)):
        with pytest.raises(ManifestError, match="cannot be false while"):
            read_manifest(path)
        return
    config = read_manifest(path).governance
    for risk in ("Low", "Medium"):
        assert (config.gates_for(risk).ready, config.gates_for(risk).pr_merge) == non_high
    for risk in ("High", None, "Unknown", "disputed", "low"):
        assert (config.gates_for(risk).ready, config.gates_for(risk).pr_merge) == high


@pytest.mark.parametrize("section", [
    "", "governance: {}\n", "governance:\n  human_approval_required: {}\n",
    "governance:\n  human_approval_required:\n    high_risk: {}\n",
])
def test_missing_gates_require_approval(tmp_path: Path, section: str) -> None:
    config = read_manifest(write(tmp_path, HEAD + section)).governance
    for gates in (config.non_high_risk, config.high_risk):
        assert gates.ready is True and gates.pr_merge is True


def test_one_gate_can_be_set_alone(tmp_path: Path) -> None:
    section = "governance:\n  human_approval_required:\n    non_high_risk:\n      ready: false\n"
    config = read_manifest(write(tmp_path, HEAD + section)).governance
    assert config.non_high_risk.ready is False
    assert config.non_high_risk.pr_merge is config.high_risk.ready is config.high_risk.pr_merge is True


@pytest.mark.parametrize("section", [
    "governance:\n", "governance: []\n", "governance:\n  other: true\n",
    "governance:\n  human_approval_required: false\n",
    "governance:\n  human_approval_required:\n    medium_risk: {}\n",
    "governance:\n  human_approval_required:\n    high_risk:\n      merge: false\n",
    "governance:\n  human_approval_required:\n    high_risk:\n      1: false\n",
    *(f"governance:\n  human_approval_required:\n    non_high_risk:\n      ready: {value}\n"
      for value in ('"false"', "0", "null", "[]", "nope", "off", "no", "on", "yes", "False", "TRUE")),
])
def test_invalid_sections_are_rejected(tmp_path: Path, section: str) -> None:
    with pytest.raises(ManifestError):
        read_manifest(write(tmp_path, HEAD + section))


GATES = governance((True, True), (True, True))


@pytest.mark.parametrize("text", [
    HEAD + GATES + "artifacts: []\n",
    HEAD + GATES + GATES,
    HEAD + GATES + "  human_approval_required: {}\n",
    HEAD + GATES + "    non_high_risk: {}\n",
    HEAD + GATES + "      ready: false\n",
    HEAD + GATES.replace("      pr_merge: true\n", "      pr_merge: true\n      ready: false\n", 1),
])
def test_repeated_keys_are_rejected(tmp_path: Path, text: str) -> None:
    with pytest.raises(ManifestError, match="repeats the key"):
        read_manifest(write(tmp_path, text))


@pytest.mark.parametrize("text", [
    HEAD + "governance:\n  human_approval_required:\n    non_high_risk: &off\n      ready: false\n"
    "    high_risk:\n      <<: *off\n",
    HEAD.replace("artifacts: []\n", "") + "<<: {artifacts: []}\n" + GATES,
])
def test_merge_keys_cannot_carry_a_gate(tmp_path: Path, text: str) -> None:
    with pytest.raises(ManifestError, match="merge key"):
        read_manifest(write(tmp_path, text))


def test_other_sections_keep_yaml_booleans(tmp_path: Path) -> None:
    assert read_manifest_mapping(write(tmp_path, "test: {quiet: yes}\n"))["test"] == {"quiet": True}


def test_recursive_section_is_rejected(tmp_path: Path) -> None:
    with pytest.raises(ManifestError):
        read_manifest(write(tmp_path, HEAD + "governance: &g\n  human_approval_required: *g\n"))


@pytest.mark.parametrize("version", ["", "schema_version: 1\n"])
def test_version_one_manifests_are_unchanged(tmp_path: Path, version: str) -> None:
    body = HEAD.removeprefix("schema_version: 2\n")
    manifest = read_manifest(write(tmp_path, version + body + "artifacts: []\n"))
    assert manifest.schema_version == 1
    assert manifest.governance.non_high_risk.ready is True
    with pytest.raises(ManifestError, match="governance requires schema_version: 2"):
        read_manifest(write(tmp_path, version + body + GATES))


def test_version_two_does_not_need_the_section(tmp_path: Path) -> None:
    assert read_manifest(write(tmp_path, HEAD)).schema_version == 2


def test_newer_version_asks_for_an_upgrade_before_naming_an_unknown_section(tmp_path: Path) -> None:
    text = HEAD.replace("schema_version: 2", "schema_version: 3") + "future_section: {}\n"
    with pytest.raises(ManifestError, match="Upgrade Base to read this manifest"):
        read_manifest(write(tmp_path, text))


def test_a_gate_change_alone_changes_the_trust_identity(tmp_path: Path) -> None:
    path = write(tmp_path, HEAD + GATES)
    before = compute_trust_identity_for_manifest(path)
    path.write_text(HEAD + GATES.replace("ready: true", "ready: false", 1), encoding="utf-8")
    after = compute_trust_identity_for_manifest(path)
    assert before.manifest_sha256 != after.manifest_sha256
    assert before.identity_key != after.identity_key

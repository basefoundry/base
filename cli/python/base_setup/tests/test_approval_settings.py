"""Schema v2 expresses approval requirements, never an authorization."""
from __future__ import annotations
from itertools import product

import pytest

from base_setup.manifest import ManifestError, read_manifest


def manifest(tmp_path, text):
    path = tmp_path / "base_manifest.yaml"
    path.write_text("project: {name: demo}\n" + text, encoding="utf-8")
    return path


@pytest.mark.parametrize("header", ["", "schema_version:", "schema_version: 1", "schema_version: 2"])
def test_omitted_governance_requires_approval(tmp_path, header):
    loaded = read_manifest(manifest(tmp_path, header))
    assert loaded.governance.self_review_enabled is False
    assert loaded.schema_version == (2 if header.endswith("2") else 1)
    for action in ("ready", "pr_merge"):
        for risk in ("Low", "Medium", "High", "Unknown", None):
            assert loaded.governance.requires_human_approval(action, risk)


@pytest.mark.parametrize("gates", product((True, False), repeat=4))
@pytest.mark.parametrize("enabled", [True, False])
def test_approval_matrix(tmp_path, gates, enabled):
    ready, merge, high_ready, high_merge = gates
    path = manifest(tmp_path, f"""schema_version: 2
governance:
  self_review_enabled: {enabled}
  human_approval_required:
    non_high_risk: {{ready: {ready}, pr_merge: {merge}}}
    high_risk: {{ready: {high_ready}, pr_merge: {high_merge}}}
""".lower())
    if (ready and not high_ready) or (merge and not high_merge):
        with pytest.raises(ManifestError, match="high_risk"):
            read_manifest(path)
        return
    settings = read_manifest(path).governance
    assert settings.self_review_enabled is enabled
    for risk in ("Low", "Medium"):
        assert settings.requires_human_approval("ready", risk) is ready
        assert settings.requires_human_approval("pr_merge", risk) is merge
    for risk in ("High", "Disputed", "unknown", None):
        assert settings.requires_human_approval("ready", risk) is high_ready
        assert settings.requires_human_approval("pr_merge", risk) is high_merge
    assert settings.requires_human_approval("other", "Low")


@pytest.mark.parametrize("header", ["", "schema_version: 1\n"])
def test_governance_requires_v2(tmp_path, header):
    with pytest.raises(ManifestError, match="schema_version: 2"):
        read_manifest(manifest(tmp_path, header + "governance: {}"))


def test_future_version_precedes_unknown_keys(tmp_path):
    with pytest.raises(ManifestError, match="Upgrade Base"):
        read_manifest(manifest(tmp_path, "future: {}\nschema_version: 3"))


@pytest.mark.parametrize("bad", [
    "null", "[]", "{unknown: true}", "{human_approval_required: false}",
    "{human_approval_required: {other: {}}}", "{human_approval_required: {high_risk: null}}",
    "{human_approval_required: {non_high_risk: {merge: false}}}",
    "{human_approval_required: {high_risk: {ready: false}}}",
])
def test_invalid_settings_rejected(tmp_path, bad):
    with pytest.raises(ManifestError, match="governance"):
        read_manifest(manifest(tmp_path, f"schema_version: 2\ngovernance: {bad}"))


@pytest.mark.parametrize("value", [
    "null", "0", "off", "no", "yes", "on", "True", "False", '"false"', "[]", "{}", "!!bool bogus",
])
def test_only_boolean_switches(tmp_path, value):
    text = f"schema_version: 2\ngovernance:\n  human_approval_required:\n    non_high_risk:\n      ready: {value}"
    with pytest.raises(ManifestError):
        read_manifest(manifest(tmp_path, text))


@pytest.mark.parametrize("extra", [
    "governance: {<<: {}, <<: {human_approval_required: {}}}",
    "<<: {governance: {}}\ngovernance: {}",
    "project: {name: demo}\ngovernance: {}",
    "schema_version: 2\ngovernance: {}",
    "governance: {}\ngovernance: {}",
    "governance: {human_approval_required: {}, human_approval_required: {}}",
    "governance: {human_approval_required: {high_risk: {}, high_risk: {}}}",
    "governance: {human_approval_required: {high_risk: {ready: true, ready: true}}}",
    "governance: {human_approval_required: {non_high_risk: {pr_merge: true, 'pr_merge': false}}}",
    "governance: {human_approval_required: {non_high_risk: {<<: {ready: true}, ready: false}}}",
])
def test_repeated_keys_rejected(tmp_path, extra):
    with pytest.raises(ManifestError, match="duplicate"):
        read_manifest(manifest(tmp_path, "schema_version: 2\n" + extra))


def test_partial_settings_default_each_action_separately(tmp_path):
    path = manifest(tmp_path, """schema_version: 2
governance:
  human_approval_required:
    non_high_risk: {ready: false}
""")
    settings = read_manifest(path).governance
    assert not settings.requires_human_approval("ready", "Low")
    assert settings.requires_human_approval("ready", "High")
    assert settings.requires_human_approval("pr_merge", "Low")


def test_alias_cannot_hide_duplicate_switch(tmp_path):
    path = manifest(tmp_path, """schema_version: 2
governance:
  human_approval_required:
    non_high_risk: &gates {ready: true, ready: false}
    high_risk: *gates
""")
    with pytest.raises(ManifestError, match="duplicate"):
        read_manifest(path)


def test_unreadable_settings_never_return_relaxed_gates(tmp_path):
    with pytest.raises(ManifestError, match="unable to read"):
        read_manifest(tmp_path / "missing.yaml")


def test_v1_merge_overrides_still_work_without_governance(tmp_path):
    path = tmp_path / "base_manifest.yaml"
    path.write_text("<<: {project: {name: old}}\nproject: {name: demo}\n", encoding="utf-8")
    assert read_manifest(path).project_name == "demo"


@pytest.mark.parametrize("raw", ["yes", "on", "1", "null", "'true'", "[]", "true\n  self_review_enabled: true"])
def test_self_review_requires_one_literal_boolean(tmp_path, raw):
    with pytest.raises(ManifestError):
        read_manifest(manifest(tmp_path, f"schema_version: 2\ngovernance:\n  self_review_enabled: {raw}"))


def test_inactive_migration_and_rollback_preserve_gates_and_recheck_trust(tmp_path):
    from base_setup.manifest_trust import (
        ManifestCommandTrustStore,
        compute_trust_identity_for_manifest,
    )

    store = ManifestCommandTrustStore(home=tmp_path / "home")
    path = manifest(tmp_path, "schema_version: 1\ntest: {command: pytest}\n")
    original = path.read_bytes()

    def inspect_manifest(version):
        loaded = read_manifest(path)
        assert loaded.schema_version == version
        assert loaded.governance.self_review_enabled is False
        for action, risk in product(("ready", "pr_merge"), ("Medium", "High")):
            assert loaded.governance.requires_human_approval(action, risk)
        return compute_trust_identity_for_manifest(path)

    prior = inspect_manifest(1)
    store.allow(prior, base_version="fixture")
    path.write_bytes(original.replace(
        b"schema_version: 1",
        b"schema_version: 2\ngovernance:\n  self_review_enabled: false",
    ))
    migrated = inspect_manifest(2)
    assert migrated.manifest_sha256 != prior.manifest_sha256
    assert not store.status(migrated).is_allowed
    assert store.status(migrated).changed_record is not None

    path.write_bytes(original)
    restored = inspect_manifest(1)
    assert restored.identity_key == prior.identity_key
    assert store.status(restored).is_allowed

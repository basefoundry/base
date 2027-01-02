"""Validate the optional approval settings on a version-checked manifest."""
from __future__ import annotations

from pathlib import Path
from typing import Any

from .manifest_loader import ManifestError
from .manifest_model import ApprovalGates, GovernanceConfig


def _section(path: Path, name: str, value: Any, allowed: set[str]) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise ManifestError(f"{path}: {name} must be a mapping.")
    unknown = sorted(set(value) - allowed)
    if unknown:
        raise ManifestError(f"{path}: unsupported {name} keys: {', '.join(unknown)}.")
    return value


def read_governance(path: Path, data: dict[str, Any]) -> GovernanceConfig:
    """Validate the entire section before exposing any relaxed gate."""
    allowed = {"human_approval_required", "self_review_enabled"}
    section = _section(path, "governance", data.get("governance", {}), allowed)
    enabled = section.get("self_review_enabled", False)
    if not isinstance(enabled, bool):
        raise ManifestError(f"{path}: governance.self_review_enabled must be true or false.")
    name = "governance.human_approval_required"
    tiers = _section(path, name, section.get("human_approval_required", {}), {"non_high_risk", "high_risk"})

    def gates(tier: str) -> ApprovalGates:
        values = _section(path, f"{name}.{tier}", tiers.get(tier, {}), {"ready", "pr_merge"})
        for action, value in values.items():
            if not isinstance(value, bool):
                raise ManifestError(f"{path}: {name}.{tier}.{action} must be true or false.")
        return ApprovalGates(**values)

    normal, high = gates("non_high_risk"), gates("high_risk")
    for action in ("ready", "pr_merge"):
        if getattr(normal, action) and not getattr(high, action):
            raise ManifestError(
                f"{path}: {name}.high_risk.{action} must require approval when non_high_risk.{action} does."
            )
    return GovernanceConfig(non_high_risk=normal, high_risk=high, self_review_enabled=enabled)

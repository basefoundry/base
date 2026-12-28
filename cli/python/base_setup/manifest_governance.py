"""Read the human approval gates. A gate that is missing means a human must approve."""
from __future__ import annotations

from pathlib import Path
from typing import Any

from .manifest_loader import ManifestError
from .manifest_model import ApprovalGates
from .manifest_model import GovernanceConfig

RISK_SETS = ("non_high_risk", "high_risk")
ACTIONS = ("ready", "pr_merge")


def read_governance_config(path: Path, data: Any) -> GovernanceConfig:
    governance = _mapping(path, "governance", data, ("human_approval_required",))
    name = "governance.human_approval_required"
    required = _mapping(path, name, governance.get("human_approval_required", {}), RISK_SETS)
    sets = {}
    for risk_set in RISK_SETS:
        gates = _mapping(path, f"{name}.{risk_set}", required.get(risk_set, {}), ACTIONS)
        for action, value in gates.items():
            if not isinstance(value, bool):
                raise ManifestError(f"{path}: {name}.{risk_set}.{action} must be true or false.")
        sets[risk_set] = ApprovalGates(**gates)
    config = GovernanceConfig(**sets)
    for action in ACTIONS:
        if getattr(config.non_high_risk, action) and not getattr(config.high_risk, action):
            raise ManifestError(
                f"{path}: {name}.high_risk.{action} cannot be false while "
                f"{name}.non_high_risk.{action} requires human approval."
            )
    return config


def _mapping(path: Path, name: str, data: Any, allowed: tuple[str, ...]) -> dict[str, Any]:
    if not isinstance(data, dict):
        raise ManifestError(f"{path}: {name} must be a mapping.")
    unknown = sorted(str(key) for key in set(data) - set(allowed))
    if unknown:
        raise ManifestError(f"{path}: unsupported {name} keys: {', '.join(unknown)}.")
    return data

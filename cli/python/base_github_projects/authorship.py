"""Interpret recorded signatures without rewriting identity or attesting to history."""
from __future__ import annotations

import json
from pathlib import Path
import re

from .readiness_github import EvidenceError

ALIASES = Path(__file__).resolve().parents[3] / "governance/tool-families.v1.json"
_SIGNATURE = re.compile(r"^(Author|Assisted-by):[ \t]*(.*)$", re.M)


def tool_families() -> dict[str, str]:
    """Read only the trusted installation's versioned list."""
    try:
        groups = json.loads(ALIASES.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise EvidenceError("Restore the trusted tool family list.") from exc
    families: dict[str, str] = {}
    if not isinstance(groups, list) or not groups:
        raise EvidenceError("Require tool families.")
    for group in groups:
        if not isinstance(group, list) or not group:
            raise EvidenceError("Require nonempty alias groups.")
        for name in group:
            if (not isinstance(name, str) or not name.strip() or name != name.strip()
                    or name.casefold() in families):
                raise EvidenceError("Reconcile invalid or ambiguous tool aliases.")
            families[name.casefold()] = group[0]
    return families


def family(tool: str, families: dict[str, str]) -> str:
    """Unknown spellings cannot establish a distinct reviewer."""
    try:
        return families[tool.casefold()]
    except KeyError as exc:
        raise EvidenceError("Clarify an unknown tool before relying on review.") from exc


def original_owner(original: str) -> str | None:
    """Use only an original, ordered record. Never use this for exclusions."""
    signatures = _SIGNATURE.findall(original)
    authors = [value.strip() for label, value in signatures if label == "Author"]
    if len(authors) == 1:
        return authors[0] or None
    return next((value.strip() for _, value in signatures
                 if value.strip() and value.strip() != "none"), None)


def check_history(records: list[str], reviewer: str, selection: list[str], artifact: str) -> bool:
    """Check all recorded contributors, including those removed on transfer."""
    families = tool_families()
    candidate = family(reviewer.split(":")[0], families)
    gap = False
    for record in records:
        signatures = _SIGNATURE.findall(record)
        if not signatures or "Legacy history: incomplete" in record.splitlines():
            gap = True
        for label, value in signatures:
            name, separator, _ = value.strip().partition(":")
            if label == "Assisted-by" and value.strip() == "none":
                continue
            if not separator and label == "Author" and name.casefold() not in families:
                continue  # Human attribution is checked in the attended review.
            if family(name, families) == candidate:
                raise EvidenceError("Require an independent reviewer outside the contribution history.")
    expected = [f"{artifact} · {reviewer}"] if gap else []
    if selection != expected:
        raise EvidenceError("Reconcile incomplete legacy history and the maintainer's exact reviewer selection.")
    return gap

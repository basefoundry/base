"""Pure v1 issue contract fingerprint. See docs/github-workflow.md for the grammar."""

from __future__ import annotations

import hashlib
import json
import re
from collections.abc import Iterator
from dataclasses import dataclass, field
from io import StringIO

_COMMON = ("Problem", "Expected behavior", "Scope and non-goals", "Affected areas",
           "Impact and evidence", "Open questions", "Plan", "Assisted-by")
_LEGACY = ("Goal", "Background", "Scope", "Acceptance Criteria", "Validation", "Non-Goals")
_OPTIONAL = ("Project Fields", "Agent Assignment", "Plan", "Assisted-by")
_PLAN = ("Approach", "Rejected alternative", "Risks")
_PROTECTED = {*_COMMON[:3], "Goal", "Scope", "Acceptance Criteria", "Non-Goals", *_PLAN}
_EVIDENCE = {"File lists", "Validation commands", "Machine-owned metadata"}
_DELIVERY = "Delivery slices"
_RESERVED = {**dict.fromkeys(_COMMON + _LEGACY + _OPTIONAL, 2),
             **dict.fromkeys(_PLAN, 3), **dict.fromkeys(_EVIDENCE | {_DELIVERY}, 4)}
_RESERVED_NAMES = {name.casefold() for name in _RESERVED}
_FENCE = re.compile(r" {0,3}(`{3,}|~{3,})(.*)")
_HEADING = re.compile(r"(#{1,6}) ([^\s].*)")


def _heading(line: str) -> tuple[int, str] | None:
    if not re.match(r"^[ \t]*#{1,6}(?:\s|$)", line):
        return None
    match = _HEADING.fullmatch(line)
    if not match:
        raise ValueError("body: ambiguous heading spacing")
    hashes, label = match.groups()
    if label.startswith("**") and label.endswith("**"):
        label = label[2:-2]
    if not label or label != label.strip() or re.search(r" +#+$", label):
        raise ValueError("body: ambiguous heading label")
    if label not in _RESERVED and label.strip("* ").casefold() in _RESERVED_NAMES:
        raise ValueError("body: malformed reserved heading")
    level = len(hashes)
    if level == 1 or _RESERVED.get(label, level) != level:
        raise ValueError("body: misplaced heading")
    return level, label


def _lines(body: str) -> Iterator[tuple[str, tuple[int, str] | None, bool]]:
    """Split on LF only. Unicode line separators are contract text."""
    fence = ""
    for raw in StringIO(body):
        line = raw.removesuffix("\n")
        literal = bool(fence)
        opening = _FENCE.fullmatch(line)
        heading = None
        if fence:
            if opening and opening[1].startswith(fence) and not opening[2].strip(" \t"):
                fence = ""
        elif opening:
            fence = opening[1]
            if fence.startswith("`") and "`" in opening[2]:
                raise ValueError("body: ambiguous backtick fence")
        else:
            heading = _heading(line)
        yield raw, heading, literal
    if fence:
        raise ValueError("body: unclosed fence")


def _form(headings: list[str]) -> str:
    if tuple(headings) == _COMMON:
        return "common"
    optional = tuple(name for name in _OPTIONAL if name in headings)
    if tuple(headings) == _LEGACY + optional:
        return "legacy"
    raise ValueError("body: missing, mixed, duplicate or out-of-order sections")


@dataclass
class _Contract:
    """Collect protected text, validating the complete layout before encoding."""

    headings: list[str] = field(default_factory=list)
    plan: list[str] = field(default_factory=list)
    sections: dict[str, list[str]] = field(default_factory=dict)
    slices: list[tuple[str, str]] = field(default_factory=list)
    section: str = ""
    excluded: bool = False
    delivery: bool = False
    seen: set[str] = field(default_factory=set)

    def _section(self, label: str) -> None:
        self.section = label
        self.seen.clear()
        if label in _PROTECTED:
            self.sections[label] = []

    def heading(self, level: int, label: str, raw: str) -> None:
        """End a slice list at any heading, but keep H5 and H6 inside excluded H4 blocks."""
        self.finish_delivery()
        if level <= 4:
            self.excluded = False
        if level == 2:
            self.headings.append(label)
            self._section(label)
        elif level == 3 and self.headings[-1:] == ["Plan"]:
            self.plan.append(label)
            self._section(label)
        elif label in _PLAN:
            raise ValueError("Plan: misplaced subheading")
        elif label in _EVIDENCE or label == _DELIVERY:
            self._block(label)
        else:
            self.prose(raw)

    def _block(self, label: str) -> None:
        if self.section not in _PROTECTED or label in self.seen:
            raise ValueError("body: repeated or misplaced reserved block")
        self.seen.add(label)
        if label == _DELIVERY:
            if self.section != "Approach":
                raise ValueError("Delivery slices: expected under Approach")
            self.delivery = True
        else:
            self.excluded = True

    def finish_delivery(self) -> None:
        if self.delivery and not self.slices:
            raise ValueError("Delivery slices: empty block")
        self.delivery = False

    def prose(self, raw: str, literal: bool = False) -> None:
        """Retain the blank line ending a slice list as part of Approach."""
        if self.delivery and raw.strip():
            identifier, _, outcome = raw.removesuffix("\n").partition(" — ")
            if identifier != f"S{len(self.slices) + 1}" or not outcome.strip():
                raise ValueError("Delivery slices: expected sequential S<number> — outcome")
            self.slices.append((identifier, outcome))
            return
        self.finish_delivery()
        if not literal and re.match(r"^S[0-9]+ — ", raw):
            raise ValueError("Delivery slices: record outside slice block")
        if self.excluded:
            return
        if self.section in ("", "Plan") and raw.strip():
            raise ValueError("body: unexpected preamble")
        if self.section in self.sections:
            self.sections[self.section].append(raw)

    def serialize(self, issue_type: str) -> bytes:
        self.finish_delivery()
        form = _form(self.headings)
        if "Plan" in self.headings and (tuple(self.plan) != _PLAN or not self.slices):
            raise ValueError("Plan: expected ordered subheadings and delivery slices")
        sections = {key: "".join(value) for key, value in self.sections.items()}
        for key, text in sections.items():
            if not text.strip() and not (key == "Approach" and self.slices):
                raise ValueError(f"{key}: missing protected text")
        data = {"version": "v1", "type": issue_type, "form": form,
                "sections": sections, "slices": self.slices}
        return json.dumps(data, sort_keys=True, ensure_ascii=False,
                          separators=(",", ":"), allow_nan=False).encode("utf-8")


def _canonical(issue_type: str, body: str) -> bytes:
    for name, value in (("type", issue_type), ("body", body)):
        if not isinstance(value, str) or not value.strip() or re.search(r"[\x00\ud800-\udfff]", value):
            raise ValueError(f"{name}: expected nonblank Unicode text without NUL")
    if issue_type.splitlines() != [issue_type]:
        raise ValueError("type: expected a single line")
    contract = _Contract()
    for raw, heading, literal in _lines(body.replace("\r\n", "\n").replace("\r", "\n")):
        if heading:
            contract.heading(*heading, raw)
        else:
            contract.prose(raw, literal)
    return contract.serialize(issue_type)


def fingerprint(issue_type: str, body: str) -> str:
    """Return v1 identity for a complete supported contract, or raise ValueError."""
    return "v1:sha256:" + hashlib.sha256(_canonical(issue_type, body)).hexdigest()

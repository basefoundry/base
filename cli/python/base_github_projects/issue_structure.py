"""Mechanical common-form checks. Reviewers judge substance and evidence quality."""
from __future__ import annotations

import re
from collections import defaultdict

from .authorship import family, tool_families
from .readiness_github import EvidenceError
from .issue_fingerprint import _COMMON, _PLAN, _lines, fingerprint

_NUMBERED = re.compile(r"^([0-9]+)[.)]\s*(.*)")
_REFERENCE = re.compile(
    r"\b(?:ACs?|acceptance(?: criteria)?|criteria|criterion)\s*#?([0-9]{1,5})"
    r"(?:\s*[-–—]\s*(?:AC)?([0-9]{1,5}))?\b", re.I,
)
_IMPACT_LABEL = re.compile(
    r"product intent|architecture(?: and contracts)?|(?:user )?guidance|(?:cli/)?api(?: and reference)?|"
    r"(?:operations and )?safety|validation(?: and testing)?|(?:examples and )?downstream(?: use)?|"
    r"governance(?: and contributor process)?|decision(?:s| records)|release(?: notes)?", re.I,
)
_PLACEHOLDER = re.compile(r"(?:TBD|TODO|TBC|_?No response_?|\.\.\.|\W*)[.!]?", re.I)
_BUG_FIELDS = {
    "version or commit": r"version|commit|revision|sha",
    "environment": r"environment|platform|os",
    "reproduction steps": r"repro(?:duce|duction)?(?: steps)?|steps(?: to reproduce)?",
    "actual behavior": r"actual|observed",
    "expected behavior": r"expected",
}


def visible_prose(body: str) -> str:
    """Reuse v1 Markdown boundaries. Examples and comments cannot fill required fields."""
    normalized = body.replace("\r\n", "\n").replace("\r", "\n")
    prose = "".join(raw for raw, _, literal in _lines(normalized)
                    if not literal and not raw.lstrip().startswith(("```", "~~~")))
    return re.sub(r"<!--.*?(?:-->|\Z)", "", prose, flags=re.S)


def _sections(body: str) -> dict[str, str]:
    visible = visible_prose(body)
    lines = defaultdict(list)
    current = ""
    for raw, heading, _ in _lines(visible):
        if heading and (heading[0] == 2 or heading[1] in _PLAN):
            current = heading[1]
        else:
            lines[current].append(raw)
    return {key: "".join(value).strip() for key, value in lines.items()}


def _items(text: str) -> list[tuple[str, str]]:
    """Read numbered items with wrapped prose, or rows of a numbered impact table."""
    items: list[tuple[str, str]] = []
    for line in text.split("\n"):
        match = _NUMBERED.match(line)
        if match:
            items.append((match[1], match[2]))
        elif line.startswith("|"):
            cells = line.strip("|").split("|")
            if len(cells) >= 3 and cells[0].strip().isdigit():
                items.append((cells[0].strip(), " — ".join(cells[1:])))
        elif items and line.strip():
            number, value = items[-1]
            items[-1] = (number, value + " " + line.strip())
    return items


def _impact_errors(text: str, count: int) -> list[str]:
    entries = _items(text)
    if [key for key, _ in entries] != [str(i) for i in range(1, 11)]:
        return ["Impact and evidence: provide the ten ordered, numbered §12.10 dispositions."]
    errors = []
    for key, value in entries:
        value = value.replace("**", "")
        parts = re.split(r"[:–—]| - ", value, maxsplit=1)
        detail = parts[-1].strip() if _IMPACT_LABEL.fullmatch(parts[0].strip()) else value.strip()
        if (_PLACEHOLDER.fullmatch(detail) or _IMPACT_LABEL.fullmatch(detail)
                or re.fullmatch(r"(?:no impact|none|n/a)[. ]*", detail, re.I)
                or re.match(r"unknown\b", detail, re.I)):
            errors.append(f"Impact {key}: name the destination or explain why there is no impact.")
    missing = set(range(1, count + 1))
    validation = entries[5][1]
    for match in _REFERENCE.finditer(validation):
        start, stop = int(match[1]), int(match[2] or match[1])
        if not 1 <= start <= stop <= count:
            errors.append("Impact 6: use AC numbers within Expected behavior.")
        else:
            missing.difference_update(range(start, stop + 1))
    checks = re.sub(r"\b(?:validation|and|testing)\b", "", _REFERENCE.sub("", validation), flags=re.I)
    if not re.search(r"[^\W\d_]{2}", checks):
        errors.append("Impact 6: describe the checks for the referenced criteria.")
    if missing:
        refs = ", ".join(f"AC{i}" for i in sorted(missing))
        errors.append(f"Impact 6: map {refs} to validation checks.")
    return errors


def _bug_errors(sections: dict[str, str]) -> list[str]:
    # A missing value must not borrow the next field's label as its evidence.
    missing = set(_BUG_FIELDS)
    markers = "|".join(f"({pattern})" for pattern in _BUG_FIELDS.values())
    problem = sections["Problem"]
    matches = list(re.finditer(rf"\b(?:{markers})\b", problem, re.I))
    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(problem)
        value = problem[match.end():end].strip(" \n\t:*-.`")
        if not _PLACEHOLDER.fullmatch(value):
            missing.discard(list(_BUG_FIELDS)[match.lastindex - 1])
    errors = [f"Problem: provide Bug {field}." for field in _BUG_FIELDS if field in missing]
    if not re.search(r"\b(?:test[_-]\w+|[\w./-]+\.bats|regression test[: ]+\S+)", sections["Expected behavior"], re.I):
        errors.append("Expected behavior: name the regression test for the reproduction.")
    if not re.search(r"fail(?:ing|s|ed)?[- ]test|test[- ]first|test.*(?:cannot|can't|impossible|fail)",
                     sections["Approach"], re.I):
        errors.append("Approach: give failing-test-first evidence or explain why a test cannot capture the Bug.")
    return errors


def _type_errors(kind: str, sections: dict[str, str]) -> list[str]:
    errors = []
    alternative = sections["Rejected alternative"]
    if re.match(r"(none|n/a|no alternative)\b", alternative, re.I):
        if kind == "Feature" or not re.match(r"none:\s*\S", alternative, re.I):
            errors.append("Rejected alternative: give a real alternative for Features or None: reason for Task/Bug.")
    if kind == "Bug":
        errors.extend(_bug_errors(sections))
    return errors


def _credited_models(contributions: list[str]) -> list[str]:
    families = tool_families()
    models = []
    for line in contributions:
        tool, _, model = line.partition(":")
        family(tool, families)
        if re.fullmatch(r"[\w.-]+(?: .*)?", model):
            models.append(tool + ":" + model.split()[0])
    return models


def _credit_errors(text: str) -> list[str]:
    if not re.match(r"(?:### Authorship|\*\*Authorship\*\*)[ \t]*\n", text):
        return ["Assisted-by: group the author and credits under Authorship."]
    authors = re.findall(r"^Author:[ \t]*(.*)$", text, re.M)
    contributions = re.findall(r"^Assisted-by:[ \t]*(.*)$", text, re.M)
    if len(authors) != 1 or _PLACEHOLDER.fullmatch(authors[0].strip()):
        return ["Authorship: name one accountable Author."]
    if contributions == ["none"] and ":" not in authors[0]:
        return []
    models = _credited_models(contributions)
    if not models or "none" in contributions or (":" in authors[0] and authors[0] not in models):
        return ["Assisted-by: credit each AI tool and model, including an AI author, or use none for human-only work."]
    if len(models) < len(contributions) and not (
        all(re.fullmatch(r"[\w.-]+(?::[\w.-]+(?: .*)?)?", line) for line in contributions)
        and re.search(r"historical.*unknown", text, re.I)
    ):
        return ["Assisted-by: supply the model for each credit or document the unknown historical credit."]
    return []


def structure_errors(issue_type: str, body: str) -> list[str]:
    """Report structural omissions in a common issue before human review."""
    if issue_type not in ("Task", "Bug", "Feature"):
        return ["Select a native Type of Bug, Feature or Task."]
    try:
        # Validate v1 order, protected sections, slice IDs, outcomes and scope first.
        fingerprint(issue_type, body)
        sections = _sections(body)
    except ValueError as exc:
        return [f"Use the ordered common issue form and delivery slices (§4.2): {exc}"]
    required = (*_COMMON[:6], *_PLAN, "Assisted-by")
    errors = [f"{key}: provide substantive content." for key in required
              if _PLACEHOLDER.fullmatch(sections.get(key, ""))]
    if errors:
        return errors
    criteria = _items(sections["Expected behavior"])
    if not criteria or any(key != str(i) or _PLACEHOLDER.fullmatch(value.strip())
                           for i, (key, value) in enumerate(criteria, 1)):
        errors.append("Expected behavior: give sequential numbered acceptance criteria starting at 1.")
    outcomes = re.findall(r"^S[0-9]+ — (.*)$", sections["Approach"], re.M)
    if not outcomes or any(_PLACEHOLDER.fullmatch(outcome.strip()) for outcome in outcomes):
        errors.append("Delivery slices: provide an outcome for every slice.")
    if not re.match(r"(?:none|no (?:open|blocking|unresolved|outstanding)|(?:all )?(?:resolved|answered|closed))\b",
                    sections["Open questions"], re.I):
        errors.append("Open questions: resolve blockers and state None or record the resolution.")
    errors.extend(_impact_errors(sections["Impact and evidence"], len(criteria)))
    errors.extend(_type_errors(issue_type, sections))
    try:
        errors.extend(_credit_errors(sections["Assisted-by"]))
    except EvidenceError as exc:
        errors.append(f"Assisted-by: {exc}")
    return errors

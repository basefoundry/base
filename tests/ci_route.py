"""Read-only CI selection. Run from the trusted base checkout, never the PR."""

import json
import os
from pathlib import Path
import re
import subprocess

PROSE = frozenset({
    b"AGENTS.md",
    b"CONTRIBUTING.md",
    b"docs/github-workflow.md",
    b"docs/first-run-troubleshooting.md",
    b"docs/governance/DESIGN.md",
    b"docs/governance/IMPLEMENTATION-PLAN.md",
    b"docs/governance/BASE-PROFILE.md",
})


def git(*args: str) -> bytes:
    return subprocess.run(
        ["git", "--no-replace-objects", *args],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=90,
    ).stdout


def eligible_delta(old: str, new: str) -> bool:
    """Parse raw NUL-delimited paths. Renames and copies become deletes/adds."""
    raw = git("diff-tree", "-r", "--no-commit-id", "--no-abbrev", "--no-renames",
              "--no-ext-diff", "--no-textconv", "--raw", "-z", old, new, "--")
    fields = raw.split(b"\0")
    if not raw or fields.pop() or len(fields) % 2:
        return False
    for header, path in zip(fields[::2], fields[1::2]):
        if path not in PROSE:
            return False
        match = re.fullmatch(rb":100644 100644 ([0-9a-f]{40}) ([0-9a-f]{40}) M", header)
        if not match:
            return False
        if not all(text_blob(oid.decode("ascii")) for oid in match.groups()):
            return False
    return True


def text_blob(blob: str) -> bool:
    if int(git("cat-file", "-s", blob)) > 1_000_000:
        return False
    try:
        text = git("cat-file", "blob", blob).decode("utf-8")
    except UnicodeDecodeError:
        return False
    return bool(text.strip()) and all(c.isprintable() or c in "\n\t\r" for c in text)


def compare(base: str, head: str, merge: str) -> tuple[str, str]:
    if git("rev-parse", "--is-shallow-repository").strip() != b"false":
        return "full", "incomplete history"
    if git("show", "-s", "--format=%P", merge).decode().split() != [base, head]:
        return "full", "merge parent mismatch"
    ancestors = git("merge-base", "--all", base, head).decode().splitlines()
    if len(ancestors) != 1:
        return "full", "ambiguous merge base"
    if not eligible_delta(ancestors[0], head):
        return "full", "PR delta outside reviewed prose set"
    if not eligible_delta(base, merge):
        return "full", "merge delta outside reviewed prose set"
    return "docs", "both deltas contain only eligible prose edits"


def classify(event: dict) -> tuple[str, str]:
    """Check live refs in one fetch without checking out head or merge content."""
    pr = event["pull_request"]
    number = event["number"]
    repo = "basefoundry/base"
    if os.environ["GITHUB_EVENT_NAME"] != "pull_request":
        return "full", "non-PR event"
    if (os.environ["GITHUB_REPOSITORY"] != repo
            or pr["base"]["repo"]["full_name"] != repo
            or pr["head"]["repo"]["full_name"] != repo
            or pr["base"]["ref"] != "main" or not isinstance(number, int)):
        return "full", "outside same-repository main PR scope"
    base, head, merge = pr["base"]["sha"], pr["head"]["sha"], os.environ["GITHUB_SHA"]
    if not all(re.fullmatch("[0-9a-f]{40}", oid) for oid in (base, head, merge)):
        return "full", "invalid revision"
    if git("rev-parse", "HEAD").decode().strip() != base:
        return "full", "base checkout mismatch"
    git("fetch", "--no-tags", "--no-recurse-submodules", "https://github.com/basefoundry/base.git",
        "+refs/heads/main:refs/ci/base", f"+refs/pull/{number}/head:refs/ci/head",
        f"+refs/pull/{number}/merge:refs/ci/merge")
    actual = git("rev-parse", "refs/ci/base", "refs/ci/head", "refs/ci/merge").decode().splitlines()
    if actual != [base, head, merge]:
        return "full", "event revisions no longer current"
    return compare(base, head, merge)


def main() -> None:
    try:
        route, reason = classify(json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_bytes()))
    except (KeyError, OSError, TypeError, ValueError, subprocess.SubprocessError):
        route, reason = "full", "could not verify complete Git evidence"
    print(f"{route}: {reason}")
    with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as output:
        print(f"route={route}", file=output)
    with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as summary:
        print(f"**{route}** — {reason}", file=summary)


if __name__ == "__main__":
    main()

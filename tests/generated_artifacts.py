"""Compare two untrusted workflow copies as data. Run from a trusted checkout."""

from __future__ import annotations

import json
import os
import stat
import sys
from contextlib import ExitStack
from dataclasses import dataclass
from pathlib import Path

MARKER = "governance/generated-artifacts.json"
MARKER_LIMIT = 4096
FILE_LIMIT = 1024 * 1024
NAMES = ("issue-branch-policy", "project-intake")


def _declaration(name: str) -> dict[str, str]:
    """The trusted copy-v1 allowlist is independent of the candidate."""
    return {
        "source": f"templates/{name}.yml",
        "output": f".github/workflows/{name}.yml",
        "scope": "whole-file",
        "writer": f"base_repo_write_{name.replace('-', '_')}_workflow",
        "procedure": "copy-v1",
    }


@dataclass(frozen=True)
class Comparison:
    source: str
    output: str
    status: str
    detail: str


def _unique_object(pairs: list[tuple[str, object]]) -> dict[str, object]:
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("duplicate key")
    return result


def _read(root: int, relative: str, limit: int) -> bytes:
    """Read one fixed path under the snapshot without following links."""
    *parents, leaf = relative.split("/")
    with ExitStack() as stack:
        directory = root
        for part in parents:
            directory = os.open(part, os.O_RDONLY | os.O_NOFOLLOW | os.O_DIRECTORY, dir_fd=directory)
            stack.callback(os.close, directory)
        before = os.stat(leaf, dir_fd=directory, follow_symlinks=False)
        if not stat.S_ISREG(before.st_mode) or before.st_nlink != 1 or not 0 < before.st_size <= limit:
            raise ValueError("unsafe or oversized file")
        fd = os.open(leaf, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=directory)
        stack.callback(os.close, fd)
        current = os.fstat(fd)
        if not os.path.samestat(before, current) or not stat.S_ISREG(current.st_mode):
            raise ValueError("file changed")
        data = os.read(fd, limit + 1)
        if len(data) > limit or len(data) != before.st_size:
            raise ValueError("incomplete file")
        return data


def _marker_valid(raw: bytes) -> bool:
    try:
        marker = json.loads(raw.decode("utf-8"), object_pairs_hook=_unique_object)
    except (ValueError, RecursionError):
        return False
    return marker == {name: _declaration(name) for name in NAMES}


def _compare(root: int, source: str, output: str) -> Comparison:
    try:
        expected = _read(root, source, FILE_LIMIT)
        submitted = _read(root, output, FILE_LIMIT)
        if _read(root, source, FILE_LIMIT) != expected or _read(root, output, FILE_LIMIT) != submitted:
            return Comparison(source, output, "incomplete", "inputs changed, retry on a stable snapshot")
    except (ValueError, OSError):
        return Comparison(source, output, "incomplete", "check both files, links, permissions and nonzero size")
    if expected != submitted:
        return Comparison(source, output, "drift", "review the template and reproduce the whole copy")
    return Comparison(source, output, "match", f"{len(expected)} identical bytes")


def compare_workflows(candidate: Path) -> list[Comparison]:
    """Return ordered evidence for the two pairs. Never select paths from submitted data."""
    pairs = [(_declaration(name)["source"], _declaration(name)["output"]) for name in NAMES]

    def incomplete(reason: str) -> list[Comparison]:
        return [Comparison(source, output, "incomplete", reason) for source, output in pairs]

    supported = os.name == "posix" and {os.open, os.stat}.issubset(os.supports_dir_fd)
    if not supported or not candidate.is_absolute():
        return incomplete("use an absolute snapshot path on a supported POSIX host")
    try:
        root = os.open(candidate, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            if os.path.samestat(os.fstat(root), Path(__file__).resolve().parents[1].stat()):
                return incomplete("use a separate trusted checkout for the helper")
            marker = _read(root, MARKER, MARKER_LIMIT)
            if not _marker_valid(marker):
                return incomplete(f"check both copy-v1 declarations in {MARKER}")
            results = [_compare(root, source, output) for source, output in pairs]
            if _read(root, MARKER, MARKER_LIMIT) != marker:
                return incomplete(f"{MARKER} changed, retry on a stable snapshot")
            return results
        finally:
            os.close(root)
    except (ValueError, OSError):
        return incomplete(f"check snapshot access and {MARKER}")


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("Usage: generated_artifacts.py ABSOLUTE_CANDIDATE_ROOT", file=sys.stderr)
        return 2
    for result in compare_workflows(Path(argv[0])):
        warning = result.status != "match"
        prefix = "WARNING " if warning else ""
        print(
            f"{prefix}{result.status}: {result.source} -> {result.output}: {result.detail}",
            file=sys.stderr if warning else sys.stdout,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

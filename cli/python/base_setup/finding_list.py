"""Validate doctor layer output, including before Base dependencies are available."""

from __future__ import annotations

import json
import sys
from typing import Any


def read_findings(raw: str) -> list[dict[str, Any]]:
    """Accept exactly one finding list. Keep any additional JSON fields."""
    items = json.loads(raw)
    if not isinstance(items, list):
        raise ValueError("Expected a list of findings")
    for item in items:
        if not isinstance(item, dict) or not all(
            isinstance(item.get(key), str) for key in ("id", "status", "name", "message", "fix")
        ):
            raise ValueError("Incomplete finding")
        if item["status"] not in ("ok", "warn", "error"):
            raise ValueError("Invalid finding status")
    return items


def main() -> None:
    """Produce two lines for Bash, without interpreting arbitrary output in shell."""
    try:
        items = read_findings(sys.stdin.buffer.read().decode("utf-8"))
        compact = json.dumps(items, separators=(",", ":"), allow_nan=False)
    except (ValueError, RecursionError):
        raise SystemExit("Invalid doctor finding list.") from None
    statuses = {item["status"] for item in items}
    print("error" if "error" in statuses else "warn" if "warn" in statuses else "ok")
    print(compact)


if __name__ == "__main__":
    main()

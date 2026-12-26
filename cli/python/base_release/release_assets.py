from __future__ import annotations

import hashlib
import re
import shutil
from dataclasses import dataclass
from pathlib import Path

from .release_model import ReleaseContext, ReleaseError

RESERVED_ASSET_NAMES = frozenset(("release-bom.json", "release-bom.sha256", "release-notes.md"))


@dataclass(frozen=True)
class ReleaseAssetInput:
    source: Path
    name: str


def validate_release_asset_inputs(ctx: ReleaseContext) -> tuple[ReleaseAssetInput, ...]:
    """Validate the entire name set before opening or staging any input."""
    seen: dict[str, Path] = {}
    pattern = re.compile(
        r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?-v"
        + re.escape(ctx.version) + r"\.[A-Za-z](?:[A-Za-z0-9.-]*[A-Za-z0-9])?"
    )
    for path in ctx.asset_paths:
        name = path.name
        if name in RESERVED_ASSET_NAMES:
            raise ReleaseError(f"Reserved release asset name {name!r}: {path}.")
        if not re.fullmatch(r"[A-Za-z0-9.-]+", name) or not pattern.fullmatch(name):
            raise ReleaseError(
                f"Invalid release asset name {name!r}: {path}. Expected "
                f"<prefix>-v{ctx.version}.<suffix> using ASCII letters, digits, hyphens and periods; "
                "prefix must have alphanumeric ends and suffix must start with a letter and end alphanumeric."
            )
        folded = name.lower()  # The grammar is ASCII-only.
        if folded in seen:
            raise ReleaseError(
                f"Conflicting release asset inputs {str(seen[folded])!r} and {str(path)!r}: "
                f"upload names {seen[folded].name!r} and {name!r} must be unique ignoring ASCII case."
            )
        seen[folded] = path
    inputs = []
    for path in ctx.asset_paths:
        try:
            source = (ctx.manifest_path.parent / path).resolve(strict=True)
            if not source.is_file():
                raise OSError("not a regular file")
            with source.open("rb") as stream:
                stream.read(1)
        except (OSError, RuntimeError) as exc:
            raise ReleaseError(f"Release asset {path} must resolve to a regular readable file: {exc}") from exc
        inputs.append(ReleaseAssetInput(source, path.name))
    return tuple(inputs)


def stage_canonical_assets(ctx: ReleaseContext, directory: Path) -> tuple[Path, ...]:
    inputs = validate_release_asset_inputs(ctx)
    assets = []
    for index, asset in enumerate(inputs):
        # Numeric private directories cannot alias on case-insensitive storage.
        private = directory / str(index)
        private.mkdir(mode=0o700)
        destination = private / asset.name
        with asset.source.open("rb") as source, destination.open("xb") as output:
            shutil.copyfileobj(source, output)
        destination.chmod(0o600)
        assets.append(destination)
    return tuple(assets)


def release_asset_summary(asset: Path) -> str:
    content = asset.read_bytes()
    return f"{asset.name}: size={len(content)} SHA-256={hashlib.sha256(content).hexdigest()}"

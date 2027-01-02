from __future__ import annotations

from pathlib import Path
from typing import Any

try:
    import yaml
except ImportError as exc:
    yaml = None
    _yaml_import_error = exc
else:
    _yaml_import_error = None

from .manifest_schema import CURRENT_MANIFEST_SCHEMA_VERSION, DEFAULT_MANIFEST_SCHEMA_VERSION
from .text import read_utf8_text


class ManifestError(ValueError):
    pass


MANIFEST_TOP_LEVEL_KEYS = {
    "schema_version",
    "governance",
    "project",
    "brewfile",
    "mise",
    "ide",
    "artifacts",
    "test",
    "health",
    "commands",
    "activate",
    "python",
    "github",
    "demo",
    "build",
    "release",
}


def _read_schema_version(path: Path, schema_version_data: Any) -> int:
    if isinstance(schema_version_data, bool) or not isinstance(schema_version_data, int):
        raise ManifestError(f"{path}: schema_version must be an integer when provided.")
    if schema_version_data < 1:
        raise ManifestError(f"{path}: schema_version must be greater than or equal to 1.")
    if schema_version_data > CURRENT_MANIFEST_SCHEMA_VERSION:
        raise ManifestError(
            f"{path}: schema_version {schema_version_data} is newer than supported schema version "
            f"{CURRENT_MANIFEST_SCHEMA_VERSION}. Upgrade Base to read this manifest."
        )
    return schema_version_data


def _check_governance_nodes(path: Path, root: Any, repeated_merges: set[Any]) -> None:
    """Inspect original pairs, including keys expanded by SafeLoader's merge handling."""
    pending = [root]
    seen = set()
    while pending:
        node = pending.pop()
        if node in seen:
            continue
        seen.add(node)
        if isinstance(node, yaml.MappingNode):
            if node in repeated_merges:
                raise ManifestError(f"{path}: duplicate YAML merge key in manifest with governance.")
            keys = set()
            for key, value in node.value:
                if key.value in keys:
                    raise ManifestError(f"{path}: duplicate key {key.value!r} in manifest with governance.")
                keys.add(key.value)
                if node is not root or key.value == "governance":
                    pending.append(value)
        elif isinstance(node, yaml.SequenceNode):
            pending.extend(node.value)
        elif node.tag == "tag:yaml.org,2002:bool" and node.value not in ("true", "false"):
            raise ManifestError(f"{path}: governance switches must use true or false.")


def _load_yaml(text: str) -> tuple[Any, Any, set[Any]]:
    repeated_merges = set()

    class Loader(yaml.SafeLoader):  # pylint: disable=too-many-ancestors
        def flatten_mapping(self, node):
            # PyYAML expands << in place. Preserve duplicate merge evidence
            # even when the two merged mappings supply disjoint keys.
            if sum(key.tag == "tag:yaml.org,2002:merge" for key, _ in node.value) > 1:
                repeated_merges.add(node)
            super().flatten_mapping(node)

    loader = Loader(text)
    try:
        root = loader.get_single_node()
        data = loader.construct_document(root) if root is not None else None
        return root, data, repeated_merges
    finally:
        loader.dispose()


def read_manifest_mapping(path: Path) -> dict[Any, Any]:
    if yaml is None:
        raise ManifestError(
            "PyYAML is required to read base_manifest.yaml. "
            "Run 'basectl setup' to install Base Python bootstrap dependencies."
        ) from _yaml_import_error

    try:
        root, data, repeated_merges = _load_yaml(read_utf8_text(path))
    except UnicodeError as exc:
        raise ManifestError(f"{path}: manifest must use UTF-8 encoding: {exc}") from exc
    except OSError as exc:
        raise ManifestError(f"{path}: unable to read manifest: {exc}") from exc
    except (yaml.YAMLError, KeyError, ValueError, OverflowError, RecursionError) as exc:
        raise ManifestError(f"{path}: invalid YAML: {exc}") from exc

    if data is None:
        data = {}
    if not isinstance(data, dict):
        raise ManifestError(f"{path}: manifest must be a YAML mapping.")

    # Legacy manifests may have an empty version field.
    if data.get("schema_version") is None:
        data.pop("schema_version", None)
    version = _read_schema_version(path, data.get("schema_version", DEFAULT_MANIFEST_SCHEMA_VERSION))
    validate_mapping_keys(data, path)
    if "governance" in data:
        if version < 2:
            raise ManifestError(f"{path}: governance requires schema_version: 2.")
        _check_governance_nodes(path, root, repeated_merges)

    unknown_top_level = sorted(set(data) - MANIFEST_TOP_LEVEL_KEYS)
    if unknown_top_level:
        raise ManifestError(f"{path}: unsupported top-level keys: {', '.join(unknown_top_level)}.")

    return data


def validate_mapping_keys(data: Any, path: Path) -> None:
    """Validate nested keys before schema readers sort or join them.

    YAML aliases can share or cycle through containers. Visit each container
    once so key validation neither recurses forever nor repeats shared work.
    """
    pending = [(data, "manifest")]
    visited: set[int] = set()
    while pending:
        value, location = pending.pop()
        if not isinstance(value, (dict, list)) or id(value) in visited:
            continue
        visited.add(id(value))
        if isinstance(value, dict):
            for key, child in value.items():
                if not isinstance(key, str):
                    raise ManifestError(
                        f"{path}: {location} mapping keys must be strings; got {type(key).__name__}."
                    )
                pending.append((child, f"{location}.{key}"))
        else:
            pending.extend((child, f"{location}[{index}]") for index, child in enumerate(value))

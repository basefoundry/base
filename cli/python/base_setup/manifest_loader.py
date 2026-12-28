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

from .manifest_schema import CURRENT_MANIFEST_SCHEMA_VERSION
from .manifest_schema import DEFAULT_MANIFEST_SCHEMA_VERSION
from .manifest_schema import GOVERNANCE_SCHEMA_VERSION
from .text import read_utf8_text


class ManifestError(ValueError):
    pass


MANIFEST_TOP_LEVEL_KEYS = {
    "schema_version",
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
    "governance",
}


def read_manifest_mapping(path: Path) -> dict[Any, Any]:
    if yaml is None:
        raise ManifestError(
            "PyYAML is required to read base_manifest.yaml. "
            "Run 'basectl setup' to install Base Python bootstrap dependencies."
        ) from _yaml_import_error

    try:
        text = read_utf8_text(path)
        data = yaml.safe_load(text)
    except UnicodeError as exc:
        raise ManifestError(f"{path}: manifest must use UTF-8 encoding: {exc}") from exc
    except OSError as exc:
        raise ManifestError(f"{path}: unable to read manifest: {exc}") from exc
    except yaml.YAMLError as exc:
        raise ManifestError(f"{path}: invalid YAML: {exc}") from exc

    if data is None:
        data = {}
    if not isinstance(data, dict):
        raise ManifestError(f"{path}: manifest must be a YAML mapping.")

    # A newer manifest can hold sections that this Base does not know. Name the
    # upgrade first, not the section.
    schema_version = read_schema_version(path, data)
    validate_mapping_keys(data, path)

    unknown_top_level = sorted(set(data) - MANIFEST_TOP_LEVEL_KEYS)
    if unknown_top_level:
        raise ManifestError(f"{path}: unsupported top-level keys: {', '.join(unknown_top_level)}.")
    if "governance" in data:
        if schema_version < GOVERNANCE_SCHEMA_VERSION:
            raise ManifestError(
                f"{path}: governance requires schema_version: {GOVERNANCE_SCHEMA_VERSION}."
            )
        _check_governance_source(text, path)

    return data


def read_schema_version(path: Path, data: dict[Any, Any]) -> int:
    value = data.get("schema_version")
    if value is None:
        return DEFAULT_MANIFEST_SCHEMA_VERSION
    if isinstance(value, bool) or not isinstance(value, int):
        raise ManifestError(f"{path}: schema_version must be an integer when provided.")
    if value < 1:
        raise ManifestError(f"{path}: schema_version must be greater than or equal to 1.")
    if value > CURRENT_MANIFEST_SCHEMA_VERSION:
        raise ManifestError(
            f"{path}: schema_version {value} is newer than supported schema version "
            f"{CURRENT_MANIFEST_SCHEMA_VERSION}. Upgrade Base to read this manifest."
        )
    return value


def _check_governance_source(text: str, path: Path) -> None:
    """Reject YAML that could silently turn a gate off once it is converted.

    PyYAML keeps the last repeated key, a merge key can hide a value in the same
    way, and "off" and "no" become false.
    """
    pending = [(yaml.compose(text, Loader=yaml.SafeLoader), "manifest")]
    seen: set[int] = set()
    while pending:
        node, location = pending.pop()
        if id(node) in seen:
            continue
        seen.add(id(node))
        names: set[str] = set()
        for key, value in node.value:
            if key.tag == "tag:yaml.org,2002:merge":
                raise ManifestError(f"{path}: {location} cannot use a YAML merge key with governance.")
            if key.value in names:
                raise ManifestError(f"{path}: {location} repeats the key '{key.value}'.")
            names.add(key.value)
            in_governance = location != "manifest" or key.value == "governance"
            if in_governance and isinstance(value, yaml.MappingNode):
                child = key.value if location == "manifest" else f"{location}.{key.value}"
                pending.append((value, child))
            elif in_governance and value.tag == "tag:yaml.org,2002:bool" and value.value not in ("true", "false"):
                raise ManifestError(f"{path}: {location}.{key.value} must be written as true or false.")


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

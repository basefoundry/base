"""Approval and dependency checks before executing a project test contract."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import base_cli

from base_cli_adapters.protocol import dumps_record
from base_projects.project_commands import command_record, test_command as resolve_test_command
from base_setup.errors import ArtifactError
from base_setup.manifest_model import BaseManifest
from base_setup.test_requirements import check_test_requirements
from base_setup.manifest_trust import (
    ManifestCommandTrustStore,
    ManifestCommandTrustIdentity,
    TrustStatus,
    compute_trust_identity,
    manifest_command_surfaces_from_manifest,
)
from base_setup.manifest_trust_guidance import print_blocked_command_text
from base_trust.revision import digest


def project_test_trust_status(
    manifest: BaseManifest,
    *,
    trust_store: ManifestCommandTrustStore | None = None,
) -> TrustStatus:
    """Return the trust status used by project and workspace test preflight."""
    identity = compute_trust_identity(manifest)
    return (trust_store or ManifestCommandTrustStore()).status(identity)


def project_test_preflight(ctx: base_cli.Context, manifest: BaseManifest) -> bool:
    trust_status = project_test_trust_status(manifest)
    if not trust_status.is_allowed:
        print_blocked_command_text(
            trust_status, manifest_command_surfaces_from_manifest(manifest), stream=sys.stderr,
        )
        return False
    # Requirements checks may start the project interpreter. Revalidate the
    # original route before that probe as well as before the test command.
    if "BASE_TEST_EXPECTED_PLAN" in os.environ:
        launcher = ctx.application_home / "bin/basectl" if ctx.application_home else None
        try:
            validate_launch(build_launch_plan(manifest, trust_status.identity),
                            os.environ["BASE_TEST_EXPECTED_PLAN"], launcher)
        except ArtifactError as exc:
            ctx.log.error("EXECUTION BLOCKED: %s", exc)
            return False
    check = check_test_requirements(manifest)
    if check is None or check.ok:
        return True
    ctx.log.error(check.message)
    if check.fix:
        ctx.log.error("Fix: %s", check.fix)
    return False


def build_launch_plan(
    manifest: BaseManifest,
    identity: ManifestCommandTrustIdentity,
    protocol: str | None = None,
) -> str:
    if not manifest.test:
        raise ArtifactError("test_missing")
    record = command_record(
        identity.project_name, identity.project_root, identity.manifest_path,
        resolve_test_command(manifest.test), manifest,
    )
    if protocol is not None and protocol != dumps_record("project-command", record).rstrip("\n"):
        raise ArtifactError("plan_changed")
    return json.dumps({
        "root": str(identity.project_root),
        "identity_sha256": identity.identity_key,
        "controller": identity.revision.fields.get("controller") if identity.revision else None,
        "plan_sha256": digest(record),
    }, sort_keys=True, separators=(",", ":"))


def validate_launch(plan: str, expected: str | None, launcher: Path | None) -> None:
    if expected is not None and expected != plan:
        raise ArtifactError("plan_changed")
    controller = json.loads(plan)["controller"]
    if controller and (launcher is None or str(launcher.resolve()) != controller["launcher"]):
        raise ArtifactError("controller_changed")

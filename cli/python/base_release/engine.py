from __future__ import annotations

import sys
import tempfile
from pathlib import Path

import base_cli
from base_cli_profile import base_cli_app
from base_cli.inspection import InspectionStatus
from base_cli.inspection import render_inspection_json
from base_setup.manifest import read_manifest
from base_setup.manifest_loader import ManifestError

from . import release_readiness
from .release_assets import release_asset_summary, stage_canonical_assets, validate_release_asset_inputs
from .release_model import ReleaseContext, ReleaseError, ReleaseFinding
from .release_parser import ReleaseArguments
from .release_parser import ReleaseUsageError
from .release_parser import parse_release_args
from .release_parser import print_usage
from .release_parser import selected_release_check_format
from .release_publish import (
    create_or_resume_draft_release,
    github_release_state,
    inspect_remote_annotated_tag,
    local_tag_ref_exists,
    release_publish_recovery_guidance,
    release_bom_commit,
)
from .release_publish import release_tag_push_recovery_guidance, require_interactive_publish_confirmation
from .release_publish import run_release_step, verify_github_release
from .release_publish import verify_local_annotated_tag, verify_remote_annotated_tag
from .release_publish import (
    publish_draft_release,
    stage_release_files,
    upload_and_verify_release_assets,
    verify_release_assets,
    require_immutable_release_setting,
    verify_canonical_release,
)
from .release_readiness import extract_changelog_section, gh_cli_finding, github_release_finding
from .release_readiness import require_release_provenance

app = base_cli_app(name="base_release")


def release_findings(ctx: ReleaseContext) -> tuple[ReleaseFinding, ...]:
    return release_readiness.release_findings(ctx, gh_cli_finding_func=gh_cli_finding)


def main(argv: list[str] | None = None) -> int:
    return base_cli.run_app(app, argv)


@app.command(
    context_settings={
        "allow_extra_args": True,
        "help_option_names": ["-h", "--help"],
        "ignore_unknown_options": True,
    }
)
@base_cli.argument("arguments", nargs=-1)
def run(ctx: base_cli.Context, arguments: tuple[str, ...]) -> int:
    selected_format = selected_release_check_format(arguments)
    try:
        args = parse_release_args(arguments)
        release_context = build_release_context(ctx, args)
        if args.command == "check":
            return release_check_command(release_context, output_format=args.output_format)
        if args.command == "plan":
            return release_plan_command(release_context)
        if args.command == "notes":
            return release_notes_command(release_context)
        if args.command == "publish":
            return release_publish_command(release_context, args)
        raise ReleaseUsageError(f"Unknown release command '{args.command}'.")
    except ReleaseUsageError as exc:
        if selected_format == "json":
            print(
                render_inspection_json(
                    command="release check",
                    status="error",
                    data={},
                    error={"type": "usage_error", "message": str(exc), "details": {}},
                ),
                end="",
            )
        else:
            print_usage(file=sys.stderr)
            print(f"ERROR: {exc}", file=sys.stderr)
        return base_cli.ExitCode.USAGE_ERROR
    except (ManifestError, ReleaseError) as exc:
        if selected_format == "json":
            guidance = getattr(exc, "guidance", "")
            details = {"guidance": guidance} if guidance else {}
            print(
                render_inspection_json(
                    command="release check",
                    status="error",
                    data={},
                    error={"type": "execution_error", "message": str(exc), "details": details},
                ),
                end="",
            )
        else:
            print_error(exc)
        return base_cli.ExitCode.FAILURE


def print_error(exc: ManifestError | ReleaseError) -> None:
    print(f"ERROR: {exc}", file=sys.stderr)
    guidance = getattr(exc, "guidance", "")
    if guidance:
        print("", file=sys.stderr)
        print("Recovery guidance:", file=sys.stderr)
        print(guidance, file=sys.stderr)


def build_release_context(ctx: base_cli.Context, args: ReleaseArguments) -> ReleaseContext:
    manifest_path = args.manifest_path or ctx.manifest_path
    if manifest_path is None:
        raise ReleaseError("No base_manifest.yaml was found. Pass --manifest <path>.")
    manifest_path = manifest_path.resolve()
    ctx.bind_project(None, manifest_path.parent, manifest_path)
    manifest = read_manifest(manifest_path)
    if manifest.release is None:
        raise ReleaseError(f"{manifest_path}: manifest does not declare release metadata.")

    project_root = manifest_path.parent
    ctx.bind_project(manifest.project_name, project_root, manifest_path)
    release = manifest.release
    release_context = ReleaseContext(
        manifest_path=manifest_path,
        manifest=manifest,
        release=release,
        version=args.version,
        tag_name=f"{release.tag_prefix}{args.version}",
        version_file=project_root / release.version_file,
        changelog=project_root / release.changelog,
        bom_path=(manifest_path.parent / args.bom_path).resolve() if args.bom_path else None,
        asset_paths=tuple(manifest_path.parent / path for path in args.asset_paths),
    )

    validate_release_asset_inputs(release_context)
    return release_context


def release_check_command(ctx: ReleaseContext, *, output_format: str = "text") -> int:
    validate_release_asset_inputs(ctx)
    findings = release_findings(ctx)
    inspection_status = release_inspection_status(findings)
    payload = {
        "schema_version": 1,
        "command": "release check",
        "status": inspection_status,
        "data": {
            "project": ctx.manifest.project_name,
            "version": ctx.version,
            "tag_name": ctx.tag_name,
            "manifest_path": str(ctx.manifest_path),
            "findings": [
                {"status": finding.status, "name": finding.name, "message": finding.message}
                for finding in findings
            ],
        },
        "error": None,
    }
    if output_format == "json":
        print(render_inspection_json(command="release check", status=inspection_status, data=payload["data"]), end="")
        if inspection_status == "error":
            return base_cli.ExitCode.FAILURE
        return base_cli.ExitCode.SUCCESS
    if output_format == "yaml":
        base_cli.render_document(payload, requested_format="yaml")
        return base_cli.ExitCode.FAILURE if inspection_status == "error" else base_cli.ExitCode.SUCCESS
    if output_format in {"csv", "tsv"} or not base_cli.is_terminal():
        base_cli.render_records(
            payload["data"]["findings"],
            requested_format=output_format,
            columns=(("STATUS", "status"), ("NAME", "name"), ("MESSAGE", "message")),
        )
        return base_cli.ExitCode.FAILURE if inspection_status == "error" else base_cli.ExitCode.SUCCESS
    print(f"\nRelease check for {ctx.manifest.project_name} v{ctx.version}\n")
    for finding in findings:
        print(f"{finding.status:<5}  {finding.name:<14}  {finding.message}")
    if any(finding.status == "error" for finding in findings):
        return base_cli.ExitCode.FAILURE
    return base_cli.ExitCode.SUCCESS


def release_inspection_status(findings: tuple[ReleaseFinding, ...]) -> InspectionStatus:
    if any(finding.status == "error" for finding in findings):
        return "error"
    if any(finding.status == "warn" for finding in findings):
        return "warn"
    return "ok"


def release_plan_command(ctx: ReleaseContext) -> int:
    title = render_release_title(ctx)
    print(f"Release plan for {ctx.manifest.project_name} v{ctx.version}")
    print("")
    print(f"Version file: {ctx.release.version_file}")
    print(f"Changelog: {ctx.release.changelog}")
    print(f"Tag: {ctx.tag_name}")
    print(f"GitHub repository: {ctx.release.github.repository}")
    print(f"GitHub release title: {title}")
    print("")
    if ctx.asset_paths:
        try:
            with tempfile.TemporaryDirectory(prefix="base-release-plan-") as directory:
                for asset in stage_canonical_assets(ctx, Path(directory)):
                    print(f"Canonical asset: {release_asset_summary(asset)}")
        except OSError as exc:
            raise ReleaseError(f"Unable to inspect canonical assets: {exc}") from exc
    print_homebrew_handoff(ctx, after_publish=False)
    return base_cli.ExitCode.SUCCESS


def release_notes_command(ctx: ReleaseContext) -> int:
    print(extract_changelog_section(ctx.changelog, ctx.version))
    return base_cli.ExitCode.SUCCESS


# The optional enforcement flag applies only to explicit-asset callers.
# pylint: disable=too-many-arguments
def publish_and_verify_github_release(
    ctx: ReleaseContext,
    title: str,
    notes_path: Path,
    expected_sha: str,
    bom_assets: tuple[Path, ...] | None,
    *, immutable_required: bool = False,
) -> None:
    """Create/resume a draft, verify assets, then make the release immutable."""
    release_id = create_or_resume_draft_release(ctx, title, notes_path, expected_sha)
    verify_github_release(ctx, expected_sha, release_id=release_id)
    if bom_assets is not None:
        upload_and_verify_release_assets(ctx, release_id, tuple(bom_assets))
    if ctx.asset_paths:
        def verify_draft() -> None:
            verify_canonical_release(ctx, release_id, expected_sha, title, notes_path, tuple(bom_assets or ()))

        verify_draft()
        publish_draft_release(ctx, release_id, before_publish=verify_draft)
        verify_canonical_release(
            ctx, release_id, expected_sha, title, notes_path, tuple(bom_assets or ()),
            published=True, immutable_required=immutable_required,
        )
        return
    publish_draft_release(ctx, release_id)
    verify_github_release(
        ctx,
        expected_sha,
        release_id=release_id,
        expected_assets=("release-bom.json", "release-bom.sha256") if bom_assets else (),
    )
    if bom_assets is not None:
        verify_release_assets(ctx, release_id, tuple(bom_assets))
        print("Release BOM assets uploaded and verified: release-bom.json, release-bom.sha256")


def release_publish_command(ctx: ReleaseContext, args: ReleaseArguments) -> int:
    validate_release_asset_inputs(ctx)
    title = render_release_title(ctx)
    findings = tuple(release_findings(ctx))
    blockers = tuple(finding for finding in findings if finding.status != "ok")
    recovery_commit = None
    if not blockers:
        findings = findings + (github_release_finding(ctx),)
        blockers = tuple(finding for finding in findings if finding.status != "ok")
    else:
        recovery_commit = release_publication_recovery_commit(ctx, blockers)
    if recovery_commit is not None:
        print(
            f"Resuming tagged release publication for {ctx.manifest.project_name} v{ctx.version} "
            f"from reviewed commit {recovery_commit}.",
            file=sys.stderr,
        )
        blockers = ()
    if blockers:
        print(f"\nRelease publish blocked by readiness findings for {ctx.manifest.project_name} v{ctx.version}\n")
        print_findings(blockers)
        if ctx.asset_paths:
            print(release_publish_recovery_guidance(ctx, title), file=sys.stderr)
        return base_cli.ExitCode.FAILURE

    immutable_required = False
    if ctx.asset_paths:
        state, _ = github_release_state(ctx)
        if state not in {"absent", "draft"}:
            raise ReleaseError(
                f"Explicit-asset publication requires an absent release or mutable draft, found {state}.",
                guidance=release_publish_recovery_guidance(ctx, title),
            )
        immutable_required = require_immutable_release_setting(ctx)
    notes = extract_changelog_section(ctx.changelog, ctx.version)

    if args.dry_run:
        print_release_publish_preview(
            ctx, title, recovery_commit or require_release_provenance(ctx),
            recovering=recovery_commit is not None, immutable_required=immutable_required,
        )
        return base_cli.ExitCode.SUCCESS

    if not args.yes:
        require_interactive_publish_confirmation(ctx, title)

    expected_sha = recovery_commit or require_release_provenance(ctx)
    with stage_release_files(ctx, notes, expected_sha) as (notes_path, bom_assets):
        if ctx.asset_paths:
            publish_release_from_staged_files(
                ctx, title, notes_path, expected_sha, bom_assets, immutable_required=immutable_required,
            )
        else:
            publish_release_from_staged_files(ctx, title, notes_path, expected_sha, bom_assets)

    print(f"GitHub Release published: {github_release_url(ctx.release.github.repository, ctx.tag_name)}")
    print(f"Tag URL: {github_tag_url(ctx.release.github.repository, ctx.tag_name)}")
    print(f"Release commit verified: {expected_sha}")
    print("")
    print_homebrew_handoff(ctx, after_publish=True)
    return base_cli.ExitCode.SUCCESS


def print_release_publish_preview(
    ctx: ReleaseContext, title: str, expected_sha: str, *, recovering: bool, immutable_required: bool,
) -> None:
    if ctx.asset_paths:
        notes = extract_changelog_section(ctx.changelog, ctx.version)
        with stage_release_files(ctx, notes, expected_sha) as (_, assets):
            print(f"DRY RUN: release publish for {ctx.manifest.project_name} v{ctx.version}")
            print(f"Verified reviewed release commit: {expected_sha}")
            print(f"Immutable releases enabled: {immutable_required}")
            for asset in assets or ():
                print(f"Canonical asset: {release_asset_summary(asset)}")
            print("Would create/reuse annotated tags; create/resume mutable draft; upload missing assets; "
                  "download and verify exact set/state/bytes/metadata; repeat verification immediately "
                  "before publishing; publish; verify published set/state/bytes/metadata/immutability.")
        return
    print(f"DRY RUN: release publish for {ctx.manifest.project_name} v{ctx.version}")
    print("")
    print(f"Verified reviewed release commit: {expected_sha}")
    if not recovering:
        print(f"Would create annotated tag: {ctx.tag_name}")
        print(f"Would push tag to origin: {ctx.tag_name}")
    else:
        print(f"Would reuse verified annotated tag: {ctx.tag_name}")
    print(f"Would create GitHub Release: {title}")
    if ctx.release.bom is not None and ctx.release.bom.required:
        print("Release BOM requirement: required by manifest")
    if ctx.bom_path is not None:
        print("Would upload release assets: release-bom.json, release-bom.sha256")
    print(f"Tag URL: {github_tag_url(ctx.release.github.repository, ctx.tag_name)}")
    print(f"GitHub Release URL: {github_release_url(ctx.release.github.repository, ctx.tag_name)}")
    print("")
    print_homebrew_handoff(ctx, after_publish=True)


def release_publication_recovery_commit(
    ctx: ReleaseContext, blockers: tuple[ReleaseFinding, ...],
) -> str | None:
    """Use normal provenance for no-BOM assets, or the existing verified BOM anchor."""
    no_bom_assets = bool(ctx.asset_paths) and ctx.bom_path is None
    allowed = {"local_tag", "remote_tag"} if no_bom_assets else {"bom", "release_commit", "local_tag", "remote_tag"}
    if not blockers or {finding.name for finding in blockers} - allowed:
        return None
    state, _ = github_release_state(ctx)
    if state not in {"absent", "draft"}:
        return None
    try:
        expected_sha = require_release_provenance(ctx) if no_bom_assets else release_bom_commit(ctx)
        verify_local_annotated_tag(ctx.manifest_path.parent, ctx.tag_name, expected_sha)
        verify_remote_annotated_tag(ctx.manifest_path.parent, ctx.tag_name, expected_sha)
    except ReleaseError:
        return None
    return expected_sha


# pylint: disable=too-many-arguments
def publish_release_from_staged_files(
    ctx: ReleaseContext, title: str, notes_path: Path, expected_sha: str,
    bom_assets: tuple[Path, ...] | None,
    *, immutable_required: bool = False,
) -> None:
    project_root = ctx.manifest_path.parent
    if not local_tag_ref_exists(project_root, ctx.tag_name):
        run_release_step(
            ["git", "tag", "-a", ctx.tag_name, expected_sha, "-m", f"Release {ctx.tag_name}"],
            cwd=project_root,
        )
    verify_local_annotated_tag(project_root, ctx.tag_name, expected_sha)
    remote_tag_state = inspect_remote_annotated_tag(project_root, ctx.tag_name, expected_sha)
    if remote_tag_state == "absent":
        try:
            run_release_step(["git", "push", "origin", ctx.tag_name], cwd=project_root)
        except ReleaseError as exc:
            remote_tag_state = inspect_remote_annotated_tag(project_root, ctx.tag_name, expected_sha)
            raise ReleaseError(
                str(exc),
                guidance=release_tag_push_recovery_guidance(ctx, title, remote_tag_state),
            ) from exc

    try:
        verify_remote_annotated_tag(project_root, ctx.tag_name, expected_sha)
        if ctx.asset_paths:
            publish_and_verify_github_release(
                ctx, title, notes_path, expected_sha, bom_assets, immutable_required=immutable_required,
            )
        else:
            publish_and_verify_github_release(ctx, title, notes_path, expected_sha, bom_assets)
    except ReleaseError as exc:
        raise ReleaseError(
            str(exc),
            guidance=release_publish_recovery_guidance(ctx, title),
        ) from exc


def print_findings(findings: tuple[ReleaseFinding, ...]) -> None:
    for finding in findings:
        print(f"{finding.status:<5}  {finding.name:<14}  {finding.message}")


def render_release_title(ctx: ReleaseContext) -> str:
    return ctx.release.github.release_title.format(
        repository=ctx.release.github.repository,
        version=ctx.version,
        tag=ctx.tag_name,
    )


def github_tag_archive_url(repository: str, tag_name: str) -> str:
    return f"https://github.com/{repository}/archive/refs/tags/{tag_name}.tar.gz"


def github_release_url(repository: str, tag_name: str) -> str:
    return f"https://github.com/{repository}/releases/tag/{tag_name}"


def github_tag_url(repository: str, tag_name: str) -> str:
    return f"https://github.com/{repository}/tree/{tag_name}"


def print_homebrew_handoff(ctx: ReleaseContext, *, after_publish: bool) -> None:
    for line in homebrew_handoff_lines(ctx, after_publish=after_publish):
        print(line)


def homebrew_handoff_lines(ctx: ReleaseContext, *, after_publish: bool) -> tuple[str, ...]:
    homebrew = ctx.release.homebrew
    if homebrew is None or not homebrew.required:
        return ("Homebrew handoff: not declared",)

    archive_url = github_tag_archive_url(ctx.release.github.repository, ctx.tag_name)
    header = "Homebrew handoff required after GitHub release:" if after_publish else "Homebrew handoff required:"
    lines = [
        header,
        f"  Tap repository: {homebrew.tap_repository}",
        f"  Formula path: {homebrew.formula_path}",
        f"  Package: {homebrew.package}",
        f"  Archive URL: {archive_url}",
        f"  SHA256 command: curl -fsSL {archive_url} | shasum -a 256",
        "  Validation commands:",
        f"    brew install --build-from-source {homebrew.formula_path}",
        f"    brew test {homebrew.package}",
        f"    brew audit --new --formula {homebrew.formula_path}",
        "  Upgrade smoke:",
        "    brew update",
        f"    brew upgrade {homebrew.package}",
    ]
    if requires_homebrew_upgrade_rehearsal(ctx.version):
        lines.append("  1.0 reminder: validate the Homebrew upgrade path before publishing.")
    return tuple(lines)


def requires_homebrew_upgrade_rehearsal(version: str) -> bool:
    return version == "1.0.0" or version.startswith("1.0.0-rc")

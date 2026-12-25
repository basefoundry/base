from __future__ import annotations

# The boundary harness keeps all publisher/provenance/staging helpers real.
# pylint: disable=too-many-lines,too-many-arguments,too-many-branches,too-many-return-statements

import hashlib
import json
import os
import shlex
import subprocess
import tempfile
from dataclasses import replace
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import pytest

from base_release import release_publish
from base_release.release_model import ReleaseContext, ReleaseError
from base_release.release_parser import ReleaseUsageError, parse_release_args
from base_release.tests._bom_fixtures import valid_bom_bytes
from base_release.tests.test_engine import run_engine
from base_setup.manifest import read_manifest

SHA = 'a' * 40
TAG_OBJECT = 'b' * 40
COMMANDS = ('check', 'plan', 'publish')
SUFFIXES = ('tar.gz', 'spdx.json', 'provenance.json', 'SHA256SUMS')


class PublisherBoundary:
    """Disposable Git/GitHub process state; no real git/gh command escapes."""

    def __init__(self, root: Path):
        self.root = root
        root.mkdir(parents=True)
        self.manifest = root / 'base_manifest.yaml'
        self.manifest.write_text(
            'project:\n  name: demo\nrelease:\n  version_file: VERSION\n'
            '  changelog: CHANGELOG.md\n  tag_prefix: v\n  github:\n'
            '    repository: example/disposable\n    release_title: "Demo v{version}"\n'
        )
        (root / 'VERSION').write_text('1.2.3\n')
        (root / 'CHANGELOG.md').write_text('## [1.2.3]\n\n- Reviewed release.\n')
        self.local_tag = None
        self.remote_tag = None
        self.local_type = 'tag'
        self.remote_annotated = True
        self.remote_unavailable = False
        self.head = SHA
        self.remote_head = SHA
        self.branch = 'main'
        self.origin = 'https://github.com/example/disposable.git'
        self.dirty = ''
        self.release = None
        self.assets = {}
        self.setting = {'enabled': True}
        self.setting_failure = False
        self.release_failure = False
        self.upload_failure = False
        self.download_failure = False
        self.byte_conflict = False
        self.lost_upload = False
        self.lost_create = False
        self.lost_publish = False
        self.push_failure = False
        self.post_immutable = True
        self.post_fault = None
        self.before_mutation = None
        self.before_patch = None
        self.mutations = []
        self.trace = []
        self.staged_paths = []
        self.head_reads = 0
        self.on_head = None

    def context(self, paths=(), bom=None):
        manifest = read_manifest(self.manifest)
        return ReleaseContext(
            self.manifest, manifest, manifest.release, '1.2.3', 'v1.2.3',
            self.root / 'VERSION', self.root / 'CHANGELOG.md', bom, tuple(paths),
        )

    def draft(self):
        self.release = {
            'id': 42, 'tag_name': 'v1.2.3', 'name': 'Demo v1.2.3', 'body': '- Reviewed release.\n',
            'draft': True, 'prerelease': False, 'target_commitish': SHA, 'immutable': False,
        }

    def input(self, suffix='tar.gz', content=b'archive\x00bytes', directory='first attempt'):
        path = self.root.parent / directory / f'lib-v1.2.3.{suffix}'
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(content)
        return path

    def add_asset(self, name, content, state='uploaded'):
        self.assets[name] = {'id': len(self.assets) + 100, 'name': name, 'state': state, 'content': content}

    def install(self, monkeypatch):
        real_run = subprocess.run

        def run(command, **kwargs):
            if command[0] not in {'git', 'gh'}:
                return real_run(command, check=kwargs.pop("check", False), **kwargs)
            try:
                output = self.capture(command)
                return subprocess.CompletedProcess(command, 0, output, '')
            except ReleaseError as exc:
                return subprocess.CompletedProcess(command, 1, '', str(exc))

        monkeypatch.setattr(subprocess, 'run', run)
        monkeypatch.setattr(release_publish, 'capture_release_step', self.capture)
        monkeypatch.setattr(release_publish, 'download_github_step', self.download)

    def capture(self, command, **_):
        self.trace.append({'command': list(command), 'exit': 0})
        try:
            return self.dispatch(command)
        except ReleaseError:
            self.trace[-1]['exit'] = 1
            raise

    def mutate(self, command):
        if self.before_mutation:
            action, self.before_mutation = self.before_mutation, None
            action()
        self.mutations.append(list(command))

    # One dispatch table describes the external Git/GitHub boundary.
    # pylint: disable=too-many-statements
    def dispatch(self, command):
        if command[:2] == ['git', 'status']:
            return self.dirty
        if command[:2] == ['git', 'remote']:
            return self.origin
        if command[:3] == ['git', 'ls-remote', '--symref']:
            return f'ref: refs/heads/main\tHEAD\n{self.remote_head}\tHEAD'
        if command[:2] == ['git', 'branch']:
            return self.branch
        if command[:2] == ['git', 'rev-parse']:
            if command[-1] == 'HEAD':
                self.head_reads += 1
                if self.on_head:
                    self.on_head(self.head_reads)
                return self.head
            if not self.local_tag:
                raise ReleaseError('tag absent')
            return self.local_tag if command[-1].endswith('^{}') else TAG_OBJECT
        if command[:2] == ['git', 'cat-file']:
            return self.local_type
        if command[:3] == ['git', 'ls-remote', '--tags']:
            if self.remote_unavailable:
                raise ReleaseError('remote unavailable')
            if not self.remote_tag:
                return ''
            output = f'{TAG_OBJECT}\trefs/tags/v1.2.3'
            if len(command) > 5 and self.remote_annotated:
                output += f'\n{self.remote_tag}\trefs/tags/v1.2.3^{{}}'
            return output
        if command[:2] == ['git', 'tag']:
            self.mutate(command)
            self.local_tag = command[4]
            return ''
        if command[:2] == ['git', 'push']:
            self.mutate(command)
            self.remote_tag = self.local_tag
            if self.push_failure:
                raise ReleaseError('push response lost')
            return ''
        if command[:2] == ['gh', 'auth']:
            return 'authenticated'
        if command[:2] != ['gh', 'api']:
            raise AssertionError(f'Unexpected external command: {command}')
        endpoint = command[2]
        method = command[command.index('--method') + 1] if '--method' in command else 'GET'
        if endpoint.endswith('/immutable-releases'):
            if self.setting_failure:
                raise ReleaseError('HTTP 403: Resource not accessible by integration')
            return json.dumps(self.setting)
        if '/git/ref/tags/' in endpoint:
            return f'tag\t{TAG_OBJECT}'
        if '/git/tags/' in endpoint:
            return f'commit\t{self.remote_tag}'
        if endpoint.endswith('/releases') and method == 'GET':
            if self.release_failure:
                raise ReleaseError('HTTP 404 unavailable release state')
            return json.dumps([[self.release] if self.release else []])
        if endpoint.startswith('https://uploads.github.com/'):
            self.mutate(command)
            if self.upload_failure:
                raise ReleaseError('upload failed')
            source = Path(command[command.index('--input') + 1])
            self.staged_paths.append(source)
            name = parse_qs(urlparse(endpoint).query)['name'][0]
            assert name == source.name
            assert name not in self.assets  # Never overwrite.
            self.add_asset(name, source.read_bytes())
            if self.lost_upload:
                raise ReleaseError('upload response lost')
            return '{}'
        if endpoint.endswith('/assets'):
            return json.dumps([[{k: v for k, v in asset.items() if k != 'content'}
                                for asset in self.assets.values()]])
        if endpoint.endswith('/releases') and method == 'POST':
            self.mutate(command)
            self.draft()
            fields = dict(value.split('=', 1) for value in command if '=' in value)
            self.release.update({key: fields[key] for key in ('tag_name', 'name', 'body', 'target_commitish')})
            if self.lost_create:
                raise ReleaseError('draft response lost')
            return '42'
        if endpoint.endswith('/releases/42'):
            if method == 'PATCH':
                self.mutate(command)
                if 'draft=false' in command:
                    self.release['draft'] = False
                    self.release['immutable'] = self.post_immutable
                    if self.post_fault:
                        self.post_fault()
                    if self.lost_publish:
                        raise ReleaseError('publication response lost')
                else:
                    fields = dict(value.split('=', 1) for value in command if '=' in value)
                    self.release.update({key: fields[key] for key in ('name', 'body', 'target_commitish')})
                return json.dumps(self.release)
            if self.before_patch and self.assets:
                action, self.before_patch = self.before_patch, None
                action()
            return json.dumps(self.release)
        raise AssertionError(f'Unexpected external command: {command}')

    def download(self, command, destination, **_):
        self.trace.append({'command': list(command), 'exit': 0})
        if self.download_failure:
            self.trace[-1]['exit'] = 1
            raise ReleaseError('download unavailable')
        asset_id = int(command[2].rsplit('/', 1)[-1])
        asset = next(asset for asset in self.assets.values() if asset['id'] == asset_id)
        Path(destination).write_bytes(b'conflicting bytes' if self.byte_conflict else asset['content'])

    def invoke(self, paths=(), *, command='publish', bom=None, dry_run=False, version='1.2.3'):
        args = [command, '--version', version, '--manifest', str(self.manifest)]
        for path in paths:
            args.extend(('--asset', str(path)))
        if bom:
            args.extend(('--bom', str(bom)))
        if command == 'publish':
            args.append('--dry-run' if dry_run else '--yes')
        return run_engine(args, self.root)

    def publication_commands(self):
        return [entry for entry in self.mutations if 'draft=false' in entry]


@pytest.fixture(name="boundary")
def boundary_fixture(tmp_path, monkeypatch):
    harness = PublisherBoundary(tmp_path / 'checkout')
    harness.install(monkeypatch)
    return harness


@pytest.mark.parametrize('command', COMMANDS)
@pytest.mark.parametrize('prefix,version', [('base-bash-libs', '2.2.2'), ('beacon', '0.1.2')])
@pytest.mark.parametrize('suffix', SUFFIXES)
def test_real_canonical_names(boundary, command, prefix, version, suffix):
    (boundary.root / 'VERSION').write_text(version + '\n')
    (boundary.root / 'CHANGELOG.md').write_text(f'## [{version}]\n\n- Reviewed release.\n')
    path = boundary.root.parent / f'{prefix}-v{version}.{suffix}'
    path.write_bytes(b'canonical input')
    # Check/plan run all parsing and input checks; dry-run publish also stages.
    code, _, error = boundary.invoke((path,), command=command, version=version, dry_run=True)
    assert code == 0, error
    assert not boundary.mutations


BAD_NAMES = (
    'lib-v9.0.0.tar.gz', 'lib.tar.gz', '-v1.2.3.tar.gz', 'lib-v1.2.3.',
    'lib-v1.2.3.tar_gz', 'lib-v1.2.3.tar gz', 'lib-v1.2.3.tar\\gz',
    'lib-v1.2.3.tár.gz', '.lib-v1.2.3.tar.gz', 'lib-v1.2.3.tar.gz.',
    '-lib-v1.2.3.tar.gz', 'lib-v1.2.3.tar.gz-', 'lib--v1.2.3.tar.gz',
    'lib.-v1.2.3.tar.gz', 'lib-v1.2.3..gz', 'lib-v1.2.3.-gz', 'lib-v1.2.3.1.tar.gz',
)


@pytest.mark.parametrize('command', COMMANDS)
@pytest.mark.parametrize('name', BAD_NAMES)
def test_bad_names_fail_before_mutation(boundary, command, name):
    path = boundary.root.parent / name
    path.write_bytes(b'input')
    code, _, error = boundary.invoke((path,), command=command)
    assert code == 1
    assert 'Invalid release asset name' in error
    assert not boundary.mutations


@pytest.mark.parametrize('command', COMMANDS)
def test_numeric_prerelease_continuation(boundary, command):
    path = boundary.root.parent / 'lib-v1.0.0-rc.1.tar.gz'
    path.write_bytes(b'input')
    code, _, error = boundary.invoke((path,), command=command, version='1.0.0-rc')
    assert code == 1 and 'Invalid release asset name' in error
    assert not boundary.mutations


@pytest.mark.parametrize('command,bom', [('check', False), ('plan', False), ('publish', False),
                                        ('check', True), ('publish', True)])
@pytest.mark.parametrize('name', ['release-bom.json', 'release-bom.sha256', 'release-notes.md'])
def test_reserved_names_precede_version_and_bom_checks(boundary, command, bom, name):
    code, _, error = boundary.invoke((name,), command=command, bom='missing-bom' if bom else None)
    assert code == 1 and 'Reserved release asset name' in error
    assert 'Invalid release asset name' not in error
    assert not boundary.mutations


@pytest.mark.parametrize('command', COMMANDS)
@pytest.mark.parametrize('case_only', [False, True])
def test_duplicate_inputs_rejected_before_staging(boundary, command, case_only):
    first = boundary.input()
    second = boundary.root.parent / 'second'
    second.mkdir()
    second = second / (first.name.upper().replace('-V', '-v') if case_only else first.name)
    second.write_bytes(b'distinct')
    code, _, error = boundary.invoke((first, second), command=command)
    assert code == 1 and 'Conflicting release asset inputs' in error
    assert str(first) in error and str(second) in error
    assert not boundary.mutations


@pytest.mark.parametrize('command', COMMANDS)
@pytest.mark.parametrize('kind', ['missing', 'broken', 'directory', 'fifo', 'unreadable'])
def test_invalid_paths(boundary, command, kind):
    path = boundary.root.parent / 'lib-v1.2.3.tar.gz'
    if kind == 'broken':
        path.symlink_to('missing-target')
    elif kind == 'directory':
        path.mkdir()
    elif kind == 'fifo':
        os.mkfifo(path)
    elif kind == 'unreadable':
        path.write_bytes(b'private')
        path.chmod(0)
    try:
        code, _, error = boundary.invoke((path,), command=command)
        assert code == 1 and 'regular readable file' in error
        assert not boundary.mutations
    finally:
        if kind == 'unreadable':
            path.chmod(0o600)


@pytest.mark.parametrize('command', COMMANDS)
@pytest.mark.parametrize('kind', ['absolute', 'manifest-relative', 'parent', 'symlink'])
def test_supported_paths(boundary, command, kind):
    path = boundary.input()
    if kind == 'manifest-relative':
        inside = boundary.root / path.name
        inside.write_bytes(path.read_bytes())
        path = Path(inside.name)
    elif kind == 'parent':
        path = Path('..') / path.parent.name / path.name
    elif kind == 'symlink':
        link = boundary.root.parent / path.name
        link.symlink_to(path)
        path = link
    code, _, error = boundary.invoke((path,), command=command, dry_run=True)
    assert code == 0, error
    assert not boundary.mutations


def test_parser_repeatability_and_command_limits():
    args = parse_release_args(('plan', '--version', '1.2.3', '--asset', 'a', '--asset', 'b'))
    assert args.asset_paths == (Path('a'), Path('b'))
    for command, option in [('notes', '--asset'), ('plan', '--bom')]:
        with pytest.raises(ReleaseUsageError, match='only supported'):
            parse_release_args((command, '--version', '1.2.3', option, 'input'))
    with pytest.raises(ReleaseUsageError, match='requires an argument'):
        parse_release_args(('publish', '--version', '1.2.3', '--asset'))


def test_snapshot_ordering_and_private_per_input_paths(boundary):
    paths = [boundary.input(suffix, f'content-{suffix}'.encode()) for suffix in SUFFIXES]
    originals = {path.name: path.read_bytes() for path in paths}
    boundary.before_mutation = lambda: [path.write_bytes(b'rebuilt after staging') for path in paths]
    code, _, error = boundary.invoke(paths)
    assert code == 0, error
    assert {name: asset['content'] for name, asset in boundary.assets.items()} == originals
    assert len({str(path.parent).lower() for path in boundary.staged_paths}) == len(paths)
    assert all(path.parent.name.isdigit() for path in boundary.staged_paths)
    publish_index = next(i for i, entry in enumerate(boundary.trace) if 'draft=false' in entry['command'])
    for asset in boundary.assets.values():
        download = f'repos/example/disposable/releases/assets/{asset["id"]}'
        assert any(download in entry['command'] for entry in boundary.trace[:publish_index])
        assert any(download in entry['command'] for entry in boundary.trace[publish_index + 1:])
    assert boundary.release['immutable'] is True


def test_dry_run_reports_exact_snapshot(boundary):
    paths = [boundary.input(), boundary.input('spdx.json', b'sbom')]
    code, output, error = boundary.invoke(paths, dry_run=True)
    assert code == 0, error
    for path in paths:
        assert path.name in output
        assert f'size={path.stat().st_size}' in output
        assert hashlib.sha256(path.read_bytes()).hexdigest() in output
    assert 'upload missing assets' in output and 'before publishing' in output
    assert not boundary.mutations


@pytest.mark.parametrize('setting', [{'enabled': True}, {'enabled': False}, {}, {'enabled': None},
                                     {'enabled': 'true'}, {'enabled': 1}, [], None])
@pytest.mark.parametrize('dry_run', [False, True])
def test_immutable_setting_fails_closed(boundary, setting, dry_run):
    boundary.setting = setting
    code, _, error = boundary.invoke((boundary.input(),), dry_run=dry_run)
    valid = isinstance(setting, dict) and isinstance(setting.get('enabled'), bool)
    assert code == (0 if valid else 1), error
    if not valid or dry_run:
        assert not boundary.mutations


@pytest.mark.parametrize('dry_run', [False, True])
def test_permission_failure_names_administration_read(boundary, dry_run):
    boundary.setting_failure = True
    code, _, error = boundary.invoke((boundary.input(),), dry_run=dry_run)
    assert code == 1 and 'Administration (read)' in error
    assert not boundary.mutations


@pytest.mark.parametrize('fault', ['upload', 'download', 'bytes', 'extra', 'starter', 'metadata', 'staging'])
def test_prepublication_faults_never_publish(boundary, fault):
    path = boundary.input()
    if fault == 'upload':
        boundary.upload_failure = True
    elif fault == 'download':
        boundary.download_failure = True
    elif fault == 'bytes':
        boundary.byte_conflict = True
    elif fault in {'extra', 'starter'}:
        boundary.draft()
        boundary.add_asset('stray-v1.2.3.tar.gz' if fault == 'extra' else path.name, b'stray',
                           'starter' if fault == 'starter' else 'uploaded')
    elif fault == 'metadata':
        boundary.before_patch = lambda: boundary.release.update(prerelease=True)
    elif fault == 'staging':
        # The final real provenance read precedes staging. Remove the second
        # input there, so the complete snapshot cannot be staged.
        second = boundary.input('spdx.json', b'sbom')
        boundary.on_head = lambda count: second.unlink() if count == 2 else None
        code, _, error = boundary.invoke((path, second))
        assert code == 1 and not boundary.mutations, error
        return
    code, _, error = boundary.invoke((path,))
    assert code == 1, error
    assert not boundary.publication_commands()
    assert not any('--clobber' in cmd or 'DELETE' in cmd for cmd in boundary.mutations)
    assert 'draft=false' not in error
    if fault in {'extra', 'starter'}:
        assert 'separately authorized' in error and 'original inputs' in error


@pytest.mark.parametrize('state', ['absent', 'draft'])
def test_unchanged_main_no_bom_resume_uploads_only_missing(boundary, state):
    paths = [boundary.input(), boundary.input('spdx.json', b'sbom')]
    boundary.local_tag = boundary.remote_tag = SHA
    if state == 'draft':
        boundary.draft()
        boundary.add_asset(paths[0].name, paths[0].read_bytes())
    code, _, error = boundary.invoke(paths)
    assert code == 0, error
    assert not any(cmd[:2] in (['git', 'tag'], ['git', 'push']) for cmd in boundary.mutations)
    uploads = [cmd for cmd in boundary.mutations if cmd[2].startswith('https://uploads.')]
    assert len(uploads) == (1 if state == 'draft' else 2)


@pytest.mark.parametrize('fault', ['advanced', 'origin', 'branch', 'dirty', 'version', 'local-mismatch',
                                  'local-unverifiable', 'remote-mismatch', 'remote-unverifiable',
                                  'remote-lightweight', 'published', 'unavailable'])
def test_no_bom_anchor_refusals(boundary, fault):
    path = boundary.input()
    boundary.local_tag = boundary.remote_tag = SHA
    if fault == 'advanced':
        boundary.head = boundary.remote_head = 'c' * 40
    elif fault == 'origin':
        boundary.origin = 'https://github.com/example/wrong.git'
    elif fault == 'branch':
        boundary.branch = 'topic'
    elif fault == 'dirty':
        boundary.dirty = '?? untracked'
    elif fault == 'version':
        (boundary.root / 'VERSION').write_text('9.0.0\n')
    elif fault == 'local-mismatch':
        boundary.local_tag = 'c' * 40
    elif fault == 'local-unverifiable':
        boundary.local_type = 'commit'
    elif fault == 'remote-mismatch':
        boundary.remote_tag = 'c' * 40
    elif fault == 'remote-unverifiable':
        boundary.remote_unavailable = True
    elif fault == 'remote-lightweight':
        boundary.remote_annotated = False
    elif fault == 'published':
        boundary.draft()
        boundary.release['draft'] = False
    elif fault == 'unavailable':
        boundary.release_failure = True
    code, _, error = boundary.invoke((path,))
    assert code == 1, error
    assert not boundary.mutations
    assert 'draft=false' not in error
    assert f'--asset {shlex.quote(str(path))}' in error
    assert 'first-attempt' in error and 'anchor cannot be established' in error


def write_bom(boundary):
    path = boundary.root.parent / 'original bom.json'
    content = valid_bom_bytes('example/disposable', '1.2.3', SHA)
    path.write_bytes(content)
    path.with_suffix('.sha256').write_text(f'{hashlib.sha256(content).hexdigest()}  {path.name}\n')
    return path


@pytest.mark.parametrize('explicit', [False, True])
def test_bom_anchored_advanced_main_compatibility(boundary, explicit):
    bom = write_bom(boundary)
    boundary.local_tag = boundary.remote_tag = SHA
    boundary.head = boundary.remote_head = 'c' * 40
    code, _, error = boundary.invoke((boundary.input(),) if explicit else (), bom=bom)
    assert code == 0, error
    assert {'release-bom.json', 'release-bom.sha256'} <= boundary.assets.keys()
    assert any(cmd[2].endswith('/immutable-releases') for cmd in
               [entry['command'] for entry in boundary.trace] if cmd[:2] == ['gh', 'api']) == explicit


@pytest.mark.parametrize('stage', ['create', 'upload', 'publish', 'push'])
def test_lost_responses_preserve_guarded_ordering(boundary, stage):
    setattr(boundary, f'lost_{stage}' if stage != 'push' else 'push_failure', True)
    path = boundary.input()
    code, _, error = boundary.invoke((path,))
    assert code == (1 if stage == 'push' else 0), error
    if stage == 'push':
        assert not boundary.publication_commands()
        assert 'draft=false' not in error
        boundary.push_failure = False
        code, _, error = boundary.invoke((path,))
        assert code == 0, error
    assert len(boundary.publication_commands()) == 1


@pytest.mark.parametrize('fault', ['extra', 'missing', 'bytes', 'state', 'metadata', 'immutable-false',
                                  'immutable-missing'])
def test_postpublication_verification_never_repairs(boundary, fault):
    path = boundary.input()
    if fault == 'extra':
        boundary.post_fault = lambda: boundary.add_asset('extra-v1.2.3.tar.gz', b'extra')
    elif fault == 'missing':
        boundary.post_fault = boundary.assets.clear
    elif fault == 'bytes':
        boundary.post_fault = lambda: boundary.assets[path.name].update(content=b'changed')
    elif fault == 'state':
        boundary.post_fault = lambda: boundary.assets[path.name].update(state='starter')
    elif fault == 'metadata':
        boundary.post_fault = lambda: boundary.release.update(name='changed')
    elif fault == 'immutable-false':
        boundary.post_immutable = False
    elif fault == 'immutable-missing':
        boundary.post_immutable = None
    code, _, error = boundary.invoke((path,))
    assert code == 1, error
    assert len(boundary.publication_commands()) == 1
    assert boundary.mutations[-1] == boundary.publication_commands()[0]


def test_disabled_enforcement_still_checks_payload(boundary):
    boundary.setting = {'enabled': False}
    boundary.post_immutable = False
    assert boundary.invoke((boundary.input(),))[0] == 0


@pytest.mark.parametrize('bom', [False, True])
def test_all_explicit_recovery_guidance_quotes_inputs_without_manual_publish(boundary, bom):
    paths = (boundary.input(), boundary.input('spdx.json', directory="operator's files"))
    ctx = boundary.context(paths, write_bom(boundary) if bom else None)
    texts = [release_publish.release_publish_recovery_guidance(ctx, 'Demo')]
    texts += [release_publish.release_tag_push_recovery_guidance(ctx, 'Demo', state)
              for state in ('intended', 'absent', 'conflict', 'unavailable')]
    for text in texts:
        for path in paths:
            assert f'--asset {shlex.quote(str(path))}' in text
        assert 'first-attempt files and bytes' in text
        assert 'draft=false' not in text and 'publish the draft by release ID' not in text
    legacy = release_publish.release_publish_recovery_guidance(replace(ctx, asset_paths=()), 'Demo')
    assert '--field draft=false' in legacy


def test_immediate_prepublication_recheck_catches_new_extra_asset(boundary):
    path = boundary.input()
    boundary.draft()

    def introduce_extra():
        # Uploaded-byte readback and the first full draft check have finished.
        downloads = [entry for entry in boundary.trace if '/releases/assets/' in entry['command'][2]]
        if len(downloads) >= 2:
            boundary.add_asset('stray-v1.2.3.tar.gz', b'extra')
        else:
            boundary.before_patch = introduce_extra

    boundary.before_patch = introduce_extra
    code, _, error = boundary.invoke((path,))
    assert code == 1 and 'exact expected set' in error
    assert not boundary.publication_commands()


def test_each_download_is_compared_with_its_own_snapshot(boundary):
    paths = (boundary.input(), boundary.input('spdx.json', b'different sbom'))
    boundary.draft()
    boundary.add_asset(paths[0].name, paths[1].read_bytes())
    boundary.add_asset(paths[1].name, paths[0].read_bytes())
    code, _, error = boundary.invoke(paths)
    assert code == 1 and 'differs from the reviewed staged bytes' in error
    assert not boundary.publication_commands()


@pytest.mark.parametrize('state', ['published', 'unavailable'])
def test_first_attempt_release_state_refusal_is_read_only(boundary, state):
    if state == 'published':
        boundary.draft()
        boundary.release['draft'] = False
    else:
        boundary.release_failure = True
    code, _, error = boundary.invoke((boundary.input(),))
    assert code == 1, error
    assert not boundary.mutations


@pytest.mark.parametrize('command', COMMANDS)
def test_version_literal_cannot_admit_invalid_upload_characters(boundary, command):
    version = '1.2.3+build'
    path = boundary.root.parent / f'lib-v{version}.tar.gz'
    path.write_bytes(b'input')
    code, _, error = boundary.invoke((path,), command=command, version=version)
    assert code == 1 and 'Invalid release asset name' in error
    assert not boundary.mutations


def run_offline_rehearsal() -> dict:
    """Emit reproducible AC4 evidence; only the external process boundary is fake."""
    commit = subprocess.run(
        ['git', 'rev-parse', 'HEAD'], check=True, capture_output=True, text=True,
    ).stdout.strip()
    evidence = {'tested_commit': commit, 'boundary': 'offline git/gh only', 'scenarios': []}
    for scenario in ('publish', 'dry-run', 'lost-upload', 'resume', 'extra-refusal'):
        with tempfile.TemporaryDirectory(prefix='base-canonical-rehearsal-') as directory:
            harness = PublisherBoundary(Path(directory) / 'checkout')
            paths = [harness.input(suffix, f'canonical-{suffix}\n'.encode()) for suffix in SUFFIXES]
            assets = [{'name': path.name, 'size': path.stat().st_size,
                       'sha256': hashlib.sha256(path.read_bytes()).hexdigest()} for path in paths]
            if scenario == 'lost-upload':
                harness.lost_upload = True
            if scenario in {'resume', 'extra-refusal'}:
                harness.local_tag = harness.remote_tag = SHA
                harness.draft()
                harness.add_asset(paths[0].name, paths[0].read_bytes())
            if scenario == 'extra-refusal':
                harness.add_asset('stray-v1.2.3.tar.gz', b'stray')
            with pytest.MonkeyPatch.context() as patch:
                harness.install(patch)
                code, output, error = harness.invoke(paths, dry_run=scenario == 'dry-run')
            expected = 1 if scenario == 'extra-refusal' else 0
            if code != expected:
                raise RuntimeError(f'Offline scenario {scenario}: unexpected exit {code}: {error}')
            # The test harness's temporary paths are not durable evidence paths.
            trace = [{**entry, 'command': [arg.replace(directory, '<fixture>') for arg in entry['command']]}
                     for entry in harness.trace]
            for entry in trace:
                if '--input' in entry['command']:
                    index = entry['command'].index('--input') + 1
                    staged = Path(entry['command'][index])
                    parent = staged.parent.name if staged.parent.name.isdigit() else ''
                    entry['command'][index] = str(Path('<staging>') / parent / staged.name)
            ordered = [entry for entry in trace if ('https://uploads.github.com/' in ' '.join(entry['command'])
                       or '/releases/assets/' in ' '.join(entry['command']) or 'draft=false' in entry['command'])]
            evidence['scenarios'].append({
                'scenario': scenario, 'exit_code': code, 'release_commit': SHA, 'assets': assets,
                'ordered_upload_download_publish': ordered, 'all_process_commands': trace,
                'mutation_count': len(harness.mutations),
                'stdout': output.replace(directory, '<fixture>'),
                'stderr': error.replace(directory, '<fixture>'),
            })
    return evidence


if __name__ == '__main__':
    print(json.dumps(run_offline_rehearsal(), indent=2))


def test_no_explicit_assets_do_not_read_immutable_setting(boundary):
    boundary.setting_failure = True
    code, _, error = boundary.invoke()
    assert code == 0, error
    assert not any('/immutable-releases' in ' '.join(entry['command']) for entry in boundary.trace)


@pytest.mark.parametrize('state', ['conflict', 'unavailable'])
def test_unverified_tag_guidance_retains_no_delete_boundary(boundary, state):
    ctx = boundary.context((boundary.input(),))
    text = release_publish.release_tag_push_recovery_guidance(ctx, 'Demo', state)
    assert 'Do not retry blindly, force-update, or delete any tag' in text
    assert 'git tag -d' not in text and 'git push origin :refs/tags/' not in text
    assert 'only after resolving the tag state' in text

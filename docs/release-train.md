# Cross-Repository Release Train

This document defines the release-train contract for Base and its independently
released companion repositories. It complements [Release Process](release-process.md):
that page explains how to publish Base, while this page defines how to decide
whether the whole release state is coherent enough to begin publication.

## Version and milestone policy

Base always uses a GitHub milestone named exactly `vX.Y.Z` for the Base release
version. The companion repositories should use the same convention for their
own versions:

- `base-demo`
- `base-cli`
- `base-bash-libs`
- `base-cli-demo`
- `base-bash-libs-demo`

The latest released version comes from the public GitHub Release/tag, never
from `main`, `VERSION` in an untagged checkout, or a README badge. When a new
issue is intentionally assigned to a future release and its milestone does not
exist, release-aware intake creates the next patch milestone by default. Raw
issue creation remains neutral; it must not silently assign a release.

## Release blockers

A release train is not ready when any of these are true:

1. The release milestone is missing or contains an open issue or pull request.
2. A required pull request has unresolved review threads, conflicts, red checks,
   or queued required checks.
3. A version, changelog, README, context file, lockfile, dependency pin, or
   workflow default disagrees with the selected release state. The only limited
   treatment of a known command-version defect is the carried Beacon v0.1.2
   [B2 disposition](#base-1120-legacy-carry-28-december-2026); it exempts no other
   version, participant, defect or release-identity/integrity check.
4. A component is represented by a branch name, short SHA, mutable ref, draft,
   prerelease, or a newly published GitHub Release that is not reported
   immutable. A `legacy_mutable` warning is also a release blocker unless the
   exact candidate and participant identity are covered by the reviewed, merged
   and accepted [1.12.0 exception](#base-1120-legacy-carry-28-december-2026) and
   its manual checks pass, or a newly linked explicit maintainer decision covers
   another candidate or identity. Repository-level immutable-release enforcement
   must still be on. A flag, warning, checker exit 0 or green CI alone supplies
   no carry permission.
5. The release BOM is missing, does not use full 40-character SHAs, omits a
   required platform, or does not validate on Ubuntu 24.04 and the macOS 14
   support platform using the pinned macOS 15 hosted runner.
6. Public release assets, checksums, package metadata, or hosted readback have
   not been verified after publication.

The release issue may be the final tracking item in the milestone while work is
underway. It must be closed, or explicitly moved to another milestone with an
evidence-backed explanation, before the final empty-milestone preflight.

## Versioned state

`.release/release-train.json` is the machine-readable planning state. It records
the target Base version, the current version during planning, each selected
component release, full 40-character component commits, the expected milestones,
and the BOM workflow inputs. The file is deliberately JSON so the preflight can
run without adding a new parser dependency.

Run the local, read-only preflight from the Base checkout:

```bash
python3 tools/release_train_check.py
python3 tools/release_train_check.py --format json
```

Run the hosted-state preflight when GitHub readback is needed:

```bash
python3 tools/release_train_check.py --remote --format json
```

During release preparation, after the release-prep PR has updated `VERSION`,
README, context metadata, and the changelog, add `--release-prep`:

```bash
python3 tools/release_train_check.py --remote --release-prep --format json
```

The BOM workflow's `base_version` dispatch default is checked against both
`candidate.target_version` and `gates.release_bom.inputs.base_version` in the
release-train manifest. Update those values together in the release-prep PR;
do not rely on a stale workflow default. Dispatch publication validation with
all `-f` inputs explicit, including `base_version` and the exact `base_ref`.

The checker is read-only. It never creates milestones or issues, changes a
Project field, pushes a branch, merges a pull request, creates a release, or
updates Homebrew.

## Version-consistency contract

Every release-aware repository declares its authoritative version file and
required public version surfaces in
`.release/version-consistency.json`. Base's release-train preflight delegates
to the reusable checker on every release-train pull request; invoke it
directly when debugging the contract:

```bash
python3 tools/version_consistency_check.py
python3 tools/version_consistency_check.py --format json
```

The checker validates the authority, file-specific required text, and every
allowlist exception's rationale and expiry. An active exception must be
attached to a named surface, and that surface is reported as a warning until
the exception expires. The checker does not reject historical
examples merely because they contain an older version; such examples must be
listed explicitly as expiring exceptions. Registry or public-release
readback remains a separate hosted gate: `release_train_check.py --remote`
checks GitHub release/tag state, while package repositories must add their own
registry readback to the same release-prep workflow.

Adoption status is tracked here until each repository carries the same small
contract and workflow invocation:

| Repository | Current adoption |
| --- | --- |
| `base` | Implemented by `.release/version-consistency.json` and `Release Train Policy` |
| `base-cli` | Tracked for adoption in #2536 |
| `base-bash-libs` | Tracked for adoption in #2536 |
| `base-demo` | Tracked for adoption in #2536 |
| `base-cli-demo` | Tracked for adoption in #2536 |
| `base-bash-libs-demo` | Tracked for adoption in #2536 |

## Lifecycle

1. Create or confirm the exact `vX.Y.Z` milestone in every repository that
   owns work for the train.
2. Review the open issues and pull requests in those milestones. Reassign
   unrelated work before implementation begins; do not hide it by closing it.
3. Complete component releases and record their public tags and peeled commits.
4. Update downstream pins and run the consumer checks required by the selected
   Base BOM.
5. Run the local and hosted preflight. Treat every error as a blocker and
   record warnings in the release issue. A `legacy_mutable` warning outside
   candidate `1.12.0` or the four exact identities in the
   [dated exception](#base-1120-legacy-carry-28-december-2026) blocks release and
   returns to Ramesh unless a newly linked explicit maintainer decision covers
   it. Recording that warning or receiving checker exit 0 does not permit the
   train to proceed. The exact 1.12.0 carry still requires the complete
   inventory and byte comparison below, both at candidate selection and again
   before publication.
6. Dispatch the BOM workflow at the exact reviewed Base commit. Require both
   Ubuntu 24.04 and macOS 14 support-platform jobs to pass on their declared
   runners, including the pinned macOS 15 runner, and preserve the downloaded
   BOM.
7. Run the existing `basectl release check` and guarded publish flow with the
   same BOM. Do not publish merely because ordinary component CI is green.
8. Read back the tag, GitHub Release, assets, checksums, package registries,
   immutable-release metadata, and public documentation.
9. Close the release issue and milestone only after the public readback is
   complete. Preserve the evidence paths in the release issue.

After distribution is verified, use the existing release issue for the
[post-rollout relevance review](product-assessment.md#post-rollout-relevance-review).
The comment and any follow-up work leave closure and the next train independent.

The `legacy_mutable` marker is a narrow migration aid for releases published
before GitHub immutability was enabled. Neither the original one-train wording
nor retention until the next component release authorizes repeated carries.
The dated 1.12.0 exception below is the only currently covered candidate and
identity set. It expires with that candidate; every 1.12.x corrective/recovery
release or later train needs a fresh explicit maintainer decision if it would
carry a legacy identity. Never copy the marker to a new component version.
Each carried participant's next release enters the next Base train immutable
and without the flag; if that exit is infeasible, Ramesh re-plans instead of
silently extending the carry.

## Base 1.12.0 legacy carry (28 December 2026)

### Authority, scope and expiry

Ramesh approved the [component versions](https://github.com/basefoundry/base/issues/2925#issuecomment-8150097454)
for **1.12.0 only**. Four participants keep mutable releases. This exception
expires when 1.12.0 is published or abandoned. It covers no 1.12.x release and
no later train. It waives no review, check or compatibility evidence.

base-bash-libs 2.3.0 is an immutable release at
`bad4a77d87750341fd344f660ff155088d40d8b7`. It has no legacy flag and is
outside this exception.

### Exact retained identities

| Participant | Role | Version | Peeled full commit |
| --- | --- | --- | --- |
| `basefoundry/base-cli` | BOM | `0.5.1` | `aa20cfe89bc3568ff19f8cc1414372feadb00fd4` |
| `basefoundry/base-cli-demo` | non-BOM | `0.2.0` | `1ae55d70ddbaae536261ec77dc26461996791050` |
| `basefoundry/base-bash-libs-demo` | non-BOM | `0.1.2` | `ab4da09cdca638354570aee1b44a3f47a8664551` |
| `basefoundry/base-demo` | BOM | `0.2.1` | `784c8c975fe4954b5274219cb0a86ffec821e029` |

Each participant's next selected release must be immutable and carry no legacy
flag. Otherwise the choice returns to Ramesh.

### Complete uploaded-asset anchor

On 28 December 2026 we downloaded all 17 uploaded assets. Their names, URLs,
sizes and SHA-256 digests matched GitHub's asset records and the 1.11.0 anchor.
Nothing downloaded was installed, imported or executed. The table excludes the
source archives that GitHub generates.

| Participant | Uploaded asset / source | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `basefoundry/base-cli` | [base_cli-0.5.1-py3-none-any.whl](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1-py3-none-any.whl) | 144686 | `541a0cce3b77a6c69265aaef5ede362807474c916502cce347caeb2f670b9767` |
| `basefoundry/base-cli` | [base_cli-0.5.1.tar.gz](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1.tar.gz) | 415236 | `847ebf5bbc3dbe9286849cbf9d3819351757798dc46eebac55a967e16e763962` |
| `basefoundry/base-cli` | [RELEASE-BOM-ROW.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/RELEASE-BOM-ROW.json) | 452 | `a6e2986d249e70a1ea7a22269ef1e150760963792a426c2f11472d5fed838f81` |
| `basefoundry/base-cli` | [SBOM.spdx.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SBOM.spdx.json) | 8673 | `daa1a6f7173416a0d0c5b53519e77891021923d1a3fdbbef2450ed79c50a015e` |
| `basefoundry/base-cli` | [SHA256SUMS](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SHA256SUMS) | 186 | `7fc2e1bb5177ef53e68815a3c2435d834f2b2cc6cbbcf58634d4bf4f0d547999` |
| `basefoundry/base-cli-demo` | [base_cli_demo-0.2.0-py3-none-any.whl](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0-py3-none-any.whl) | 18874 | `fe01016889096ab4c6596ef381a602dbae1c9ae02be2df383893af8e565acef1` |
| `basefoundry/base-cli-demo` | [base_cli_demo-0.2.0.tar.gz](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0.tar.gz) | 25453 | `45fec8ea28903f00552606b18b9e49eeb75adde346c5b90dfe7256ef5c342f43` |
| `basefoundry/base-cli-demo` | [COMPATIBILITY.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/COMPATIBILITY.txt) | 827 | `a733f5b8f9887b94da4d8f095b4028200502a8bb0edf04bb41072c4e7a92033b` |
| `basefoundry/base-cli-demo` | [SHA256SUMS.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/SHA256SUMS.txt) | 319 | `26887e59b83761ad7326edb1fe30d76c71c72ad3e214610b5edd364233e67abb` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.provenance.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.provenance.json) | 1047 | `46d50b807d24e47e36d127b6ffd9f51aacafb9e8ca2816d8247342b8b9e8946e` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.SHA256SUMS](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.SHA256SUMS) | 273 | `299cfd81b5925be6d510848bfa75604010310c5ef876d00c069aca8e07c2e908` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.spdx.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.spdx.json) | 48824 | `867efefbbda2a1dc42ff509e35c267cfc51c9b9daf91bb041aa5bbf2ed8ec908` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.tar.gz](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.tar.gz) | 275561 | `19d0995c00744433a5480c8d430f828a3cffecf733a68ca753b49701bffd7e54` |
| `basefoundry/base-demo` | [install.sh](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/install.sh) | 9941 | `fabba78e4047e9dc67ab82114a63c05c7de30961419421a3a5f6896483db1587` |
| `basefoundry/base-demo` | [install.sh.sha256](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/install.sh.sha256) | 77 | `cbd9ca44e2f82d2250026b73d279811eb0ef2518af265f946e32f005bbf78b58` |
| `basefoundry/base-demo` | [release-bom.json](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/release-bom.json) | 2855 | `2d531a054161fe1b3674bc8d014ec0352b7c364c59e9f7c037f7a871f9bfec51` |
| `basefoundry/base-demo` | [release-bom.sha256](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/release-bom.sha256) | 83 | `94c52eda855201f0caf7f88e68b5226a18795f5e131b2925a3818d530974715b` |

### Manual acceptance

Do steps 1 to 3 when the candidate is selected, before the BOM run. Repeat them
immediately before publication:

1. For each participant verify the repository, role, version, tag and full
   peeled commit. Confirm that its release is public and is neither a draft nor
   a prerelease. Confirm that the repository still enforces immutable releases
   and that the participant's milestone has no open items.
2. Download every uploaded asset again. Compare the complete inventory, exact
   names, URLs, sizes and SHA-256 digests with all 17 rows. A checksum file from
   the same mutable release is not proof.
3. Confirm that this H2, from its heading to the line before the 1.11.0 section,
   is byte-identical to the merged release-prep commit. Record both full commits
   and the comparison result on #2925.

After the BOM run in lifecycle step 6, record the platform evidence and the BOM
digest on #2925. Before publication, confirm that this evidence covers the exact
candidate commit and that the downloaded BOM still matches its digest.

**B1 — fail closed.** A missing, extra, renamed or changed asset, a changed
identity or an altered anchor stops the release and returns the decision to
Ramesh. Never replace a recorded digest to make the check pass.

**B2 — known Beacon defect.** The `beacon` command in base-bash-libs-demo 0.1.2
reports its version as 0.1.0. Ramesh [accepted this discrepancy](https://github.com/basefoundry/base/issues/2925#issuecomment-8150456526)
for 1.12.0 only. The fix is on that repository's `main` and is not released
([#83](https://github.com/basefoundry/base-bash-libs-demo/issues/83)). This
disposition covers no other defect or participant.

## Base 1.11.0 legacy carry (25 December 2026)

### Authority, scope and expiry

Ramesh's [release-specific direction](https://github.com/basefoundry/base/issues/2876#issuecomment-8072489544) supersedes the earlier
three-participant amendment and new-library/demo prerequisites for **1.11.0
only**. #2915's original merged amendment remains in Git history; #2876's
release-prep change contains this final five-participant anchor. The release
acceptance record names its full merged commit and this entire H2, from its
heading through the line before `## Patch versus minor scope`. Do not invent
the future merge commit or silently accept a later anchor change.

No further independent issue/PR review rounds or elapsed-time bake are required
for the remaining 1.11.0 work. This is a named maintainer-directed exception,
not an independent approval, a generic override mechanism or a relaxation for
later work. Existing findings retain explicit fix/accept/defer dispositions.
Automated checks, exact-commit compatibility/BOM/platform evidence, actual-byte
integrity and guarded immutable Base publication remain required. Work already
running may finish; deferred PRs and their evidence are preserved.

### Exact retained identities

| Participant | Role | Version | Peeled full commit |
| --- | --- | --- | --- |
| `basefoundry/base-cli` | BOM | `0.5.1` | `aa20cfe89bc3568ff19f8cc1414372feadb00fd4` |
| `basefoundry/base-cli-demo` | non-BOM | `0.2.0` | `1ae55d70ddbaae536261ec77dc26461996791050` |
| `basefoundry/base-bash-libs` | BOM | `2.2.2` | `1333c0e7e4c3004663cda635e04965cb9d76511d` |
| `basefoundry/base-bash-libs-demo` | non-BOM | `0.1.2` | `ab4da09cdca638354570aee1b44a3f47a8664551` |
| `basefoundry/base-demo` | BOM | `0.2.1` | `784c8c975fe4954b5274219cb0a86ffec821e029` |

All five selected GitHub Releases remain mutable historical releases, while
repository immutable-release enforcement is enabled. The four previous trains
do not supply permission; the explicit direction above supplies this bounded
exception. Existing 1.10.5 pins and full refs are retained; no new version gains
a legacy flag. No carry extends automatically to 1.11.x or another train. Each
component's next released selection must be immutable without the legacy flag,
or return to Ramesh for an explicit decision.

### Complete uploaded-asset anchor

The release-preparation audit downloaded all 21 uploaded assets through the
release-asset API and verified actual sizes/SHA-256 against GitHub's asset
digests and all available checksum-manifest/sidecar entries. Nothing downloaded
was installed, imported or executed. GitHub-generated source archives are
excluded. This is preparation evidence; repeat the complete inventory/byte
comparison against the merged anchor immediately before publication.

| Participant | Uploaded asset / source | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `basefoundry/base-cli` | [base_cli-0.5.1-py3-none-any.whl](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1-py3-none-any.whl) | 144686 | `541a0cce3b77a6c69265aaef5ede362807474c916502cce347caeb2f670b9767` |
| `basefoundry/base-cli` | [base_cli-0.5.1.tar.gz](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1.tar.gz) | 415236 | `847ebf5bbc3dbe9286849cbf9d3819351757798dc46eebac55a967e16e763962` |
| `basefoundry/base-cli` | [RELEASE-BOM-ROW.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/RELEASE-BOM-ROW.json) | 452 | `a6e2986d249e70a1ea7a22269ef1e150760963792a426c2f11472d5fed838f81` |
| `basefoundry/base-cli` | [SBOM.spdx.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SBOM.spdx.json) | 8673 | `daa1a6f7173416a0d0c5b53519e77891021923d1a3fdbbef2450ed79c50a015e` |
| `basefoundry/base-cli` | [SHA256SUMS](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SHA256SUMS) | 186 | `7fc2e1bb5177ef53e68815a3c2435d834f2b2cc6cbbcf58634d4bf4f0d547999` |
| `basefoundry/base-cli-demo` | [base_cli_demo-0.2.0-py3-none-any.whl](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0-py3-none-any.whl) | 18874 | `fe01016889096ab4c6596ef381a602dbae1c9ae02be2df383893af8e565acef1` |
| `basefoundry/base-cli-demo` | [base_cli_demo-0.2.0.tar.gz](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0.tar.gz) | 25453 | `45fec8ea28903f00552606b18b9e49eeb75adde346c5b90dfe7256ef5c342f43` |
| `basefoundry/base-cli-demo` | [COMPATIBILITY.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/COMPATIBILITY.txt) | 827 | `a733f5b8f9887b94da4d8f095b4028200502a8bb0edf04bb41072c4e7a92033b` |
| `basefoundry/base-cli-demo` | [SHA256SUMS.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/SHA256SUMS.txt) | 319 | `26887e59b83761ad7326edb1fe30d76c71c72ad3e214610b5edd364233e67abb` |
| `basefoundry/base-bash-libs` | [base-bash-libs-v2.2.2.provenance.json](https://github.com/basefoundry/base-bash-libs/releases/download/v2.2.2/base-bash-libs-v2.2.2.provenance.json) | 794 | `9cb4c2ee455d29f250af673903610efd22e0f999f892188b38bd8b49608e076b` |
| `basefoundry/base-bash-libs` | [base-bash-libs-v2.2.2.SHA256SUMS](https://github.com/basefoundry/base-bash-libs/releases/download/v2.2.2/base-bash-libs-v2.2.2.SHA256SUMS) | 297 | `375ec6ba51a669a422bff323322dcb6759ad44dbeb1d0bc31851afb6194344cb` |
| `basefoundry/base-bash-libs` | [base-bash-libs-v2.2.2.spdx.json](https://github.com/basefoundry/base-bash-libs/releases/download/v2.2.2/base-bash-libs-v2.2.2.spdx.json) | 18029 | `0443a19ceba59ed1d45bb465d943e38f64d635bb211c2d4cce52c169fb163c78` |
| `basefoundry/base-bash-libs` | [base-bash-libs-v2.2.2.tar.gz](https://github.com/basefoundry/base-bash-libs/releases/download/v2.2.2/base-bash-libs-v2.2.2.tar.gz) | 230910 | `cc2f3edab61435dfe0dbc8767613d979ae9ac0c450f90a9d9814c961c652861e` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.provenance.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.provenance.json) | 1047 | `46d50b807d24e47e36d127b6ffd9f51aacafb9e8ca2816d8247342b8b9e8946e` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.SHA256SUMS](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.SHA256SUMS) | 273 | `299cfd81b5925be6d510848bfa75604010310c5ef876d00c069aca8e07c2e908` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.spdx.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.spdx.json) | 48824 | `867efefbbda2a1dc42ff509e35c267cfc51c9b9daf91bb041aa5bbf2ed8ec908` |
| `basefoundry/base-bash-libs-demo` | [beacon-v0.1.2.tar.gz](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.tar.gz) | 275561 | `19d0995c00744433a5480c8d430f828a3cffecf733a68ca753b49701bffd7e54` |
| `basefoundry/base-demo` | [install.sh](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/install.sh) | 9941 | `fabba78e4047e9dc67ab82114a63c05c7de30961419421a3a5f6896483db1587` |
| `basefoundry/base-demo` | [install.sh.sha256](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/install.sh.sha256) | 77 | `cbd9ca44e2f82d2250026b73d279811eb0ef2518af265f946e32f005bbf78b58` |
| `basefoundry/base-demo` | [release-bom.json](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/release-bom.json) | 2855 | `2d531a054161fe1b3674bc8d014ec0352b7c364c59e9f7c037f7a871f9bfec51` |
| `basefoundry/base-demo` | [release-bom.sha256](https://github.com/basefoundry/base-demo/releases/download/v0.2.1/release-bom.sha256) | 83 | `94c52eda855201f0caf7f88e68b5226a18795f5e131b2925a3818d530974715b` |

### Manual acceptance and final preflight

At candidate selection and immediately before publication:

1. Verify exact repository, role, public non-draft/non-prerelease release,
   version/tag, full peeled commit, enabled repository immutable enforcement,
   and the exact component milestone's empty/closed state.
2. Compare the complete uploaded-asset set, exact names/source URLs, sizes and
   actual-byte SHA-256 with all 21 rows above. Re-download every asset. Reject
   missing, extra, renamed or changed assets; mutable neighboring checksum
   files alone are not the evidence anchor.
3. Require this entire H2 at the candidate commit to be byte-identical to the
   accepted release-prep merge commit. Record both full commits, this path,
   section extent, platform workflow evidence and the BOM digest on #2876.
4. **A1 — fail closed.** Any identity/inventory/byte/eligibility failure or altered anchor returns
   the route and schedule to Ramesh. Never silently replace the recorded bytes,
   omit a participant, choose a new release or waive a failing compatibility
   check. No historical version is described as newly immutable.

**A2 — bounded known-defect disposition.** Known limitations remain visible: the base-bash-libs-demo VERSION/self-reported
command-version discrepancy (#83) is deferred; the historical demo release
does not include #371's later frontend-development-dependency repair, even
though demo main now does. Its exact released fixture must pass the final Base
candidate checks. The carry proves observed byte identity, not trusted
authorship, perpetual registry availability or future immutability. The prior
base-cli registry evidence and unavailable base-cli-demo PyPI publication
remain limitations, not permission to weaken the asset checks.

New library/demo releases (#590/#377/#92), new-library uptake, its Homebrew
update and the new explicit-asset publication capability (#2917/#2920) are
outside this candidate. Their open work is preserved. Base 1.11.0 uses the
existing guarded draft-first two-BOM-asset publication path. Required Base
distribution and later downstream work remain explicitly tracked after
publication; release-tracker closure requires accurate final acceptance.


## Patch versus minor scope

The Base `1.10.2` recovery patch may contain documentation, CI, internal
preflight tooling, release manifests, and non-breaking AI harness fixtures. It
must not silently establish a new supported public command contract. The
stable `basectl release train` command surface, machine-readable contract, and
replayable AI harness are tracked for Base `1.11.0` in issue #2499.

## Patch-release dogfood sequence

Use this sequence to exercise the release process with progressively different
dependency inputs. Every component patch must have an issue-backed fix or
guardrail; version-only releases create noise without testing a real contract.

1. Recover Base with a patch release that keeps the latest released component
   pins unchanged. For the v1.10.2 recovery release, the selected pins are
   `base-cli` 0.5.1, `base-bash-libs` 2.2.2, and `base-demo` 0.2.1.
2. For a single-component exercise, publish the component patch first, verify
   its public tag, release, and peeled commit, then update the Base manifest and
   BOM inputs and repeat the full Base preflight, BOM, publication, and
   Homebrew readback. Do not use a component branch or local checkout as a
   released dependency.
3. Repeat the single-component exercise for each Base BOM participant. The
   companion demos remain independently aligned but are not Base BOM inputs.
4. For an all-component exercise after those single-component releases, publish
   another patch of each component so the final Base diff changes all three
   pins—for example `base-cli` 0.5.3, `base-bash-libs` 2.2.4, and `base-demo`
   0.2.3—then publish the next Base patch with all three exact refs.

Each cycle ends only after the immutable release assets, checksums, package or
installer metadata, downstream documentation, and Homebrew upgrade path have
been read back publicly. A green component workflow alone is not release
evidence.

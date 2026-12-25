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
   [A2 exception](#base-1110-legacy-carry-25-december-2026); it exempts no other
   version, participant, defect or release-identity/integrity check.
4. A component is represented by a branch name, short SHA, mutable ref, draft,
   prerelease, or a newly published GitHub Release that is not reported
   immutable. A `legacy_mutable` warning is also a release blocker unless the
   exact candidate and participant identity are covered by the reviewed, merged
   and accepted [1.11.0 exception](#base-1110-legacy-carry-25-december-2026) and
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
   candidate `1.11.0` or the three exact identities in the
   [dated exception](#base-1110-legacy-carry-25-december-2026) blocks release and
   returns to Ramesh unless a newly linked explicit maintainer decision covers
   it. Recording that warning or receiving checker exit 0 does not permit the
   train to proceed. The exact 1.11.0 carry still requires all three manual
   inventory/byte-readback gates below.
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

The `legacy_mutable` marker is a narrow migration aid for releases published
before GitHub immutability was enabled. Neither the original one-train wording
nor retention until the next component release authorizes repeated carries.
The dated 1.11.0 exception below is the only currently covered candidate and
identity set. It expires with that candidate; every 1.11.x corrective/recovery
release or later train needs a fresh explicit maintainer decision if it would
carry a legacy identity. Never copy the marker to a new component version.
Each carried participant's next release enters the next Base train immutable
and without the flag; if that exit is infeasible, Ramesh re-plans instead of
silently extending the carry.

## Base 1.11.0 legacy carry (25 December 2026)

### Bound, effectiveness and exit

[#2915](https://github.com/basefoundry/base/issues/2915) owns this
**documentation-only, one-candidate amendment**, under Ramesh's
[D1–D3](https://github.com/basefoundry/base/issues/2915#issuecomment-8067140692)
and [A1–A2](https://github.com/basefoundry/base/issues/2915#issuecomment-8069311707).
It covers exactly `candidate.target_version: 1.11.0` and these identities/roles:

| Participant | Role | Exact release/tag | Peeled full commit |
| --- | --- | --- | --- |
| `basefoundry/base-cli` | Base BOM input | [v0.5.1](https://github.com/basefoundry/base-cli/releases/tag/v0.5.1) | `aa20cfe89bc3568ff19f8cc1414372feadb00fd4` |
| `basefoundry/base-cli-demo` | Non-BOM participant | [v0.2.0](https://github.com/basefoundry/base-cli-demo/releases/tag/v0.2.0) | `1ae55d70ddbaae536261ec77dc26461996791050` |
| `basefoundry/base-bash-libs-demo` | Non-BOM participant | [v0.1.2](https://github.com/basefoundry/base-bash-libs-demo/releases/tag/v0.1.2) | `ab4da09cdca638354570aee1b44a3f47a8664551` |

Only base-cli is a Base BOM input; both companion demos remain non-BOM
participants. Actual candidate selections/pins belong to
[#2876 S1](https://github.com/basefoundry/base/issues/2876), and
`requirements-dev.txt` remains `base-cli==0.5.1`. The separately owned
base-bash-libs v2.3.0 and pre-Base base-demo v0.2.2 route-A releases remain
required, immutable and unflagged. No other participant, role, identity or new
component release receives this exception.

The carry is effective only after the documentation PR completes independent
current-head review and required checks, Ramesh merges it, acceptance-time gate
(a) below passes against that merged anchor, and Ramesh explicitly accepts the
policy. All must precede #2876 S1. Issue Ready, PR validation and the amendment's
merge alone do not make the carry effective.

Permission ends with **1.11.0**. Every **1.11.x corrective or recovery release**
requires a fresh explicit maintainer decision. For any other candidate or
participant/identity, a `legacy_mutable` warning blocks release and returns to
Ramesh unless a newly linked explicit decision covers it. The next release of
each carried participant must enter the next Base train immutable and without
its legacy flag. If those next inputs are infeasible, Ramesh re-plans all
necessary routes/schedule; there is no silent or automatic extension.

### Complete uploaded-asset anchor

This is the complete uploaded-asset inventory for the three exact releases.
GitHub-generated `tarball_url`/`zipball_url` source archives are excluded because
they are not uploaded release assets. Names below link to the exact source
URLs; sizes are bytes and digests are SHA-256 of the downloaded bytes.

| Participant | Uploaded asset / source URL | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| base-cli | [base_cli-0.5.1-py3-none-any.whl](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1-py3-none-any.whl) | 144686 | `541a0cce3b77a6c69265aaef5ede362807474c916502cce347caeb2f670b9767` |
| base-cli | [base_cli-0.5.1.tar.gz](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/base_cli-0.5.1.tar.gz) | 415236 | `847ebf5bbc3dbe9286849cbf9d3819351757798dc46eebac55a967e16e763962` |
| base-cli | [RELEASE-BOM-ROW.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/RELEASE-BOM-ROW.json) | 452 | `a6e2986d249e70a1ea7a22269ef1e150760963792a426c2f11472d5fed838f81` |
| base-cli | [SBOM.spdx.json](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SBOM.spdx.json) | 8673 | `daa1a6f7173416a0d0c5b53519e77891021923d1a3fdbbef2450ed79c50a015e` |
| base-cli | [SHA256SUMS](https://github.com/basefoundry/base-cli/releases/download/v0.5.1/SHA256SUMS) | 186 | `7fc2e1bb5177ef53e68815a3c2435d834f2b2cc6cbbcf58634d4bf4f0d547999` |
| base-cli-demo | [base_cli_demo-0.2.0-py3-none-any.whl](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0-py3-none-any.whl) | 18874 | `fe01016889096ab4c6596ef381a602dbae1c9ae02be2df383893af8e565acef1` |
| base-cli-demo | [base_cli_demo-0.2.0.tar.gz](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/base_cli_demo-0.2.0.tar.gz) | 25453 | `45fec8ea28903f00552606b18b9e49eeb75adde346c5b90dfe7256ef5c342f43` |
| base-cli-demo | [COMPATIBILITY.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/COMPATIBILITY.txt) | 827 | `a733f5b8f9887b94da4d8f095b4028200502a8bb0edf04bb41072c4e7a92033b` |
| base-cli-demo | [SHA256SUMS.txt](https://github.com/basefoundry/base-cli-demo/releases/download/v0.2.0/SHA256SUMS.txt) | 319 | `26887e59b83761ad7326edb1fe30d76c71c72ad3e214610b5edd364233e67abb` |
| base-bash-libs-demo | [beacon-v0.1.2.provenance.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.provenance.json) | 1047 | `46d50b807d24e47e36d127b6ffd9f51aacafb9e8ca2816d8247342b8b9e8946e` |
| base-bash-libs-demo | [beacon-v0.1.2.SHA256SUMS](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.SHA256SUMS) | 273 | `299cfd81b5925be6d510848bfa75604010310c5ef876d00c069aca8e07c2e908` |
| base-bash-libs-demo | [beacon-v0.1.2.spdx.json](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.spdx.json) | 48824 | `867efefbbda2a1dc42ff509e35c267cfc51c9b9daf91bb041aa5bbf2ed8ec908` |
| base-bash-libs-demo | [beacon-v0.1.2.tar.gz](https://github.com/basefoundry/base-bash-libs-demo/releases/download/v0.1.2/beacon-v0.1.2.tar.gz) | 275561 | `19d0995c00744433a5480c8d430f828a3cffecf733a68ca753b49701bffd7e54` |

PR-validation readback ran from `2026-12-25T16:53:40.945878+00:00` to
`2026-12-25T16:54:16.930134+00:00`: all 13 assets matched through the release-asset API
and source URLs, with equal downloaded bytes, sizes and SHA-256 values. This
point-in-time readback is **PR validation, not gate (a) or policy acceptance**.
Nothing downloaded was extracted, installed, imported or executed.

### Manual enforcement and the accepted text

The accepted anchor is the whole `## Base 1.11.0 legacy carry (25 December 2026)`
section of `docs/release-train.md`, heading-inclusive through the line immediately
before the next H2 (`## Patch versus minor scope`), including all its subsections.
This includes the identity/role table and the complete 13-row uploaded-asset inventory.

For traceability, the acceptance record may also name the reconciled blockers
3/4, Lifecycle step 5 and legacy note outside that H2. Those passages are not
part of the anchor's identity/inventory evidence; this adds no gate or prerequisite.

The checker remains unchanged: no checker code, new schema/manifest key,
automated expiry or train-counting algorithm is introduced. Its warning path,
exit 0 and green CI are never permission. The operator performs these checks
at all three existing execution points:

| Gate | When and evidence of record |
| --- | --- |
| (a) Policy acceptance | Fresh readback against the merged anchor, posted on #2915 at acceptance time. Record the full #2915 merge commit, `docs/release-train.md` and the accepted anchor section defined above, plus Ramesh's explicit acceptance. PR-time readback is PR validation only. |
| (b) Candidate selection | Inside #2876 S1, before selecting the carry; record evidence under that existing gate. |
| (c) Final pre-publication preflight | Inside #2876 AC5; record evidence under that existing gate before publication direction. |

At **every gate (a)–(c)**:

1. Verify the exact repository, release/tag version, annotated tag peeling to
   the full anchored commit, and participant role. Re-read public,
   non-draft/non-prerelease state, enabled repository immutable-release
   enforcement, and the exact-version milestone with zero open issues/PRs.
2. Compare the **complete live uploaded-asset inventory** with the anchored
   names, source URLs, byte sizes and SHA-256 values. Re-download **every**
   asset and compare actual byte size and SHA-256 against this repository
   anchor. A checksum manifest stored beside mutable assets is never the sole
   integrity evidence. Any **missing, extra or renamed asset**, **size/digest
   change**, other inventory mismatch, or failed eligibility/identity check
   rejects the evidence and invokes A1 for all three participants.
3. At (b)/(c), require the exact accepted-anchor extent defined above at the
   candidate commit to be **byte-identical** to the same extent at the recorded
   #2915 merge commit. Compare directly against that merge commit or against
   the accepted text recorded from it; do not substitute an altered or moved
   anchor. **Any later anchor change returns to Ramesh.** Record the comparison
   and full commit IDs with the gate evidence.

**A1 — one failure rule:** if the amendment/carry is not accepted, or any
participant fails eligibility or integrity at any gate, return the routes and
schedule for **all three** participants to Ramesh for an explicit decision.
No participant automatically reverts to route A; none is silently carried,
omitted or re-routed. No new release issue, version selection or execution is
authorized automatically. These manual checks run inside #2876's existing
S1/AC5 gates, not as additional prerequisites.

### Historical carries and residual risks

These four earlier manifests carried the same five legacy identities/flags.
They establish history, **not authority** for another carry:

| Prior Base release | Exact manifest commit |
| --- | --- |
| 1.10.2 | [13e898518438a410789b7c5725f7c8fd707e041c](https://github.com/basefoundry/base/blob/13e898518438a410789b7c5725f7c8fd707e041c/.release/release-train.json) |
| 1.10.3 | [c7983183fdb287aa3865d66e36d63170092496e1](https://github.com/basefoundry/base/blob/c7983183fdb287aa3865d66e36d63170092496e1/.release/release-train.json) |
| 1.10.4 | [b1dc53d523df66a20561d94d28fd201cf96f3c3b](https://github.com/basefoundry/base/blob/b1dc53d523df66a20561d94d28fd201cf96f3c3b/.release/release-train.json) |
| 1.10.5 | [8e75d3f6497c8c327ab98d20575f928ace41c64e](https://github.com/basefoundry/base/blob/8e75d3f6497c8c327ab98d20575f928ace41c64e/.release/release-train.json) |

The one-train policy predates those carries
([#2504](https://github.com/basefoundry/base/pull/2504)); repeated warning-only
practice did not enforce that bound. The 1.11.0 amendment reconciles blocker 4,
Lifecycle step 5 and the legacy note; it does not retroactively approve earlier
carries or change the current 1.10.5 manifest.

All three releases read `immutable: false`. Enabling repository enforcement
does not retroactively make these releases immutable, and their assets can
change after a readback. Tag protection also differs: base-cli has an active
repository tag ruleset created after its v0.5.1 release, while both demos return
no repository tag ruleset. Organization rulesets are **not verified**. The tags
are unsigned although the three commits read GitHub-verified; neither that
verification nor unsigned SBOM/provenance declarations authenticate every
published artifact or remove future-mutation risk.

Upload provenance differs: base-cli and Beacon assets name `codeforester`, while
base-cli-demo assets name `github-actions[bot]`. PyPI base-cli 0.5.1 wheel/sdist
bytes match GitHub and are non-yanked at readback. The base-cli-demo version,
project and simple PyPI endpoints return 404; Beacon declares GitHub assets
only. No registry observation guarantees future immutability or availability.
The CLI checksum file covers its wheel/sdist only; the CLI-demo checksum file
covers wheel/sdist/compatibility text; Beacon's covers archive/SBOM/provenance.
Each checksum file omits itself, and base-cli's also omits its BOM row/SBOM.
The complete inventory anchor includes those omissions independently.

**A2 — limited blocker-3 treatment:** only for the carried
base-bash-libs-demo **v0.1.2**, the known
[#83](https://github.com/basefoundry/base-bash-libs-demo/issues/83) command-version
reporting defect is not a release-blocker-3 disagreement or carry disqualifier.
The released archive has `VERSION` 0.1.2 and `lib/beacon.sh` reports 0.1.0;
readback confirmed that file matches the exact tag source. No other version,
participant, defect or repository/tag/full-commit/artifact check is exempted.
The #83 fix and [#92's new release](https://github.com/basefoundry/base-bash-libs-demo/issues/92)
remain deferred beyond 1.11.0 and add no prerequisite. This documents the known
defect; it does not repair it or claim Base 1.11 compatibility.

### Delivery and retained authority

The single documentation PR uses `Part of #2915` and `--no-fixes`. After merge,
the evidence recorder links only the **merged** PR through Development or
`addCloseIssueReferences`, verifies #2915 remains open, records acceptance-time
gate (a), and obtains Ramesh's explicit acceptance linked to #2876 AC2 before
S1. Do not make that native link while the PR is open: its merge could close
#2915 before acceptance. Close #2915 only after evidence/acceptance and before
v1.11.0's empty-milestone preflight. On failure, Ramesh records terminal
disposition and chooses the close reason. Ramesh retains Ready, scheduling,
merge, publication and acceptance authority.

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

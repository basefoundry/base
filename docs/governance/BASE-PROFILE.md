# Base Governance Profile

This is the single binding-prose profile for Base's approved governance rules.
Numbered § references here refer to DESIGN unless another document is named.
[DESIGN](DESIGN.md) owns generic policy; [PLAN](IMPLEMENTATION-PLAN.md) owns
delivery, stages and verification. #2684 later adopts/extends this same profile;
its creation does not complete Stage 4. `base_manifest.yaml` is the future
authoritative structured-settings target under #2668, not a second prose profile.
No `base-profile.yaml` or unsupported manifest key is introduced. Existing
machine-read sources remain authoritative until reviewed replacements ship.
Using Base tooling/environment or its manifest does not itself adopt governance;
exact opt-in mechanics remain OPEN under #2668.

## Repository scope

Phase 1 covers the nine ecosystem repositories `base`, `base-cli`,
`base-bash-libs`, `base-demo`, `base-bash-libs-demo`, `base-cli-demo`,
`base-workspace`, `base-platform-tools` and `homebrew-base`, plus the supported
consumer `banyanlabs`. The organization `.github` repository supplies templates
and is not a product repository. PLAN inventories Projects/inheritance before
adoption; no local Project or enabled Issues is assumed where absent.

## Roles and identity

The configured Base convention is Codex as author/planner/implementer and Claude
Code as independent reviewer. It is a binding profile default, not a generic
two-vendor ceiling. The ecosystem independence default is `different-tool`;
`banyanlabs` uses consumer `fresh-session` and no required `governance/` directory.
Required unavailable tools mean wait or maintainer escalation, never same-tool
fallback when different-tool is required.

Check [the full artifact history](DESIGN.md#61-roles-and-reviewer-independence)
before assigning Claude Code. If no eligible reviewer remains, record why
each candidate is excluded. Ramesh may select a qualified third tool or
independent human, or defer. Ramesh can review only when personally eligible.
Keep the required human decisions and account controls in force.

For legacy artifacts apply [§6.1](DESIGN.md#61-roles-and-reviewer-independence)
and [§13.3](DESIGN.md#133-verdict-provenance). Only missing contributor
history alone can be settled by explicit maintainer selection. Keep the
gap visible in the [attended record](../github-workflow.md#legacy-authorship).
All known exclusions and isolation rules remain in force.

For a known earlier author only, the maintainer may instead use the
[selected prior-author procedure](../github-workflow.md#selected-prior-author).
Record the exception explicitly. Keep personal Ready, start authority and
PR reviews separate. The Base maintainer login is `codeforester`. Check
current repository admin permission separately from the receiving
author agent's attestation. Neither the shared login nor this check
proves who gave the instruction.

Example after an authorized transfer (replace bracketed identifiers):

```text
**Authorship**
Author: Codex:[model]
Assisted-by: Claude-Code:[original model]
Assisted-by: Codex:[model]
```

Handoff comment: “On [date] Ramesh authorized [link] the transfer from
Claude Code [model/session] to Codex [model/session] for [reason]. Both
authored requirements on [issue, Type, fingerprint]. Both tools are
excluded. Findings [links] stay open. Awaiting an independent reviewer.”
Use the PR identity in §6.1 for a PR transfer. An implementer change alone
does not transfer the issue.

Base applies [DESIGN §6.5](DESIGN.md#65-base-review-routing) only after
[recorded activation](IMPLEMENTATION-PLAN.md#activation-and-rollback).
Until then Codex requests the existing independent Claude Code loops.
After activation Codex records its own review on every issue and PR and
requests Claude Code on both when independence is required. Ramesh owns
risk reductions, disputes, exceptions, Done and publication. He also owns Ready
and merge, which he can delegate for a named batch under the
[human approval gates](#human-approval-gates).
The Base exception does not change consumer bindings.

Codex requests review from a fresh eligible Claude Code session. Apply
[the attended handoff](DESIGN.md#attended-handoff) to selected independent
reviews. The #2929 offline rehearsal supplies no live adapter. For now,
the operator transfers redacted material manually, verifies returned pins
and posts attributed comments through `codeforester`, shared with the author
and maintainer. Keep GitHub credentials away from the reviewer. No App key
is needed for either local transport. Test manual fallback under the same
isolation and disclosure limits. Stop if independence or safety is uncertain.

A reviewed profile could bind Claude Code as author and Codex as reviewer
for new work. Swap the inputs and results by role, preserve all prior
contributor exclusions and require fresh different-tool sessions. Neither
implementation nor live validation of this pairing is authorized here.

The shared account remains the attended path until separately authorized
cutover. Base 1.13 requires [verified operation by both tools](IMPLEMENTATION-PLAN.md#base-identity-pilot)
before release. Apply the [role and evidence limits](DESIGN.md#tool-identities-for-base-113).
Loss of a required identity pauses agent writes. Retain human control and
never fall back to shared credentials for agent operations after cutover.

Package 26 may change the posting identity only after its own decision and
verified readback under [PLAN §4.3](IMPLEMENTATION-PLAN.md#optional-capabilities).
Hosting is a separate decision.
The maintainer audits shared-account provenance and author resolution versus
maintainer override. A reviewer App alone separates only the publisher.
The author and maintainer remain indistinguishable while sharing an account.
No account name proves model/session identity.

Stage 1 uses shared-account comments. Later App reviews remain COMMENT-only with zero required approvals.
APPROVE, REQUEST_CHANGES and dismissal wait for a ruleset test/new maintainer
decision. App unavailability after the verified switch requires pause/escalation,
never an author session, general workflow token or shared machine-user substitute.
The profile does not claim the production App has passed that switch gate.

### Verifying issue edits on a shared account

For a decision under [DESIGN §5.4](DESIGN.md#54-returning-to-triage),
link Ramesh’s direct instruction and record the date, author, starting body
digest, Type, exact diff, rationale, impact, affected PRs and chosen path.
Use an attributable confirmation from Ramesh for that specific revision and
diff. If the original channel is private, preserve the evidence there and
obtain a public-safe confirmation. A shared login, agent summary, reviewer
agreement or silence alone cannot authenticate his decision. Reconfirm
directly if uncertain.

Before relying on the edit, compare the applied diff, record the resulting
body digest and check both contract fingerprints. A body digest identifies
the text including non-contract edits. #2842 owns the shared fingerprint
format. If the revision drifted, stop and have Ramesh reconcile the actual
change. Record separate authorization for a round restart and for resumption
when applicable.

### Issue self-review evidence

**Inactive.** Follow the [issue-start safeguards](DESIGN.md#starting-work-after-issue-self-review)
and complete the
[activation checklist](IMPLEMENTATION-PLAN.md#activation-and-rollback)
before enabling it. Only the trusted Base CLI reads this evidence.

1. Use the reviewed schema v2 switch on trusted main. Omitted or false
   keeps independent review. For rollout, change only the root manifest,
   changing `governance.self_review_enabled` from false to true on its
   existing line. Keep all four human
   approval gates unchanged. Review older clients and renew trust explicitly.
2. After independent approval, the maintainer posts one unedited decision
   on that PR in the format below and personally merges the approved head.
   Use the PR number, full head, current rules tree, numeric review ID and
   UTC expiry. Review, decision and merge must be in that order with distinct
   timestamps. The merge starts the grant. Retain the comment URL and merge
   SHA in the evidence. Verify actual authorship, reviewer independence,
   holds and any revocation before use. The shared account cannot establish
   identity or recover deleted comments. Stop if evidence is uncertain.
3. Verify the [review evidence](../github-workflow.md#checking-a-self-review)
   before personal Ready. The maintainer directs the agent once in interactive chat
   for the named issue. The agent checks current direction, scope and discussion,
   inspects readiness and runs start. No repeat prompt. Start repeats the
   GitHub reads before writing. Any drift stops the write. Report exceptions
   in chat and record the verified evidence without publishing private direction.
4. To suspend, merge a reviewed change setting the switch to false or
   removing it. Until that merge the switch remains unchanged. Stop
   affected work on drift or a hold. A new activation needs a new review,
   decision and merge. Never reuse a grant after rollback.

Use exactly these three lines for the enabling PR decision.

```text
Base self-review v1: enable basefoundry/base main PR #<number> at <head>
Maintainer: codeforester · scope: eligible issue and PR review · rules: v1@<tree>
Independent review: <review ID> · effective: merge · until: <YYYY-MM-DDTHH:MM:SSZ>
```

The reader follows the manifest history back to the enabling change.
It verifies the exact merged PR, latest independent review record and
specific decision. Unrelated tracker discussion has no effect. Missing,
edited or ambiguous evidence, changed rules or expired grants require
independent review. If the last 20 manifest changes or the first 100 PR
comments cannot establish the full decision, use independent review.

### Attended confirmation for issue start

Keep decisions and review evidence on GitHub. The shared account cannot
distinguish Ramesh from an agent. Under [ADR-0004](../decisions/0004-personal-ready.md)
a valid personal Ready event on Project #10 suffices for a directed start
when no delegation or other uncertainty applies. For eligible self-review,
the maintainer judges eligibility before personal Ready. This accepts the residual
risk of mistaken or malicious impersonation. Suspend this path on doubt.

Follow the [start procedure](../github-workflow.md#confirming-the-evidence).
The [temporary v1.13.0 direction](https://github.com/basefoundry/base/issues/3006#issuecomment-8246888021)
requires an operator check before each named start. It leaves ADR-0004
and Ramesh’s Ready and merge decisions intact. The earlier v1.12.0
delegation ended at publication. Retain attended review for Ready events
in the same second when ordering is uncertain.
Only Ramesh can answer an exception prompt at a trusted terminal. Agents must
never type, simulate, pipe or relay the answer. Stop if direct confirmation is
required but unavailable. A terminal cannot authenticate a person. Never
waive a failed check. Review the prepared record before posting. Keep private
instructions private. No local evidence files are required.

### Human approval gates

[DESIGN §14.7](DESIGN.md#147-human-approval-gates) defines when an agent may set
Ready or merge. Base's gates live in its own `base_manifest.yaml`, under
`governance.human_approval_required`. While that section is absent, every gate
counts as `true` and both actions stay with Ramesh, except under his temporary
v1.12.0 decision ([DESIGN §14.3](DESIGN.md#143-override)). Read the file on current
main to see the mode. No document states it.

**What always needs Ramesh in Base**

| Area | Examples |
| --- | --- |
| Workflows and rulesets | `.github/workflows/`, branch rules, required checks |
| Credentials, security and trust | Secret handling, `SECURITY.md`, `cli/python/base_trust/` |
| Installers | `install.sh`, `bootstrap.sh`, setup and update paths |
| MCP | Any change to the tools or permissions an MCP server offers |
| Gates and protected paths | `governance.human_approval_required`, and the protected paths list, which protects itself |
| Governance | `docs/governance/`, `governance/`, `AGENTS.md`, with the exception below |
| External contributions | The merge of a PR from outside the project |
| Decisions | Accepting a decision record, risk reductions, exceptions, overrides, Done |
| Releases | Every publication, tag and release artifact |

The examples help a reviewer. The exact paths are in
[`governance/protected-paths.txt`](../../governance/protected-paths.txt), and
[`basectl gh pr protected-paths`](../github-workflow.md#protected-paths-check)
compares a PR with them. Some rows have no path, such as a ruleset edited on
GitHub, so a clean result does not replace this table.

**Governance exception.** Until Ramesh completes the #2989 review, direct
instruction for a named governance action covers that action alone. Verify
§6.5 review, both actors’ effective rights and current revocation evidence.
The exception excludes work that touches any other reserved area.
The shared login alone cannot support live delegation.
Apply [DESIGN §11](DESIGN.md#11-decision-records) to pending governance proposals.
He also approves the exact PR that changes the protected paths list. After that
review, all governance work needs his own approval again.

**How to stop.** Ramesh says "stop delegation" in any channel. Agents stop before
the next Ready or merge, leave unfinished work as it is and report what is open.
The stop holds until he gives a new direction.

**How to go back.** Open a PR that sets the gates to `true`. Ramesh approves and
merges it. Check the gates on main afterwards. Work that was already merged stays
merged. If a delegated merge caused harm, revert it through the normal PR loop
and record it on [#2989](https://github.com/basefoundry/base/issues/2989).

**Trust after a gate change.** Changing a gate changes the manifest digest, so an
existing local trust approval stops matching, even with a compatible Base version.
Review the manifest and approve it again as described in
[Upgrading Base](../upgrading.md#readiness-trust-and-recovery) before running
`basectl test base` or other manifest commands.

**What this does not do.** Agents and Ramesh share `codeforester`, so GitHub
cannot tell them apart and does not enforce the gates. This is a limit on what an
agent is authorized to do, not a technical barrier. #2978, #2986 and #2987 cover
a separate agent identity.

## Status writers and audit

During the Stage 1 pilot, account for every existing writer and record unexpected
transitions. The accepted baseline records these writers and observations:

| Current writer | Observed behavior |
|---|---|
| basectl gh issue start | Sets In Progress unless --no-project is passed. |
| basectl gh project issue set-fields --status | Manual Status mutation. |
| .github/workflows/project-intake.yml | Runs on issue opened, reopened and closed. It sets Backlog for opened/reopened issues and Done for closed issues, overwriting the current Status whatever the close reason. |
| Base Project built-in workflows | Five workflows remain enabled: Item added to project; Item closed; Pull request merged; Auto-close issue; Auto-add sub-issues to project. Pull request linked to issue is off on every Base Project. Verify the enabled workflows' Status effects in the pilot rather than inferring them from their names, including when an existing issue with a native GitHub status is added later. |
| Pull request linked to issue | Ramesh disabled this workflow on every Base Project on 27 November 2026 (Appendix E, decision 31). Its configured value was In Progress, but github-project-automation changed #2706 from In Progress to In Review on 23 November and #2711, #2714 and #2712 from Ready to In Review on 27 November. Removing #2712's PR closing reference moved it from In Review to In Progress. These writes followed PR creation or description edits by 3–9 seconds despite the UI's sync setting being off; the evidence is recorded in #2719. The API exposes the workflow's enabled flag, but not its configured value or a toggle mutation. |
| GitHub issue status and Sync with issue status | GitHub's native issue status is a separate issue property in public preview, distinct from Base's Project Status. Native issue status and status sync are not authorized Base Status writers. Sync stays off on every Base Project and is checked in the UI because the API does not expose it. During Stage 1, find unexpected Status changes by actor github-project-automation, not by wasAutomated: the observed timeline events report false for that flag. |

Keep Pull request linked to issue and Sync with issue status off. Enabling
either requires a maintainer decision and DESIGN amendment. The other five
built-in workflows remain enabled subject to behavior tests/audit. These
observations do not claim a fresh UI rehearsal of each workflow or sync flag.
Apply [DESIGN §5.2](DESIGN.md#52-status-derivation-and-ownership) to
all required slices. The maintainer owns non-PR exceptions and corrections.
Keep the existing writers and audit controls while O15 remains open.
[DESIGN §14.7](DESIGN.md#147-human-approval-gates)
decides who sets Ready. The Risk field alone delegates nothing.

## Metadata and current sources

Base uses native Types Task/Bug/Feature and exactly one branch-routing category
label (`bug`, `enhancement`, `documentation`, `ci`, `security`). Category and Type
are separate; no Feature rename or Type-based branch migration is selected.
Shared Project defaults/options live in `cli/python/base_github_projects/project_model.py`;
`.github/base-project.yml` supplies repository-specific Areas/Initiatives/defaults.
Do not duplicate these in new catalogs. `github.pr.required_sections` in
`base_manifest.yaml` remains the current PR-body contract. The legacy
`.github/base-review-policy.yml` reader remains until #2668 ships compatible
replacement/deprecation. Base's schema v2 root sets
`governance.self_review_enabled: false`. Independent review continues.
The omitted `human_approval_required` mapping keeps all four human gates
in effect. Broader settings and display remain with #2668.

Base Project #10 completed #2704's issue-field cutover at
`2026-11-26T13:03:23Z` (PR #2710, `da93ba7b`). The Risk-record-only population
includes the 26 in-flight issues listed in
[#2704 S3 step 8](https://github.com/basefoundry/base/issues/2704#issuecomment-7243136346).
The four record-only categories and overriding genuine Ready-assessment rule
remain DESIGN §7.1; do not use record-only history as review-intensity evidence.

Base Project #10's Legacy-field exception requires deletion before v1.11.0,
after final export/readback proves zero Legacy-only values, mapped mismatches
and unmapped Priority/Effort options (#2732). This is an approved deletion
condition, not a claim that this S3 task executed it. Other repositories retain
Legacy fields for one release after their migrations. Rollback has one home in
the [workflow runbook](../github-workflow.md#rollback-after-issue-field-migration).

**One-time Start date backfill — #2745.** Keep existing values. For a completed closed issue with no date, use the UTC date of the earliest authored commit across merged closing PRs; otherwise the earliest authored commit on the earliest-merged referencing PR; otherwise the issue's creation date. For Not planned/Duplicate use the UTC close date by convention; this does not mean work began, so Start-date metrics exclude those issues. Record the source PR/commit/authoredAt or fallback and reason. Failed/truncated reads are not evidence of absence. This applies only to the one-time snapshot plus accepted delta through Tfinal; later closures get no Start date backfill. Risk provenance/usage follows §7.1, and all closed-issue field writes follow §5.2's no-defaults/direct-field condition.

Current field-source behavior and its future removal condition:

Each repository's `.github/base-project.yml` field-source setting tells `basectl` and Project Intake which fields to use:

- **Not set (default):** preserve current behavior. Priority and Size come from Project fields; no Risk tier or dates are read. Other `basefoundry` repositories remain here until their own migration.
- **Issue fields:** Priority, Effort, Risk tier and dates come from issue fields.
- **Project fields (rollback only):** Priority and Effort come from the legacy Project fields; Risk tier and dates continue to come from issue fields.

Only Priority and Effort have homes in both systems. Risk tier and dates have no Project-field counterpart; whenever the setting is set, readiness requires Risk tier in both the issue-field and rollback states. `basectl repo configure` writes the issue-field setting for a new repository configured from the migrated template, whose Project has no Priority or Size fields. The Project-field path is temporary: after Stage 4, a later release removes it once all eleven repositories use issue fields; the preceding release carries the deprecation note. Until then, two code paths and their tests are accepted. Do not auto-detect organization fields, switch all repositories at once, or write both homes.

## Historical metadata exceptions

The bounded #2745 title exception carried from DESIGN §4.1:

**One-time closed-title exception — #2745.** For Base's snapshot plus accepted delta through the recorded Tfinal cutoff, match prefixes case-insensitively. Remove `docs:`/`documentation:`, `fix:`/`bug:`, `feat:`/`feature:`/`enhancement:`, `ci:` and `security:`. Normalize category labels first under §10.3; add/read back a missing matching category before removing its prefix, but keep an existing different single category. Capitalize the first remaining letter after a direct-prefix removal, except a leading code identifier (file/path, command, function, flag, package or repository name), which the proposal flags and preserves exactly. Rewrite a scoped prefix to its scope, for example `fix(workspace): X` → `workspace: X`, also for scoped chore/test/refactor forms; preserve scope and remaining text. Keep unscoped area-style `release:`, `README:`, `community:`, `packaging:` and `test:`, `refactor:`, `chore:`. Export every old/new title. This supersedes Appendix E decision 5's closed-title default only for the one-time migration; new/open title policy and PR titles are unchanged. #2689 retains its own title scope. The nine repository-local cleanup issues listed in #2745 retain their separately approved procedures and local adoption prerequisites; decision 38 retires their mandatory Stage 4 scheduling/gating, not the safety rules (Appendix E, decision 34).
The current prospective title rule is DESIGN §4.1. No cleanup runs in S3.

Generic label and retirement rules remain in DESIGN §10.3. Base's retained mapping is type:feat to Feature; type:fix to Bug; type:chore to generic Task; and type:docs to generic Task because GitHub has no Documentation Issue Type. Retain the separate documentation category label where applicable. If a valid Type is already set and conflicts, do not overwrite it automatically: keep the label and send the issue through human Triage.

Map area: docs to the current Area Docs and area: runtime to Runtime. There is no current Area named Release or Community, so area: release and area: community have no automatic mapping. Keep those labels and current Area values on open items until package 22 supplies an approved active option or a maintainer selects an existing valid Area with a recorded rationale. Then remove the legacy label. Stop assigning retired labels, remove them from open issues after mapping, and preserve their associations on closed issues. Do not delete a repository label if that erases closed-issue history.

**One-time encoded-label exception — #2745 (Appendix E, decision 34).** Remove `type:feat`, `type:fix`, `type:chore`, `type:docs`, `area: docs`, `area: runtime`, `area: release` and `area: community` from all Base issues in the checked population, open or closed, then delete those eight definitions only after repository-wide readback shows no issue carries them. Export every assignment and each definition's name/color/description. A type label comes off only after the correct category exists and is read back. Remove area labels whatever the current Area, without Area remapping or a package 22 dependency. Preserve a closed issue's existing single category; add a missing category or reduce several to one using merged PR branch prefix, category-named title prefix, issue content and then legacy type label, in that order. Category and native Type remain separate; do not blindly turn a fix/chore label into a category.

There are no direct forward PR edits. The accepted indirect exception is deletion of `type:chore` from closed PR #2454 when its definition is deleted; export/read back its labels. Stop deletion on a newly discovered PR impact. Restoration of #2454's exported label is the sole rollback-only direct PR write, and rollback label events enter the pacing budget. No replacement `area: community` label is created: use Project Area and `adoption support` for adopter-facing gaps. Every other retirement still preserves closed-issue history.

The same historical exception and §4.1 title cleanup cover the nine D7 repository-local trains (their mandatory Stage 4 scheduling/gating is retired by decision 38): base-cli#517, base-bash-libs#587, base-demo#375, base-cli-demo#64, base-bash-libs-demo#87, base-platform-tools#18, base-workspace#22, banyanlabs#90 and homebrew-base#98. Their own adoption/configuration and maintainer directions remain prerequisites. This covers the four named area labels in base-cli/base-bash-libs and `type:ci`/`type:enhancement` in banyanlabs; unknown encoded labels need an explicit disposition. #2745 writes only to Base, and its 25-issue D2 Type override does not transfer to those repositories.

Project-option retirement follows DESIGN §10.3; Base's specific Legacy deletion condition is above.

Dependabot's generated python:uv label is not an exception to the flat-label rule. Override it in base-cli/.github/dependabot.yml with the existing plain dependencies label; verify that config in its own migration.

First-party sub-issue guidance is at most one parent/child level and no
grandchildren. This is guidance only, without an enforcement check or consumer
default. Initiatives use durable documents, not artificial issue hierarchy.

## PR navigation

GitHub's native linked-pull-request view shows only GitHub links; a `Part of` reference alone does not put a PR in that view or the Project's "Linked pull requests" column. A one-PR `Part of` issue has no native PR link before merge; the after-merge step in §8.2 makes the merged PR appear in its Development section and the column. On 28 November 2026, Ramesh narrowed the dashboard gap accepted in #2719 to issues with more than one PR (#2727; Appendix E, decision 32). The gap remains accepted for multi-PR issues. Native column visibility is not a prerequisite for the linked-PR process-miss signal in §5.2 or the every-slice evidence rule in §8.3: both use §8.2's description-based association, including open `Part of` PRs.

## Required checks and security evidence

Read-only ruleset #17646120 on 17 December 2026 requires
`base/issue-branch-policy` and `Core product validation`. It permits squash merge,
requires zero approving reviews and does not yet require conversation resolution.
Its strict required-status-check flag is false; legacy branch protection reports
strict true with no named contexts. Neither snapshot replaces the independent
review/manual integration gates in DESIGN §§8.5–8.6.

The 27 December 2026 preflight for #2674 found thread resolution off in
both active default branch ruleset 17646120 and classic main protection.
Both required zero approvals. The ruleset allowed squash only with no bypass
actors. Classic protection enforced admin coverage and stale-review dismissal.
Repository auto-merge was disabled. Branch naming ruleset 18969101 is separate.
Only the default branch ruleset's thread flag is in scope. Follow the
[controlled change and thread audit](../github-workflow.md#conversation-resolution-on-base-main)
and check [#2674](https://github.com/basefoundry/base/issues/2674) for dated
readbacks and an actual PR exercise before relying on GitHub enforcement.
Keep zero approvals throughout. [DESIGN §14.7](DESIGN.md#147-human-approval-gates) decides who merges.

`tests.yml` always reports the aggregate. Require successful classification,
`stability-compatibility` and `security` on both routes. Full validation requires
`python` (the matrix), `bats` and `integration` to succeed and `documentation`
to skip. Only the [verified documentation route](../testing.md#documentation-only-pull-requests)
reverses those four expectations under [DESIGN §14.5](DESIGN.md#145-branch-protection).
macOS smoke and both Ubuntu provider variants run on the full route and
skip on the documentation route. They retain separate advisory reporting.
Scanner
and test lane names are not independent required contexts merely because they
run. Preserve all underlying lanes and represent future mandatory lanes in the
aggregate. #2838 must review any alternate CodeQL merge-rule/context architecture
before departure from this stable interface. This document mutates no ruleset.

The repository API reports Dependabot security updates, secret scanning and push
protection enabled and Discussions available. These settings do not prove CodeQL
coverage. No checked-in CodeQL workflow is present in the baseline; the default-setup
API reports `state: not-configured`. Its returned `actions`/`python` language
defaults do not prove scanning. The analyses API returned HTTP 404 with a scope
diagnostic, so analysis results and actual PR/fork
coverage were **not verified**. #2838 owns setup/coverage evidence; CodeQL remains
the approved requirement in DESIGN §17.1. Existing scanner lanes remain mandatory.

**Scratch App evidence — #2698:** The tested App is owned by basefoundry; the baseline is repository Contents read, Issues write and Pull requests write, plus GitHub's implicit Metadata read and no other granted permission. The tested installation was limited to private basefoundry/app-scratch, with webhooks off. Its installation token was limited to one repository and expired after one hour; the test could read public repositories and public Project #10 as an anonymous reader but could not write Project fields because it lacked Projects permission. See [Claude's scratch-App results on #2698](https://github.com/basefoundry/base/issues/2698#issuecomment-6973635209). These facts describe the test installation, not untested production setup.

With that baseline, the App can post issue/PR comments, edit its own comments, submit COMMENT reviews with inline findings, reply to review threads, and add/remove needs decision. It cannot resolve or unresolve review threads with these permissions. GraphQL viewerCanResolve returned false even when resolution succeeded after broader access; do not rely on this field. Adding Contents write allowed resolution, but also allowed code pushes and converting a PR to draft; therefore Contents stays read-only. Baseline tests refused merge and push; merging with broader permissions was not tested.

**Not verified/activation gates:** The scratch test did not establish required-review-rule behavior, private-key storage, production publishing, provider credentials, fork behavior, the unavailable-App fallback, or a comparative test against GITHUB_TOKEN/machine-user accounts. Treat these as open implementation security gates, not verified capabilities. Pin workflow actions/tools where possible; cap usage; record actor, tool/model, commit SHA, prompt/rule version and outcome without storing secrets or unnecessary private data. No automated fix runs until a separate trusted trigger, isolated environment, no-secret/no-network policy (unless reviewed), patch validation, independent review and maintainer gate are approved.
These are the historical scratch-test observations, not a new production test.
Keep policy prohibitions separate from technical permissions. The original
[scratch results](https://github.com/basefoundry/base/issues/2698#issuecomment-6973635209)
and [immutable source](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#146-automated-review-and-fix-security--decided-baseline-proposed-implementation-architecture)
preserve provenance. Broker, publisher and gateway architectures remain proposals
with #2580/#2581/#2785, not selected implementations.

## Dogfooding and trust preflight

A second laptop runs only released Base from Homebrew, never a source checkout,
for Bleach, BankBuddy and similar work. File a discovered Base problem there and
fix it on the main machine. Intentional dogfooding names BankBuddy, Bleach and
Blend; deferred consumer evidence stays deferred in PLAN, never assumed tested.
Workspace commands preflight the whole selected set for trust, manifest validity
and eligibility before any execution, announce each project and summarize through
the shared preflight helper/contract test. A skipped or untrusted consumer is not
successful evidence. PLAN package 17 records baseline limits, historical review
estimates, exact targets and proof boundaries; governance samples do not replace
controller/test-bed/independent-adopter claims.

## Current command and platform boundaries

**Attended cleanup after merge.** Base requires the
[PR-scoped procedure](../github-workflow.md#cleaning-up-one-pr) for every
merge. Use `basectl gh review prune`, `basectl gh worktree prune` and
`basectl gh branch prune --remote`, each with the same `--pr <number>`.
[Verified selectors](https://github.com/basefoundry/base/issues/2935#issuecomment-8118784914)
supply the mechanism. The 27 December 2026 decision on
[#2935](https://github.com/basefoundry/base/issues/2935) sets the following limits.

- Check #2935 for the independently reviewed S1 governance PR merge and
  Ramesh’s dated explicit acceptance of standing cleanup authority. Record
  both events and the later effective point there. Until both are evidenced,
  [D2](https://github.com/basefoundry/base/issues/2752#issuecomment-7372067044)
  permits only eligible review disposal. Implementation, origin and tracking
  removals require separate authorization. Ready, CI and agreement on the
  procedure cannot substitute for acceptance.
- From the later event, an attended agent may also apply verified merged-only
  removals of the selected implementation checkout, local branch, repository
  origin branch and direct tracking ref without per-merge permission. All
  preview, identity, coverage, lease, hold and reporting rules still apply.
  Ramesh owns exception decisions. Preserve uncertain artifacts and hand off
  the PR, evidence, reason and next safe action without automatic retries.
- On unsafe behavior, suspend expanded authority immediately, preserve
  evidence and revert to D2 plus separate authorization for other removals.
  Escalate to Ramesh before resuming.

`basectl export-context [project]` bundles tracked `.ai-context/` as Markdown/ZIP,
supports `--project`, `--workspace`, `--format`, `--output`, `--print` and
`--list-files`, and defaults to the cache root. Today `--output` may be inside
the project; it does not invoke an AI CLI. Base's duplicate summaries are dated
frozen snapshots; README/INDEX/WORKFLOWS retain live canonical navigation,
DECISIONS stays maintained pending accepted migration, and operational prompts
stay live. No routine issue/PR context refresh, separate assessment, checkbox,
no-impact explanation or snapshot-version synchronization is required. Keep the
direct context-path impact rule and canonical documentation duties. Existing
historical links stay untouched; specific validation exceptions require evidence
and review, never a directory-wide bypass. See DESIGN §12.9.

#2686/#2687 generation and #2627 tracked-pack seeding are closed Not planned.
Preserve the current bundle through the governance rollout; #2875 owns later
compatibility-reviewed retirement and #2688 cleanup after released/verified
retirement and required migrations. These later gates do not delay v1.11 relief.

`basectl release notes --version <version>` is read-only changelog extraction.
Issue #2670, package 5, adds assembly separately from #2572 PR-entry validation
and #2679 decision-link checks. It does not change the existing extraction mode.

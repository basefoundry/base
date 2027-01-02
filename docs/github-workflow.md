# GitHub Workflow

Base uses GitHub Issues as the public product backlog and Git worktrees for
parallel pull request trains. This page captures the repository workflow so
humans and AI-assisted development agents follow the same rules.

## Pre-Edit Workflow Gate

Before modifying Base files, classify the request.

For internal implementation work in `basefoundry/base`, do not edit on `main`. Create
or choose the GitHub issue, set the required Project metadata, move Project
`Status` to `In Progress`, create the issue branch and dedicated worktree, and
verify the active branch is not `main` before editing files.

External fork contributors may use the ordinary issue-backed fork/branch path
in [First External Change](contributor-first-change.md); they do not need Base
tooling or a local worktree. Required-check compatibility for that approved
policy is tracked in #2840; current validation/security gates remain in force.

This gate does not apply to read-only investigation, design-only discussion, or
requests explicitly scoped to local-only/no-PR work. If the scope changes into
issue-backed implementation work after edits have started, stop, create or
choose the issue, move the work onto the issue branch/worktree, and then
continue.

### Base issue preflight

From the trusted Base installation, check the linked Project #10 before
requesting review and again before starting. Both commands are read-only.

```bash
basectl gh issue readiness 2896 --repo basefoundry/base
basectl gh issue readiness 2896 --repo basefoundry/base --mode before-start --format json
```

The default `before-review` mode accepts an open Triage contract without
a verdict. Follow [DESIGN §4](governance/DESIGN.md) in order. Include
numbered outcomes, scope, affected areas, ten impact dispositions, explicit
AC references in validation, resolved questions, the ordered plan with
`#### Delivery slices` and `S1 — outcome`, and Authorship credits. Include
reproduction and regression evidence for a Bug and a rejected alternative
for a Feature. Reviewers judge adequacy. Set native Type and assignee, Project
Status and Area, Priority and Effort at their configured sources, and a
current Risk assessment when the field source is configured. Initiative
and dates are optional. A record-only Risk value cannot establish readiness.

Use native blocked-by relationships. For each open prerequisite, document
its effect on a separate line in the issue body, for example
`Blocked by #123 (implementation): consumes the merged API.` or
`Blocked by #123 (review): acceptance criteria depend on that decision.`
Use `owner/repo#123` across repositories. Missing or ambiguous scope stops
both modes. Only an implementation prerequisite may remain open for review.
A reference alone does not add a dependency.

`before-start` also requires an open Ready issue, satisfied dependencies,
attributable maintainer approval and current independent review unless the
[verified self-review route](#checking-a-self-review) applies. The existing
[9 December transition](governance/DESIGN.md#6-issue-review-loop) preserves
verified original contracts without retroactive conversion, an invented
verdict or renewed expiry. A material change or maintainer Triage return
requires fresh review. Verify each lightweight edit against its prior and
resulting revision. Never renew the original review date through edits.
Urgency and a Low risk tier do not waive independent review.

A successful check grants no implementation authority. After explicit
direction, `basectl gh issue start` repeats the checks before writing. It
rejects Project bypasses, verifies In Progress and preserves an existing
Start date. If write or readback fails, inspect Project #10 and the native
Start date, reconcile any partial change with the maintainer and confirm
the live contract before proceeding. Never infer permission to rerun a
partially completed start. No branch instructions are emitted on failure.
Future intake automation can call the read-only `issue_readiness.evaluate`
with a fresh evidence snapshot. It must keep human decisions separate.

#### Checking a self-review

Until [activation](governance/BASE-PROFILE.md#issue-self-review-evidence),
use the independent route. For example, a policy change needs a fresh
independent reviewer and the [normal verdict](#review-and-change-checks)
even after activation. Never convert an independent review in progress.

For new routine work after activation, use one unedited author comment.
This synthetic example shows the exact order. Substitute the live issue,
Type, fingerprint, author, session, rules tree, UTC comment date and evidence.

```text
Self-review: Feature #42 at <v1 fingerprint>
Author: Codex:<model> · <session UUID>
Rules: v1@<rules tree OID>
Date: 2026-12-28
Risk: Medium — only the reader exit status changes
Scope: single internal CLI reader
Reversal: revert the reader change
Checks: PASS https://github.com/basefoundry/base/actions/runs/123 — success and failure covered
Independent triggers: none
Findings: none
Self-review result: Ready
```

Use Low or bounded, reversible Medium only. The initial route requires a
single credited AI author, a new unchanged issue filed through
`codeforester`, one comment, no prior
Ready cycle and no contrary evidence. Keep independent review for other
histories, CI, security, urgent, breaking or external work, and the
Development Governance, Security & Trust, Release & Distribution and
Provisioning areas. Also exclude the legacy CI, Security, Setup and Packaging
areas and the `area: release` label. Apply every [§6.5 trigger](governance/DESIGN.md#65-base-review-routing)
even if metadata fails to identify it.

The maintainer checks the decision, current rules, actual scope, authorship, linked
passing deterministic checks, coverage, reversal and findings before setting
Ready personally. A fresh review must precede Ready and be under 30 days old.
The maintainer directs implementation once in interactive chat for the named issue.
The agent checks that direction and the full discussion, inspects readiness,
then runs `basectl gh issue start <number>` on a clean result. Start rereads
the evidence before writing. Verify readback and record the public evidence
on the issue. Never publish the private direction. There is no terminal
challenge or repeated authorization for this path.

Stop and surface later discussion or uncertainty to the maintainer in chat. Ask
only about the exception. A chat response cannot waive failed checks.
Multiple comments fall outside this self-review format and require independent
review. Reassess the PR separately and pause on risk or scope growth.

#### Selected prior author

Use this Base issue route only under [DESIGN §6.1](governance/DESIGN.md#61-roles-and-reviewer-independence).
Normally an uninvolved reviewer returns the independent verdict. The [legacy selection](#legacy-authorship)
cannot qualify a known prior author. Never combine these routes. For a known former author,
check the original revisions, handoff and contributions. Compare tools
case-insensitively using the [trusted families](../governance/tool-families.v1.json).
An earlier Claude author may review a Codex revision only by explicit
selection. Claude Code editing that revision disqualifies the family.
ChatGPT cannot review a Codex revision this way.

1. Verify personal direction, actor authority, scope, isolation and the full
   history. Preserve earlier credits and advice. In v1.13 the receiving
   author agent may attest a direct voice or typed instruction. Human origin
   remains unproved. An agent relay cannot create a decision. Stop on
   contrary evidence or uncertainty, including uncertain revocation.
2. After the handoff and revision, post the decision before review. Supply
   its link and verified evidence to a fresh selected reviewer. Keep the
   existing review limit. The reviewer judges substance and confirms every
   disposition. Preserve the actual report, evidence and findings. Earlier
   advice remains advisory. Require a fresh review when the evidence cannot
   support an explicit current verdict. Never promote, re-date or infer one.
3. For a qualifying result relay the actual reviewer record separately.
   Check the pair before personal Ready. Recheck before a separately directed
   start. A hold, unresolved finding, change, stale evidence or lost access
   stops the route. Do not delete evidence or bypass a refusal.

**Record format.** Use two unedited, visible comments via the configured
shared account. Each contains the exact header below on its own first line
and one JSON object. No extra keys, duplicates, Markdown or surrounding
prose. The operator checks provenance and the full report separately.
The checker reads the configured maintainer's repository permission,
not an identity supplied by issue text. A false attestation may escape
detection. GitHub comment deletion can obscure history.

- `Base selection v1` binds `repository` (`basefoundry/base`), integer `issue`,
  `type`, `fingerprint`, `body` (raw UTF-8 SHA-256 hex), `handoff` (same-issue
  comment URL), `handoff_digest` (same digest method for that comment),
  `prior` (earlier Author credit), `current_contributors` (array of current
  tool:model credits), `author`, `reviewer`, `reporter` (receiving author),
  `maintainer` (profile login), `reason`, `scope` (`issue-review`),
  `direction` (`direct-attested`), `issued`, `expires` and boolean `revoked`.
  Use `tool:model · session-uuid` for author, reviewer and reporter.
- `Base verdict v1` binds `decision` (selection URL), the same `reviewer`,
  `body` and `fingerprint`, boolean `isolated`, `risk`, `findings` (ID to
  resolved or withdrawn, empty object for none), `result` (Ready only for
  approval), `report` (verbatim R4 assessment including the round and
  limitations) and `reviewed` (original result time). Use UTC seconds ending
  in Z. The original time controls freshness. No repost renews approval.

The checker accepts one unambiguous pair for the current revision and
no later discussion. A new revision requires a new decision and review.
Keep earlier records intact. Include
the actual report in the verdict record. Check round limits, any extensions,
all dispositions and the original time against reviewer output. Never
interpret report prose as structured proof. Preserve
all findings in the review history. Stop and reconcile conflicting records
or subsequent comments with the maintainer. Keep other review routes,
personal Ready and start checks in force. See the synthetic
[record examples](../tests/test_prior_author_selection.py).

#### Confirming the evidence

Before personal Ready, Ramesh checks the current risk, reviewer eligibility
over the full history, findings, authorized edits and their materiality.
Before starting, the operator reads the entire discussion and checks for
holds, objections, attribution doubts and changes. Stop on doubt and ask
Ramesh. A shared login cannot prove identity. An eligible personal Ready
on Project #10 supplies procedural sign-off without another prompt.

For example, if Ramesh directs work on #123 and #124, inspect each with
`basectl gh issue readiness 123 --mode before-start --format json` using
its own number. Run `basectl gh issue start 123` only when beginning #123.
Repeat separately when beginning #124. Never use start for inspection.

Both readiness modes leave stdin untouched. In before-start JSON,
`data.readiness` is `ready`, `not_ready` for failed checks or
`needs_confirmation` for human judgment. For example, a later question
requires the maintainer to assess it. For independent and historical review
exceptions, only start can ask at a terminal. Review
the body digest, Type, Ready event, risk, review result, later discussion and
edit chain against GitHub. Never confirm an unresolved hold or objection.
Resolve failed checks before trying again.

For [directed v1.13.0 starts](https://github.com/basefoundry/base/issues/3006#issuecomment-8246888021),
the operator checks Ramesh’s interactive implementation direction before
**each** issue. It must name the issue or a finite list. Verify the open
issue still belongs to v1.13.0 and check for revocation, publication of
v1.13.0 or activation of a permanent reviewed mechanism. Any of these
ends the temporary direction. The ordinary [personal Ready policy](decisions/0004-personal-ready.md)
continues independently. A tracker comment alone grants no CLI authority.
Keep direction separate from issue discussion. The CLI checks evidence
and rereads it before writing. It cannot verify a conversation.

For example, given an explicit direction to implement #123 and #124 in
v1.13.0, start #123 as above if eligible. Before #124, repeat the operator
checks and read-only inspection. Stop if direction expired or was withdrawn,
a dependency reopened, approval expired, the contract changed or a hold
appeared. Do not carry the first result forward. Surface exceptions in chat.
Never answer a human-only terminal prompt for the maintainer. Stop on
uncertain write or readback and
reconcile the Project before any retry.

Apply the [temporary decision](#if-you-act-under-the-temporary-v1120-decision)
at the time of the Ready event, even after expiry. The window opened at
05:40:08 UTC on 28 December 2026 and ended with [v1.12.0 publication](https://github.com/basefoundry/base/releases/tag/v1.12.0)
at 14:30:54 UTC that day, before the calendar deadline. Treat the entire
publication second as uncertain. Later personal events need no exception
solely for that decision. Reject conflicting delegation records. During its window,
the named issues, scope change and possible new release preparation work
require attended checks. If no record exists, Ramesh may confirm only
that he set Ready himself. A known delegated transition needs one unedited
[record](#records). Ramesh verifies the authority, event, links, checks,
risk and verdict before answering. Reject missing required evidence,
conflicts, stale or repeated records. Reconcile any unexpected transition
before starting. Agents never answer for him. See the
[attended confirmation policy](governance/BASE-PROFILE.md#attended-confirmation-for-issue-start).

Use the following lines in the independent review comment, replacing
placeholders with the actual issue, model IDs, session UUIDs and versioned
digest. The human-readable review and the §6.1 eligibility record still
belong in the comment. End with the verdict. Use `All findings resolved.`
instead of `No findings.` only after actual verification.

```text
Feature #123 · High risk
Author Codex:<model> · <author-session>
Reviewer Claude-Code:<model> · <reviewer-session>
No findings.
Verdict: Ready at v1:sha256:<digest>
```

This reader recognizes the active shared-account relay format, including
the GitHub creation date. It uses the 30-day period until configured
overrides ship under #2668. An unsupported record requires reconciliation.
Preserve previous verdicts and obtain a supported review when necessary.
For an issue in the Risk cutover population document a genuine assessment
on a separate line, e.g. `Risk assessment: Medium`, matching the current
native field. Never treat a historical record-only value as an assessment.

For each lightweight edit retain the exact §5.4 diff and decision. Include
these lines in one unedited issue comment, binding the GitHub edit ID and
both complete body digests. Existing-set decisions omit Old and New.

```text
Lightweight edit <GitHub UserContentEdit ID>
Reason: <why the change preserves meaning>
Authorization: <public-safe reference to the maintainer decision>
Before: <original body SHA-256>
After: <resulting body SHA-256>
Old: <original versioned fingerprint>
New: <resulting versioned fingerprint>
```

Record a dispute with `Challenge: <requirement>`. Restoring continuity
requires a later `Continuity restored: <challenge comment URL>` with a
`Rationale: <reason>` line, followed by the reviewer's separate
`Reviewer acknowledgment: <resolution comment URL>`. Material changes
and unresolved findings require fresh review. Confirmation cannot waive
these steps. The CLI checks recorded facts mechanically and leaves the
meaning of free text and attribution to the maintainer.

The read-only command writes nothing. The authorized start command
rechecks the whole snapshot just before writing, even without a prompt. After successful readback it
prints a public-safe record on stderr for posting on the issue. Never
reuse a past response for a different invocation. There is no unattended
confirmation option.

## Legacy authorship

Use [DESIGN §13.3](governance/DESIGN.md#133-verdict-provenance) for issue
and PR ownership. For example, original Assisted-by credits in the order
ChatGPT then Codex give the first signer ownership absent a clear Author.
A documented transfer changes the current Author. Keep both raw credits.
A reordered copy cannot establish original order. When the original is
missing, record the maintainer’s designation without inventing an author.
Current bodies still need one Author.

Compare **every** contributor using the [trusted families](../governance/tool-families.v1.json).
Each row is one family. Changing spelling or model cannot restore eligibility.
Unknown tools block reliance. The author edits and reviewers comment only.

For missing legacy history, keep a line `Legacy history: incomplete` in
Authorship. If this alone prevents review, the maintainer’s explicit choice
is sufficient and final under [§6.1](governance/DESIGN.md#61-roles-and-reviewer-independence).
In the existing verdict handoff include a separate line before the heading,
for example:

```text
Maintainer selection: #42 · Claude-Code:model-b · 22222222-2222-2222-2222-222222222222
```

Match the local artifact number and exact Reviewer identity. The operator
verifies direct selection, original order, authorized transfers and isolation.
The shared login cannot prove them. The issue checker compares the handoff
with the gap marker or unsigned historical revisions and checks all recorded
tool credits. Missing or mismatched selection keeps the hold. Keep unknowns
visible and withdraw reliance if contrary evidence appears. Selection grants
no verdict, Ready transition or merge. No additional confirmation is needed.

## Recording durable decisions

For Development Governance, follow the [§11 pause](governance/DESIGN.md#11-decision-records).
Keep behavior in the design. The ADR steps below apply to other areas.

Before changing an area, read its design, the [decision index](decisions/README.md)
and relevant [earlier decisions](../.ai-context/DECISIONS.md). In the issue
plan identify any durable product, architecture or governance choice and
whether it changes a previous decision.

Use the [ADR template](decisions/TEMPLATE.md) and update the index in the
same PR. If implementation depends on an earlier decision, link its accepted
record. If that decision still needs approval, land a decision-only PR first.
Keep current behavior in design and user guidance. Reviewers check the
rationale, status, affected documents and links in both directions.

Request explicit maintainer acceptance during review. Update the record and
index to Accepted in this PR before merge. Merge activates the decision.
Follow [DESIGN §11](governance/DESIGN.md#11-decision-records) for capture,
rejection, supersession and migration.

## Review Policy

**Base 1.11.0 only:** Ramesh's [explicit release direction](https://github.com/basefoundry/base/issues/2876#issuecomment-8072489544)
waives further independent issue/PR review rounds and the elapsed-time bake for
the remaining named release work. Final automated, artifact and compatibility
checks remain required. The [release-train exception](release-train.md#base-1110-legacy-carry-25-december-2026)
records the exact scope, evidence and expiry. Subsequent work follows the
ordinary review rules. The separate [Base timing exception](release-stabilization-policy.md#base-timing-exception)
affects elapsed time only.

**Base decision point.** Check the [activation record required by the plan](governance/IMPLEMENTATION-PLAN.md#activation-and-rollback)
before starting an issue and again against the PR diff. Without positive
evidence use the independent rules below, including for #2928. After activation
apply [DESIGN §6.5](governance/DESIGN.md#65-base-review-routing) to both
checkpoints. Only qualifying work may substitute a recorded self-review for
the independent verdict. Keep current revision evidence, validation, mandatory
maintainer checks and human decisions on either route. Stop on uncertainty
and restore attended independent review on drift.

New issues and Backlog/Triage issues being prepared for Ready complete the independent issue loop; authors answer findings, reviewers verify them, and Ready is then set under [DESIGN §14.7](governance/DESIGN.md#147-human-approval-gates). Open issues already Ready/In Progress/In Review when the [9 December IR1 decisions](https://github.com/basefoundry/base/issues/2780#issuecomment-7550552115) were recorded keep their maintainer Ready and may start/continue without fresh issue review. A material contract change, Type change or Ramesh returning the issue to Triage triggers a new loop; milestone/field/dependency moves and freshness expiry alone do not. Never invent a verdict, require a missing-verdict inventory or change Status in bulk.

Under the default route every PR requires independent `Verdict: Approved at <full-head-SHA>` before merge. The [binding Base profile](governance/BASE-PROFILE.md#roles-and-identity) records Codex author/implementer and Claude Code reviewer defaults; [DESIGN §6.1](governance/DESIGN.md#61-roles-and-reviewer-independence) defines the independent role policy. Until verified App configuration/readback, reviewers declare provenance through shared `codeforester`; afterward use the App identity. Unavailable required reviewers mean wait/escalation, never a waiver. Ramesh retains Done. He sets Ready and merges, or [delegates them for a named batch](#delegated-ready-and-merge); mechanical readiness is not approval.

Governance is the priority without a feature freeze. Lower-priority work is permitted by Ramesh, but neither gates governance releases nor supplies stage exit evidence. The explicitly designated urgent path retains failing-test-first and both loops before merge; release-class waivers/shortened bake never waive those loops. Essential governance work supplies stage samples. See [plan §1.1](governance/IMPLEMENTATION-PLAN.md#11-review-loops-priority-and-transition-rules) and [DESIGN §§5.4/6](governance/DESIGN.md#54-returning-to-triage) for the transition/legacy-input mapping, bounded closeout, private-advisory mechanics and separate scope pass.

Before assigning a review, check [DESIGN §6.1](governance/DESIGN.md#61-roles-and-reviewer-independence)
and record the [role evidence](governance/BASE-PROFILE.md#roles-and-identity).
Name one Author and preserve Assisted-by credits in each body. Reviewers
suggest changes only in comments. If one edits directly, stop relying on
their verdict, record the role change and hand off all findings to a fresh
eligible reviewer. For an author transfer, link maintainer authorization,
both identities and the reason. Check every prior material contributor on
that artifact. If none of the available reviewers qualify, escalate or wait.

For an issue edit follow [DESIGN §5.4](governance/DESIGN.md#54-returning-to-triage)
and the [shared-account check](governance/BASE-PROFILE.md#verifying-issue-edits-on-a-shared-account).
Propose changes in Backlog. In Triage the authorized author may incorporate
agreed decisions within scope. From Ready onward get Ramesh’s approval of
the exact diff and review path first. Preserve Done bodies.

For example, if new acceptance evidence is required at an unchanged head,
stop all slices, return the issue to Triage and draft every open PR. Record
the decision, both revisions, slice, head and test impact on each PR. After
independent issue review, renewed Ready and explicit direction, assess
each slice before restarting work. Record In Progress, obtain current PR
review under [§8.5](governance/DESIGN.md#85-review-comments-responses-and-approval-freshness)
and apply the every-slice In Review gate as soon as all slices are reviewable.
A verified typo correction instead keeps approvals and counts via a linked
continuity record. Pause on challenge. See the [worked cases](governance/IMPLEMENTATION-PLAN.md#issue-edit-and-resumption-cases).

Review validity and merge readiness are separate. Unrelated target-branch changes
alone do not invalidate unchanged approved content. Verify the actual current
head under [DESIGN §8.5](governance/DESIGN.md#85-review-comments-responses-and-approval-freshness);
material changes require re-review. Current integration, actual merge result,
check freshness and applicable validation still gate merge; an unchanged approved
head alone is insufficient. Do not manufacture change records when nothing
applicable changed; retain all mandatory truthful evidence/provenance.

### Run an attended Base PR review

1. **Pin the handoff.** Record the repository, date, issue number, native
   Type, versioned fingerprint, planned slice, full base and head SHAs,
   round, risk and rationale. Record both tools, models and session IDs.
   At assignment and before relying on the verdict, check the issue and PR
   histories separately for edits, commits and transfers. Record contributors
   and exclusions under [R2](../governance/rules/README.md#r2--verify-independence).
   Exclude material contributors and their tools from reviewing that artifact.
   Record the trusted rules as `v1@<full-base-SHA>` separately from the
   PR base. At that trusted revision link the
   [reviewer map](../governance/rules/README.md), [PR rules](../governance/rules/pr.md)
   and [PR review prompt](../governance/prompts/pr-review.md).
   For the pilot, give a fresh eligible Claude Code reviewer the redacted material under the
   [attended handoff](governance/DESIGN.md#attended-handoff). Exclude the
   Codex author's transcript, state and persistent memory. Stop and ask
   Ramesh about mixed authorship, unavailable reviewers or missing evidence.
   Before posting, compare the returned issue number, versioned fingerprint,
   slice and full head with live evidence. Verify the base and rules pin.
   Reject a stale reply even if it says Approved.
2. **Review the change.** Compare the actual diff, tests and documentation
   with the slice and pinned rules. Reassess risk and routing from changed
   paths and behavior. Escalate scope or risk increases at both checkpoints
   before resuming. Open a thread for each actionable finding. The author
   replies with a fix and evidence or a reasoned challenge. The reviewer
   checks every response, reports new findings and follows the
   [confirmation sequence](#conversation-resolution-on-base-main). For example,
   if a test disproves a finding, the reviewer records withdrawal with the
   reason at the full head before the author resolves the thread.
   If a fix addresses F1 but breaks a second example, confirm F1 at the
   corrected head and open F2 separately. Keep approval pending for F2.
3. **Count rounds separately for the issue and PR.** Start at one of three.
   Escalate disputes immediately and remaining findings at the limit to
   Ramesh. Only he can extend under [§6.2 step 6](governance/DESIGN.md#62-issue-loop).
   Before review resumes he records one or two additional rounds (two extra
   total), the new limit and why each finding is a bounded correction or
   evidence check. If any open finding requires a contract or scope change,
   no extension is allowed. Stop for Ramesh’s decision. During an extension
   recheck only the recorded findings and their edits. Silence or exhaustion
   never grants approval.
4. **Bind the verdict.** With no actionable finding left, the independent
   reviewer records `Verdict: Approved at <full-head-SHA>`. A material
   issue amendment requires [issue reapproval](#review-policy), renewed
   Ready, explicit direction and fresh independent review of every open PR,
   even at unchanged heads. If only the base
   advances alone, keep the unchanged head's verdict and refresh integration
   and checks. An implementation change requires a full new round.
   For a claimed base-only update, record both base/head pairs. From a
   trusted full checkout, use [`basectl gh pr review-evidence`](#inspect-a-reviewed-revision-before-merge)
   with a verified record. For manual inspection use the same trusted
   checkout and check each introduced merge below. Stop on conflicting
   evidence. Never run either procedure from the PR checkout.

   ```bash
   git range-diff "$old_base..$old_head" "$new_base..$new_head"
   git rev-list --first-parent --reverse --parents "$old_head..$new_head"
   # For each introduced merge
   git merge-base --is-ancestor "$merge^2" "$new_base"
   git show --format= --remerge-diff "$merge"
   ```

   Require unchanged non-merge commits. Trace an unbroken chain of
   two-parent base updates from the old head to the new one. Each first
   parent must be the preceding head. For each merge set `merge` to its
   SHA and require both commands to succeed, with no remerge patch.
   The reviewer records re-verification at the new full head separately from the round ledger.
   An unrelated merge, manual conflict resolution or doubt requires a full
   round.
5. **Check before merge.** For this pilot Ramesh compares the live issue
   number, versioned fingerprint, slice and full head with the eligible
   verdict. He checks holds, shared-account actions, all findings and the
   confirmation and resolution order on each thread. Verify the current
   base, actual merge result, required checks, impacts and release notes.
   Stale checks block merge even when the verdict stands.

#### Record the paired pilot

Link the [accepted #2973 exercise](https://github.com/basefoundry/base/issues/2973#issuecomment-8282312229).
Immediately before sampling, verify #2583, #2669, #2674 and #2680 against
live evidence. Recheck that effective main rules require conversation
resolution and zero approvals. Stop on drift or uncertainty. Require
recorded activation on [#2924](https://github.com/basefoundry/base/issues/2924)
and separate sample authorization. A closed issue or a rehearsal cannot
establish success.

After activation record the [§6.5 self-review](governance/DESIGN.md#65-base-review-routing)
at both checkpoints. Preserve in-flight independent reviews. Self-review
alone requires Low or bounded, reversible Medium risk, passing deterministic
checks and no stricter trigger. For example, a policy change still requires
independent review at both checkpoints. Keep required human checks.

Keep handoffs manual until separate security review, verification and authorization
permit the live relay under [plan §4.1](governance/IMPLEMENTATION-PLAN.md#local-pilot-and-exit).
Then use it by default for eligible independent reviews. At each checkpoint
test an outage. Transfer the same sanitized request and findings manually
to an eligible isolated reviewer, preserve the round count and verify the
returned identifiers. Stop if transfer is unsafe. Record live relay evidence
separately from manual results and the #2929 offline rehearsal.

For real first-party governance work, link the pilot records on
[issue #2576 (issue review)](https://github.com/basefoundry/base/issues/2576)
and [issue #2573 (PR review)](https://github.com/basefoundry/base/issues/2573).
Together cover eligible self-review and mandatory independent review,
including independent evidence for this PR loop. If no eligible sample
exists, keep exit open and ask Ramesh for another. Preserve assessed risk.

- Link attempts, revisions, handoff mode, rules, routing reasons, tests,
  release-note decisions, thread outcomes, extensions, stale rejections,
  disputes, escalations, replaced slices, changed impacts, bypasses and
  bug-test exceptions. Record weekly friction and any unmet relay requirement.
- Compare maintainer minutes, manual transfers, review time, rework,
  rounds, meaningful findings and reported tokens per round
  (rolled up by issue and PR) with the #2583
  v1.11 baseline under [plan §7.3](governance/IMPLEMENTATION-PLAN.md#73-pilot-evidence).
  Mark missing data unavailable and explain sample limits.
- Record the safe stop and rollback. On drift or unsafe behavior
  stop affected work. Preserve affected revisions and last trusted rules,
  suspend relay and selective routing, restore
  attended independent review and revalidate both checkpoints and readbacks
  before seeking fresh maintainer acceptance.

### Inspect a reviewed revision before merge

From a trusted full Base checkout with the reviewed and current objects already
available, use this optional [P3](../governance/rules/pr.md#p3-verify-revisions-and-integration-separately)
inspection. Obtain PR objects separately with [review fetch](#review-worktrees).
Never run the inspection from a PR checkout or pipe a submitted comment into it.

```bash
./bin/basectl gh pr review-evidence 2966 --trusted-record --format json < trusted-review.json
```

This historical example illustrates the record shape. A merged PR cannot be
used for a live check. For an open PR, independently verify the reviewer,
exclusions, exact verdict and revision, history, issue discussion, disputes
and current holds. Use the latest PR `updatedAt` from that inspection and
the review ID from the GitHub review link. Replace the timestamp placeholder
with the live value from `gh pr view NUMBER --repo basefoundry/base --json updatedAt --jq .updatedAt`
when checking that discussion. The operator supplies the trust
decision. A login and a verdict string cannot establish independence.

```json
{
  "repository": "basefoundry/base", "pr": 2966, "issue": 2669, "slice": "S1",
  "fingerprint": "v1:sha256:2ed2de1a2e1a45c6ba0197656a8ee9760e8b2d11dcc3a8ce5174a6dde9c952d4",
  "base": "550005be6ba4f02c34e629370276d262d1d1f4cb",
  "head": "8be95dee4f2536727cc11eea10fba920ed266c68",
  "review": 6522712952, "updated_at": "<current PR updatedAt>", "disposition": "reviewed"
}
```

Use `hold` for any hold or dispute and `none` if no review qualifies.
In either case set `review`, `head` and `base` to JSON null. Only use
`reviewed` for an independently verified record. The command requires
the latest unedited shared-account COMMENT review to match the trusted
ID, approval line, head, base, issue, slice and current fingerprint. It
supports a sole `Fixes #N` or `Part of #N` owner and one explicit slice
in the PR's `## Issue` section. Check other formats and lightweight
continuity chains manually. Never replace an old fingerprint in a verdict.

With unchanged content, target movement alone preserves review. For a
changed head the inspector requires identical non-merge commits in order,
an unchanged range-diff, a first-parent chain of base updates with advancing
base parents, empty remerge patches and matching merge trees. Unsupported
Git or uncertain history requires a full review. Git runs against local
objects through a temporary bare repository without checkout filters,
repository helpers, hooks or network fetches.

For [#2966](https://github.com/basefoundry/base/pull/2966), comparing
the first approval to the final head checks all five merges in one call.
It cannot supply any of the five independent re-verifications. The reviewer
still verifies the full head, contract and evidence under §§8.5–8.6.
Ramesh checks holds, provenance, resolution order, integration, validation
and current required checks before a personal merge. A green rollup is
only an observation on the stated merge result. See [output and exit
states](inspection-json.md#gh-pr-review-evidence).

### Conversation resolution on Base main

Check every review thread before merging. For a [delegated merge](#delegated-ready-and-merge)
the agent makes this check and Ramesh audits it afterwards. Until the
[#2674](https://github.com/basefoundry/base/issues/2674) exercise below succeeds,
treat resolution as a manual gate. Even after verification, GitHub can establish
that a thread was resolved but cannot distinguish people and agents using
`codeforester`. Zero required approvals never waives the applicable review.

1. Record the author and reviewer tools, models, sessions, round, full head
   SHA and verdict. The author answers each finding with evidence or a challenge.
2. The independent reviewer verifies the response and posts
   `Fixed at <full-head-SHA>` or `Withdrawn at <full-head-SHA>: <reason>`.
   The reviewer leaves the thread open. Only then does the author resolve it.
   A later verified reviewer App would identify confirmations only.
3. Before merging, compare each resolution with its preceding confirmation, timestamps
   and applicable head under [DESIGN §8.5](governance/DESIGN.md#85-review-comments-responses-and-approval-freshness--decided).
   Stop on missing evidence, premature resolution or dispute. Only Ramesh may
   override a finding, recording the reason and resolving it directly.
   Check the final verdict, integration, merge result and fresh checks under
   §8.6. Ramesh merges, or an agent does so for a named batch under
   [DESIGN §14.7](governance/DESIGN.md#147-human-approval-gates). No agent gains policy or publication rights.

#### Controlled change and verification

[PR #2946](https://github.com/basefoundry/base/pull/2946) merged after the
[hold](https://github.com/basefoundry/base/pull/2946#pullrequestreview-6521829199)
and closed [#2674](https://github.com/basefoundry/base/issues/2674) without
proving live enforcement. Preserve that record. Reconcile the hold, closure
and outstanding criteria with Ramesh on [#2973](https://github.com/basefoundry/base/issues/2973).
Record any separate corrective work there. Do not infer who merged from the
shared account.

Use the #2973 S1 runbook PR as the proposed replacement. Mark it **HOLD —
do not merge**. Record its URL, base and head on #2973. Ramesh must explicitly
accept this substitution, review security and authorize the change for that
specific PR. The earlier authorization does not transfer. Keep #2573 sampling
on hold until Ramesh accepts the evidence.

1. Obtain independent review of the proposed change and Ramesh's separate
   authorization above. Before any protection change, capture the [two protection layers](governance/BASE-PROFILE.md#required-checks-and-security-evidence),
   effective main rules, bypass actors, permissions and repository auto-merge.
   Attach sanitized, dated comparisons to #2973 and link them from the held
   PR. Stop on drift or missing access.
2. From the Base worktree root, check the Bash library fixture first.
   The test helper looks for `std/lib_std.sh` under `BASE_BASH_LIBS_FIXTURE_DIR`,
   then `BASE_BASH_LIBS_DIR`, then `../base-bash-libs/lib/bash`. If the checkout
   is elsewhere, export `BASE_BASH_LIBS_DIR` pointing to its `lib/bash` directory.
   Run `bats --filter '^default branch ruleset reconciliation preserves controls without a review policy file$' cli/bash/commands/basectl/tests/repo.bats`.
   Require one executed pass with `required_review_thread_resolution` still
   true in the generated payload. This fixture preserves two approvals.
   If missing, skipped or failing, stop for separately reviewed remediation.
3. On a fresh offline copy of ruleset 17646120 require exactly one
   `pull_request` rule. Change only its `parameters.required_review_thread_resolution`
   from false to true. Require zero approvals in both snapshots and classic
   protection. Reverse the flag and require deep equality with the original.
   Record the results and stop on any failure.
4. Ramesh enables only that flag on the live ruleset. Repeat step 1 and
   compare the effective rule and both layers. Require the same zero approvals,
   checks, strictness, squash policy, bypass list, permissions and disabled
   auto-merge. Leave classic protection and branch naming untouched.
5. On the authorized replacement PR, start with a current base, green checks
   and no other blockers. Record base and head SHAs, checks and merge state.
   Add a labelled test review thread. Capture GitHub's explicit unresolved
   conversation block. After the author answers, the reviewer withdraws
   the test finding with the full head and reason, then the author resolves.
   Have Ramesh audit the sequence. Record the thread timeline and show
   that the block clears without an approval or any other gate changing.
   Hold the head, base and other gates constant. Never try a merge as a test.
   Repeat under controlled conditions or stop if the reason is ambiguous or
   the inputs change. Link the evidence and obtain Ramesh’s acceptance
   before he releases the hold. Repeat final review and integration checks
   on the live head. Ramesh retains the merge decision for this exercise.
6. On failure or uncertainty retain both holds and manual checks.
   Recheck for intervening changes before rollback. Only Ramesh may
   authorize and restore the previous
   flag. Repeat the readbacks and record the outcome. Never relax another rule
   to make the exercise pass.
7. After merge, record S2 on #2973. Read back effective main rules, both
   protection layers and the merge commit. Confirm the PR link and that
   #2973 remains open for Ramesh to accept the post-merge evidence. Link the
   accepted record from #2573 and the #2924 activation checklist. Recheck
   immediately before sampling. Drift or a missing record stops the sample.

#### Sensitive changes and audit examples

The #2674 manual walkthrough applied the rules above and
[DESIGN §6.5](governance/DESIGN.md#65-base-review-routing) to these cases.
**Protected** means mandatory maintainer review with no automatic repair or
merge. On the ordinary route [DESIGN §14.7](governance/DESIGN.md#147-human-approval-gates)
decides who merges. These are manual decisions
for reviewers and future consumers (#2680, #2580 and #2581). They demonstrate
neither automated enforcement nor activation of a new review route.

| Case | Expected | Observed decision and reason |
| --- | --- | --- |
| Change security policy | Protected | Protected because it alters a safety boundary |
| Change credential storage | Protected | Protected because it affects secret handling |
| Edit trust checks in `cli/python/base_trust/engine.py` | Protected | Protected because it affects trust decisions |
| Change `install.sh` | Protected | Protected because it changes installation |
| Edit `.github/workflows/tests.yml` | Protected | Protected because it changes CI |
| Edit ruleset 17646120 | Protected | Protected because it changes merge enforcement |
| Change release publication | Protected | Protected because it affects distribution |
| Hypothetical MCP tool permission change | Protected | Protected because it changes tool authority |
| Correct a typo outside sensitive areas | Ordinary | Ordinary review, merged under DESIGN §14.7, no scope change |
| Author resolves before confirmation without override | Stop | Stop merge because the recorded order fails the audit |

### Delegated Ready and merge

Ramesh can hand Ready and merge to an agent for issues that he names. An agent
needs one of two authorities:

- **The gates** in [DESIGN §14.7](governance/DESIGN.md#147-human-approval-gates),
  together with a current batch direction.
- **The temporary v1.12.0 decision**, which does not use the gates.

First pass every check for your authority. Then pass every common check for the
action. If a check fails or cannot be verified, stop and ask Ramesh.

#### If you act under the gates

1. Read `governance.human_approval_required` in `base_manifest.yaml` on current
   main, never in the PR.
2. Pick the gate for the action and the actual risk. Unknown or disputed risk is
   High. Continue only if that gate is `false`. If it is `true`, missing or
   unclear, Ramesh acts.
3. Find the direction in which Ramesh named this issue. Check that it has not
   ended and that he has not said stop.
4. Check the work against the [always-Ramesh list](governance/BASE-PROFILE.md#human-approval-gates).
   Governance work is allowed only when he named the issue, the review of the
   relaxed rules is not complete, and the work touches nothing else that is
   reserved. When [§11](governance/DESIGN.md#11-decision-records) requires a
   record, an agent may prepare it. Accepting it is his.
5. For a merge, run the [protected paths check](#protected-paths-check). Continue
   only on no match, or on governance paths alone under step 4.

#### If you act under the temporary v1.12.0 decision

1. Check that Ramesh's [decision](https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728)
   names the issue and that he has not said stop.
2. Check that it has not ended. It ends when v1.12.0 is published or at 23:59 IST
   on 29 December 2026, whichever comes first.
3. Check that the work is not one of the things it keeps for him: accepting a
   decision record, the PR that turns on the gates, publication, and any change to
   the protected paths list, workflows, rulesets, credentials, security, trust,
   installers or MCP paths. For a merge, run the
   [protected paths check](#protected-paths-check) and also read every changed
   file yourself. A match on anything in this step goes to Ramesh. The decision
   also names the release preparation issue. For that issue only, `releases`
   matches, alone or with governance matches, do not stop the merge. Publication
   stays with him, and so does any doubt about what that issue covers.

#### Common checks to set Ready

1. The latest verdict is independent and says Ready at the live fingerprint. A
   self-review does not qualify.
2. No finding, question or human decision is open.
3. `basectl gh issue readiness N --format json` passes. Post its output as a
   comment, so that the record can link it.
4. Set the Status to Ready and post the record.

#### Common checks to merge

1. The PR is not an external contribution. Ramesh merges those.
2. An independent reviewer approved the exact current head. A self-review does not
   qualify.
3. No finding or thread is open, and each thread was confirmed or withdrawn before
   it was resolved. Ramesh [audits the threads afterwards](https://github.com/basefoundry/base/issues/2988#issuecomment-8141164449).
4. No hold exists.
5. Ramesh explicitly accepted any decision record in the PR. If the PR creates or
   changes the protected paths list, he explicitly approved that exact PR. This
   includes #2988 S3. The ADR check applies only where §11 requires a record.
6. The PR says `Part of #N`, even when it is the only PR for its issue. Create it
   with `basectl gh pr create --no-fixes`. Nothing in its body, its commits or its
   linked issues would close an issue, because that would set Done, which stays
   with Ramesh.
7. Refresh main, the head and GitHub's merge revision just before merging. The
   required checks pass on that merge revision, and its parents are that main and
   that head. `base/issue-branch-policy` reports on the head instead, and it passes
   there.
8. All evidence covers those same revisions. Under the gates, the gate values and
   the protected paths result were read at that main, and the result names that
   merge revision. Under the temporary decision, the changed files were read from
   that merge revision. If main, the head or the merge revision has moved, repeat
   every check that used the old one.
9. Merge that same head and post the record.

For example, the protected paths check finds no match, and then main moves one of
the edited files into a protected folder. The head is unchanged and the required
checks pass on the new merge result, but the earlier paths result is out of date.
Step 8 fails, so read the gates and run the paths check again. The new result
matches a protected path, and the merge goes to Ramesh.

#### Protected paths check

The check compares a PR with
[`governance/protected-paths.txt`](../governance/protected-paths.txt) on current
main. It is read-only. Run it from a clean checkout of current main, with that
checkout's own command and never from the PR:

```bash
./bin/basectl gh pr protected-paths 124
```

It compares the PR's own changes, and the changes from main to the merge revision
that the required checks ran on. Both names of a renamed file count.

| Result | Exit | What to do |
| --- | --- | --- |
| `no match` | 0 | Continue with the other checks. This does not prove the change is safe. |
| `governance match only` | 3 | Continue only if the governance exception covers the work. |
| `protected match` | 3 | Ramesh decides. The one exception is the release preparation issue, in [step 3 of the temporary decision](#if-you-act-under-the-temporary-v1120-decision). |
| Stopped with a reason | 1 | Do not merge on it. Fix the reason and run it again, or ask Ramesh. |

It stops when main, the head or the merge revision moved, when there is a conflict,
when `Core product validation` has not passed on that merge revision, when
`base/issue-branch-policy` has not passed on the head, or when the list is missing
or invalid. The branch policy checks the branch and never runs on a merge revision,
so the result names the revision that each check covers. Post the full output as a comment and link it from the
merge record.

#### Records

Post one comment for each action, and do not edit it afterwards. For a delegated
Ready:

```text
Delegated Ready for Feature #123 · Medium risk
Direction: <link to the direction that names this issue>
Gates read at: <full main SHA>
Basis: <link to the independent verdict>
Checks: <link to the comment with the readiness output>
Fingerprint: v1:sha256:<digest>
Ready event: <ID and time of the Status change>
```

For a delegated merge:

```text
Delegated merge for #123 S1 · PR #124 · Medium risk
Direction: <link to the direction that names this issue>
Gates read at: <full main SHA>
Basis: <link to the independent approval>
Head: <full head SHA>
Main and merge revision: <full main SHA>, <full merge SHA>
Checks: <links to the required checks on the current merge result>
Protected paths: <no match, or governance match on PATHS allowed by DIRECTION>, <link to the full result>
Resolved threads: <links, or none>
```

Under the temporary decision, both records replace the gates line:

```text
Gates read at: not used, temporary v1.12.0 decision
```

A merge record also replaces the protected paths line:

```text
Protected paths: <no match, or match on PATHS allowed by the decision>, <link to the full result>, changed files read by the merging agent, <findings>
```

## Labels

Base uses GitHub default-style labels instead of `type:*` labels.

Use one primary category label on each issue:

- `bug`
  Unexpected behavior, correctness issues, regressions, and defects.
- `enhancement`
  New capabilities, product improvements, refactors, and most maintenance work.
- `documentation`
  Documentation-only changes.
- `ci`
  GitHub Actions, test automation, release automation, and CI reliability.
- `security`
  Security hardening, dependency pinning, static analysis, and permission
  tightening.
- `needs-demo`
  Changes that should update Base's self-demo, the `base-demo` reference
  project, or demo documentation. See [Demo Maintenance](demo-maintenance.md).
- `good first issue`
  Small, well-scoped issues that an external contributor can complete without
  private maintainer context.
- `help wanted`
  Issues where maintainers want outside contribution, even if the work is too
  broad or specialized to be a first contribution.

Use the category labels above. The one-time historical cleanup and encoded-label
exception are recorded in [DESIGN §10.3](governance/DESIGN.md#103-areas-labels-and-views).

## Starter Issues

Use `good first issue` only when the issue is genuinely ready for a first
external PR. Advertise `help wanted` only at `Ready` too; the additional
first-contribution criteria below apply to `good first issue`. Maintainers remove
advertising labels when an issue returns to `Triage`.

A Ready issue the maintainer advertises with either label is standing direction
for any outside contributor while it remains Ready. For any other Ready issue,
a maintainer comment or assignment must direct that contributor's stated scope.
An open, unadvertised or non-Ready issue, or a claim comment alone, is not
direction; a label on a non-Ready issue does not count. Searching branches/PRs
and commenting with intended scope is coordination, not authorization. Do not
proceed merely because no acknowledgement arrives.

Starter issues should have:

- clear acceptance criteria in the issue body
- one primary category label, usually `documentation`, `ci`, or a very narrow
  `enhancement`
- Metadata set before advertising the issue: `Status` `Ready`, `Priority` `P3`
  or `P2` for legacy Project fields (or `Low` or `Medium` in `issue_fields`
  mode), concrete `Area` and `Initiative`, and Effort `Tiny` or `Small` (or
  legacy Size `T` or `S`)
- a validation path that can be run locally without credentials, paid services,
  or private repository state

Good first issues should not require architectural decisions, cross-command
refactors, release coordination, secret configuration, or knowledge that only
maintainers have. Use `help wanted` without `good first issue` when outside
help is welcome but the work needs deeper Base context.

Maintainers should keep at least one real starter issue open when the project is
inviting new contributors. If no open backlog item qualifies, create a small
documentation, fixture, or test-hygiene issue instead of labeling broad design
work as a starter task.

Public support is an activity; Triage is Base's internal planning stage.
[Community Support and Contributions](community-triage.md) explains contribution
entry and the Discussion/support-issue handoff into the single Base lifecycle;
[DESIGN §5](governance/DESIGN.md#5-lifecycle) remains canonical. External fork
mechanics remain under [§19.5](governance/DESIGN.md#195-external-contributors):
no Base CLI, local worktree or particular AI vendor is required, and the same
validation, independent-review, security and human-merge gates apply.

The [O10 decision evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959) was
[independently verified](https://github.com/basefoundry/base/issues/2671#issuecomment-7990759494) and
[separately accepted by Ramesh](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448).
That accepted S1 record is the support-language/handoff artifact for #2672's
remaining Status-order/meaning work; the field cutover is not rerun.

## Manual Ready checklist

Apply this to **every planned issue**, whether it came from the
[Planned work form](../.github/ISSUE_TEMPLATE/planned_work.yml), a blank
issue, CLI, API or connector. Keep [support](community-support.md) and
[private security reports](../SECURITY.md) separate. This Base form changes
no [organization defaults](https://github.com/basefoundry/base/issues/2685).

### From report to review

- **Reporter.** Give a plain title and Problem. Include all Bug or Feature
  details below at intake. Expected behavior, Scope and non-goals, Open
  questions and Assisted-by are optional at intake. A form cannot enforce
  Type-specific requirements. Ask for missing evidence before proceeding.
- **Maintainer.** In Triage check the current native Type (Task, Bug or
  Feature). Assign exactly one [category label](#labels) independently of
  Type. Correct any automatic default. Branch policy matches its prefix
  to that label. Reject absent, multiple or mismatched categories.
- **Planner.** Preserve the original body in a comment before rewriting
  it. Convert field labels to `##` headings, discard unanswered placeholders,
  retain reporter evidence and fill the eight sections below in order.
  Read Priority, Effort and assessed Risk tier from the configured issue
  fields, Area from the Project, and Type and assignee from the issue.
  Check Project Status and Initiative too. Stop for missing metadata or
  record-only Risk. Keep Project fields and agent assignment out of the body.

| Section | Required evidence for review |
| --- | --- |
| Problem | Explain who is affected and why. For Bug include version or commit, environment, steps, actual and expected behavior. For Feature identify the audience and need. |
| Expected behavior | Number each observable outcome. Name the Bug regression test, or document why a test cannot capture it. |
| Scope and non-goals | State what changes and what stays out. |
| Affected areas | Name the systems and documentation involved. |
| Impact and evidence | Address all ten [impact categories](governance/DESIGN.md#1210-documentation-impact-and-drift-checks) in order. Give a destination or reasoned exclusion for each. Map each numbered criterion to a test or check with commands and expected results. Include the release-note action marker and any user action. |
| Open questions | Record decisions and sources. Use None when settled. Stop for unresolved blockers, unanswered questions or unknown impact. |
| Plan | Use `### Approach`, `### Rejected alternative` and `### Risks`. Put `#### Delivery slices` under Approach with one `S1 — outcome` line per slice as in the [fingerprint grammar](#what-v1-compares). Name files, decision impact, validation and rollback. Plan the failing regression test first for user-found bugs or explain impossibility under [§17.2](governance/DESIGN.md#172-testing-rules). Features need a real rejected alternative. Check the [decision index](decisions/README.md). |
| Assisted-by | Nest **Authorship** here with exactly one `Author:` line, then a separate `Assisted-by:` line per assistant or `Assisted-by: none` for human-only work. Include AI tool and model. Preserve previous credits. Keep session IDs in review and handoff records. |

### Worked intake and planner examples

A contributor selects Planned work and enters this Task. The form labels
and answers below are also a copyable CLI/API body. Optional unanswered
fields convey no evidence.

```markdown
### Problem

The installation guide sends contributors to an obsolete heading.

### Expected behavior

1. The guide opens the current setup section.

### Scope and non-goals

Correct only the link. No installer changes.

### Open questions

None.

### Assisted-by

Assisted-by: none
```

Here is the same hypothetical human-authored Task after Triage. Its
metadata and review record live outside the text.

```markdown
## Problem

The installation guide sends contributors to an obsolete heading.

## Expected behavior

1. The guide opens the current setup section.

## Scope and non-goals

Correct only the link. No installer changes.

## Affected areas

Documentation — the installation entry in docs/README.md.

## Impact and evidence

1. Product intent — unchanged audience and goal.
2. Architecture and contracts — no guarantees change.
3. User guidance — update the installation link in docs/README.md.
4. CLI/API and reference — no commands change.
5. Operations and safety — keep the existing bootstrap instructions.
6. Validation and testing — AC1 run python3 -m pytest -q tests/test_documentation_links.py and expect no failures. Follow the link and verify the Quick Start heading.
7. Examples and downstream use — no recipe or consumer changes.
8. Governance and contributor process — the link does not alter policy.
9. Decision records — no durable choice changes.
10. Release notes — none for a link repair. Breaking / action required: no.

## Open questions

None.

## Plan

### Approach

Point the installation entry at bootstrap.md#quick-start. Verify AC1 above.

#### Delivery slices
S1 — Repair and check the installation link in one PR.

### Rejected alternative

Renaming the target would break other links.

### Risks

Low. Revert the link if the destination is wrong.

## Assisted-by

**Authorship**

Author: Example contributor

Assisted-by: none
```

Use these variations to check submissions against the same list. Each
example assumes all other required sections, fields and checks are complete.

| Type | Sufficient evidence for this step | Hold for correction |
| --- | --- | --- |
| Task | The completed example with a native assignee and assessed Risk | The raw submission alone, missing Area or an unresolved dependency |
| Bug | Version 1.11 on macOS, open the installation link, observe the page top instead of Quick Start. AC1 names `test_install_fragment` and the plan runs it red before repair, green afterward. | Missing steps or observed result, or no failing test plan and no reason why a test is impossible |
| Feature | New contributors need a direct route to Quick Start. Reject duplicating recipes because copies drift. | No audience, no need or an empty alternative |

### Review and change checks

**Current route.** For new and Triage work require fresh independent issue
review, a matching [fingerprint](#issue-fingerprint) and a current Ready
verdict after findings are verified. Keep the [existing-set transition](#review-policy).
Validate the author history, reviewer eligibility and dated verdict evidence.
Use [§6.2](governance/DESIGN.md#62-issue-loop) for the three-round limit,
maintainer exceptions for bounded extensions and escalation.
Ready is set under [DESIGN §14.7](governance/DESIGN.md#147-human-approval-gates),
and Ramesh directs work separately. No checklist or command grants approval. Require independent review again on each PR. Bind that
review to issue number, versioned contract fingerprint, slice and full
PR head. Apply the [reviewer duties](governance/DESIGN.md#9-reviewer-rule-sets)
with the [versioned rules and prompts](../governance/rules/README.md) from the trusted base.

**Only after [activation](governance/IMPLEMENTATION-PLAN.md#activation-and-rollback).**
Record [§6.5 self-review](governance/DESIGN.md#65-base-review-routing)
at both gates, reassess the actual diff and preserve stricter requirements,
including independent review for external work. Record scope, risk, reversal, rule version, results,
open findings, identities and date with the revision evidence. An eligible
self-review is never an independent verdict. Ramesh sets Ready and merges work
that has only a self-review.
On drift or missing evidence stop, suspend selective routing and the relay,
restore attended independent review and revalidate before reactivation.

| PLAN §7 example | Current | After activation |
| --- | --- | --- |
| Low typo or bounded reversible Medium, deterministic checks pass, no stricter trigger | Independent issue and PR review | Self-review may suffice at each eligible gate |
| Unbounded Medium or High policy work | Independent | Independent at both gates, including policy at any tier |
| Mixed authors or unavailable reviewer | Stop and escalate | Stop and escalate until eligibility is clear and any required reviewer available |
| Low issue whose diff touches credentials | Independent plus mandatory maintainer checks | Pause, escalate and obtain both independent reviews and mandatory maintainer checks |
| Changed intent | Material amendment below | Same independent reapproval |
| Stale fingerprint or changed head | Stop and revalidate the affected review | Same, test eligibility again |
| Maintainer-designated urgent patch | Failing test first and both independent loops | Same, release timing remains separate |
| Unrelated base movement | Retain valid unchanged review, refresh integration and checks | Same, verify actual merge result |

Check [independence](governance/DESIGN.md#61-roles-and-reviewer-independence)
per artifact over its full history. A comment-only reviewer may verify an
author’s correction. A direct edit ends that reviewer role. Material authors
are permanently excluded on that artifact. Preserve findings and credits,
record a maintainer-authorized transfer with identities and reason, and
use a fresh eligible reviewer. Escalate to Ramesh if none is available.
There is no waiver.

Apply [§5.4](governance/DESIGN.md#54-returning-to-triage) before reusing evidence.

- In Backlog suggest edits in comments. In Triage the authorized author
  may fix wording and incorporate agreed decisions within scope. Link and
  reconcile maintainer decisions. Changed requirements need human approval.
- From Ready onward obtain explicit human authorization for each edit.
  Verify the starting Type and body, exact diff, reason, impact and affected
  PRs. For a meaning-preserving edit record authorization, original verdict,
  both fingerprints and verified continuity. Check the applied diff and notify
  reviewers. Preserve approval age, rounds and state. A challenge pauses
  work and merges pending Ramesh’s disposition and reviewer acknowledgment.
- A Type change or material amendment invalidates affected approval.
  Ramesh returns the issue to Triage. Stop work and review across all slices,
  draft every open PR and preserve merged history. Require fresh independent
  issue review, renewed Ready and explicit resumption. Reassess and re-review
  each open PR under [§8.5](governance/DESIGN.md#85-review-comments-responses-and-approval-freshness),
  even for an unchanged head.

## Issue Assignment

Issues created by automation for the Base repository should be assigned to the
current primary maintainer. Today that maintainer is `codeforester`, and
`.github/base-project.yml` carries the same repo-local default for
`basectl gh issue create`.

If assignment fails, the automation should mention that in its summary instead
of silently leaving the issue unassigned.

Before assigning issue-backed implementation work to an agent, run:

```bash
basectl gh issue readiness <number> --repo <owner/name> --project-owner <login> --project-number <number>
basectl gh issue readiness <number> --repo <owner/name> --project-owner <login> --project-number <number> --format json
```

For basefoundry/base use the [Base issue preflight](#base-issue-preflight).
Use the [manual Ready checklist](#manual-ready-checklist) on every intake
path. An older CLI that expects legacy headings can report a false negative
on planned work. Keep the common form intact and use a current trusted CLI.
[#2571](https://github.com/basefoundry/base/issues/2571) owns intake automation.

For other repositories the readiness check is read-only. It verifies that the issue body has non-empty
`Goal`, `Background`, `Scope`, `Acceptance Criteria`, `Validation`,
`Non-Goals`, `Project Fields`, and `Agent Assignment` sections, reports label
and assignee state, and checks the repository's configured metadata source when
Project coordinates are provided. With no `project.field_source`, it checks
Project `Status`, `Priority`, `Size`, `Area`, and `Initiative`. In `issue_fields`
mode, it checks Project `Status`, `Area`, and `Initiative`, plus issue-field
`Priority` and `Effort`. In `project_fields` rollback mode, it checks Project
`Status`, `Priority`, `Effort`, `Area`, and `Initiative`, preferring standard
`Priority` and `Size` fields and falling back to `Legacy priority` and
`Legacy size` only when a genuine standard Project field is absent. The same
Legacy fallback applies with the source unset. Issue fields displayed in a
Project are excluded from Project-field resolution. In either configured mode,
Risk tier is required once the organization has that issue field; S2 repositories can use the setting before S3 creates the field. Only a tier assessed for the Ready contract supplies review-intensity evidence; record-only values and reapproval follow [DESIGN §7.1](governance/DESIGN.md#71-risk-tiers). The current presence check is not a substitute for that manual assessment.
Omitting Project coordinates reports a partial result so maintainers do not
mistake body-only validation for full assignment readiness.
JSON output follows the stable shared v1 envelope in
[Inspection JSON](inspection-json.md). `gh branch stale --format json` uses the
same envelope and returns an empty `branches` array when no refs meet the age
threshold.

## Issue fingerprint

Authors and reviewers use the same Python function, from a trusted Base
checkout. Supply the **current native Type** and complete issue body from the
same revision. Keep the original body and review record separately. This
function reads no GitHub data and makes no readiness or approval decision.

Run this example at the repository root. The author records the full result.
The reviewer independently obtains the inputs and checks both the version
and digest against that record. Here the two roles use the published
[common and legacy vectors](../tests/fixtures/issue_fingerprint/).

```bash
PYTHONPATH=cli/python python3 - <<'PY'
import json
from pathlib import Path
from base_github_projects.issue_fingerprint import fingerprint

for form in ("common", "legacy"):
    path = Path("tests/fixtures/issue_fingerprint") / (form + ".json")
    vector = json.loads(path.read_text(encoding="utf-8"))
    actual = fingerprint(vector["expected"]["type"], vector["body"])
    print(form, actual)
    if actual != vector["digest"]:
        raise SystemExit("Version or digest mismatch")
PY
```

### What v1 compares

`fingerprint(issue_type: str, body: str) -> str` accepts a nonblank,
single-line Type verbatim. It raises `ValueError` with a reason and no digest
for invalid input, including NUL, invalid Unicode, ambiguous structure,
missing protected text or an unsupported layout. Preserve whitespace and
Unicode. Only CRLF and CR in the body become LF.

- Use the [common form](governance/DESIGN.md#42-single-issue-form-and-ready-contract--decided)
  in order. V1 keeps Problem, Expected behavior, Scope and non-goals,
  and the Plan's Approach, Rejected alternative and Risks. It omits Affected
  areas, Impact and evidence, Open questions and Assisted-by.
- The supported legacy order is Goal, Background, Scope, Acceptance Criteria,
  Validation and Non-Goals. Project Fields, Agent Assignment, Plan and
  Assisted-by may follow in that order, each optional. V1 keeps Goal, Scope,
  Acceptance Criteria, Non-Goals and any Plan as above.
- Use column-zero ATX headings with one space and exact labels. A fully
  bold label is equivalent. Sections use H2 and Plan subheadings H3. Keep
  their text through the next peer or higher heading, including line endings.
  Keep nested prose, inline paths, commands, Markdown comments and fenced
  examples. Backtick or tilde fences use at least three markers and up to
  three leading spaces. Close with at least as many of the same marker
  followed only by optional spaces or tabs. Reject unclosed fences, text
  before the first section or Plan subheading, and misplaced or duplicate
  reserved headings.
- A Plan requires one `#### Delivery slices` in Approach. Write one
  `S1 — outcome` line per slice, numbered consecutively from 1. Store ordered
  ID and outcome pairs separately. The first blank line ends the list and
  remains in Approach. A heading or end of input also ends the list.
  Approach can consist entirely of slices. Within protected text, H4
  File lists, Validation commands and Machine-owned metadata exclude their
  headings and contents up to the next H4 or higher heading. Keep slice
  declarations out of excluded blocks. Fence literal examples. GitHub comments
  and external fields other than Type are outside the input.
- The vectors show the extracted object and exact UTF-8 JSON bytes. Keys
  are version (`v1`), type, form (`common` or `legacy`), sections (canonical
  label to text) and slices (an array of `[identifier, outcome]` string
  pairs). Sort object keys, use compact separators and unescaped Unicode,
  with no BOM or added newline. The result is `v1:sha256:` followed by the
  64 lowercase hex digits of SHA-256 over those bytes.

### Changing versions

Keep both identifiers, the source bodies, native Types and the exact diff.
For example, when migrating a one-off review pin, recompute both saved and
current inputs under the same supported version. Never relabel an old hash.
Even matching v1 results need verified [§5.4 continuity](governance/DESIGN.md#54-returning-to-triage--decided)
for a changed identity. Preserve the original verdict and expiry when every
link is verified. Missing inputs or unsupported versions cannot establish
continuity. Seek fresh review where required and preserve the existing-set
transition. A challenge pauses work and merges until resolved and acknowledged.
Material changes, including Type changes, require fresh review and maintainer
Ready. This callable does not activate the intake workflow.

## Issue Project Metadata

When an issue is tracked in the repo-named Project, use the standard Base
Project metadata. Priority and effort locations depend on the repository's
`.github/base-project.yml` `project.field_source` setting:

- `Status`: `Backlog`, `Triage`, `Ready`, `In Progress`, `In Review`, `Done`
- `Area`: the active shared options and any repository-specific extras in
  [`.github/base-project.yml`](../.github/base-project.yml). Use the
  [shared purposes](../cli/python/base_github_projects/project_model.py) and
  [Area boundaries/path map](design/development-governance.md#area-path-map) to classify the
  responsibility served; record secondary impacts separately. Follow
  [DESIGN §10.3](governance/DESIGN.md#103-areas-labels-and-views) for the canonical
  definition, qualification and vocabulary-proposal rules.
- `Initiative`: repo-specific options declared in
  [`.github/base-project.yml`](../.github/base-project.yml)
- **Unset:** preserve Project `Priority` (`P0`–`P3`) and `Size` (`T`, `S`, `M`,
  `L`).
- **`issue_fields`:** use issue-field `Priority` (`Urgent`, `High`, `Medium`,
  `Low`), `Effort` (`Tiny`, `Small`, `Medium`, `Large`), Risk tier, and dates.
  Status, Area, and Initiative remain Project fields.
- **`project_fields` (rollback only):** issue-field Priority and Effort are
  copied back to standard Project `Priority` and `Size`, falling back to
  `Legacy priority` and `Legacy size` only when the corresponding standard
  field is absent; Risk tier and dates continue to use issue fields.

Backlog holds queued work. Triage is internal planning. Requests for help
use [Community Support and Contributions](community-triage.md). Ready means
the maintainer has approved the current issue contract. Start implementation
only with maintainer direction. Keep Ready until authorized start. The
authoring agent checks authority, dependencies and the approved contract,
then uses issue start to record In Progress. Reviewers never write Status.
See [Status ownership](governance/DESIGN.md#52-status-derivation-and-ownership)
and [how shared defaults apply](repo-baseline.md#status-options).

Project-field lookups always exclude organization issue fields displayed in a
Project. For Priority and Size, each role resolves independently: a genuine
standard Project field wins, then its genuine Legacy field. This Legacy fallback
also applies to readiness and every Intake path in unset mode. A displayed issue
field with the standard name and no genuine standard or Legacy field is a clash:
`doctor` reports `conflict`, `set-fields` and `copy-fields` reject it, and
`configure` fails before any copy, rename, field change, link or default write.
Readiness reports the role missing and Intake fails closed. With neither a
Project field nor an issue-field clash, existing missing-field behavior applies.
In `issue_fields` mode, Priority and Size are outside the Project schema.

Use `Agentic Coding Platform` for work that makes GitHub-centered agentic
implementation more repeatable: agent-ready repo baselines, agent-readiness
checks, issue-readiness gates, Copilot/cloud-agent readiness, and local
handoff/context artifacts. Keep provider-specific runtime integrations out of
this initiative unless the issue is about Base's GitHub-owned workflow contract.

Use the smallest accurate size when creating or triaging an issue. With legacy
Project fields, choose `Size` `T`, `S`, `M`, or `L`; with `issue_fields`, choose
Effort `Tiny`, `Small`, `Medium`, or `Large`:

- `T`: tiny, obvious change; usually one file or one Project metadata action,
  with no design decision or cross-module behavior.
- `S`: small, focused change that may still need tests, docs, or a few files.
- `M`: medium change with multiple files or interactions.
- `L`: large change that should be split if possible.

Automation defaults to `S` for legacy Project fields and `Small` for issue-field
Effort when no explicit size is supplied. Agents creating issues should pass an
explicit value when the scope is already clear; use the small default when the
issue still needs normal triage.

Keep the issue's `Status` field aligned with the implementation train:

- Check the approved plan against the current owning PR for each required
  slice, including `Part of` associations. Apply the same rule to parallel
  and sequential delivery. Keep In Progress until every slice has an open
  non-draft or merged PR, then record In Review pending acceptance.
- Recheck when evidence changes. Draft, abandoned, superseded and closed-unmerged
  PRs alone do not count. On lost coverage return to In Progress while work
  remains authorized. Verify each write. Stop on ambiguity, invalid Ready or
  conflicting updates and refer them to the maintainer.
- When legitimate non-PR slices alone prevent advancement, link each slice’s
  reviewable evidence and acceptance owner on the issue. Ask the maintainer
  to decide the move under [§5.2](governance/DESIGN.md#52-status-derivation-and-ownership).
  Keep In Progress pending that decision. Preserve independent evidence review
  and separate acceptance.
- Only the maintainer accepts Done after verifying every merge or approved
  terminal disposition and all required evidence. The maintainer checks the
  close reason and resulting Status, correcting automation if needed.
  Where field_source is set,
  the maintainer assesses missing Risk under DESIGN §7.1 and records the tier,
  rubric row and evidence in a comment at or after close, including automatic
  closes. That closed-issue field write changes no other metadata and adds no
  Project item: use `set-fields --no-defaults` or a direct issue-field write;
  each batch's dry run must show only the intended field. Start date stays
  optional and is not backfilled after #2745's one-time sweep.
- If Project V2 access is unavailable, the issue is not in the Project, or the
  status update fails, mention that in the work summary instead of silently
  skipping it.

Do not add pull requests as separate Project items by default. The issue owns
milestone and Project tracking so roadmap views do not double count the work.

`basectl repo init` and `basectl repo configure` configure a repo-named Project
by default when a GitHub repository is available. Base copies
`base-project-template` when the repo Project is missing, links the Project to
the repository, and backfills existing repository issues. When
`.github/base-project.yml` exists, Base also adds missing repo-specific `Area`
and `Initiative` options from that file and applies Project-field defaults to
Project issue items that are missing those values. In `issue_fields` mode,
`issue_defaults.priority` uses `Urgent`, `High`, `Medium`, or `Low`, and
`issue_defaults.effort` uses `Tiny`, `Small`, `Medium`, or `Large`; issue
creation and Project Intake fill missing issue-field values. With the setting
unset or `project_fields`, defaults use Project option names (`P0`–`P3`
and `T`–`L`). The same config can set `project.issue_defaults.assignee` as a
repo-local issue creation default. `basectl gh issue create` uses those
defaults immediately when it creates an issue and adds it to the repo Project.

Base-managed repositories also carry `.github/workflows/project-intake.yml`.
That workflow is a repo-visible, advisory metadata fallback for issues created through GitHub UI,
plain `gh issue create`, or external connectors that can bypass
`basectl gh issue create` and GitHub's hidden Project auto-add filters.
`basectl repo configure` creates this workflow when it is missing from older
Base-managed repositories. Set a `BASE_PROJECT_TOKEN` Actions secret with
Project access and, when using `issue_fields`, the organization issue-field
access required to read and write issue metadata. The workflow idempotently adds
the issue to the repo-named Project and manages `Status`, `Area`, and
`Initiative` on issue open, reopen, and close events. With the setting unset or
`project_fields`, it also fills missing Project `Priority` and `Size`; in
`issue_fields` mode it fills missing issue-field `Priority` and `Effort` instead.
Manually dispatching Intake applies the same Status rule: an open issue whose
Status is not already `Backlog` is changed to `Backlog`. Do not dispatch Intake
for an issue in `Triage` or later; use a fixture whose intended Status is
`Backlog`.
If the repository config endpoint returns 404, the workflow keeps working with
the existing unset-source defaults (`Priority: P2`, `Size: S`); other config
read failures still fail the run.
`basectl repo configure` verifies that the secret exists when Project
support is enabled and prints a `gh secret set BASE_PROJECT_TOKEN` command when
the required secret is missing. Without that secret, Project Intake fails before
running Project operations. During Project operations, the workflow classifies
GitHub API pressure such as rate limits, secondary limits, and retry windows,
waits for the reported retry/reset delay when available, and retries the failed
operation once. When the GraphQL-backed `gh project` transport exhausts its
quota or reports `unknown owner type`, Project Intake falls back to the REST
Projects API. The fallback resolves organization and user owners explicitly,
finds the exact issue item, preserves non-empty metadata values, applies the
open/closed Status policy, and reads back the Project fields it manages. In
`issue_fields` mode it also reads back Priority and Effort after writing them.
The workflow is named
`Project Intake metadata (advisory)` and reports quota, transport, and delayed
visibility conditions as a warning plus step summary while leaving required
product validation workflows independent. Authentication, missing-Project, and
field-validation/readback failures remain fail-closed. `401 Unauthorized` /
`Bad credentials` errors are treated as token configuration failures with
`BASE_PROJECT_TOKEN` rotation guidance and can be rerun through
`workflow_dispatch` after the secret is repaired.
Use `basectl gh project` directly for lower-level Project inspection,
schema repair, or issue field updates. `basectl gh project issue set-fields`
checks that the selected Project is linked to the issue's repository before it
can add or update the item. This prevents a repository typo or stale Project
name from silently placing an issue in another repository's Project. For a
deliberate cross-repository maintenance operation, pass
`--allow-cross-repo`; the command emits a warning when that override is used.
`--priority` uses option names from the selected source. `--effort` accepts
`Tiny`, `Small`, `Medium`, or `Large`; `--size` remains a `T`, `S`, `M`, or `L`
compatibility alias converted according to the source. Risk tier and date
options require `project.field_source` to be set. With either configured state,
`basectl gh issue start` also sets Start date when it is empty.
Risk at Ready is a review-intensity assessment; the other values classified in
DESIGN §7.1 are record-only and are excluded from readiness/report/metric/pilot
evidence. Start date is optional; start work with `basectl gh issue start` before
any PR so an empty date is filled. The one-time closed-issue fallback and its
Not planned/Duplicate metric exclusion are in the [Base profile](governance/BASE-PROFILE.md#metadata-and-current-sources); later closures get
no Start date backfill.

`basectl gh project issue copy-fields` previews the Priority/Effort migration
in either direction. Applying it requires `--write --export <new-path>` to
preserve the before-state without overwriting an existing export. Readback
checks every attempted write against its original target identity and expected
value, then re-plans the refreshed population. Missing items, target values
that are unset or not returned, known value mismatches, joined/departed items,
changed source values and pending changes cause exit 1. Verification makes no
compensating writes. Keep the
export and investigate any incomplete verification or drift before cutover or
rollback; after resolving the cause, rerun with a new export path to copy only
remaining differences. See the [command reference](command-reference.md#repository-and-github-workflow)
for count meanings.

When GraphQL quota or transport pressure is classified before mutation,
`project doctor` and
`project issue set-fields` recover through the REST Projects API. REST recovery
resolves the exact owner and Project, handles duplicate or delayed item
visibility with bounded retries, and reads back the fields before reporting
success. On both paths, `set-fields` verifies each attempted Project option
on the selected item and each native field on the issue by ID and value.
A missing, ambiguous, stale or unreadable result returns a nonzero status.
Changes may be partial. The command neither replays writes nor rolls them
back. Inspect the issue fields and the Project item, then rerun with
`--no-defaults` and only the outstanding changes.

Because the REST API does not expose the GraphQL linked-repository
list, recovery fails closed for cross-owner repositories unless
`--allow-cross-repo` is supplied; Project configuration and replacement remain
GraphQL-only. If `basectl gh issue create` has already created the issue but
Project metadata fails, it reports the issue as created and prints the exact
idempotent `set-fields` command to resume the metadata update.

Base-managed repositories also carry
`.github/workflows/issue-branch-policy.yml`. Unlike Project Intake, this
workflow does not need a repository secret and is installed even when Project
metadata is disabled. It validates pull-request branch metadata from the
trusted default-branch workflow without checking out pull-request code, and it
revalidates matching open pull requests when an issue category label changes.
When migrating from an existing shared Project, pass
`--copy-project-fields-from <title>` to copy missing `Status`, `Priority`,
`Area`, `Initiative`, and `Size` issue item values into the repo Project without
overwriting values already set there. Older Base issues may have been tracked in
`Base Roadmap`; use that title only as the migration source when copying legacy
field values into the current repo-named Project.

`project doctor` and `project configure` accept `--config <path>` as an explicit
override. Otherwise they discover the checkout root's `.github/base-project.yml`
only when the effective Project owner and title match the owner and repository
name of the checkout's `origin`; for `configure`, `--repo` must also be absent or
match that same `owner/name`. A different target uses no config and the full
schema. Both commands print the resolved file or the reason for using no config,
including any mismatched coordinates. They never fetch another repository's
config.

A discovered config selects the field source and Area/Initiative options only.
Applying item defaults with `configure` still requires explicit `--config`.
Invalid explicit or discovered config stops either command before any Project
API call. Doctor's REST fallback uses the same resolution and schema rules.

When the schema includes Priority or Size, each command independently preserves
`Legacy priority` or `Legacy size` if its standard field is absent, and names
the Legacy field in use. Doctor does not report that standard field missing;
configure leaves the Legacy field unchanged instead of creating a duplicate.
If neither genuine Project field exists, a displayed issue field holding the
standard name is reported as a clash; otherwise the field is missing. A genuine
standard Project field takes precedence when both Project names exist. In
`issue_fields` mode Priority and Size are excluded from the schema. `configure --dry-run` lists the effective schema and
only the item defaults that an explicit config would actually apply.

```bash
basectl gh project doctor --project base --owner basefoundry
basectl gh project configure --project base --owner basefoundry --schema base-project --config .github/base-project.yml
basectl repo configure ~/work/base --repo basefoundry/base --copy-project-fields-from "Base Roadmap"
basectl gh project issue set-fields 604 --repo basefoundry/base --project base --owner basefoundry --status Backlog --priority Medium --area CLI --initiative "v1.0 Readiness" --effort Medium
```

### Rollback after issue-field migration

This is a maintainer-authorized operational rollback, not an instruction to run
it during documentation work. Keep issue fields intact and retain before-state
exports. Base Project #10's field cutover is completed; rollback is distinct from
rerunning that migration or the abandoned #2802 allocation.

Re-create `Legacy priority` with P0/P1/P2/P3 and `Legacy size` with T/S/M/L.
Reverse-copy every current Project #10 item's issue-field Priority/Effort:
Urgent→P0, High→P1, Medium→P2, Low→P3; Tiny→T, Small→S, Medium→M, Large→L.
The copy command prefers genuine standard Priority/Size fields if they exist,
otherwise genuine Legacy fields; displayed issue fields do not count as Project
fields. Verify the intended destinations and resolve schema clashes first.

Preview without writing:

```bash
basectl gh project issue copy-fields --project base --owner basefoundry --direction issue-to-project
```

Only after maintainer authorization, apply with a fresh before-state export path:

```bash
basectl gh project issue copy-fields --project base --owner basefoundry --direction issue-to-project \
  --write --export ./base-project-10-rollback-before.json
```

Retain that export. The reverse copy writes one Project-field value per request
with eight seconds between requests: allow about six hours at the original
migration population for both fields, plus creation/API/verification time.
Recalculate pacing from the actual population; do not parallelize those writes.
Read back every copied value against the mapped issue-field source with zero
mismatches, no unmapped source option, no unverified/truncated reads and no
unexplained membership/source drift. Verification makes no compensating writes;
investigate failure and use a fresh export on any reviewed retry.

Only after complete successful readback switch `.github/base-project.yml` to
`project.field_source: project_fields` through a reviewed repository change.
Risk tier and dates remain in issue fields; Risk is required at Ready in rollback
mode too. Never delete source issue fields or write both homes as active sources.
Other repositories use their own approved snapshots and rollback maps.
See [the Base profile](governance/BASE-PROFILE.md#metadata-and-current-sources)
for the Base-only Legacy deletion condition and retained migration evidence.

## Preferred GitHub Interface

Use the Base auth wrapper when diagnosing or repairing local GitHub CLI access:

```bash
basectl gh auth status
basectl gh auth refresh --scope project
```

`auth status` reports credential state without exposing token values and
distinguishes network failures from unavailable login. `auth refresh` updates
the stored GitHub CLI credential and can request additional scopes, but it does
not change `GH_TOKEN`, `GITHUB_TOKEN`, or the corresponding Enterprise
variables. Those environment tokens take precedence over stored credentials;
rotate or unset them at their source before refreshing the stored credential.

Keep login and refresh explicit. Ordinary `basectl gh` commands should report
an actionable login or scope hint rather than silently starting an OAuth flow.

Use `basectl gh` as the preferred interface for Base repository GitHub
workflows when it supports the operation.

This keeps Base dogfooding its own workflow tool for common issue, branch, PR,
and repository hygiene tasks. For example, prefer `basectl gh issue create`,
`basectl gh issue start`, `basectl gh pr create`, and `basectl gh branch prune`
over hand-written `gh` commands when those commands are available and local
tooling is authenticated.

`basectl gh issue create` defaults to the `enhancement` category when
`--category` is omitted and prints that choice. Issues are unassigned unless
`--assignee <login>` is passed or `.github/base-project.yml` sets
`project.issue_defaults.assignee`; pass `--no-assignee` to ignore a repo-local
default for one issue. `basectl gh pr create` requires the current branch to
follow the Base `<category>/<issue>-<YYYYMMDD>-<slug>` convention and
adds `Fixes #<issue>` to a generated draft by default. Supplying a body
or body file bypasses generation. Use `--no-fixes` to disable automatic linking. Every multi-slice PR, including the last, and a single-PR issue whose acceptance
needs the merged change use `Part of #<issue>` and
`basectl gh pr create --no-fixes`. `Refs #<issue>` is non-owning traceability;
it supplies no delivery, closure or Status evidence. An invalid branch fails before
`gh pr create` runs.

Run `basectl gh pr preflight` to check the current branch without creating a PR.
For example, `enhancement/117-20280229-check-input` passes when #117 is an
accessible issue with only `enhancement` among the category labels.
`enhancement/117-20270229-check-input` fails because the date does not exist.
Use `basectl gh pr preflight --repo OWNER/REPO --format json` for a specific
target and [machine-readable results](inspection-json.md#gh-pr-preflight).
The target defaults to `GH_REPO`, then origin. Use the active GitHub host.
Both commands require an explicit `--head` or `-H` value to match the checked-out
branch. Check it out first. Use separate options for head and repository.
Creation repeats the check even with an explicit body or `--no-fixes`.
CI runs the same validator from the trusted workflow without reading PR code.
`basectl gh issue start` updates the linked repo Project to `In Progress` and
verifies the transition before printing the worktree handoff. If the target
repository has no linked Project, it reports that condition and continues;
pass `--no-project` for an intentional Project-independent handoff, or use
`--project`, `--project-owner`, and `--allow-cross-repo` for an explicitly
selected Project.
When `base_manifest.yaml` declares `github.pr`, PR creation renders the body
from that project policy and still preserves the issue link.

Fallbacks are allowed when `basectl gh` does not support the needed operation,
when local GitHub CLI authentication is unavailable, or when the GitHub
connector provides a safer structured API for the task. In those cases, use the
GitHub connector, raw `gh`, or `git` as appropriate and keep the resulting
issue labels, branch names, assignments, and PR bodies aligned with this
policy.

## GitHub API Budget Discipline

Treat GitHub API budget, especially Project V2 mutation capacity and
content-generating issue, PR, label, and comment writes, as shared
infrastructure. Agents and scripts should be quiet, exact, and idempotent even
when the primary API rate limit still has capacity.

Use these rules for issue and Project writes:

- Serialize mutating requests. Do not run parallel `gh issue`, `gh pr`,
  `gh label`, comment, or Project field writes against the same repository or
  Project.
- Prefer exact-item GraphQL or Base wrapper operations when the issue, PR, or
  Project item is already known. Avoid broad Project scans to update one issue.
- Read the current item state first, compute the minimal diff, and write only
  fields that actually need to change.
- Reuse data gathered earlier in the run instead of refetching the same issue,
  Project item, or field schema repeatedly.
- Page through lists only when the task genuinely needs a list. Stop once the
  target item is found.
- Keep dry runs read-only. They may explain planned writes, but should not probe
  by performing and undoing mutations.

If GitHub reports rate limiting, abuse detection, a secondary limit,
content-generation throttling, `retry-after`, or `x-ratelimit-reset`, stop
mutating immediately. Wait for any reset or retry window GitHub provides, then
retry the smallest failed operation once. If pressure continues, leave the item
unchanged, report the exact operation that failed, and resume later instead of
looping or widening the scan.

GitHub Apps are appropriate for recurring multi-repo automation that needs its
own installation-level rate budget and narrowly scoped permissions. They are not
required for ordinary one-off Base issue, PR, or Project updates from a local
development session.

## Watching GitHub Actions

Use `basectl gh watch --repo OWNER/REPO --run ID --sha FULL_HEAD_SHA` for
attended CI monitoring on GitHub.com, including downstream release runs.
Select the expected revision independently. Run the watcher once and await
its result. Do not wrap it in an agent polling loop. It uses the existing
GitHub CLI credentials and makes no model calls. The first read is immediate.
Subsequent delays are 15, 30, 60 and then 120 seconds, subject to longer
server backoff. The original 45-minute deadline (90 with `--release`) includes
requests, waits and any retry. `--timeout N` shortens it to N whole minutes.

The watcher prints one JSON result. Zero requires a successful run and
consistent job evidence. `--job NAME` additionally requires a unique successful
job of that exact name. A nonzero result requires inspection. Read the run URL,
status, elapsed seconds, attempt, reason and next action. A monitor deadline
does not cancel jobs, confirm a GitHub timeout or authorize publication.
Existing `basectl gh pr checks` remains a passthrough. Standalone GitHub CLI
calls, hosted workflows and external monitoring do not acquire this lock.

### Retry ownership and recovery

Observation is the default. Use `--retries 0` for an explicit read-only ceiling.
Only pass `--authorized-retry-job ID` when you have **already** verified
exclusive authority to rerun that job and its dependents, including any
side effects. Never use it while another operator or automation such as
#2903 can retry. The local lock cannot coordinate independent hosts.
A budget of one grants no permission. The only supported retry is a sole
cancelled job on the first attempt with no runner or steps and GitHub's
explicit hosted runner acquisition failure. Test failures, competing runs,
missing evidence or prior attempts stop dispatch.

Keep the private journal under `~/.base.d/gh-watch/`. One local watcher
owns a repository and revision at a time. Workflow, event and branch bind
the time budget across replacement runs and jobs. The watcher records run
and job IDs by attempt and reserves a retry before sending it. Resume with
the same arguments plus `--resume` to require existing history. Never clear
state, switch machines or start a fresh budget to bypass a stop. On corrupt
history, clock rollback, interrupted dispatch or uncertain outcome, inspect
Actions and reconcile manually. Do not replay the request. Stop using the
watcher and inspect checks manually for rollback.

## Branch Names

Every non-default branch must be derived from the issue category:

```text
<category>/<issue>-<YYYYMMDD>-<slug>
```

Examples:

```text
bug/245-20260529-fix-profile-project-prompt
enhancement/222-20260529-add-changelog
documentation/241-20260529-document-github-workflow
ci/246-20260529-pin-shellcheck-version
security/247-20260529-restrict-log-permissions
```

Use `enhancement/` for maintenance work unless the issue is more specifically
`documentation`, `ci`, or `security`.

This is a repository policy, not a convention owned by a particular coding
agent. Humans, Codex, Copilot, other AI tools, GitHub Actions, and Base helpers
must use the same shape. Prefixes such as `feat/`, `agent/`, `codex/`, and bare
`<issue>-<slug>` names are invalid. `YYYYMMDD` must be a real calendar date.

`basectl repo configure` creates or updates the active `Base branch naming`
GitHub ruleset, requesting a branch-name regular expression for all non-default
branches. The default branch is excluded and remains protected by the separate
`Base default branch protection` ruleset. GitHub documents branch/tag-name
[metadata restrictions](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#metadata-restrictions)
as a GitHub Enterprise feature; general repository-ruleset availability on Free
does not establish support for this particular rule. A successful configuration
write, `enforcement: active`, or a rules-for-branch response establishes the
stored configuration, not demonstrated rejection of an invalid ref write.
When GitHub explicitly rejects repository rulesets or the branch-name rule,
Base reports that enforcement was skipped and keeps the trusted issue branch
policy workflow as the fallback. API acceptance alone does not establish that
the repository is protected at push time.

The [#2569 investigation](https://github.com/basefoundry/base/issues/2569#issuecomment-7630203234)
reproduced this distinction on 11 December 2026: `basefoundry` reported the Free
plan, while ruleset `18969101` was active, had no bypass actors, and appeared in
the rules-for-branch response. The invalid name
`ci/2569-ruleset-probe-20261211` was nevertheless accepted by `git push` and the
Git Data REST API, exercised both directly and through its `gh api` client.
Git creation and update with a new commit also succeeded. Each temporary ref
was deleted and its absence verified. For this repository/plan, branch-name
rejection at push time is therefore unavailable; the required PR status below
gates merges into the default branch. Revalidate with an explicitly authorized
throwaway-ref probe after a plan or capability change before claiming
synchronous enforcement. Read-only configuration checks are not such a probe.

Teams can declare an optional `.github/base-review-policy.yml` with
`required_approving_reviews` from 0 through 6 and
`require_code_owner_review: true|false`. `basectl repo configure --dry-run`
shows the requested policy; apply mode reads the existing default-branch
ruleset and preserves any stronger approval or code-owner requirement. An
absent file preserves the solo-maintainer-compatible default of zero required
approvals. The command fails closed when a declared policy cannot be validated
or the effective GitHub settings cannot be read back.

Where enforced, the regular expression validates shape but cannot look up the
referenced issue or validate a calendar date.
`.github/workflows/issue-branch-policy.yml` validates the branch shape, real
calendar date, and issue/category relationship after a PR exists. Its
trusted `pull_request_target` job never checks out pull-request code; it reads
the PR and issue through GitHub APIs, requires exactly one standard issue
category, compares that label to the branch prefix, and publishes
`base/issue-branch-policy` on the PR head commit. It only reads PR and issue
data through GitHub's API and publishes the status using the default
`GITHUB_TOKEN`; it does not execute PR code. In a public repository, GitHub
requires an Actions event policy permitting `pull_request_target` for
`.github/workflows/issue-branch-policy.yml`. Event rules are allowlists, so the
policy must also permit `issues` and `workflow_dispatch`, and must target this
workflow path rather than all workflows. If a PR head's run fails to start,
dispatch the workflow from the default branch as a fallback:

```bash
gh workflow run issue-branch-policy.yml --ref <default branch> \
  -f pull_request_number=<N> -f head_sha=<SHA>
```

Label and unlabel events find all matching open pull requests and queue
default-branch workflow dispatches for them. Validation is serialized by head
commit, checks every open pull request sharing that commit, and revalidates
peers left on an earlier commit when a pull request synchronizes. Those
dispatches share the head commit's concurrency key, so they supersede any older
validation that read the previous issue category or branch state. After the
workflow is active and a default-branch dispatch has produced a successful
GitHub Actions status within the previous seven days, `basectl repo configure`
binds that context to the GitHub Actions integration and adds it to `Base
default branch protection` as a required check. Feature-branch workflow runs
cannot bootstrap the requirement. Until then, configuration warns and leaves
the status optional rather than blocking every merge with a check that cannot
run. Reconfiguration preserves an already trusted requirement when workflow
run history expires and fails closed on unexpected API errors or an existing
unbound requirement without a recent trusted success.

GitHub commit statuses are SHA-scoped rather than pull-request-scoped. The
workflow therefore aggregates every open pull request sharing a head commit
and treats any mismatch as a failure for that commit. The status workflow is
asynchronous and also validates pull requests whose branches live in forks that
this repository's branch ruleset cannot govern. Once its status is required, it
blocks nonconforming PRs from merging into the default branch, but it never
prevents a direct branch create or push. An available, behaviorally verified
branch-name metadata rule can additionally reject invalid ref writes in its
owning repository; do not infer that boundary from the ruleset's presence alone.
Local PR preflight is
tracked separately in [#2570](https://github.com/basefoundry/base/issues/2570).

Before committing or opening a pull request, verify the active branch is not
`main` and follows the issue-backed branch convention.

## Worktrees

All pull request implementation work should happen in a dedicated worktree.

The main checkout can stay as the user's active working copy:

```text
~/work/base
```

Issue work should use:

```text
~/work/base-worktrees/<slug>
```

Base-supported worktree creation keeps implementation and review roots next to
the repository, never inside it. `basectl gh issue start` prints the canonical
peer path, and `basectl gh review fetch` rejects an explicit root that resolves
to the repository or any descendant of it, including through a symlink. This
keeps worktrees out of the primary checkout so workspace synchronization can
reason about the checkout independently of unmerged work.

Before creating a worktree, check whether the current checkout is already a
linked worktree for the intended issue:

```bash
git rev-parse --git-dir
git rev-parse --git-common-dir
git branch --show-current
git rev-parse --show-superproject-working-tree
```

When the git directory differs from the common directory, and the checkout is
not a submodule, the current checkout is already a linked worktree. A
non-empty `--show-superproject-working-tree` result means the checkout is a
submodule and should be treated as a normal repository for worktree detection.
Continue in an existing issue worktree instead of creating a nested or
duplicate worktree. If the checkout is a normal repository, create the issue
worktree from current `origin/main`.

Create a worktree from current `origin/main`:

```bash
git fetch origin main
git worktree add -b documentation/241-20260529-document-github-workflow \
  ~/work/base-worktrees/documentation-241-github-workflow origin/main
```

Keep the worktree while the pull request is open so review feedback can be
handled on the same branch. Cleanup happens after merge, or after an explicit
discard decision.

For every merged PR, including one slice of an open issue, the agent verifying
the merge owns an attended cleanup attempt. If no agent handled the merge,
the next attended session in this repository checks outstanding handoffs
before it ends. Handle each PR separately. Leave open slices and contributors’
forks alone.

### Cleaning up one PR

**Check authority first.** Respect explicit holds. Check the
[Base activation record and limits](governance/BASE-PROFILE.md#current-command-and-platform-boundaries).
Until activation, [D2](#review-worktrees) permits eligible review cleanup only.
Preview implementation cleanup and obtain separate authorization before
applying it. After activation, the attended agent may apply the verified
removals below without routine per-merge approval. A merge alone proves
neither eligibility nor completion.

**Verify the target.** Work from a safe checkout outside all removal targets.
Match the repository and origin, merged PR number, recorded head OID, merge
result and current default branch against GitHub. Check that the local default
branch is current and contains the merge result. Verify the installed
`basectl` supports `--pr` on all three commands. Stop and report any missing
support or evidence. Never substitute a repository-wide operation.

**Preview one step at a time.** Use the same positive decimal PR number
throughout. For PR #2936, take each preview below immediately before its step.

```bash
basectl gh review prune --pr 2936
basectl gh worktree prune --pr 2936
basectl gh branch prune --pr 2936 --remote
```

For each step, inspect the dry-run before proceeding. For a custom review
root, pass the recorded durable `--root` on every review command. Check every
proposed path, ref and tip against the selected PR. If authorized and eligible,
repeat **only that command** with `--yes` in the same attended session, with
identical repository, PR, root and remote scope. A scope or evidence change
invalidates the preview. Re-preview before any newly authorized attempt.
Verify the remaining paths and refs and repeat the preview before moving on.
An already absent artifact needs no apply.

1. Review pruning handles only clean, detached, metadata-owned review
   checkouts and their verified review refs and records.
2. Worktree pruning removes an eligible linked implementation checkout and
   conditionally deletes its local branch. An attached branch stays protected
   from branch pruning.
3. Branch pruning with `--remote` checks the remaining local branch, live
   origin branch and direct tracking ref. A deleted origin branch alone proves
   nothing about local work. A covered stale tracking ref can remain eligible.

Scoped branch and worktree runs require `jq`, GitHub CLI access, a matching
GitHub origin and complete paginated PR evidence. Base rechecks the selected
PR before each removal. Only a unique same-repository source qualifies.
Even a tip in default history needs coverage by the selected head and
corroboration of the merge result. Remote cleanup requires one matching
fetch and push destination and the standard origin tracking mapping. It
leases the live tip and verifies remote absence before conditionally
deleting the direct tracking ref at its expected OID.

**Stop on uncertainty.** Preserve dirty or untracked work, locked, current,
protected or unowned checkouts, open, shared, reused or fork sources, later
commits, gone upstreams and ambiguous evidence. Stop on drift, incomplete
inventory, invalid registration, failure or partial removal. Do not retry
automatically, broaden scope, force removal, use raw Git deletion or use
`--closed-unmerged`. Scheduled and unattended cleanup, legacy migration and
exceptional recovery are outside this authority.

**Report the outcome.** At handoff record the PR, commands and result for
each checkout, review ref and record, local branch, origin branch and tracking
ref. Distinguish removed, already absent, retained with reason, partial and
failed. Preserve uncertain artifacts. Send exceptions to Ramesh with evidence,
reason and next safe action. For example, if the directory was removed but
the branch deletion failed, report both results as a partial cleanup. Leave
the branch intact pending a separate recovery decision. Keep private paths
in the private handoff.

### Repository-wide pruning

These commands are for separately directed manual maintenance. They do not
belong in the attended post-merge sequence. A closed-unmerged discard requires
its own explicit decision.

```bash
basectl gh branch prune
basectl gh branch prune --yes
basectl gh branch prune --remote --yes
basectl gh branch prune --remote --closed-unmerged
basectl gh branch prune --remote --closed-unmerged --yes
basectl gh worktree prune
basectl gh worktree prune --yes
basectl gh worktree prune --closed-unmerged --yes
```

The command is dry-run by default. Its report names the mode and resolved default
branch, then groups full names by outcome and reason. Each domain's inspected
total equals removed (would-remove in preview) + retained + partial + failed.
Local `refs/heads/*`, live GitHub `refs/heads/*` and local
`refs/remotes/origin/*` are separate domains. Tracking totals use the inventory
from before any push: a tracking ref removed by a successful GitHub branch
deletion is counted once locally, separately from the server branch. Symbolic
`refs/remotes/origin/HEAD` is listed with its target and excluded from inspected
outcomes; a direct HEAD ref is inspected. Tracking-ref removal does not itself
delete a GitHub branch.

Attachment is a secondary attribute. An earlier PR-state retention may not
evaluate attachment, so the attached-worktree reason is not a complete worktree
inventory. `no PR uses this exact source-branch name` describes the lookup;
a number in an alias does not establish a PR association or safe deletion.
Available PR numbers and closed dates/ages remain on each row. Worktree reports
inspect branch-attached registrations and separately list excluded detached
paths. Preview makes local branch deletion conditional on apply checks. If the
worktree is removed but its branch deletion is refused, apply reports one partial
outcome and exits 1. Invalid metadata includes remediation and preserves the
path and branch. Unavailable verification is failed-preserved, rather than
ordinary retention; a whole-operation failure reports unavailable item totals.
Phase diagnostics and elapsed wall time go to stderr at actual waits. Nested
timings are not additive; an ancestry-only run has no PR-load phase.

`--remote` combines GitHub branch cleanup and stale local tracking-ref cleanup.
Local/worktree tips already ancestral to the explicit default branch remain
eligible. For squash/rebase cleanup, Base checks individual same-repository PRs:
the reported merge result must be in default history, and merging the reported
head into that result must reproduce its tree. The candidate must equal or be
ancestral to that corroborated head. A reused name, fork PR or null head
repository cannot authorize unrelated work. Relevant same-repository open PRs
remain protected. When needed, one paginated REST read is shared by the
invocation; there is no per-branch GraphQL or extra PR-detail request.

Closed-unmerged branches remain review-only by default. `--closed-unmerged`
selects only tips equal to or ancestral to the closed PR's recorded head;
`--yes` applies that scope. Later or different work stays retained, including
when an older PR for the same name merged. This is explicit discard consent,
not proof of a merge. Reachability through GitHub's `refs/pull/<N>/head` is
long-standing practice, not a documented retention guarantee.

Known noncoverage is ordinary retention. Separate grouped reasons distinguish a
closed head that does not cover the tip, an ineligible head repository, a
corroborated merged head that does not cover the tip, and an uncorroborated
reported head. Rows show the available PR identities, tip, recorded head, merge
result, default OID and cause. A corroborated same-repository merge that covers
the tip can establish eligibility despite unavailable evidence on another PR
record; relevant open-PR protection is checked first. Without a covering proof,
missing required objects, malformed/inconsistent evidence,
failed reads or tool errors produce one failed-preserved outcome and a nonzero
exit. Resolve the cause and rerun the preview before applying. Base does not
fetch missing objects implicitly. The merged-head check feature-detects
`git merge-tree --write-tree`; unsupported Git preserves candidates needing
that check, while direct ancestry cleanup can still work.

Remote branch pruning is deliberately conservative. Its tip comes from live
`git ls-remote --heads origin`, never a possibly stale tracking ref, and PR
authority requires a matching non-null head repository. Deletion uses an
explicit expected-OID lease. A refused push is reported with its actual cause
and is never retried at a new tip. The server branch is failed-preserved;
tracking refs are accounted separately by their observed presence after pushes
and explicit prune. A rejected lease does not predict tracking-ref removal.
Default/current branches and branches named by a worktree's HEAD or its
in-progress rebase/bisect state stay protected, including branches reserved by
`rebase --update-refs`. State is read from each worktree's Git metadata even
when its checkout directory is missing, including the invoking worktree while
its HEAD is detached. Detached-HEAD pseudo-entries are not local branch
candidates; local enumeration inspects only explicit `refs/heads/*` entries.

Worktree pruning is also dry-run by default. It verifies coverage before
removing a clean, non-current branch-attached directory, then rechecks its tip,
HEAD, attachment and cleanliness immediately before removal. Local ref deletion
compares the original OID atomically, checks HEAD and rebase/bisect attachment
again and cleans branch
configuration only after success. A changed tip before removal preserves both
artifacts as a failed verification. A compare-and-delete refusal after removal
preserves the branch/configuration as one partial outcome and exits 1. Existing
upstream/delete checks still run on apply after worktree removal; preview's
conditional wording does not promise branch deletion. With `--closed-unmerged`,
only tips covered by the recorded closed head are selected. That option deletes
only local worktree/branch state; remote cleanup requires
`basectl gh branch prune --remote --closed-unmerged`.

A configured upstream whose ref is `[gone]` remains an ordinary upstream-policy
refusal, not unavailable candidate verification. Standalone branch pruning
retains it under `not fully merged to upstream` and exits 0; worktree apply may
remove the directory while retaining that branch as the existing partial/exit-1
outcome. Tool or object errors remain verification failures.

Worktree pruning only handles branch-attached worktrees with valid linked
worktree metadata. If a branch-attached path still exists but is no longer a
valid Git worktree, Base retains the path and local branch, reports a failure,
and does not delete the directory contents. Stop and report this during routine
cleanup. For separately authorized manual recovery, preserve anything needed
from that path, then use `git worktree prune --dry-run -v` followed by
`git worktree prune -v` to remove stale Git administrative records. Git's prune
only removes stale worktree metadata; it does not delete an orphaned directory.
Unmanaged detached worktrees are intentionally outside Base's branch/PR cleanup
boundary and should be handled through the explicit Git command after review.

## Review Worktrees

Review-only checkouts use a separate, detached namespace so a reviewer never
has to create a local `pr-*` branch merely to inspect a pull request. Create one
with:

```bash
basectl gh review fetch 2621 --name stale-worktree-review
```

The command records the checkout outside the worktree itself and uses these
stable names:

```text
refs/base-review/pr/<number>/<slug>
<repo>-review-worktrees/pr-<number>-<slug>
```

The worktree is detached, the review ref is not an ordinary
`refs/heads/pr-*` branch, and the default root is next to the repository root
represented by the common Git directory. Agents acquire and refresh review
checkouts only through `basectl gh review fetch`: do not create PR-head refs
in `refs/heads/*`, `refs/remotes/<unconfigured>/*` or any other ad-hoc
namespace, or detached worktrees of this repository inside tool scratch
directories. Disposable migration-rehearsal repositories are separate from
review checkouts.

Use the default peer root. If an agent sandbox cannot write there, stop and
ask for access or a durable root; never fall back to a scratch directory or
ad-hoc ref. A custom `--root <path>` must be durable, outside tool scratch or
temporary directories, and resolve outside the repository and its descendants.
Record it in a private durable handoff and pass the same root consistently
to later fetch, refresh and prune commands. An omitted/different root or a
missing checkout is not permission to recreate ownership or delete artifacts.
`--refresh` requires valid ownership metadata for the same repository, review
name and resolved root, a clean detached checkout, and both HEAD and the review
ref matching the recorded `head_sha`. Missing, invalid or mismatched metadata,
a different root, a branch-attached checkout, changed HEAD/ref, or failed
inspection at the initial preflight refuses refresh before fetching. After
fetching and verifying `FETCH_HEAD`, Base repeats the ownership checks immediately
before removal and requires the original HEAD/ref OIDs. A refusal keeps the
checkout, review ref and metadata unchanged and names what to inspect; a fetch
that already ran may have changed `FETCH_HEAD`.
Preserve local commits with `git -C <worktree> branch <name>`, then return the
checkout to the metadata's recorded `head_sha` with
`git -C <worktree> switch --detach <head_sha>` before retrying with the recorded
root. Alternatively, fetch under a new `--name`. There is no force-disposal option.

If replacement fails after that preflight, Base attempts to restore the previous
checkout; incomplete recovery identifies the remaining worktree, ref and
metadata. Existing nested worktrees are not moved or deleted automatically;
retain/report them until a separately authorized migration preserves any local
work.
The optional `--repo <owner/name>` selector must match the checkout's `origin`
repository; use a checkout of that repository when reviewing an upstream PR.

For routine review disposal use [Cleaning up one PR](#cleaning-up-one-pr).
The preview defaults to dry-run. Keep the same durable root and PR scope for
preview, authorized apply and verification.

The pruner removes only Base-owned metadata records whose worktrees are inside
the configured review root, still detached and clean, whose local ref and
checkout still match the recorded pull-request head, and whose current GitHub
pull request is merged. Open, changed, missing, dirty, branch-attached,
closed-unmerged, invalid, or unowned review checkouts remain in place and are
reported. `--closed-unmerged` is an explicit opt-in for clean closed-but-not-
merged reviews; it never removes an open review. `--pr <number>` narrows a
preview or cleanup to one pull request.

At the end of each review round, the reviewer checks the PR's current state.
Retain/report an open-PR checkout for the next round, refreshing only through
the clean/owned rules. Closed-unmerged, changed, missing, dirty or unowned
checkouts are retained and reported, never force-disposed. Once merged,
follow the [attended procedure](#cleaning-up-one-pr). Route review artifacts
only through `basectl gh review prune --pr <number>`.

[Maintainer decision D2](https://github.com/basefoundry/base/issues/2752#issuecomment-7372067044)
authorizes an attended agent to apply `basectl gh review prune --pr <number> --yes` only
after inspecting a same-session dry-run with the same root and PR scope.
It covers only metadata-owned, merged, OID-verified review checkouts. Report
removals and every exception. D2 excludes raw Git deletion, closed-unmerged
discard and scheduled or unattended runs. Only the separate authorization
requirement for eligible implementation and origin cleanup changes upon
[#2935 activation](governance/BASE-PROFILE.md#current-command-and-platform-boundaries).

Legacy aliases are tracked in [#2752](https://github.com/basefoundry/base/issues/2752),
not owned by a prefix or retroactively adopted by the review pruner. The
inspected migration population includes every local branch except protected
main, refs under unconfigured remote namespaces, all `refs/base-review/*`
(including invalid/orphaned ownership records), the stash and every registered
worktree. Main is retained as context. Inventory dispositions are disjoint:

| Disposition | Meaning |
|---|---|
| protected | Main or an alias associated with an open PR, regardless of name/namespace. |
| retain-recovery | Stash or a recorded recovery ref; never migration deletion. |
| retain-attached | Branch-attached artifact or candidate OID matching a registered detached HEAD. |
| retain-ambiguous | Unproven association/history, divergent or unavailable proof, or an unowned detached scratch worktree, including missing/invalid registrations. |
| owned-review-lifecycle-only | Valid metadata-owned review artifact; use the existing owned lifecycle, never raw migration deletion. |
| proposed-remove | Every positive-evidence condition in #2752 holds; a proposal for S2, not approval. |

Keep secondary reasons, ownership validity and attachment cross-links even
when another reason determines the primary disposition. Association requires
the destination-matched fetch refspec from the full reflog (parse every
refspec), or an exact PR source-head-ref match. A merged PR alone is not enough:
prove the candidate tip and local committed history are included in its
recorded current head, and retain recovery, attached and uncertain refs.

S1 captures complete available ref and relevant worktree HEAD reflogs before
they expire, proposes removals, verifies a self-contained bundle and restores
every selected OID in a disposable repository. Its audit/apply/restore command
set is issue evidence, not a checked-in executable. Actual manifests, reflogs,
journals and archive locations remain private in durable storage outside the
repository and tool scratch directories; public evidence uses redacted
locations, counts, checksums and the proposed ref/OID list. S1 completes only
after its guidance PR merges and Ramesh accepts the linked non-PR evidence on
the issue.

S2 requires that acceptance, #2747's merged and verified fix under D3, and
Ramesh's explicit direction against the concrete manifest/command set. S1
deletes no legacy refs. Apply rechecks attachment immediately before each
expected-OID deletion, uses one ref per transaction and journals each result.
Changed, missing, newly attached, symbolic or uncertain refs remain retained;
new/unselected refs remain untouched. Restore is create-only or into a separate
recovery namespace, never a bundle fetch into live names. Keep the archive,
manifests, full reflogs, journal and recovery instructions until Ramesh accepts
S2 and records recovery disposition; agents never delete them afterwards
without explicit direction.

If a worktree is removed but its local branch cannot be deleted, the command
retains the branch, reports the incomplete cleanup, and exits nonzero. Resolve
the branch condition before treating the cleanup as complete.

For separately authorized repository-wide maintenance only, when
`basectl gh branch prune` reports branches attached to worktrees, preview
those worktrees with `basectl gh worktree prune`, apply the safe removals with
the same `--closed-unmerged` scope when needed, and rerun the branch-prune
command. The `--remote` option belongs to `basectl gh branch prune`; worktree
pruning only removes local worktrees and their local branches.

For merged PRs, stay within [the single-PR procedure](#cleaning-up-one-pr).
The supersession procedure below has separate authority.

### Agent configuration in review checkouts

On create and refresh, `basectl gh review fetch` warns if the pull request
changes known agent files or if Base cannot check the changes. In either
case, take the same precautions. Review rules come from the base branch.
Do not grant workspace trust for the repository. Claude Code trust covers
every worktree, including future review checkouts.

Do not start any agent session in the checkout. Claude Code loads instructions
at launch there. Starting above the checkout is insufficient. The first read
of **any** checkout file, even `README.md`, can load its instructions.
Inspect **all** review files as Git blobs from a trusted base-branch checkout
or workspace with `git show <head-oid>:<path>` without filters. You can still
run commands from outside the checkout, subject to the usual trust checks.
For Claude Code sessions started above the review root, the user-level
`claudeMdExcludes` setting can exclude review instructions. Base neither sets
nor requires it.

In an isolated linked-worktree probe without repository trust, Codex CLI
0.136.0 included `AGENTS.md` and a nested `AGENTS.override.md` in its startup
prompt. A project `.codex/config.toml` developer instruction did not appear.
Other settings, session modes and first-read behavior remain unverified.

A silent comparison only covers known paths. It cannot detect instructions
hidden in ordinary files or establish trust in manifest commands.

## Superseded Pull Requests

A pull request closed because another pull request supersedes it has a
different lifecycle from an ordinary abandoned or rejected pull request. The
agent that makes the supersession decision owns the cleanup; it must not leave
the branch as a follow-up task for the user.

Before closing, verify that the replacement pull request carries the work and
record the relationship in the closing comment, for example:

```text
Superseded by #1700. The implementation and follow-up fixes landed there.
```

For an open pull request, the GitHub CLI can perform the close and remote head
branch deletion together:

```bash
gh pr close <number> \
  --comment "Superseded by #<replacement>. The implementation landed there." \
  --delete-branch
```

`basectl gh` does not currently provide a dedicated PR-close wrapper, so raw
`gh` is the supported fallback for this operation. If the pull request was
already closed, delete its remote head ref only after the same replacement
verification:

```bash
gh api --method DELETE \
  repos/<owner>/<repo>/git/refs/heads/<head-branch>
```

Then remove the agent-created local branch and worktree when they are not
current, user-owned, or dirty. Do not remove a user-owned or dirty worktree
without explicit approval. Verify the result before ending the task:

```bash
git worktree list
git branch --list <head-branch>
git ls-remote --heads origin <head-branch>
```

All three checks should show that no agent-owned branch or worktree remains.
If any cleanup step fails, report the exact blocker and continue to own the
follow-up; do not present it as routine cleanup the user must perform. Ordinary
closed pull requests are not candidates for this flow unless a replacement has
been explicitly established.

## Pull Requests

Base pull requests are issue-backed by default. The issue is the planning
record: it owns the problem statement, category, priority, milestone, and
Project tracking. The PR is the implementation and review record: it explains
what changed, how it was validated, and whether the change is ready to merge.

Keep each PR scoped to one issue by default.

Use the [shared template](#pr-body-sections). Include all of the following:

- a short summary of the change
- the validation commands that were run
- Exactly one owning `Fixes #<issue>` when a single PR has all acceptance
  evidence before merge and Ramesh will merge it
- `Part of #<issue>` when the merge should keep the issue open: multi-PR slices,
  every [delegated merge](#delegated-ready-and-merge) and one-PR issues whose acceptance needs the merged change (see
  [Projects](#projects))
- demo details in category 7 for `needs-demo` work

Prefer small PR trains over large mixed PRs. A train may contain several
worktrees and PRs; each PR has exactly one owning issue and planned slice.
Multi-slice PRs use Part of even for the last slice, and maintainer acceptance
completes the issue after all evidence is accounted for.

Base selects the GitHub template in [its manifest](../base_manifest.yaml).
The `github.pr.required_sections` defaults match the template. Label and path
rules reuse common headings for demo, security, documentation and migration
evidence. Only changes under `.ai-context/**` need the extra
`## AI Context Impact` section. For those changes add it once in the GitHub
editor or an explicit body. The generated draft adds it for a matching path.
Describe the affected asset and how you verified the change.

### PR Metadata Inheritance

When a PR is opened for an issue, inherit metadata selectively:

- Copy the primary category label from the issue to the PR.
- Copy special workflow labels such as `needs-demo` to the PR.
- Assign the PR to the implementer when assignment is useful for review
  queues.
- Declare the sole owner with `Fixes #<issue>` for single-PR acceptance available
  before a merge by Ramesh, otherwise `Part of #<issue>` for the owning issue.
- Use `Refs #<issue>` only for other, non-owning traceability; it never counts
  toward delivery, closure or Status.

Do not copy milestone or GitHub Project fields to the PR by default. Keep those
on the issue so release planning and Project views do not double count the same
work. Follow the issue Project status transitions above instead of adding a
separate PR item to the Project.

PR reviewers are PR-specific and should be selected from the implementation
surface, ownership, and risk of the change rather than copied from the issue.

### Review Feedback

Review feedback should be handled as technical input, not as an automatic patch
queue. Before implementing a suggestion, check whether it is correct for Base's
architecture, product boundaries, supported platforms, and current tests.

Implement clear, correct feedback directly. Push back or ask for clarification
when feedback would:

- move project-specific behavior into Base
- make `check` or `doctor` mutate local state
- broaden a narrow PR into an architecture change
- conflict with existing command contracts or validation rules
- add unused behavior that is not required by the issue

Fix one review item or related group at a time, then rerun the narrowest
verification that proves the change.

<a id="multi-issue-prs"></a>
### One owning issue per PR

Every PR has exactly one owning issue and one planned slice. One issue may
have several planned PRs; there is no multi-issue ownership exception. Other
resolved/duplicate issues receive non-owning references and explanatory
cross-links and close only after verified resolution.

```markdown
## Issue

Part of #123 — S3
Refs #130 — related evidence only
```

For a single PR with acceptance evidence available before merge, use `Fixes #123`.
Every multi-slice PR, including the last, a single PR requiring merged-change
acceptance and every [delegated merge](#delegated-ready-and-merge) use `Part of`. `Refs` never supplies partial delivery of the owner.
See [DESIGN §§8.1–8.3](governance/DESIGN.md#81-issue-to-pr-relationship).

### PR Body Sections

Use the [Base template](../.github/pull_request_template.md) in the GitHub
editor or through `basectl gh pr create`. The CLI generates a draft when no
body is supplied. It adds `Fixes #<issue>` for the branch issue unless an
owning association is present. It cannot infer whether the plan needs
post-merge acceptance. Choose the intent **before** opening the PR.

To prepare an explicit body, copy the template, complete every section
and set the owner and slice. Use `Fixes #123` for pre-merge acceptance of
the only slice. For every multi-slice PR, a single PR needing post-merge
acceptance or a PR that an agent will merge, use `Part of #123` with the slice and submit the authored body:

```bash
basectl gh pr create --no-fixes --body-file path/to/completed-body.md
```

Explicit `--body` (`-b`) and `--body-file` (`-F`) values go to GitHub unchanged.
Include any required conditional sections yourself. A generated draft uses the
linked issue’s labels and detected changed paths. Check the actual diff and
PR labels before requesting review. Generation does not validate the answers.

#### Completing the evidence

Map the slice to the acceptance criteria. Fill all ten
[DESIGN §12.10 categories](governance/DESIGN.md#1210-documentation-impact-and-drift-checks)
with destinations and evidence or `No impact` with a reason. Keep commands,
results, acceptance mapping, regression proof and exclusions together in
category 6. Use category 7 for [demo details](demo-maintenance.md), including
a target, change and location on `needs-demo` work. Cover security and
migration in category 5. Link the [decision index](decisions/README.md)
and applicable records in category 9. In category 10 include the release
entry or reasoned `none` and `Breaking / action required: yes` or `no`.
For `yes`, state the user action.

For example, these are excerpts from completed drafts:

- **Docs-only guide correction.** AC1 → category 3, corrected
  `docs/bootstrap.md#quick-start`. Category 6, AC1 link test passed with
  `python3 -m pytest -q tests/test_documentation_links.py`. Category 10,
  none because the commands are unchanged. Breaking / action required: no.
- **Runtime change.** AC2 → category 4, documented the new option in
  `docs/command-reference.md`. Category 6, the focused BATS regression
  failed on the previous parser and passed after the fix. Category 7,
  update the Base CLI walkthrough in `demo/demo.sh`. Category 10,
  scripts must now pass the explicit option. Breaking / action required: yes.

#### Review evidence

State the risk, how to roll back, where review should start and what you
did not verify (`Not verified: nothing` is valid). Link the author's separate
review record. Keep verdicts and session identifiers out of the body.
Name one accountable Author and one `Assisted-by: AGENT_NAME:MODEL_VERSION`
line per assistant, or `Assisted-by: none` for human-only work. Link
authorized handoffs and preserve prior credits.

Follow [review policy](#review-policy) and
[DESIGN §6.5](governance/DESIGN.md#65-base-review-routing). Reassess the
actual PR independently of the issue route. Independent review is required
until activation. Only after activation can eligible routine changes use
recorded self-review. Escalate uncertainty and restore independent review on
drift. Bind review evidence to the issue number, contract fingerprint, slice
and full PR head.

Use these cases for both draft paths under the
[review exercises](governance/IMPLEMENTATION-PLAN.md#7-issue-and-pr-review-procedure):

| Case | Required response |
| --- | --- |
| A reviewer suggests changes in comments | The author edits. The reviewer may verify. Direct reviewer edits end that role. |
| A material author hands off work or an earlier draft is replaced | Check issue and PR separately. Exclusion on the authored artifact is permanent. If no one qualifies, escalate or wait. No waiver. |
| Authorized lightweight correction | Link both fingerprints, the exact diff and authorization. Verify continuity and continue the round count. A dispute pauses work and merge until resolved and acknowledged. |
| Material issue amendment, even at an unchanged approved head | Pause and draft every open slice. Obtain fresh independent issue review, renewed Ready and explicit resumption. Reassess all slices and require fresh PR review against the new contract. |
| New head or stale evidence | Stop relying on stale evidence. Continue at the next round under [§8.5](governance/DESIGN.md#85-review-comments-responses-and-approval-freshness). Only explicit maintainer authorization for an eligible rewrite can restart the loop. Retain threads and both ledgers. |

### Base-Managed Project Policy

Other repositories choose their own `github.pr.template` relative to the
project root and their own `github.pr.required_sections`. The renderer
adds missing sections from `default`, matching `labels` and matching `paths`
without duplicating headings. Base's matrix is specific to its own policy.

## Milestones

Milestones represent release intent, not workflow state. Active 1.x release
planning should live in the repository's
[GitHub Milestones](https://github.com/basefoundry/base/milestones); the
examples below are shipped historical milestones kept as a product-roadmap
record.

Historical shipped Base milestones:

- `SHIPPED - v0.1.0 - Public baseline`
  Current public baseline for Base's first installable product shape.
- `SHIPPED - v0.2.0 - Adoption polish`
  Installer, Homebrew, README, changelog, issue templates, and workflow polish.
- `SHIPPED - v0.3.0 - Project orchestration`
  Project test execution, mise integration, manifest refinement, and a real
  Base-managed demo project.
- `SHIPPED - v0.4.0 - CI and Linux foundation`
  Linux runtime support and CI-oriented setup/check/doctor behavior.
- `SHIPPED - v1.0.0 - Stable public release`
  Stable manifest contracts, compatibility expectations, and upgrade policy.

Every issue does not need a milestone. Use milestones when the issue contributes
to a concrete release goal.

For the release checklist itself, including `VERSION`, changelog, tags, GitHub
Releases, and the follow-up `basefoundry/homebrew-base` tap update, see
[Release Process](release-process.md).

## Projects

Use one operational GitHub Project per repository. The repo Project title should
match the repository name, and new repo Projects should be copied from
`base-project-template`.

Every Base Project keeps the built-in **Pull request linked to issue** workflow
and **Sync with issue status** off. Status records the decisions in
[DESIGN §5.2](governance/DESIGN.md#52-status-derivation-and-ownership).
On GraphQL, `project doctor` reports an enabled linked-PR workflow as a
`WORKFLOW` finding and exits 1. The REST fallback prints an INFO line that the
workflow check was skipped and preserves the exit code from its schema checks.
The API does not expose the sync setting; check that it is off in each
Project's Workflows UI.

When a one-PR issue needs the merged change for acceptance, its PR description
uses `Part of #<issue>` instead of a closing keyword. Before merge, that
reference alone does not show the PR in the issue's Development section or the
Project's "Linked pull requests" column. After the PR merges, whoever records
the after-merge evidence links the merged PR through the Development section
or `addCloseIssueReferences` and confirms that the issue is still open. Never
link an open PR for this step: merging a linked PR into the default branch
closes the issue before the maintainer can accept the evidence. The maintainer
accepts the evidence and closes the issue under
[DESIGN §5.2](governance/DESIGN.md#52-status-derivation-and-ownership);
linking does not authorize a Status change or closure. The link then fills the
Development section and the column. The persistent column gap remains accepted
for multi-PR issues; see
[DESIGN §8.2](governance/DESIGN.md#82-linking) and
[§8.7](governance/DESIGN.md#87-project-fields-and-linked-prs).

Recommended metadata depends on `project.field_source`:

- `Status`: Backlog, Triage, Ready, In Progress, In Review, Done
- `Area`: shared options plus repository-specific extras, listed in full in
  [`.github/base-project.yml`](../.github/base-project.yml). See the
  [shared purposes](../cli/python/base_github_projects/project_model.py) and
  [Area boundaries/path map](design/development-governance.md#area-path-map), with
  [DESIGN §10.3](governance/DESIGN.md#103-areas-labels-and-views) defining Area
  qualification and vocabulary proposals.
- `Initiative`: repository-specific options declared in the same configuration.
- Unset: Project `Priority` P0–P3 and `Size` T/S/M/L.
- `issue_fields`: issue-field `Priority` Urgent/High/Medium/Low and `Effort`
  Tiny/Small/Medium/Large; Status, Area, and Initiative remain Project fields.
- `project_fields` (rollback only): standard Project `Priority` and `Size`
  fields, with a legacy-name fallback only if a standard field is absent;
  Risk tier and dates remain issue fields.

Keep Status standardized across repos. Shared Area purposes belong in
`project_model.py`; repository-specific Area and Initiative extras/defaults belong
in the repository configuration. Configure adds missing options while preserving
existing definitions and assignments; it does not perform the explicit Area
migration. See [definition propagation](repo-baseline.md#area-definitions-and-propagation)
for template copies, existing Projects and installed Intake/configuration files.
Do not maintain a second option list in this workflow guide.

Useful views:

- Backlog table for open Backlog issues
- Board by status
- By Status table, grouped by Status, with columns in this order: Title, Linked
  pull requests, Status, Priority, Effort, Risk tier, Milestone, Labels, Created,
  Closed, Area, Initiative, Assignees, Start date, Target date, Updated,
  Reviewers, Parent issue, Sub-issues progress, Repository. Its descending sort
  by Closed is a manual UI setting because the API cannot set sorts on Created,
  Updated, or Closed. Doctor compares the live setting and says whether it
  already matches or needs a UI change. If it includes an extra value, the
  finding says what to remove and, when needed, what to set in its place.
- Roadmap timeline

`basectl gh project views --project <title> [--owner <login>] [--config <path>]`
previews drift from Base's four-view definition. Add `--write` to create missing
views and configured issue fields and to update layout, filter and visible
columns in place. REST creation does not preserve display-column order and
rejects Created, Updated and Closed fields, so Base immediately applies the full
ordered column list with GraphQL before checking the readback. Grouping or sort
settings on those three fields are reported as manual UI work and never trigger
recreation; set By Status's Closed descending sort in the UI. Other grouping,
board-column and sort drift stays deferred unless you also pass
`--write --recreate --journal <path>`. The journal is created exclusively with
mode `0600`, records each original view before writes, and lets a rerun resume by
recorded view IDs. Recreation changes the view URL; keep the journal for
recovery. Roadmap date fields and column widths still need manual changes. Views
outside the four standard names are left alone.

When resuming an interrupted recreation, each resumed view keeps its journaled
target throughout that run, even if Base's current view definition has changed.
Other views still use the current definition. If recovery succeeds but the
current spec differs, the command reports that the view was recovered to its
journaled spec, lists every difference with recorded and current values, and
exits `1`. Follow up with `--write` for layout, filter or columns, or
`--write --recreate --journal <path>` for grouping, board columns or sort.
That later run uses the current spec and may reuse the completed journal or
use a new one. With unchanged defaults, repeating recreation with a completed
journal makes no changes. Journal targets are never rewritten to new defaults;
missing or incompatible recorded fields stop recovery safely.

If a repo Project exists with nonstandard views such as GitHub's default
`View 1`, repair it with `basectl repo configure --replace-project`. Base
archives the old Project by renaming and closing it, creates a fresh Project
from `base-project-template`, backfills repository issues, and copies missing
issue field values from the legacy Project. The new Project has a different
Project number and URL. If the Project already has the standard Base views,
`--replace-project` leaves it intact and continues normal metadata repair.

Repo Projects show workflow and prioritization. Milestones show release
grouping. Cross-repo portfolio Projects should be curated roll-ups rather than
the default destination for every repo issue.

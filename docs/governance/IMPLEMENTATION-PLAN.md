# Base Ecosystem Governance Implementation Plan

**Version:** 4.11, 6 December 2026
**Status:** Plan; each implementation step requires its own issue/PR train and maintainer authorization.
**Owner:** Ramesh (codeforester)
**Companion:** [Base Governance Design](DESIGN.md), v1.11, with the scope/dependency reconciliation and bounded pilot amendment tracked in [#2780](https://github.com/basefoundry/base/issues/2780). The #2745 field-provenance/historical-cleanup and earlier decisions remain in force.
**Implementation tracker:** [#2665](https://github.com/basefoundry/base/issues/2665)
**Plan-review issues:** [#2691](https://github.com/basefoundry/base/issues/2691) (initial adoption through [PR #2692](https://github.com/basefoundry/base/pull/2692)); [#2695](https://github.com/basefoundry/base/issues/2695) (accepted follow-up through [PR #2696](https://github.com/basefoundry/base/pull/2696)); [#2700](https://github.com/basefoundry/base/issues/2700) (v4.3 design-alignment follow-up); [#2702](https://github.com/basefoundry/base/issues/2702) (v4.4 plan alignment, merged through [PR #2705](https://github.com/basefoundry/base/pull/2705)); [#2703](https://github.com/basefoundry/base/issues/2703) (v1.5 design decisions and v4.5 plan alignment, merged through [PR #2707](https://github.com/basefoundry/base/pull/2707)); [#2706](https://github.com/basefoundry/base/issues/2706) (v1.6 loop-extension rule and v4.6 plan citations); [#2719](https://github.com/basefoundry/base/issues/2719) (v1.7 Status writer and linked-PR amendment, and v4.7 alignment); [#2727](https://github.com/basefoundry/base/issues/2727) (v1.8 one-PR linking amendment and v4.8 audit alignment); [#2732](https://github.com/basefoundry/base/issues/2732) (v1.9 Base Legacy-field deletion exception and v4.9 migration alignment); [#2745](https://github.com/basefoundry/base/issues/2745) (v1.10 field-provenance and one-time historical-cleanup amendment and v4.10 alignment)
**Current amendment:** #2780 records the 6 December scope/dependency reconciliation, the 5 December ordinary-review pause and a separately activated bounded Stage 1 pilot. The #2745 S1 amendment and separate S2/S3 authorization gates remain unchanged.
**Design-review record:** [#2663](https://github.com/basefoundry/base/issues/2663), closed; it is not the implementation tracker.

This plan replaces v3.1 after review. Version 4.1 was adopted through #2691/#2692 and version 4.2 through #2695/#2696. Version 4.3 aligned the plan with design v1.4 and recorded Step 3's completion through #2700/PR #2701, following #2698/PR #2699. Version 4.4 aligned the remaining superseded plan lines with v1.4 through #2702/PR #2705. Version 4.5 recorded the v1.5 decisions through #2703/PR #2707, including the field, form, release-note and provenance rules in DESIGN §§4.2, 4.4, 7.1–7.2, 8.4, 10.1–10.3, 12.10, 13.3 and 18.2. Version 4.6 cited the v1.6 loop-extension rule (DESIGN §6.2 step 6) in the plan's loop and exit-evidence lines through #2706. Version 4.7 aligned the Status writer inventory, Stage 1 process-miss signal and rollback with DESIGN v1.7 and decision 31 through #2719/PR #2725. Version 4.8 added the missing-link and unsafe-link audits and aligned template and PR-loop guidance with DESIGN v1.8's one-PR exception through #2727/PR #2731. Version 4.9 recorded Base Project #10's exception to the Legacy-field retention rule and its rollback after deletion under DESIGN v1.9 through #2732/PR #2739. Version 4.10 recorded #2745 S1's bounded one-time cleanup, Risk provenance and optional Start date conventions, and v1.11.0 foundation/release gate under DESIGN v1.10. It incorporates the v4.0 draft, the accepted decisions recorded with the design review, and the pre-Triage findings on issues #2666–#2690. It separates the 1.11 foundation from four governance releases and preserves the original scope of earlier work while that work is crosswalked.

The first plan adoption was reviewed through #2691 and merged in #2692; the v4.2 follow-up was tracked in #2695 and merged through #2696. The v4.3 alignment is tracked in #2700 and PR #2701; the v4.4 follow-up is tracked in #2702 and PR #2705; the v4.5 follow-up is tracked in #2703 and PR #2707; the v4.6 follow-up is tracked in #2706; the v4.7 amendment is tracked in #2719; the v4.8 amendment is tracked in #2727; the v4.9 amendment is tracked in #2732; the v4.10 amendment is tracked in #2745; this v4.11 reconciliation and interim-review amendment is tracked in #2780. Subsequent work is tracked in #2665, requires its own issue/PR train, and needs maintainer direction. This plan does not itself authorize implementation.

## 1. Purpose and operating rules

The rollout establishes a documented, evidence-based issue and PR lifecycle across Base and Base-supported projects. Every implementation change remains issue-backed and reviewed. A package can have several implementation issues; an issue can have several delivery slices only when the plan names each slice and its acceptance outcome. The planned slices, not the history of PR numbers, determine completion.

The rollout uses the lifecycle **Backlog → Triage → Ready → In Progress → In Review → Done**. Triage remains between Backlog and Ready. Implementation-stage Status follows the accepted design's §5.2; this plan does not restate that rule. Step 3 is complete; any further proposed design change requires its own issue and PR. A user-reported bug may be fixed when needed without waiting for its governance stage; it remains issue-first and follows the failing-test-first rule, review loop, and security boundaries. The maintainer decides the release timing for that fix.

Each repository configures separate issue-loop and PR-loop limits, initially three rounds each. The initial review counts as round one. Issue-finding disposition and verdict freshness follow DESIGN §§6.2–6.3; PR finding responses, verification, thread resolution and freshness follow §8.5. The maintainer may grant bounded extensions under DESIGN §6.2 step 6. Disputes, unavailable required reviewers, and findings unresolved at the final limit go to the maintainer. The merge gate and Stage 1 approval policy follow §8.6. The maintainer retains merge and release authority.

Issue and PR reviewer independence follows DESIGN §6.1. Stage-specific reviewer identity and provenance follow §13.3; attribution limits and override audits follow §14.3. This plan does not treat GitHub account attribution as proof of which agent acted.

Every issue and PR uses the ten documentation-impact categories in the design. Each category names a destination or an evidence-based no-impact reason. Each implementation PR supplies a release-note line or a reasoned `none`. Every user-found bug gets a failing test before its fix unless the PR explains why a test is not possible; the pilot counts these exceptions. Any meaningful process change updates all documents that describe that process in the same PR.

Security-sensitive automation starts read-only. Issue text, PR descriptions, comments, diffs, test output, and artifacts are untrusted input. Reviewer jobs receive minimum permissions, no secrets, pinned actions/dependencies, and no ability to execute untrusted code. Hosted model calls require a threat review and permission test and must record provider, data disclosure, and retention assumptions. Security, trust, credential, installer, workflow/ruleset, release, and MCP paths always require maintainer review. These boundaries are named in reviewer rules (#2680), apply to the read-only reviewer (#2580), and prohibit agent repair on those paths under the deferred repair gate (#2581). Automated fixes are not authorized by this plan. Any later repair capability needs its own authorization model, branch-scoped short-lived credentials, diff allowlist, tests/scanners, kill switch, and maintainer review; agents never merge, release, publish, or change policy.

### 1.1 Interim review pause and bounded Stage 1 pilot

Ramesh's [5 December decision](https://github.com/basefoundry/base/issues/2665#issuecomment-7442013787)
pauses independent issue reviews for ordinary work until the automated issue/PR
loop replaces the interim process. Claude or Codex may open issues; authors fold
in already-posted findings without another issue-review round. Ramesh sets Ready
on the complete contract without an independent Ready verdict, and Codex
implements. Record the current contract fingerprint at Ready; do not invent a
review verdict. Triage and In Review are Ramesh's queues, Ready is Codex's queue,
and In Progress is Codex's work. Ramesh retains Ready, Done, overrides and merge.

PRs in v1.11.0 still require independent review under §7.2 and DESIGN §8.5,
with `Verdict: Approved at <full-head-SHA>` before maintainer merge. Ordinary PRs
outside v1.11.0 have no independent review unless Ramesh requests one. This
temporary exception takes precedence over §7.1 steps 3–4, §7.2 outside v1.11.0,
and the corresponding Ready-verdict conditions; it does not weaken tests,
security boundaries, provenance or maintainer authority.

Under the 6 December direction in [#2780](https://github.com/basefoundry/base/issues/2780),
keep that pause for ordinary work and allow a bounded Stage 1 sample to exercise
the manual loops. Before activating it, Ramesh records the finite named issue/PR
sample, completed prerequisites applicable to each named review (including the
reviewer App, contracts, baseline and conversation resolution where required),
available independent reviewers, separate loop limits and a completion/stop
condition. The activation record may also name #2666's first Ready review
(§4.1 step 2) and the separate representative PR (§4.1 step 9). Completed
prerequisites exclude the sample's own items: #2666's review uses the accepted
interim design after the reviewer App is configured, and dependent product/PR
pilots wait for their contracts, baseline and conversation resolution. Step 9's
exclusion of governance packages applies only to its product pilot issues.
Among ordinary work, only the named sample follows §§7.1–7.2
and the normal fresh-verdict Ready gate; v1.11.0 PRs retain §7.2. Activation
requires a separate explicit maintainer direction; this reconciliation activates no pilot and resumes no
ordinary review. The existing extension/escalation rules still apply.

Stage 1 exit still requires a representative issue and PR to complete those
loops without bypass. Record ordinary-work bypasses separately under §7.3; a
bypass log is not successful pilot evidence. If the bounded sample cannot run,
the maintainer must explicitly amend or defer the exit gate before release.

## 2. Release sequence

Each governance stage is a release. There is no feature freeze or fixed calendar schedule. A release ships when its exit evidence is met and the maintainer chooses to cut it.

| Base release | Role | Scope and exit evidence |
|---|---|---|
| **1.11.0** | Foundation | Adopt this plan; renumber Base milestones; correct the design; define areas; inventory and reorganize Base documentation; bring `base-demo` into lockstep; reconcile governance issue scopes and dependencies; complete #2745's one-time Base issue cleanup or explicitly move it with a maintainer reason. Use the accepted design as the interim document contract; the ADR template/index and conversion of durable decisions begin with #2666 in Stage 1. No new governance automation is enabled. |
| **1.12.0** | Stage 1: manual loops | Set up the reviewer App (package 26); run #2666 through the first manual Ready review and implement the document/ADR contract; then migrate the Base Project schema and deliver work-item/PR contracts, repository governance configuration, reviewer rules, baseline, conversation-resolution setting, and manual issue/PR pilots. Exit when representative pilots complete the manual loops without bypass and evidence is recorded. |
| **1.13.0** | Stage 2: deterministic checks | Implement readiness/lifecycle checks and status reconciliation; dry-run first; introduce warn-only rules and the override record. Exit when dry-run results match maintainer decisions on a declared sample and warnings remain non-blocking. |
| **1.14.0** | Stage 3: drift checks and read-only review | Pin the checker from the released 1.13.0 artifact; run drift checks and the least-privilege read-only reviewer only after their security gates. Exit with reviewed evidence and rollback demonstrated. |
| **1.15.0** | Stage 4: organization adoption | Adopt the released profile repository by repository, including Base-supported `banyanlabs`, organization templates in `basefoundry/.github`, and open-title migrations after the relevant adoption/template prerequisites. Each product repository keeps its own issue milestones and release; Base 1.15 coordinates and pins ecosystem releases. |
| **After 1.15.0** | AI-context replacement | Start packages 13–14 only after all four governance stages complete. Target the new export behavior for 1.16.0. Keep tracked `.ai-context/` until the replacement has shipped and been proven; cleanup cannot complete in the same release that first introduces the replacement. |

A work package belongs to one of these releases or is explicitly deferred. A dependency that requires a released artifact must wait for that release to ship; it cannot be declared complete in the same release that first creates the artifact. Base milestones are repository-scoped. Issues in another repository stay in that repository's milestone system and are coordinated through #2665 and the Base GitHub Project, not assigned a Base milestone.

## 3. Base 1.11 foundation sequence

Run these steps one at a time. The maintainer validates each result before the next begins. Every step after plan adoption has its own issue and PR; execution requires maintainer direction and is tracked in #2665. Keep one comment on #2665 as the running issue list, updating it in place and grouping planned issue opens, changes, and closures by step. Work a step itself carries out proceeds normally: create the package 24 issue in Step 2; open the design v1.4 issue and PR in Step 3; create package 22's issue and perform its Area remap in Step 4, recording before/after values and listing the work; create package 23's issue and carry out #2675 in Step 5. Every other governance implementation issue waits for Step 7. Step 7 applies the maintainer-approved list and pre-Triage findings in one pass; Claude reviews every new or changed issue, and findings are addressed before Step 8. This tracking rule does not replace the separate issue/PR train or maintainer authorization for each step.

### Step 1: adopt this plan

The initial review compared the v4.0 draft with v3.1, the accepted design, and live issue state/comments; #2691 and PR #2692 adopted v4.1. This follow-up records accepted decisions through #2695 and one PR, replacing only `docs/governance/IMPLEMENTATION-PLAN.md`. Upon that PR's merge, plan adoption is complete. Claude reviews the PR. No other issue bodies, milestones, Project fields, or `DESIGN.md` are changed in this train.

### Step 2: renumber Base milestones

The current inventory has Base v1.11.0, v1.12.0 (27 open issues), and v1.13.0 (19 open and one closed issue, #2574); no v1.14.0 or later numbered milestone exists. At execution, re-inventory before writing. Rename the existing v1.12.0 milestone to v1.16.0 and v1.13.0 to v1.17.0, preserving issue-to-milestone assignments and historical links rather than moving the 46 open issues one by one. Create new v1.12.0–v1.15.0 milestones for the four governance releases. If new later milestones have appeared by execution, review and map each explicitly instead of applying a blind bulk shift. Rewrite the renamed milestone descriptions to match the verified issue sets; in particular, remove v1.13.0's obsolete 2026-12-31 freeze claim. Keep closed issues attached to their historical milestone. Record milestone counts, issue assignments, descriptions and due dates before and after. Do not carry stale due dates forward: the release schedule is flexible, so use no due date unless the maintainer approves one after reviewing the new scope.

Do not renumber milestones in other repositories in this step. Inventory every open issue left in Base 1.11 that is not foundation work and present it to the maintainer for a decision; do not move it automatically. A Base milestone migration is an issue/PR train and must report per-milestone counts before and after. If rollback is needed before new work is assigned, rename v1.16.0/v1.17.0 back and restore their descriptions and dates from the captured snapshot. If issues have since moved or new milestones have been populated, restore assignments from the reviewed before/after map rather than relying on milestone renames alone.

### Step 3: revise the design to v1.4 — separate issue and PR

Use a separately reviewed design issue/PR to align `DESIGN.md` with this plan and resolve the accepted-design review follow-ups. Disposition every item in #2555 before asserting that all agent-loop scope is covered. Keep #2577's durable event ledger distinct from package 7's issue/PR review-round ledger unless the design proves their contracts equivalent. At minimum, address the interim document-home rule; Base Project migration order; delivery-slice derivation and closed-unmerged replacement behavior; the actual status writer; reviewer and author provenance; the current `basectl release notes` and `basectl export-context` contracts; document locations and ownership; and the items below. Preserve decisions that were already accepted unless a new decision is explicitly approved.

- Keep standards in `STANDARDS.md`; do not list a nonexistent `governance/standards/` directory.
- Replace the existing DESIGN §0 Summary with a one-page, plain-language method summary; do not add a separate `METHOD.md`. The #2681 contributor/agent map links to this summary.
- Add the Plan's fixed **Approach**, **Rejected alternative**, and **Risks** subheadings to the existing Ready fingerprint inputs in DESIGN §4.4: **Problem**, **Expected behavior**, **Scope and non-goals**, delivery-slice outcomes, and current Type. Keep the rest of the Plan, including file lists and validation commands, outside the fingerprint. If the approach or risks change after Ready, invalidate approval, return the issue to Triage, and return its PRs to draft under DESIGN §5.4. Use the issue verdict line `Verdict: Ready at <fingerprint>` or `Verdict: Changes needed at <fingerprint>`; the verdict body contains the remaining details required by DESIGN §6.3.
- Define P1–P4 as scheduling urgency, distinct from Risk: P1 urgent/highest, P2 high, P3 normal, and P4 lowest/opportunistic. They create no response-time SLA.
- Restore the rules that DESIGN §14.1 checks into §§5 and 10. Draft the never-reopen rule: a Done issue whose PRs merged is not reopened or moved back; later work uses a new linked issue. Define retirement separately by object type: stop assigning retired labels and remove them from open issues while preserving their associations on closed issues; for Project field options, either retain the option as retired and stop assigning it, or export and preserve its item/value mapping before deleting it, acknowledging that GitHub clears the value from open and closed items. A value remap such as P0→P1 is a migration, not a retirement.
- Define labels as flat names: do not encode fields or sub-fields through namespace prefixes or separators such as `type:`, `area:`, or `kind/`; plain-language names such as `needs decision`, `needs design`, and `good first issue` remain valid. Provide a retirement path for the existing `type:feat`, `type:fix`, `type:chore`, `type:docs`, `area: docs`, `area: runtime`, `area: release`, and `area: community` labels that preserves closed-issue history (deleting a GitHub label strips it from closed issues). Decide whether to exempt Dependabot-generated `python:uv` in `base-cli` or override its labels through `dependabot.yml`.
- Crosswalk current practice to its proposed-design destination with a keep/revise/retire disposition. Cover `.github/ISSUE_TEMPLATE/*.yml`, `.github/pull_request_template.md`, `STANDARDS.md`, `CONTRIBUTING.md`, and other relevant contribution guidance; do not lose useful existing requirements.
- Review every row in appendices A and B against the design body. Preserve historical rows verbatim and record current disposition or supersession outside those rows. At minimum reconcile A3; A10, A11 and B7; A19; A23 and B6; and A32, A33 and B4, then check every other row for contradictions.
- Set Base Foundry repository sub-issue guidance to at most one parent/child level, with no grandchildren. This is guidance only: do not add an enforcement check or make it a Base-supported-project default.
- Propose a plain `needs decision` label for maintainer escalation. On issue-loop escalation, apply it to the issue; on PR-loop escalation, apply it to the PR and linked issue. Remove it when the maintainer decides. Add a shared-template Project view filtered by this label and showing Status; because views are copied only at Project creation, require `basectl` setup to add it to existing Projects, including Base Project #10. Before relying on automation, verify that GraphQL `createProjectV2View` can set the label filter and specify a supported fallback if it cannot.
- Use one dedicated reviewer GitHub App for every issue and PR loop review, starting in Stage 1 (1.12); the Stage 3 hosted reviewer reuses it. Until the App exists, all 1.11 reviews continue through `codeforester` with declared provenance. This gives reviewer actions a distinct identity for Stage 2 checks and uses narrower permissions than the maintainer token used by a reviewer session.
- Design v1.4 specifies App ownership (recommend the `basefoundry` organization) and installations; permissions (repository contents read, issues and pull requests write, nothing else); private-key storage on the maintainer's machine and for the Stage 3 publisher job; and a helper that mints a short-lived installation token for one repository and gives it only to the reviewer session. The App may post reviews and comments, reply to and resolve threads, and add or remove `needs decision`; it never edits issue or PR bodies, changes other labels, or closes items. Design v1.4 decides whether the App submits formal approvals and request-changes reviews or stays comment-only, defines the fallback when the App is unavailable, and compares it with the shared workflow token and a separate machine-user account.
- Keep private-key handling out of the untrusted analysis job by minting a short-lived token in a separate trusted publisher job. Reconcile the reviewer job's “no secrets” rule with hosted-model authentication: specify where provider credentials are held and how a model call receives least-privilege access without exposing credentials to PR-controlled code or general-purpose tools; distinguish them from GitHub/App credentials and define fork-PR handling when provider secrets are unavailable.
- Explain in DESIGN §13 that the App identifies the reviewer role while tool, model, and session remain declared in the verdict. On the maintainer's machine, this is attribution, not enforcement.
- Record an objective light path as an approved amendment to DESIGN §3.1, “One path for every change.” It remains issue-first and may cover typo, wording, or comment-only changes with no behavior or public-contract change; it does not depend on the proposed Risk field. Reduce the issue/impact burden and use one review pass. The reviewer decides whether the change stays light; in-scope findings are fixed in place, and a finding alone does not promote it. Security, trust, credentials, installers, workflows/rulesets, releases, and MCP remain excluded.
- Add token economy as a design goal. Use deterministic scripts and linters rather than agents for mechanical checks; have reviewers read the diff and only the relevant rules and standards; keep review rounds capped; re-verify qualifying base-only updates without repeating a full review; and make the light path use less review effort. Stage 1 records token use per review round and rolls it up per issue and PR; mark it unavailable when the CLI does not report it. The restored metrics-report issue owns this data. Stage 2 sets a warning threshold from Stage 1 evidence (for example, above twice the median for comparable work); it warns only and never gates or cuts off a loop.
- Record the deferred consumer configurability principle for after 1.15: a small set of presets (light/standard/full) plus independent switches, documented interactions, plain-language rejection of incoherent combinations, and separable Stage 1–3 components. Do not implement it in this rollout.
- Require #2671 to decide the public-support handoff to internal Triage and whether to rename the public-facing term. Compare (1) retaining “triage” publicly while explaining that it differs from internal Triage, (2) calling the public process “community support” and documenting its handoff to internal Triage (recommended), or (3) choosing another plain-language public term with the same handoff. #2671 makes the decision.
- Say that the rows in appendices A and B are preserved verbatim, not their changed introductions and headings.
- Update the design version and status together; update the companion reference in this plan only when that PR merges.
- Inventory the Status writers that exist today. `basectl gh issue start` sets In Progress unless `--no-project` is passed; `basectl gh project issue set-fields --status` is a manual writer. `.github/workflows/project-intake.yml` runs when an issue is opened, reopened, or closed, setting Backlog for open issues and Done for closed issues regardless of close reason. Five built-in workflows remain enabled: Item added to project, Item closed, Pull request merged, Auto-close issue, and Auto-add sub-issues to project. Pull request linked to issue is off on every Base Project under DESIGN Appendix E decision 31. On 23–27 November 2026, `github-project-automation` moved #2706, #2711, #2714 and #2712 to In Review after PR creation or closing-keyword edits; removing #2712's closing reference moved it to In Progress. The changes followed their triggers by 3–9 seconds despite sync being off in the UI (#2719). DESIGN §5.2 records the evidence, keeps Sync with issue status off and audits all automation Status changes by actor, not `wasAutomated`. The reconciler design still decides future writer ownership; rollback keeps the linked-PR workflow off.
- Keep the issue fingerprint and slice plan consistent with the approved contract; material edits or a changed Issue Type stale Ready approval.
- Keep public community-support intake distinct from the internal Triage status.
- Keep the accepted ADR lifecycle. Package 23 inventories documents and identifies durable-decision candidates; package 1 (#2666, Stage 1) establishes the ADR template/index and performs the approved migration. `.ai-context/DECISIONS.md` remains maintained until then.

Step 3 complete: #2698 was implemented through PR #2699. The accepted DESIGN v1.4 governs where this brief differs, including thread resolution.

### Step 4: redefine Base areas — package 22

Propose the area vocabulary from the existing shared defaults in `project_model.py` and Base’s `.github/base-project.yml`; do not invent a second catalog. Provide one-line area purposes and a draft repository-path map. Update shared defaults and Base-specific options through their own issue/PR. Remap open Base issue Area values only after the maintainer approves the map, recording before/after counts and retaining the exported prior values so the migration can be reversed exactly.

### Step 5: inventory and reorganize Base documentation — packages 10 and 23; package 1 follows in Stage 1

1. Use the then-current accepted DESIGN as the source for document kinds, locations, owners and impact categories; package 1 (#2666) will establish the ADR template/index under the new manual Ready process in Stage 1.
2. Inventory every document and map it to its canonical kind and home: PRD, area design, decision record, generated reference, user guide, operational/security guide, or derived artifact. Start from existing audits rather than repeating a blind crawl.
3. Have the maintainer compare `docs/product-requirements.md` with current intent; revise it only after that review.
4. Write one area design document per approved area, using the accepted template.
5. Write/update user guides, install chooser, FAQ, references, operations and examples as the inventory requires. Leave `.ai-context/DECISIONS.md` as the maintained source until package 1 defines the ADR home; migrate durable decisions in Stage 1.
6. Revise README last, after its linked canonical documents have moved.

Until the area documents exist, record durable facts in the current canonical document. The first-party reviewer rules may live in `governance/rules/` and prompts in `governance/prompts/`; standards remain in `STANDARDS.md`. Do not create a required `governance/` directory for Base-supported projects.

### Step 6: bring `base-demo` into lockstep

After Base areas and canonical documents settle, update only references and contracts in `base-demo` that would otherwise be broken or stale: links to moved Base documents, README/guide references, its manifest, and its Base Demo E2E workflow. Write a short base-demo PRD that agrees with Base’s PRD. Its own area redesign and full documentation reorganization wait for Stage 4. Release the downstream version update after Base 1.11 ships.

### Step 7: reconcile issues and legacy scope — maintainer approval required

The bounded 6 December reconciliation is tracked in [#2780](https://github.com/basefoundry/base/issues/2780).
Its [scope and dependency record](reconciliations/2026-12-06.md) names the restored
owners, exact relationship changes, targeted downstream deferrals and before/after
graph evidence. Seven restored scopes now have explicit owners: #2783 owns the
full manifest schema; #2784 the event JSON Schema, states and contract-tested
fixtures; #2785 authoring security; #2782 L2 authoring; #2781 ongoing metrics;
#2786 manifest agent policy; and #2794 bounded CI repair and handoff. #2783,
#2784 and #2785 target v1.16.0; #2781, #2782, #2786 and #2794 remain Future.
#2581 remains the separate repair-authorization gate and follows #2785's
authority/credential contract; #2580/#2599 stay deliberate read-only evidence
inputs. #2794 also requires #2581/#2582/#2602/#2782/#2784/#2785 and blocks
#2592/#2593/#2595, which retain their #2581 gates. The original 57-change
transaction is preserved; the round-1 amendment adds ten relationships and
records exact source outcomes separately. Those assignments authorize no feature implementation.
The original fifteen unmilestoned issues retain their milestones pending the
separate sweep. This record does not declare all of Step 7 or the foundation done.

Build one reviewed crosswalk before changing any issue. Use the live comments on #2666–#2690 as pre-Triage evidence, not as issue-loop rounds. The comments do not consume the issue review limit. After the pre-Triage review, move an issue into Triage through the normal workflow to disposition its findings; before Ready, replace generic template text with its own scope, impact dispositions, real dependency issue numbers, open questions, and validation. Do not change those issue bodies or milestones in this plan PR.

The crosswalk must:

- Reconcile every governance package with the current issue that implements it, identify duplicates, and give every retained issue a real dependency link and a target stage.
- Preserve the original scope of issues whose bodies were rewritten. Use edit history and the #2555 crosswalk to restore the original work as a separate issue when it no longer matches the reused number. Never claim a partial pilot, baseline, threat model, or read-only reviewer covers an authoring controller or durable ledger.
- Link original dependents to the issue that actually owns their prerequisite. The known affected set includes #2575, #2577–#2579, #2582, #2587, #2590, #2592–#2595, and #2602; recalculate it from live relationships before editing.
- Keep #2665 as the implementation tracker and #2555 as the broader legacy roadmap until every listed scope has a disposition. Cross-link them; do not silently close or absorb #2555.
- Correct the inaccurate homebrew-base Project statement in the tracker through a separate authorized issue train. `homebrew-base` has no local Project; its issue items are in the Base Project.
- Keep milestone and metadata edits in their own authorized issue train. The maintainer approves the issue/disposition list before writes; #2780 carries the directed reconciliation and its readback. Apply §1.1's interim Ready rule to ordinary issues, and independent review to an activated bounded pilot. Preserving a backlog scope does not set Ready.

The reviewed crosswalk must propose these specific relationship changes and state their evidence in the affected issue comments before any link is edited:

- Remove #2666 as a blocker of #2675. Under DESIGN §§11.5 and 12.13, package 10 inventories documents while package 23 reorganizes them and identifies durable-decision candidates; neither depends on #2666. Package 1's ADR template/index and durable-decision migration remain owned by #2666 in 1.12.
- Remove #2573 as a blocker of #2674 and make #2674 a prerequisite of the #2573 manual PR pilot. Conversation-resolution policy is enabled before that pilot; required approving reviews remain zero.
- Retain #2684 as a blocker of #2689. Base title migration follows Base profile adoption in 1.15; #2690 follows the organization-template slice of #2685. Remove #2581 and #2602 as blockers of #2583 and attach them to the restored metrics-report issue. Remove #2578, #2579, #2582, and #2602 as blockers of #2580 and attach them to the restored controller-L2 issue. Keep #2580's governance blockers #2570, #2571, #2572, #2599, #2675, #2677–#2679, #2680, and #2683. #2668 is blocked by #1613; include #1613's current governance-key validation scope in package 3 (1.12), while preserving its broader full-JSON-Schema scope separately.
- As part of Step 7, execute package 25 (#2671) through its own issue/PR in 1.11 and complete it before Step 10. Its public support/Triage guidance precedes only #2672's Status-order slice; the issue-field migration is a separate slice in #2704 and may proceed independently (DESIGN §18.2).

#### #2555 and its original work

The accepted design governs human-reviewed issue/PR loops and a read-only reviewer. It does not by itself deliver every controller, ledger, replay, MCP, or retrieval item in #2555. The crosswalk must keep these boundaries explicit:

| Original scope | Current plan coverage | Required disposition before package milestones are assigned |
|---|---|---|
| #2576 state machine, event schema, autonomy levels, stop conditions | Manual issue-loop pilot and lifecycle rules cover only the human lifecycle and parts of the state transitions. | The accepted design does not adopt this scope; any adoption needs its own design issue and PR (DESIGN §20). |
| #2573 structured Agent Assignment proposal | The accepted design rejects an Agent Assignment field in the issue contract; the current #2573 scope is the manual PR review loop. | Keep the current PR-loop scope in package 6. Record the original assignment proposal as rejected by the accepted design, and preserve any distinct authority requirement only through an explicit #2555/design decision. |
| #2577 durable event ledger | Package 7's issue/PR review-round ledger records governance review rounds; it is not #2577's durable agent-event ledger. | Keep #2577 separate from package 7. Assign it only after the design names its owner, event contract, storage/recovery model and stage gate; combine only if a later reviewed design proves the contracts equivalent. |
| #2578 controller L1; #2579 claim/lease; #2582 replay fixtures/evals; #2602 crash-safe ledger; #2575 worktree hygiene | Not delivered by a manual pilot, status reconciler, or pre-pilot baseline. | Keep original scope and dependencies; propose separate issues/packages only after the design states who owns Status, the ledger, controller authority, and stage gates. |
| #2580 controller L2 that verifies and proposes a draft PR | Package 21 is a read-only reviewer and does not author PRs. | Keep the authoring controller separate; require an amendment and its own issue/PR before implementation. |
| #2581 bounded repair | The accepted design defers automated fixes pending authorization, threat review and permission tests. | Keep as deferred security work; do not treat the deferred design gate as implementation completion. |
| #2574 PR classes that may merge without human review | Closed as superseded by the accepted design in #2664, which requires a human maintainer to merge every PR. | Do not implement an allow-list for merging without human review. Apply the sensitive-path review boundaries in #2680, #2580 and the deferred repair gate #2581. |
| #2583 loop metrics report | Package 17 is a manually captured pre-pilot baseline, not an ongoing report. | Keep the baseline in package 17 and restore the original metrics-report scope as a separate issue blocked by #2581 and #2602. The report also owns token-use reporting; link baseline and report distinctly. |
| #2584 manifest `agent:` path/size/autonomy policy | Package 3’s `governance:` config and package 15 consumer defaults are not equivalent. | Preserve or recreate the original agent-policy scope; do not mark it covered by consumer defaults. |
| #2599 controller authority, credentials, approvals and audit | Package 21’s read-only threat model covers only a subset. | Keep the read-only and authoring-agent threat boundaries separate; get maintainer approval before authoring authority is designed. |
| #2592/#2593 pilots, #2595 scorecard, #2603 independent-adopter evidence | New feature/bug issues pilot the governance process, not the agent controller or adoption claims. | Retain these as distinct evidence work unless the crosswalk explicitly maps each original outcome. |
| #2570 branch-name/issue-link preflight; #2594 friction label and weekly log | #2570's branch/issue checks remain distinct from the PR-body validator #2572. Package 17 captures weekly governance-pilot friction but is not all of #2594's friction triage contract. | Preserve #2570's checks and keep its body-validation scope in #2572. Link #2594 to pilot evidence without silently closing or broadening it. |
| #2499 release train; #2601 matrix-evidence verifier | Governance stage sweeps use the existing release gate but do not replace release-train or matrix-evidence behavior. | Keep these scopes in the release/test-bed track; update only through their own reviewed issue trains. No freeze or fixed release dates are implied. |
| #2585–#2591 and #2600 MCP/retrieval, plus #2556–#2568/#747/#1606 and #2603 test-bed/adoption work | Outside releases 1.11–1.15; the new context export does not replace MCP/retrieval, the test matrix, or independent-adopter evidence. | Keep their original scope and links in #2555 or a separately approved roadmap; do not close them as covered by governance. |
| #2569 branch-ruleset explanation and documentation correction | #2674 uses its investigation as evidence, but the conversation-resolution setting does not complete #2569's separate explanation/fix. | Keep #2569 as its existing 1.11 CI/documentation issue and close it only against its own acceptance criteria; do not absorb it into #2674. |

The crosswalk also records the original scope of #1613’s full JSON Schema request. The governance config issue can validate governance keys through the existing runtime schema; it does not make the broader editor/schema request disappear. Preserve that full-schema work as a scope-matched issue if it remains wanted, and retain any true MCP dependency until the owning issue is changed through review.

### Step 8: prepare Stage 4 repository tracking

Review the nine repository-local adoption issues and eleven title-migration issues against the final design and Step 7 crosswalk. The organization contains eleven repositories in this rollout: Base, the nine other product repositories, and `basefoundry/.github`. The `.github` repository has Issues disabled and is handled through Base-owned issue #2685; its organization templates are consumed by seven repositories. `homebrew-base` has no manifest or local Project; its issue items are in the Base Project. `banyanlabs` is a Base-supported consumer: use the consumer defaults (`fresh-session`) without requiring a `governance/` directory.

Do not move another repository’s issue into a Base milestone. Each issue keeps its local status and milestone; the Base tracker/Project supplies the cross-repository view. At Stage 4, inventory live Project schemas before migrating each repository, then record counts and values before and after. Do not assume that all repositories have the same Project fields or options.

### Step 9: publish a one-page issue map

After issue review and stage assignment, produce a read-only dependency map for packages in 1.12–1.15. Show the first issues that can start, cross-release gates, local versus Base-owned issues, pilot selections, and any remaining gaps. The map is not approval to start an issue.

### Step 9a: one-time Base issue cleanup — package 27, #2745

Run this step now under Ramesh's RD2 direction; it does not wait for Steps 4–9 and must complete before Step 10. Base 1.11 ships only after #2745 is Done or Ramesh explicitly moves it with a reason. #2704's field cutover is already complete (26 November, PR #2710, da93ba7b); this cleanup is a separate follow-up, not a change to that migration's acceptance criteria.

- **S1:** publish the immutable T0 issue inventory, per-issue proposal, label export and repository-parameterized script with SHA-256 evidence for the maintainer's check; merge the independently reviewed DESIGN/plan/guidance amendment. This documents settled rules, not new decisions delegated to the PR.
- **S2/S3:** only after separate maintainer direction, apply the approved active/closed passes under #2745 EB1–EB12, with its D2-only override, eight-second serialized writes, delta checks, Tfinal cutoff, preservation/readback and rollback evidence. The author does not set In Review/Done while slices remain unreviewable; the maintainer accepts completion.
- Other repositories run their own Stage 4 trains, blocked by #2745 and their own adoption issues: base-cli#517, base-bash-libs#587, base-demo#375, base-cli-demo#64, base-bash-libs-demo#87, base-platform-tools#18, base-workspace#22, banyanlabs#90 and homebrew-base#98. The Base run writes only to Base; the fixed 25-issue Type override is not inherited.

### Step 10: release Base 1.11

Run the foundation stage-end sweep in §8.3, verify every 1.11 issue is closed or explicitly moved with a maintainer-approved reason, confirm required checks have completed, and release only when the maintainer directs it. Stage 1 starts after 1.11 ships and the maintainer authorizes it.

## 4. Governance stage runbooks

### 4.1 Base 1.12 — Stage 1, manual loops

Run in this order:

1. Implement package 26, the Loop reviewer App, as the first Stage 1 item; its issue is opened in Step 7. Configure it for issue and PR loop reviews before #2666's first Ready review. Creating the App and its key is maintainer work; the token helper receives maintainer review under the security rule in §1.
2. Run #2666 through the first manual Ready review, using the then-current accepted design as the review rubric. Name this review in the §1.1 activation record after the reviewer App is configured; #2666's own contract is the reviewed item, not an already-completed prerequisite. Implement its document/ADR contract as the first Stage 1 train; this establishes the canonical rule set before dependent issues proceed.
3. Migrate Base issue fields (package 8, #2704) and change Status order and meaning (#2672), as defined in DESIGN §§7.1–7.2, 10.1–10.3 and 18.2. #2704 maps Priority P0/P1/P2/P3 to Urgent/High/Medium/Low and Size T/S/M/L to Effort Tiny/Small/Medium/Large; it creates the Risk tier issue field and migrates all Project #10 items. The #2672 slice handles Status only. `homebrew-base` issues are Base Project items and migrate here; do not duplicate this operation in homebrew-base#96. Complete #2671 before changing Status order in #2672; the issue-field migration is independent.
4. Deliver the one planned-work issue form and Ready contract (package 2), and the PR template/release-note contract (package 5). The form is an intake aid, not the enforcement boundary: blank issues, CLI/API issues, and external connectors can bypass it. Keep support intake and private security advisories distinct. Triage assigns exactly one existing category label; native Issue Type and category label are separate. No category prefix is added to issue or PR titles.
5. Add repository governance config (package 3), reviewer rules/prompts, and the contributor/agent map linking to the DESIGN §0 method summary (package 16). Bounds and exact CLI syntax remain explicit Triage decisions on the implementation issue; the plan does not invent them.
6. Capture the pre-pilot baseline (package 17) before running pilots.
7. Enable required conversation resolution through a reviewed setting change (package 9) before the PR pilot. Keep required approving reviews at zero. The reviewer App confirms findings but does not resolve threads; the author resolves only after confirmation, and the maintainer audits each resolution against it (DESIGN §8.5, Appendix E, decision 17).
8. Apply the plain-language title rule to new issues and PRs; leave migration of existing open titles to package 18 in Stage 4, after #2684/#2685 as applicable. Closed/merged titles remain historical.
9. Before the stage starts, have the maintainer select a few small real feature or bug issues from the normal product roadmap planned after 1.15.0, excluding governance packages, and assign them to v1.12 as pilots. The exclusion of governance packages applies only to these product pilot issues; the activation record may also name #2666's first Ready review (step 2) and the separate representative PR. Activate only the named sample under §1.1 after its applicable prerequisites and reviewers are available, excluding the sample's own items from completed prerequisites. Run a separate representative PR through the manual PR loop; the maintainer sets Ready after checking the reviewer verdict and current fingerprint. After Ready and maintainer direction, the author agent runs `basectl gh issue start <N>` without `--no-project`; it records In Review once every planned slice has reviewable implementation or evidence. The maintainer owns Ready, Done, overrides and manual corrections, and audits agent transitions (DESIGN §5.2, Appendix E, decisions 19 and 31). Pull request linked to issue stays off. An issue still at Ready while a linked non-draft PR exists (including `Part of` references under DESIGN §8.2) is a process-miss signal: a Status transition was skipped, but it does not establish whether issue start, In Review, or both were missed. Record it in the pilot evidence.

10. Audit missing links on closed one-PR `Part of #N` issues whose PR has merged: that PR must appear in the issue's Development section and the Project's "Linked pull requests" column. A link added after merge passes this check (DESIGN §8.2).
11. Audit unsafe manual links: investigate a manual link to an unmerged PR, a manual link made before its PR merged (compare the ConnectedEvent time with the merge time), and a GitHub link whose PR description does not associate the issue under DESIGN §8.2. A link added after merge to a PR whose description says `Part of #N` for this issue is valid; the absence of a closing keyword alone is not a violation. If a premature automated close needs correction, the maintainer may reopen it; never reopen an issue the maintainer closed as Done after accepting the evidence (§5.2).

Exit evidence: at least one representative issue and PR complete the loop; issue findings are dispositioned under DESIGN §6.2 and PR threads follow §8.5 and Appendix E, decision 17; head SHA and provenance are current, configured round limits and any recorded extensions are honored, the pilot records how many extensions were granted, tests and release-note dispositions are present, and friction/exceptions are compared with the baseline.

### 4.2 Base 1.13 — Stage 2, deterministic checks

Implement issue readiness, PR-body validation, slice-based Status reconciliation and the governance review-round ledger (package 7). Keep this ledger separate from #2577's durable agent-event ledger while O14 remains open. Inventory the existing Status writers and implement the writer ownership decided by the reconciler design (O15, DESIGN §5.2); do not let a controller, `basectl gh`, and reconciler compete. Run a read-only/dry-run sample first. Add warn-only behavior and an audit-only override for actions by the shared author-agent/maintainer account (package 19, #2682; DESIGN §14.3). This package depends on #2571 and #2572. Warnings do not block, revert, or mutate Project state. Before 1.13 ships, complete the old-format issue cleanup sweep in DESIGN §4.7: convert every remaining open old-format issue or close it as Not planned.

Before Stage 2 starts, have the maintainer select a few small feature/bug issues from the normal product roadmap planned after 1.15.0, excluding governance packages, assign them to 1.13, and use them to compare automated checks with manual decisions. Continue normal feature work outside the selected pilots; there is no feature freeze.

#2682 must ship in 1.13 before its released checker can be pinned. Do not close the pinning issue in the same release that first delivers the checker. Stage exit requires a declared sample, matching maintainer decisions, recorded false positives/negatives, and a rollback path. No hosted CI check uses an unpinned checker.

### 4.3 Base 1.14 — Stage 3, pinned checks and read-only review

After 1.13 ships, use its exact released tag and full commit SHA as the checker pin; record the release BOM and how CI obtains the artifact. Complete #2683/package 20 before CI relies on the pin. Build one shared path-map runner for the drift checks rather than three competing frameworks. Local and dry-run checks may precede the pin; hosted enforcement waits for it. Extend existing documentation/link tests rather than creating a parallel test system.

Before Stage 3 starts, have the maintainer select a few small feature/bug issues from the normal product roadmap planned after 1.15.0, excluding governance packages, assign them to 1.14, and use them to test the pinned checks and read-only review process.

Run per-kind checks and the read-only reviewer only after package 21’s threat review, least-privilege permissions, untrusted-input handling, provider disclosure, and no-code-execution tests pass. Findings cite evidence and create issues; they do not silently edit policy. Do not enable automated fixes. Stage exit includes a demonstrated pin rollback and reviewed pilot evidence.

### 4.4 Base 1.15 — Stage 4, repository adoption

After 1.14 ships, adopt the accepted profile one repository at a time. The Base repository is first (#2684); it must follow the released checker gate. Then update `basefoundry/.github` templates (#2685) and the nine other repositories through their own issue/PR trains. Apply the ecosystem defaults to Base ecosystem repositories and consumer defaults to `banyanlabs`. Update repo-specific Projects only after inventory and before/after evidence, migrating Priority, Effort, Risk tier and dates to issue fields under the per-repository source setting (DESIGN §10.2). Migrate issue templates and PR templates from their actual source; seven repos inherit organization issue forms, and homebrew-base also inherits the organization PR template. After Stage 4, a later release removes the Project-field code path once all eleven repositories use issue fields; the preceding release carries its deprecation note (DESIGN §10.2).

Migrate open titles only after the relevant forms and rules exist. #2689 follows Base profile adoption #2684; #2690 follows the `basefoundry/.github` template slice of #2685; repo-local title migrations follow each repository's own adoption. Each repository retains its own release and milestone system. Base 1.15 pins the new versions of Base ecosystem dependencies in its release BOM. Before adoption starts, have the maintainer select a few repository-local feature/bug issues from each repository's normal roadmap, excluding governance packages; assign each to that repository's next local milestone and track it in #2665/Base Project. Do not assume foreign repositories use Base's 1.15.0 version or milestone calendar.

Exit evidence: all eleven repositories have an accurate profile record, Project and milestone counts where applicable, governance settings, title/template inventory and workflow checks. A repository with no local Project or disabled Issues is recorded as an exception, not reported as incomplete adoption.

### 4.5 After Base 1.15 — AI context replacement

The existing `basectl export-context` command bundles checked-in `.ai-context/` files and has `--format`, `--output`, `--print`, and `--list-files` behavior. Preserve that behavior until a replacement is implemented, released and proven. The new generation mode may invoke a user-selected installed AI CLI. Before implementation, decide supported CLIs and non-interactive flags, explicit consent, data sent, privacy disclosure, failure/offline behavior, source selection, and output location. Maintain existing `.ai-context/` files and references until cleanup. Issue #2627, which proposed seeding tracked `.ai-context/` packs during `repo init`, is closed as not planned under this replacement approach.

Target package 13 (#2686 specification and #2687 implementation) for 1.16.0 after the five releases. Keep package 14 cleanup (#2688, base-cli#509, base-demo#374) blocked until the replacement is released and verified. Because #2688 cannot be complete in the same release that first ships #2687, assign cleanup to a post-1.16.0 patch/follow-up after the evidence exists. Remove only the obsolete `.ai-context/` check from the successor to #2572; keep its other PR checks. Update the actual in-repository references listed by #2688; do not claim a Base scheduled workflow exists unless one is identified.

### 4.6 Rollback and stop conditions

- **Stage 1:** Pause new intake into the new manual loop and return to the previously documented process while preserving review evidence and decision history. For the Project schema migration, restore exact field options and item values from the captured before-state; do not infer prior values from the new schema.
- **Stage 2:** Disable warn-only checks and any reconciliation path, retain the round ledger and sample results, and return to the manual Status process. `.github/workflows/project-intake.yml` and the five enabled built-in Project workflows keep running; Pull request linked to issue stays off. Stage 2 warnings must not mutate Project state, so no issue-value rollback should be necessary.
- **Stage 3:** Revert hosted checks to the last known-good pin; if there is none, disable the hosted checks. Disable the read-only reviewer and return to the reviewed Stage 2 behavior. Retain findings, pin identity, and rollback evidence.
- **Stage 4:** Revert the affected repository's adoption PR and restore its Project fields from the captured repository-specific snapshot. Never overwrite or normalize local configuration to match Base defaults during rollback.

Stop a stage when its security, correctness or acceptance evidence fails. The maintainer records the failure and decides whether to repair within the stage's issue/PR, roll back, or defer the affected package; a failed gate does not silently advance the release.

## 5. Work-package crosswalk

The package number is an identifier, not execution order. Dependencies and the stage runbooks determine order. Existing issue numbers are reused only when their live scope matches. A package may use separate issue/PR trains for separate repositories.

| # | Package | Primary issue(s) / current crosswalk | Target |
|---:|---|---|---|
| 1 | Document kinds, owners, impact taxonomy, ADR contract | #2666; ADR template/index and decision migration; standards stay in `STANDARDS.md` | 1.12 |
| 2 | Single work-item form and manual Ready contract | #2667; readiness contract also feeds #2571 | 1.12 |
| 3 | Repository governance config and manifest validation | #2668 plus #1613's governance-key validation; full schema/editor work is #2783 in v1.16.0 | 1.12 |
| 4 | Manual issue-loop pilot | #2576 for the bounded manual pilot; event JSON Schema, documentation and contract-tested fixtures are #2784 in v1.16.0 | 1.12 |
| 5 | PR template and release-note contract | #2669 and #2670; update both PR template and `github.pr.required_sections` | 1.12 |
| 6 | Manual PR review loop | #2573 where its live scope matches; reviewer rules in #2680 | 1.12 |
| 7 | Readiness, PR-body, slice Status and round-ledger checks | #2571, #2572, #2673 | 1.13 |
| 8 | Issue-field migration and Status order | #2704 migrates Priority, Effort, Risk tier and dates; #2672 changes Status order and meaning. Base in 1.12, other repositories in Stage 4 (DESIGN §§7.1–7.2, 10.1–10.3, 18.2) | 1.12 / 1.15 |
| 9 | Conversation-resolution setting and human merge boundary | #2674; approvals remain zero | 1.12 |
| 10 | Evidence-backed document inventory | #2675; reuse the 2026 audits and verify live org facts | 1.11 |
| 11 | Documentation path map and per-kind drift checks | #2676–#2679; distinct from the Project Area options in package 22; shared runner; CI waits for #2683 | 1.14 |
| 12 | First-party and consumer repository adoption | #2684, #2685 and nine repo-local adoption issues | 1.15 |
| 13 | AI context generation outside repository | #2686, #2687; current bundle behavior preserved through replacement | 1.16.0 target |
| 14 | Remove tracked context after replacement is proven | #2688, base-cli#509, base-demo#374 | After 1.16.0 release/proof |
| 15 | Consumer governance defaults and upgrades | #2584 retains consumer defaults; original trusted `agent:` policy is #2786 (Future). After 1.15, offer light/standard/full presets plus independent switches, document interactions, reject incoherent combinations clearly, and keep Stage 1–3 modules separable | Deferred pending evidence |
| 16 | Versioned reviewer rules, prompts and method summary link | #2680, #2681; keep `.ai-context/` pointers until cleanup; link to the one-page DESIGN §0 summary | 1.12 |
| 17 | Pre-pilot baseline | #2583 for the manual baseline; #2781 separately owns ongoing metrics/token reporting and waits on #2581/#2602/#2577 | 1.12 |
| 18 | Plain-language titles for open issues/PRs | #2689 follows #2684; #2690 follows #2685; nine repo-local migrations follow local adoption | 1.15 |
| 19 | Warn-only checks and auditable override | #2682; requires #2571 and #2572 | 1.13 |
| 20 | Pin released checker and promote rules by evidence | #2683; only after #2682 is released | 1.14 |
| 21 | Read-only reviewer pilot and threat model | #2599 and #2580 for read-only review; authoring security is #2785, and L2 controller work is #2782 (Future) | 1.14 |
| 22 | Redefine Base areas | New issue after plan acceptance; existing shared vocabulary remains source | 1.11 |
| 23 | Reorganize Base documents | New issue(s) in Step 5; README last; `base-demo` has a separate downstream train; inventory durable-decision candidates and preserve their current source until package 1 migrates them | 1.11 |
| 24 | Renumber Base milestones | New issue in Step 2; count and verify every migration | 1.11 |
| 25 | Public community-support and Triage guidance | #2671; complete before #2672's Status-order slice; issue-field migration proceeds separately in #2704 (DESIGN §§10.2, 18.2) | 1.11 |
| 26 | Loop reviewer App | New issue opened in Step 7; implement before #2666's first Stage 1 Ready review | 1.12 |
| 27 | One-time Base issue metadata, encoded labels and closed titles | #2745; S1 evidence/docs, separately directed S2/S3, then repo-local D7 Stage 4 cleanup | 1.11 / Stage 4 |

The dependency/release sequence is especially important:

- #2682 (warn-only checker) ships in 1.13; #2683 pins the released artifact in 1.14.
- #2684 (Base profile adoption) starts after 1.14 ships and is the first 1.15 adoption; the remaining repositories adopt in 1.15.
- Remove #2666 as a blocker of #2675: under DESIGN §§11.5 and 12.13, package 10 inventories documents and package 23 reorganizes them; neither depends on #2666, which owns the ADR template/index and durable-decision migration in 1.12. Remove #2573 as a blocker of #2674 and make #2674 a prerequisite of the manual PR pilot. Retain #2684 as a blocker of #2689; #2690 waits for #2685. Step 7 records and reviews these relationship changes before any link is edited.
- #2686/#2687 introduce and ship the replacement export after Stage 4; #2688 cleanup waits for that release and proof.
- #2677–#2679 may be developed and run locally before pinning, but hosted CI use waits for #2683. They share the same area map and runner.
- The separate metrics-report issue retains #2583's original scope and depends on #2581/#2602.
- #2670 adds release-note assembly without changing the existing documented read-only `basectl release notes` command. Its entries come from reviewed PR text; it must define rate-limit/offline behavior and not invent changes. #2572 checks a PR’s release-note disposition; #2670 checks release completeness; #2679 checks decision-record links.
- #2669 updates both `.github/pull_request_template.md` and the CLI-generated body contract in `base_manifest.yaml` `github.pr.required_sections`. Follow DESIGN §8.2, including the one-PR exception when acceptance needs the merged change: multi-PR slices and that exception use `Part of #N`, and the CLI default must not inject `Fixes #N` for them.

## 6. GitHub metadata and repository boundaries

Use the native issue Type values Task, Bug and Feature. Do not invent Documentation, CI, Security, or Enhancement types. Type classifies work; category labels (`bug`, `enhancement`, `documentation`, `ci`, `security`) remain separate because current branch policy reads exactly one category label. Triage assigns the label; form submission is not assumed to assign a dynamic category. Private vulnerability reports stay in security advisories; follow-up work is a Bug or Task.

Issue fields hold organization-wide Priority, Effort, Risk tier, Start date and Target date; Project fields hold Status, Area and Initiative. Issue fields are Public and pinned to every Issue Type, and are never copied to PRs. Do not create PR Project items or use PRs as Project mirrors (DESIGN §8.7). The repository's `.github/base-project.yml` source setting controls which Priority/Effort home `basectl` and Project Intake use during migration and rollback (DESIGN §§8.7, 10.1–10.2). Labels serve cross-cutting routing; milestones plan repository-local releases; native relationships express parent/child, blocking, and linked PR/slice delivery. Type and fields on an issue are not substitutes for those relationships.

Migrate Priority P0→Urgent, P1→High, P2→Medium and P3→Low; map Size T/S/M/L to Effort Tiny/Small/Medium/Large, preserving meaning and recording counts before and after. Export the before-state, backfill open and closed issues, read values back and compare counts; test on `basefoundry/app-scratch` first. Stage 4 repositories keep renamed, hidden legacy Project Priority and Size fields for one release as rollback, then delete through the export-first procedure. Base Project #10 instead deletes its Legacy fields after a final export, before the first release that ships its cutover (v1.11.0); rollback after deletion follows DESIGN §10.2 and Appendix E decision 33. Delete unused Project Target date fields during the migration. Use the per-repository field-source setting and require Risk tier whenever it is set. Do not add per-area minimum Risk tier floors until the field is live and pilot evidence shows they are useful (DESIGN §7.1; Appendix F B6). (DESIGN §§7.1–7.2, 10.2–10.3.) #2672 reorders Status to Backlog, Triage, Ready, In Progress, In Review, Done and updates descriptions and internal docs together (DESIGN §5.1). Public community-triage guidance stays separate until its own reviewed decision.

The machine-readable governance settings live under `governance:` in the existing `base_manifest.yaml` where a repository has one. There are separate issue/PR loop limits, each initially three; extensions follow DESIGN §6.2 step 6. `basectl config` adds repository-scoped configuration without changing machine-local config behavior; exact command syntax and numeric bounds are resolved in #2668. Existing GitHub PR requirements remain under `github.pr`. The `.github/base-review-policy.yml` reader remains during a documented compatibility period and is removed only after replacement config and docs ship.

Labels are flat routing tags and do not encode fields or sub-fields through namespace prefixes or separators such as `type:`, `area:`, or `kind/`; plain-language names such as `needs decision`, `needs design`, and `good first issue` remain valid. Retire legacy labels by removing them from active assignment and open issues while preserving their associations on closed issues; do not delete a GitHub label that still records closed-issue history, except the explicit one-time #2745 exception in DESIGN §10.3/Appendix E decision 34: its named Base labels and D7 repository-local sets may be removed from closed issues and their definitions deleted only after export and zero-use/PR-impact readback. All other retirements preserve closed history. Reconcile the existing `type:feat`, `type:fix`, `type:chore`, `type:docs`, `area: docs`, `area: runtime`, `area: release`, and `area: community` labels through the reviewed migration. Dependabot's generated `python:uv` label in `base-cli` is overridden with the existing `dependencies` label in its migration (DESIGN §10.3, Appendix E, decision 21).

**Risk and Start date conventions (#2745 RD3/RD4, R3-D1).** Wherever field_source is set, only a Ready-contract Risk is a review-intensity assessment, including a reapproved in-flight issue and one later closed as Not planned/Duplicate. The four classes in DESIGN §7.1 identify other record-only values; readiness, reports, metrics and pilot/area-floor analysis do not use them. The maintainer supplies missing Risk at or after close under the unchanged rubric, with tier/rubric/evidence in a comment. The field write itself changes no other metadata or Project membership: no-defaults/direct-field writes and a batch dry run are required. Start date stays optional and issue start precedes PR work; #2745's one-time UTC authored-commit/referencing-PR/creation or close-date backfill is in DESIGN §10.2. Start-date metrics exclude Not planned/Duplicate conventions; later closures get no Start date backfill. These are manual conventions, not new automation.

Base-supported projects do not need a new `governance/` folder and do not inherit live settings. Explicit configure/upgrade writes a reviewed PR. `banyanlabs` uses the consumer profile. `homebrew-base` receives a minimal manifest because it has none today. `basefoundry/.github` is an organization-template repository with Issues disabled; treat its defaults as part of the eleven-repository rollout without inventing a local Project.

## 7. Issue and PR review procedure

### 7.1 Issue loop

For ordinary work during the interim pause, §1.1 supersedes the independent
review and Ready-verdict requirements below. The complete procedure applies to
an explicitly activated bounded Stage 1 sample and after the pause is lifted.

1. Intake may use the work-item form, `basectl gh issue create`, GitHub API, or an allowed blank issue. The current native Issue Type and one category label are verified at Triage.
2. The author writes the issue contract and delivery slices in the issue body. Before Ready, every impact category has a destination/reason, expected behavior is distinct from scope, dependencies use real issue numbers, bug reports include reproduction details, and open questions are real rather than a blanket `none`.
3. A separate reviewer in a fresh session (a different AI tool where repository configuration requires it) checks product and design contracts, scope, impacts, acceptance-to-validation mapping, slices, and risks. The issue limit is three rounds including initial review. The maintainer may extend it only under DESIGN §6.2 step 6; every finding receives an author response and reviewer verification/resolution, and disputes or findings still open at the final limit go to the maintainer.
4. A Ready verdict records the current contract fingerprint and uses the line `Verdict: Ready at <fingerprint>`; a negative issue-loop verdict uses `Verdict: Changes needed at <fingerprint>`. The verdict body carries the remaining details in DESIGN §6.3. Changing Type or fingerprinted issue content makes it stale. At Ready, the maintainer confirms the verdict and sets Ready.

### 7.2 PR loop

During the interim pause, this procedure remains required for v1.11.0 PRs and
an explicitly activated Stage 1 sample. Ordinary PRs outside v1.11.0 follow
§1.1 unless Ramesh requests independent review.

1. The PR links one issue and names one planned slice. Follow DESIGN §8.2: a single-PR train uses `Fixes #N` when its required evidence is available before merge; the one-PR exception requiring the merged change and multi-PR slices use `Part of #N`. Draft PRs keep the issue In Progress.
2. A separate reviewer reads the issue, slice, current PR diff, tests, documentation, and versioned rules in a new session. It records the full head SHA, author/reviewer tool, model and session, rules version, findings and round.
3. Authors and reviewers follow DESIGN §8.5 for finding responses, verification, thread resolution and disputes. Changed code starts the next review round.
4. A base-only update skips a round only under the exact verified `git range-diff` and merge-diff criteria in the accepted design; any uncertainty, conflict-resolution addition or changed non-merge commit requires a full review.
5. When no actionable finding remains, the reviewer posts `Verdict: Approved at <full-head-SHA>`. Stage 1 App behavior and the formal review gate follow DESIGN §14.6 and Appendix E decision 21. Required approving reviews stay zero under §8.6.
6. The maintainer checks the verdict SHA, checks, findings/resolutions, impact evidence, and release-note disposition, then merges. At the configured PR-loop limit, the maintainer may grant an extension only under DESIGN §6.2 step 6; findings still open at the final limit go to the maintainer, and nothing approves by timeout.

### 7.3 Pilot evidence

Package 17 records baseline sample boundaries, missing data and limitations. During Stage 1, record token use per review round, then roll it up per issue and PR; mark it unavailable when the CLI does not report usage. Use this evidence in Stage 2 to set a warning threshold (for example, above twice the median for comparable work); the threshold warns but never gates or cuts off a loop. During each stage pilot, also record attempted issues/PRs, rounds, stale verdicts, disputes/escalations, slice replacements, changed impact dispositions, bypasses, time to review and bug-test exceptions. Record friction weekly. Compare results cautiously; small samples do not prove causation. Governance pilots measure the process and do not substitute for the distinct `bankbuddy`/`blend` agent-controller pilots or independent-adopter evidence from #2555.

### 7.4 Claude's pre-Triage findings on #2666–#2690

These comments are contract findings to resolve during Step 7. They are not PR-review rounds, and posting them does not move an issue to Ready. Use exact issue numbers and current repository behavior; do not change these contracts in Step 1.

| Issue(s) | Required correction or evidence before Ready |
|---|---|
| #2666 | Remove the ten D23 nits already fixed in PR #2664 (merged as `bc892de8`); add the remaining package-1 follow-ups (standards stay in `STANDARDS.md`, appendices preserve rows rather than all prose verbatim, correct version/status references, rename the package-table `Order` column to `#`, and move provenance follow-up to #2680). Package 1 owns ADR template/index and migration of candidates identified by package 23. |
| #2667 | Keep one planned-work form distinct from support and security-advisory intake. Include blank/API/CLI intake in the readiness boundary; resolve the current-Type/category-label responsibility in Triage. Apply DESIGN §4.2's same-section contract for every Type and its `Assisted-by` disclosure (§13.3; Appendix E, decisions 25 and 28). Update or explicitly replace the old-section `basectl gh issue readiness` contract through #2571, add the template test, and link the organization-default work in #2685. |
| #2668 | Validate governance keys through the existing runtime schema and name the actual command implementation path. Preserve machine-local `basectl config`; specify repository scope, bounds, CLI syntax, reviewer-mode defaults, and the compatibility period for `.github/base-review-policy.yml`. Include #1613's current governance-key validation prerequisite in package 3, while keeping its broader full JSON Schema scope separate. |
| #2669 | Update both `.github/pull_request_template.md` and the CLI-generated PR body contract in `base_manifest.yaml` (`github.pr.required_sections`). Apply DESIGN §8.4's Risk, rollback and reviewer notes section, release-note marker and `Assisted-by` line (§13.3; Appendix E, decisions 25–27). Make `Fixes #N` versus `Part of #N` follow DESIGN §8.2, including the one-PR exception when acceptance needs the merged change. Do not ask the author to fill reviewer provenance. Record that body enforcement arrives through #2572, and link org/repository adoption. |
| #2670 | Preserve the existing read-only `basectl release notes` contract; implement an additive assembly mode. Require each release-note entry to say `Breaking / action required: yes` or `no`, and state the user action for `yes` (DESIGN §§8.4, 12.10; Appendix E, decision 26). Define merged-PR data source, offline/rate-limit behavior, release grouping, and the release-prep editor boundary. Separate PR-entry validation (#2572), release completeness (#2670), and ADR-link checking (#2679). |
| #2671 | Include `support.yml`, issue chooser links, public triage documentation and `tests/test_community_triage_docs.py`. Decide the handoff between public support intake and internal Triage, including whether to rename the public term. Compare two or three options and recommend “community support” publicly with a documented handoff to internal Triage. Only the Status redefinition depends on this decision; issue-field migration proceeds separately in #2704 (DESIGN §18.2). |
| #2672 | Change Status order and meaning only. Verify that Project option changes preserve existing Status values on the template Project before migrating Base, and include homebrew-base's issues as Base Project items. Complete after #2671's public support/Triage decision. #2704 separately migrates issue fields; do not change Priority or Size here (DESIGN §§5.1, 10.2, 18.2). |
| #2673 | Name existing `basectl gh` Status writers and implement the writer ownership decided by the reconciler design (O15, DESIGN §5.2); do not let a controller and reconciler compete. Dry-run first and gate hosted writes on the released checker (#2683); use explicit dependency issue numbers. |
| #2674 | Name the actual branch-protection and branch-ruleset mechanisms and use #2569's investigation. The setting proves conversation resolution, not reviewer identity; the App's identity records reviewer confirmations, while author resolutions use `codeforester` and are audited against those confirmations (DESIGN §§8.5, 13.3, 14.3). Enable the setting before the PR pilot, with required approvals still zero. |
| #2675 | Start from the existing documentation audits. Correct the inventory: eleven repositories including `.github`; no local Project for homebrew-base; `.github` Issues disabled; seven repositories inherit organization issue forms and homebrew-base also inherits the PR template. Inventory decision-record candidates for #2666; the inventory does not depend on, or perform, the ADR migration. |
| #2676 | Use the existing area vocabulary and state where the path map lives; the destination remains an issue-level decision. |
| #2677–#2679 | Share one path-map/check framework. Local and dry-run checks may precede the pin, but hosted CI waits for #2683. #2678 reuses existing link and doc-contract tests and names per-kind checks. #2679 does not duplicate #2572's PR release-note check or #2670's release completeness check. |
| #2680 | Store rules under `governance/rules/` and prompts under `governance/prompts/`; record both author and reviewer tool/model/session; wait or escalate if a required reviewer is unavailable. While the author agent acts through the maintainer's account, overrides are enforced by maintainer audit. Controller-authored PRs follow the same review rules. |
| #2681 | Keep `AGENTS.md` and workflow pointers to `.ai-context/` until cleanup after the replacement release. Link the contributor/agent map to the one-page plain-language method summary that replaces DESIGN §0 Summary; do not create `METHOD.md`. |
| #2682 | Add #2571 and #2572 dependencies. Treat overrides as audit-only while the author agent acts through the maintainer's account. Ship warn-only checker behavior before the pin issue can close. |
| #2683 | Depend on released #2682; record an immutable tag and full commit SHA, release-BOM provenance, and how CI obtains the artifact. |
| #2684 | Depend on #2571/#2572 and a released #2683. Correct adoption links to #2672, enumerate applicable packages (3–9, 16–17, 19–20), and link the nine local adoption issues. Remove homebrew-base's contradictory consumer-profile/no-`governance/` wording and migrate its Project items only in Base. |
| #2685 | Treat this as the source of organization-default issue/PR templates for seven repositories. Slice the template update separately so those repositories can adopt the templates before later enforcement; address category-label assignment consistently with #2667. |
| #2686–#2687 | State existing `export-context` bundle, format and output behavior. Keep it until replacement; define supported CLI/non-interactive flags, consent, privacy disclosure and external destination before implementation. Link the real cross-repository cleanup prerequisites. |
| #2688 | Depend on #2572's successor and the released/proven replacement, not #2673. Name actual references (`.github/pull_request_template.md`, manifest PR-path rules, `skills.yml`, `AGENTS.md`, `CONTRIBUTING.md`); do not claim an in-repository scheduled export workflow without evidence. |
| #2689–#2690 | Rename only open records and note that squash-merge subjects will lose category prefixes; no current CI parses title prefixes. #2689 follows #2684 in 1.15; #2690 depends on the template slice of #2685 in 1.15 and is a no-op if there are no open PRs at execution time. |

Before Ready, replace repeated generic Impact/Scope text in each issue with its own destinations and no-impact evidence, and replace placeholders such as “the P1 issue” with real issue numbers. A completed pre-Triage review permits normal Triage; it does not by itself approve an issue as Ready.

## 8. Document ownership, release notes and stage-end control

Package 10 maps the PRD, area designs, canonical command reference, user guides, README/FAQ, operational/security docs, tests, examples, templates, ADRs, release notes and generated/derived artifacts to an owner and source. The README is revised last. Existing audit findings are inputs, including `docs/documentation-alignment-audit-2026-11.md`, #2628, #2650 and #2651.

A process change updates every document that currently describes that process in the same PR. A changed implementation updates its source contract and every affected user/reference/operations/FAQ surface; evidence-based no-impact entries are allowed. Generated references remain derived from code/schema/help. `.ai-context/` remains a maintained derived-orientation layer until the replacement export ships; it is not the home for new durable decisions.

Before each release from 1.11 through 1.15, review docs, templates, prompts and `AGENTS.md` for superseded rules. Record gaps as issues and resolve them before the release. Verify package-specific release notes against merged PR entries; a release-preparation edit may improve wording but cannot add unrecorded changes.

## 9. Deferred scope and non-goals

- Superpowers skills stay deferred unless a manual pilot exposes a concrete spec-driven development or drift-prevention gap.
- Consumer governance defaults/upgrades stay deferred until first-party adoption provides evidence.
- Automated fixes stay deferred until their own authorization and security gates pass.
- MCP and retrieval, matrix/test-bed work, controller authoring, durable loop ledgers, crash recovery, and independent-adopter claims retain their original #2555 roadmap scope unless a reviewed crosswalk explicitly brings a bounded slice into this plan.
- No fixed date, feature freeze, automatic merge, auto-release, or agent authority to change Projects, workflow/ruleset policy, credentials, trust, installers or security controls is created by this plan.

## 10. Decisions that remain open for their own reviewed issues

The plan deliberately does not invent decisions that belong in the package contract or design amendment. Before an affected issue reaches Ready, its owner and reviewer resolve:

- exact loop-limit bounds and `basectl config` syntax;
- the path for the shared area-map artifact;
- exact export provider CLIs, non-interactive flags, consent and data disclosure;
- how the single work-item form and Triage set category labels while blank/API intake remains possible;
- the proposed `needs decision` Project-view method in DESIGN §10.3, including scratch-Project verification before a change to Base Project #10;
- the public support-to-Triage handoff and public term chosen by #2671;
- the original #2555 controller and agent-loop scope, with open questions recorded in DESIGN §21 O14 (Status ownership, one or several ledgers, controller levels, authoring authority, and MCP/retrieval timing);
- any issue-specific fields, dependency corrections, release note behavior and local milestone assignments identified in Claude's comments.

No issue moves to Ready with an unresolved blocking question. No design change is smuggled into an implementation package; if the accepted design must change, it gets its own issue, decision record and PR.

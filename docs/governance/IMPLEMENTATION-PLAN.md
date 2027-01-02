# Base Ecosystem Governance Implementation Plan

Version 4.25 · 2 January 2027 · Owner: maintainer.

The [technical DESIGN](DESIGN.md) owns approved requirements; the
[Base profile](BASE-PROFILE.md) owns Base bindings and exceptions. This plan owns
stages, packages, implementation status, verification and deferred scope.
Track execution in [#2665](https://github.com/basefoundry/base/issues/2665).
Each implementation needs its own reviewed issue/PR and maintainer direction.
Approval of a requirement is not proof of shipped tooling or stage completion.

Foundation snapshot (17 December 2026). For subsequent sequencing use §§2 and 4.

- #2704 is completed: Base's field cutover shipped through #2710 (`da93ba7b`,
  26 November). Do not schedule or rerun it; #2672 Status work remains separate.
- #2802 is closed Not planned; its proposed bulk allocation is abandoned. No
  release/field/milestone sweep is performed or implicitly restarted here.
- #2803 S1 is complete and S2 #2845 merged as `cfdd744c`; S3 is the one actual
  mature DESIGN/PLAN delivery. #2803 closes only after Ramesh explicitly accepts
  the merged DESIGN and PLAN. #2837 is closed
  Not planned/superseded, not delivered; its v1.11.0 milestone was Ramesh's assignment.
- The [26 December decision](https://github.com/basefoundry/base/issues/2924#issuecomment-8098080069)
  retains #2842 in 1.12 and moves #2838 and #2564 to 1.13 alongside #2571.
  All were open at that decision. See the [delivery crosswalk](#delivery-and-verification-crosswalk) for the #2842 handoff.

Contents: [operating rules](#1-purpose-and-operating-rules),
[release sequence](#2-release-sequence), [foundation](#3-base-111-foundation-sequence),
[stage runbooks](#4-governance-stage-runbooks), [packages](#5-work-package-crosswalk),
[metadata](#6-github-metadata-and-repository-boundaries), [review](#7-issue-and-pr-review-procedure),
[document control](#8-document-ownership-release-notes-and-stage-end-control),
[deferred scope](#9-deferred-scope-and-non-goals), [open decisions](#10-decisions-that-remain-open-for-their-own-reviewed-issues).

## 1. Purpose and operating rules

The rollout establishes a documented, evidence-based issue and PR lifecycle across Base and Base-supported projects. Every implementation change remains issue-backed and reviewed. A package can have several implementation issues; an issue can have several delivery slices only when the plan names each slice and its acceptance outcome. The planned slices, not the history of PR numbers, determine completion.

The rollout uses the lifecycle **Backlog → Triage → Ready → In Progress → In Review → Done**. Triage remains between Backlog and Ready. Implementation-stage Status follows the accepted design's §5.2; this plan does not restate that rule. Step 3 is complete; any further proposed design change requires its own issue and PR. The narrow explicitly designated urgent path in §1.1 replaces the broad user-reported-bug fast-track. Ordinary bugs follow the governance-priority/no-freeze rule; Ramesh decides when to take them up and when to release.

Each repository configures separate issue-loop and PR-loop limits, initially three rounds each. The initial review counts as round one. Issue-finding disposition and verdict freshness follow DESIGN §§6.2–6.3 and the existing-set transition in §1.1; PR finding responses, verification, thread resolution and freshness follow DESIGN §8.5. The maintainer may grant bounded extensions under DESIGN §6.2 step 6. Disputes, unavailable required reviewers, and findings unresolved at the final limit go to the maintainer. The merge gate and Stage 1 approval policy follow DESIGN §8.6. DESIGN §14.7 decides who merges. The maintainer retains release authority.

Issue and PR reviewer independence follows DESIGN §6.1. Reviewer identity follows DESIGN §13.1 and §1.1 R2 of this plan; provenance follows DESIGN §13.3; attribution limits and override audits follow DESIGN §14.3. This plan does not treat GitHub account attribution as proof of which agent acted.

Every issue and PR uses the ten documentation-impact categories in the design. Each category names a destination or an evidence-based no-impact reason. Each implementation PR supplies a release-note line or a reasoned `none`. Every user-found bug gets a failing test before its fix unless the PR explains why a test is not possible; the pilot counts these exceptions. Any meaningful process change updates all documents that describe that process in the same PR.

Security-sensitive automation starts read-only. Issue text, PR descriptions, comments, diffs, test output, and artifacts are untrusted input. Reviewer jobs receive minimum permissions, no secrets, pinned actions/dependencies, and no ability to execute untrusted code. Hosted model calls require a threat review and permission test and must record provider, data disclosure, and retention assumptions. Security, trust, credential, installer, workflow/ruleset, release, and MCP paths always require maintainer review. These boundaries are named in reviewer rules (#2680), apply to the read-only reviewer (#2580), and prohibit agent repair on those paths under the deferred repair gate (#2581). Automated fixes are not authorized by this plan. Any later repair capability needs its own authorization model, branch-scoped short-lived credentials, diff allowlist, tests/scanners, kill switch, and maintainer review; repair agents never merge, release, publish, or change policy.

<a id="11-interim-review-pause-and-bounded-stage-1-pilot"></a>
### 1.1 Review loops, priority and transition rules

For Base 1.11.0 only, Ramesh’s [release-specific direction](https://github.com/basefoundry/base/issues/2876#issuecomment-8072489544)
waives further independent issue/PR rounds and elapsed-time bake for the named
remaining release work. The [dated release exception](../release-train.md#base-1110-legacy-carry-25-december-2026)
records retained artifact/platform checks, exact scope and expiry. This does not
change the review rules for subsequent work. The separate
[Base timing exception](../release-stabilization-policy.md#base-timing-exception) affects elapsed time only.

**Current default.** Apply the independent issue and PR loops below through
[activation](#activation-and-rollback). Then [DESIGN §6.5](DESIGN.md#65-base-review-routing)
controls which Base issues and PRs require those loops. This amendment changes
no release-class review, urgent path, consumer policy or maintainer authority.

The [9 December decisions](https://github.com/basefoundry/base/issues/2780#issuecomment-7550552115) and DESIGN Appendix E decision 38 govern this amendment. The 5 December pause and 6 December pilot-only activation gate operated from 5 to 9 December and are superseded. The legacy fragment above is retained for the immutable reconciliation record; current links use this heading.

**9 December transition — IR1-D3.** The existing set is open issues already at Ready, In Progress or In Review when [Ramesh's decisions were recorded on 9 December 2026](https://github.com/basefoundry/base/issues/2780#issuecomment-7550552115). They keep Status and may start or continue without a fresh issue loop. Their Ready is a maintainer decision, not an independent verdict; never invent a verdict or describe that decision as independent review. A fresh issue loop is required for this set only when a material change under DESIGN §5.4 occurs, including governance-driven trimming, re-scoping or form conversion, or when Ramesh returns the issue to Triage. Milestone, field or dependency moves alone and freshness expiry alone do not trigger one. Do not require a missing-verdict inventory, change Status in bulk or reopen closed work. New issues and Backlog/Triage issues being prepared for Ready use the full independent issue loop. Every PR receives independent current-head review before merge; mechanical readiness is never a verdict.

**Reviewer identity (R2).** Keep declared provenance through shared
`codeforester` and audit resolutions against confirmations. Neither handoff
requires an App. Follow the [Base identity pilot](#base-identity-pilot) for
the required 1.13 cutover and §4.3 for an optional dedicated reviewer App. An unavailable
required reviewer or configured publisher means pause and escalation to
Ramesh. Never waive review or silently substitute an identity.

**Priority, not freeze (R3).** Governance work that establishes, safely operates or verifies the current stage is the priority, including a demonstrated bug fix needed by an essential operation. Nonessential work is lower priority, not prohibited: Ramesh may take up ordinary bugs, historical cleanup, broader testing improvements, unrelated product work or polish under the applicable issue rule and PR loop. Such work neither gates a governance release nor counts as stage exit evidence. A later stabilization release or series is a planning destination, not a ban or a mandatory gate for every candidate. Required regression tests, local/hosted checks, compatibility/BOM evidence, stabilization gates, completed field cutovers and migration-value preservation remain. Historical backfill is not a prerequisite for prospective controls. The 8 January 2027 target is a planning aim, not a promise or gate waiver.

**Narrow urgent path (R4).** The narrow urgent path covers only issues Ramesh explicitly designates as a security vulnerability, data loss/destructive behavior, or an availability regression in a shipped release (install, setup or a core command broken). Ordinary bugs are not urgent by default. It stays issue-first with a Bug or Task, follows failing-test-first and completes both independent loops before merge. Urgency shortens waiting, not loops; an unavailable reviewer means wait or ask Ramesh, never waive a loop. An existing-set Ready-or-later issue enters this path only with a current independent `Verdict: Ready at <current fingerprint>`; otherwise Ramesh returns it to Triage or opens a separately scoped new Bug/Task, and that issue completes the issue loop. Ramesh decides release timing. Shortened bake applies only where the stabilization policy's existing security-or-availability urgent class permits it; data-loss fixes use its other release classes unless Ramesh separately extends the class. This amendment designates no issue urgent. The undisclosed-vulnerability test, fix and both loops stay in the private advisory collaboration space; see [DESIGN §4.5](DESIGN.md#45-issue-type-category-labels-and-branch-policy) for verified GitHub limitations and private validation evidence.

**Release-class judgment (R5).** The stabilization policy's release-level compatibility/operational judgment is separate from issue/PR loops. Its waivers and post-release judgment never substitute for either loop; CLI checks do not enforce this semantic distinction.

**Bounded closeout (R6).** A named train with substantial reviewable implementation or maintainer-accepted slice evidence may finish a small remaining scope when its documented remaining effort is lower than the cost and risk of stopping and resuming. Record the artifact/head or accepted evidence, outstanding acceptance/reviews/checks, remaining effort, stopping/resuming cost and risk, bounded stop condition and Ramesh's per-train disposition. A reviewed specification, Ready/In Progress label, many review rounds or unsupported completion percentage is insufficient. A closeout is a scope decision, never a review exemption, cleanup/deletion authorization or permission to expand a train. A substantially complete documentation slice does not make a bulk-write sweep nearly complete.

**Separate scope pass (R7).** The separate scope pass covers in-flight work, governance-milestoned work and relevant unmilestoned prerequisites. For each issue distinguish essential work, bounded closeout, lower-priority stabilization or later product work; record destination/rationale, dependency and release-order checks and a durable resume note (accepted contract/decisions, artifact/head, completed versus remaining validation, next action and stop/authorization conditions). Package 7 (#2571/#2572) retains legacy-heading compatibility until a separately reviewed retirement. Do not inventory missing verdicts. Keep stabilization distinct from later MCP/controller/stack/context-replacement work. Its durable home is #2665's existing running-list comment, which links the trimming issue once Ramesh has it filed. This amendment defines the pass; it executes no trimming, closeout, milestone move or cleanup.

Stage samples use essential same-stage governance work and retain their technical/security gates and representative issue/PR exit evidence. Historical 5–9 December bypasses are baseline data, not successful-loop exit evidence. No tooling activation or pilot implementation is authorized by this policy amendment.

## 2. Release sequence

Normally each governance stage has its own release. The
[28 December scope decision](https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728)
splits Stage 1 across 1.12 and 1.13. Shipping 1.12 grants no activation,
pilot credit or Stage 1 completion. Both stages must meet their exit
requirements before 1.13 ships.

There is no feature freeze or fixed calendar schedule; decision 13 stays in force. Governance has priority under §1.1, but lower-priority work is not prohibited and cannot gate a governance release or count as exit evidence. A release ships when its exit evidence is met and the maintainer chooses to cut it.

| Base release | Role | Scope and exit evidence |
|---|---|---|
| **1.11.0** | Foundation | Adopt this plan; renumber Base milestones; correct the design; define areas; inventory and reorganize Base documentation; bring `base-demo` into lockstep; reconcile governance issue scopes and dependencies; #2745 remains its own lower-priority, separately authorized train and is not a completion gate. Use the accepted design as the interim document contract; the ADR template/index and conversion of durable decisions begin with #2666 in Stage 1. No new governance automation is enabled. |
| **1.12.0** | Stage 1 foundations | Deliver the #2928 bootstrap and prerequisite contracts under independent review, with the remaining scope in §4.1. Keep independent review until explicit activation. |
| **1.13.0** | Stage 1 exit and Stage 2 deterministic checks | Complete §4.1, including both review routes and safe local handoff. Implement readiness/lifecycle checks and status reconciliation; dry-run first; introduce warn-only rules and the override record. Exit when dry-run results match maintainer decisions on a declared sample and warnings remain non-blocking. Also require [verified Base identity separation](#base-identity-pilot). |
| **1.14.0** | Stage 3: drift checks and effectiveness | Verify the released 1.13.0 pin, drift samples, rollback and effectiveness evidence with maintainer acceptance under §4.3. |
| **1.15.0** | Stage 4: organization adoption | Adopt the released profile repository by repository, including Base-supported `banyanlabs`, organization templates in `basefoundry/.github`. Essential repository-local adoption samples stay in local milestones; open-title cleanup is lower priority and not exit evidence. Each product repository keeps its own issue milestones and release; Base 1.15 coordinates and pins ecosystem releases. |
| **After 1.15.0** | AI-context retirement and cleanup | #2686/#2687 generation is superseded. #2875 targets compatibility-reviewed command retirement for 1.16.0 subject to stability/deprecation obligations; #2688 waits for released/verified retirement and needed migrations. #2860 independently removes routine Base maintenance in 1.11; current bundling stays working. |

A work package belongs to one of these releases or is explicitly deferred. A dependency that requires a released artifact must wait for that release to ship; it cannot be declared complete in the same release that first creates the artifact. Base milestones are repository-scoped. Issues in another repository stay in that repository's milestone system and are coordinated through #2665 and the Base GitHub Project, not assigned a Base milestone.

## 3. Base 1.11 foundation sequence

The following stable step identifiers preserve the accepted foundation sequence.
Completed adoption/design/cutover work remains completed; verify remaining work
against live issue evidence rather than replaying historical transactions.
Maintain #2665's running list of actual planned changes and their owning issues.
#2832 owns Areas; #2675 broad inventory; #2834 corpus reorganization; #2803 this
core finalization. Separate maintainer direction and normal issue/PR gates apply.
No remaining step is authorized merely by appearing in this plan.

### Step 1: adopt this plan

Completed initial adoption: #2691/#2692 and accepted follow-up #2695/#2696.
Later amendments are in Version History/References. This is not a direction to
repeat the initial adoption transaction.

### Step 2: renumber Base milestones

Completed through #2697; its native state is closed Completed. The original
accepted procedure is retained in the immutable pre-S3 plan, and the exact
[rollback record](https://github.com/basefoundry/base/issues/2697#issuecomment-6957522935)
preserves the before/after restoration map.
Its milestone counts were a dated pre-execution snapshot, not current inventory.
Any remaining migration requires fresh inventory and separate maintainer direction,
preserving issue assignments/history, descriptions, due dates and reversible
before/after evidence. Do not renumber another repository's milestones or restart
#2802's abandoned allocation. This documentation PR performs no native sweep.

<a id="step-3-revise-the-design-to-v14--separate-issue-and-pr"></a>
### Step 3: revise the design — separate issue and PR

The original v1.4 revision completed through #2698/#2699 and #2700/#2701;
later accepted design amendments remain in immutable history. Current finalization
belongs solely to #2803 S3 under AR1-D1–D17, consolidating all 29 DR dispositions,
twelve former #2837 outcomes and seven #2836 outcomes. Deliver DESIGN and PLAN
together plus only approved receiving homes/direct guidance updates. Preserve
S1/S2 evidence, classifications, open proposals and every still-binding historical
obligation. No zero-edit/routing-only completion is accepted.

The single profile, rollback runbook subsection and complete audit prompt are
the exact §12.13 exceptions. #2834 waits for accepted #2803 and treats these homes
as link-only; #2684 later adopts/extends the same profile and #2680 the same prompt.
#2666 retains ADR/template/index/migration/proposals; #2675 retains broad inventory.
Their whole-issue completion is not a gate on the transferred S3 documentation.

### Step 4: redefine Base areas — package 22

[#2857](https://github.com/basefoundry/base/issues/2857) follows #2832 with the
[Area definition, qualification and vocabulary-change amendment](DESIGN.md#103-areas-labels-and-views).
It governs later proposals outside #2832; it does not gate its proposal approval,
renewed approvals or S2, or change its vocabulary/remap ownership and sequence.
After the amendment merges, link it from #2832 and record that evidence in
[#2665's running-list Step 4](https://github.com/basefoundry/base/issues/2665#issuecomment-6946357380).

Issue #2832 owns the proposal and remap. Propose the area vocabulary from the existing shared defaults in `project_model.py` and Base’s `.github/base-project.yml`; do not invent a second catalog. Provide one-line area purposes and a draft repository-path map. Update shared defaults and Base-specific options through their own issue/PR. Remap open Base issue Area values only after the maintainer approves the map, recording before/after counts and retaining the exported prior values so the migration can be reversed exactly.

### Step 5: inventory and reorganize Base documentation — packages 10 and 23; package 1 follows in Stage 1

1. #2675 owns broad inventory and #2834 corpus reorganization; #2803 owns the accepted core finalization and exact receiving homes. Use the then-current accepted DESIGN as the source for document kinds, locations, owners and impact categories; package 1 (#2666) will establish the ADR template/index under the new manual Ready process in Stage 1.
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
The old pending-allocation instruction is historical: #2802 is closed Not planned and its bulk allocation is abandoned. Reconcile only a specifically authorized remaining issue train; do not rerun that sweep. This record does not declare all of Step 7 or the foundation done.

The following is the retained Step-7 reconciliation contract, subject to the current #2803 S3 writer map. It is not permission to repeat completed transactions or the abandoned #2802 allocation. Check live evidence and execute only remaining separately authorized scope. Build one reviewed crosswalk before changing any issue. Use the live comments on #2666–#2690 as pre-Triage evidence, not as issue-loop rounds. The comments do not consume the issue review limit. After the pre-Triage review, move an issue into Triage through the normal workflow to disposition its findings; before Ready, replace generic template text with its own scope, impact dispositions, real dependency issue numbers, open questions, and validation. Do not change those issue bodies or milestones in this plan PR.

The crosswalk must:

- Reconcile every governance package with the current issue that implements it, identify duplicates, and give every retained issue a real dependency link and a target stage.
- Preserve the original scope of issues whose bodies were rewritten. Use edit history and the #2555 crosswalk to restore the original work as a separate issue when it no longer matches the reused number. Never claim a partial pilot, baseline, threat model, or read-only reviewer covers an authoring controller or durable ledger.
- Link original dependents to the issue that actually owns their prerequisite. The known affected set includes #2575, #2577–#2579, #2582, #2587, #2590, #2592–#2595, and #2602; recalculate it from live relationships before editing.
- Keep #2665 as the implementation tracker and #2555 as the broader legacy roadmap until every listed scope has a disposition. Cross-link them; do not silently close or absorb #2555.
- Correct the inaccurate homebrew-base Project statement in the tracker through a separate authorized issue train. `homebrew-base` has no local Project; its issue items are in the Base Project.
- Keep milestone and metadata edits in their own authorized issue train. The maintainer approves the issue/disposition list before writes; #2780 carries the directed reconciliation and its readback. Apply §1.1's current issue rule and existing-set transition; every PR receives independent review. Preserving a backlog scope does not set Ready.

The reviewed crosswalk must propose these specific relationship changes and state their evidence in the affected issue comments before any link is edited:

- Remove #2666 as a blocker of #2675. Under DESIGN §§11.5 and 12.13, package 10 inventories documents while package 23 reorganizes them and identifies durable-decision candidates; neither depends on #2666. Package 1's ADR template/index and durable-decision migration remain owned by #2666 in 1.12.
- Remove #2573 as a blocker of #2674 and make #2674 a prerequisite of the #2573 attended PR pilot. Conversation-resolution policy is enabled before that pilot; required approving reviews remain zero.
- Retain #2684 as a blocker of #2689 and #2685 as the template prerequisite of #2690. Existing-title migration is lower priority, not a 1.15 completion gate; no milestone or relationship move is performed here. Remove #2581 and #2602 as blockers of #2583 and attach them to the restored metrics-report issue. Remove #2578, #2579, #2582, and #2602 as blockers of #2580 and attach them to the restored controller-L2 issue. Keep #2580's governance blockers #2570, #2571, #2572, #2599, #2675, #2677–#2679, #2680, and #2683. #2668 is blocked by #1613; include #1613's current governance-key validation scope in package 3 (1.12), while preserving its broader full-JSON-Schema scope separately.
- As part of Step 7, execute package 25 (#2671) through its own issue/PR in 1.11 and complete it before Step 10. The [accepted S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959) and [Ramesh acceptance](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448) settle the support-language/handoff dependency for #2672's Status-order slice; S2 delivers the Base guidance before Step 10. #2704's separate field cutover is already complete and is not rerun (DESIGN §18.2).

#### #2555 and its original work

The accepted design governs human-reviewed issue/PR loops and a read-only reviewer. It does not by itself deliver every controller, ledger, replay, MCP, or retrieval item in #2555. The crosswalk must keep these boundaries explicit:

| Original scope | Current plan coverage | Required disposition before package milestones are assigned |
|---|---|---|
| #2576 state machine, event schema, autonomy levels, stop conditions | Attended issue-loop pilot and lifecycle rules cover only the human lifecycle and parts of the state transitions. | The accepted design does not adopt this scope; any adoption needs its own design issue and PR (DESIGN §20). |
| #2573 structured Agent Assignment proposal | The accepted design rejects an Agent Assignment field in the issue contract; the #2573 target is the attended PR review loop. | Keep the current PR-loop scope in package 6. Record the original assignment proposal as rejected by the accepted design, and preserve any distinct authority requirement only through an explicit #2555/design decision. |
| #2577 durable event ledger | Package 7's issue/PR review-round ledger records governance review rounds; it is not #2577's durable agent-event ledger. | Keep #2577 separate from package 7. Assign it only after the design names its owner, event contract, storage/recovery model and stage gate; combine only if a later reviewed design proves the contracts equivalent. |
| #2578 controller L1; #2579 claim/lease; #2582 replay fixtures/evals; #2602 crash-safe ledger; #2575 worktree hygiene | Not delivered by a manual pilot, status reconciler, or pre-pilot baseline. The [attended procedure](../github-workflow.md#cleaning-up-one-pr) covers merged PRs only. #2575 retains visibility and loop integration for interrupted or abandoned work. Controller and scheduling authority remain separate. | Keep original scope and dependencies; propose separate issues/packages only after the design states who owns Status, the ledger, controller authority, and stage gates. |
| #2580 controller L2 that verifies and proposes a draft PR | Package 21 is a read-only reviewer and does not author PRs. | Keep the authoring controller separate; require an amendment and its own issue/PR before implementation. |
| #2581 bounded repair | The accepted design defers automated fixes pending authorization, threat review and permission tests. | Keep as deferred security work; do not treat the deferred design gate as implementation completion. |
| #2574 PR classes that may merge without human review | Closed when the design accepted in #2664 reserved every merge for a human. [ADR-0003](../decisions/0003-human-approval-gates.md) replaced that rule on 28 December 2026 (#2988). | Do not reopen #2574. Merge is delegated through the gates in DESIGN §14.7 or, until it expires, Ramesh's temporary v1.12.0 decision (DESIGN §14.3). Apply §6.5 at both checkpoints. Keep every mandatory independent review. Apply the sensitive-path review boundaries in #2680, #2580 and the deferred repair gate #2581. |
| #2583 loop metrics report | Package 17 is a manually captured pre-pilot baseline, not an ongoing report. | Keep the baseline in package 17 and restore the original metrics-report scope as a separate issue blocked by #2581 and #2602. The report also owns token-use reporting; link baseline and report distinctly. |
| #2584 manifest `agent:` path/size/autonomy policy | Package 3’s `governance:` config and package 15 consumer defaults are not equivalent. | Preserve or recreate the original agent-policy scope; do not mark it covered by consumer defaults. |
| #2599 controller authority, credentials, approvals and audit | Package 21’s read-only threat model covers only a subset. | Keep the read-only and authoring-agent threat boundaries separate; get maintainer approval before authoring authority is designed. |
| #2592/#2593 pilots, #2595 scorecard, #2603 independent-adopter evidence | Essential same-stage governance samples verify the governance process, not the agent controller or independent-adoption product claims. | Retain these as distinct evidence work unless the crosswalk explicitly maps each original outcome. |
| #2570 branch-name/issue-link preflight; #2594 friction label and weekly log | #2570's branch/issue checks remain distinct from the PR-body validator #2572. Package 17 captures weekly governance-pilot friction but is not all of #2594's friction triage contract. | Preserve #2570's checks and keep its body-validation scope in #2572. Link #2594 to pilot evidence without silently closing or broadening it. |
| #2499 release train; #2601 matrix-evidence verifier | Governance stage sweeps use the existing release gate but do not replace release-train or matrix-evidence behavior. | Keep these scopes in the release/test-bed track; update only through their own reviewed issue trains. No freeze or fixed release dates are implied. |
| #2585–#2591 and #2600 MCP/retrieval, plus #2556–#2568/#747/#1606 and #2603 test-bed/adoption work | Outside releases 1.11–1.15; the new context export does not replace MCP/retrieval, the test matrix, or independent-adopter evidence. | Keep their original scope and links in #2555 or a separately approved roadmap; do not close them as covered by governance. |
| #2569 branch-ruleset explanation and documentation correction | #2674 uses its investigation as evidence, but the conversation-resolution setting does not complete #2569's separate explanation/fix. | Keep #2569 as its existing 1.11 CI/documentation issue and close it only against its own acceptance criteria; do not absorb it into #2674. |

The crosswalk also records the original scope of #1613’s full JSON Schema request. The governance config issue can validate governance keys through the existing runtime schema; it does not make the broader editor/schema request disappear. Preserve that full-schema work as a scope-matched issue if it remains wanted, and retain any true MCP dependency until the owning issue is changed through review.

### Step 8: prepare Stage 4 repository tracking

Historical title-migration candidates may remain in the tracking map for later prioritization; completing that cleanup is not a prerequisite for adoption or release.

Review the nine repository-local adoption issues and eleven title-migration issues against the final design and Step 7 crosswalk. The organization contains eleven repositories in this rollout: Base, the nine other product repositories, and `basefoundry/.github`. The `.github` repository has Issues disabled and is handled through Base-owned issue #2685; its organization templates are consumed by seven repositories. The retained baseline records no homebrew-base manifest/local Project and tracks its issue items in Base; re-inventory both before adoption. `banyanlabs` is a Base-supported consumer: use the consumer defaults (`fresh-session`) without requiring a `governance/` directory.

Do not move another repository’s issue into a Base milestone. Each issue keeps its local status and milestone; the Base tracker/Project supplies the cross-repository view. At Stage 4, inventory live Project schemas before migrating each repository, then record counts and values before and after. Do not assume that all repositories have the same Project fields or options.

### Step 9: publish a one-page issue map

After issue review and stage assignment, produce a read-only dependency map for packages in 1.12–1.15. Show the first issues that can start, cross-release gates, local versus Base-owned issues, pilot selections, and any remaining gaps. The map is not approval to start an issue.
[Dated governance issue map](ISSUE-MAP.md) (Step 9 snapshot).

### Step 9a: one-time Base issue cleanup — package 27, #2745

Keep #2745 as its own train under its recorded directions, subject to §1.1 priority and bounded per-train closeout decisions. Decision 38 retires its v1.11 completion gate; it need not complete before Step 10. Its implementation/evidence progress does not authorize the remaining bulk writes. #2704's field cutover is already complete (26 November, PR #2710, da93ba7b); this cleanup is a separate follow-up, not a change to that migration's acceptance criteria.

- **S1:** publish the immutable T0 issue inventory, per-issue proposal, label export and repository-parameterized script with SHA-256 evidence for the maintainer's check; merge the independently reviewed DESIGN/plan/guidance amendment. This documents settled rules, not new decisions delegated to the PR.
- **S2/S3:** only after separate maintainer direction, apply the approved active/closed passes under #2745 EB1–EB12, with its D2-only override, eight-second serialized writes, delta checks, Tfinal cutoff, preservation/readback and rollback evidence. The author does not set In Review/Done while slices remain unreviewable; the maintainer accepts completion.
- Repository-local historical cleanup trains retain #2745 and their own adoption issues as prerequisites: base-cli#517, base-bash-libs#587, base-demo#375, base-cli-demo#64, base-bash-libs-demo#87, base-platform-tools#18, base-workspace#22, banyanlabs#90 and homebrew-base#98. Their scheduling belongs to the separately reviewed scope pass in §1.1 R7; they are not required Stage 4 deliverables or governance release gates. The Base run writes only to Base; the fixed 25-issue Type override is not inherited.

### Step 10: release Base 1.11

Run the foundation stage-end sweep in §8, verify every 1.11 issue is closed or explicitly moved with a maintainer-approved reason, confirm required checks have completed, and release only when the maintainer directs it. Stage 1 tooling implementation starts after 1.11 ships and the maintainer authorizes it; the current manual review rules already apply. Nonessential cleanup is not an exit prerequisite.

## 4. Governance stage runbooks

<a id="41-base-112--stage-1-manual-loops"></a>
<a id="41-base-112--stage-1-attended-review"></a>
### 4.1 Base 1.12 and 1.13 — Stage 1, attended review

**1.12 release boundary.** The remaining work under the §2 decision is
#2988, #2982 and #2976. Include #2975 only if ready by 20:00 IST on
28 December 2026. The release still requires the §8 checks and maintainer
authorization. The earlier ledger below records the starting scope.

**Start sequencing.** [#2982](https://github.com/basefoundry/base/issues/2982#issuecomment-8149091201)
may deliver personal starts after #2988 S1. S2 and S4 are deferred beyond
1.12. Preserve attended verification for possible delegation and revisit
event attribution before enabling any gate.

**1.13 Stage 1 exit.** Deliver #2974 and verify the guarded self-review
path before requesting activation. Ramesh must record activation before
sampling. Verify conversation resolution on main under #2973 before the
PR pilot, and complete #2977 reviewer calibration and findings capture
before counting results. Require representative issue (#2576) and PR
(#2573) pilots, comparison with #2583 and all [pilot exit evidence](#local-pilot-and-exit)
without bypass.

Use the [verified ledger](https://github.com/basefoundry/base/issues/2924#issuecomment-8098292293)
to reconcile #2665 and the milestone descriptions. The 31 original open items
less 14 deferrals plus #2928 and #2929 give 19. #2917 and #2836 completed,
leaving 17 open at the decision. #2715 and #2926 were already complete.
#2925 tracks release execution separately. This order supersedes the App-first
schedule, without rewriting dated snapshots or moving any issue automatically.

1. #2928 is the bounded policy bootstrap. Complete its independent issue and PR loops under the existing rules. #2924 verifies merged evidence and downstream contracts separately. Neither issue grants activation or publication authority.
2. Resolve independence (#2858) and changed intent (#2862). #2666 is the first dependent documentation contract. Establish the minimum documentation rules before #2667, #2669 and #2680. Keep ADR template, index and decision migration with #2666 and record residual work explicitly.
3. Preserve #2704's completed Base issue-field cutover (PR #2710, 26 November);
   it already mapped Priority/Effort and created Risk for all Project #10 items,
   including homebrew-base items. Do not repeat it in Stage 1 or homebrew-base#96.
   #2672 handles only the remaining Status order/meaning after #2671's public
   support/Triage decision. Keep cutover evidence and the full rollback runbook.

4. Deliver the one planned-work issue form and Ready contract (package 2), and the PR template/release-note contract (package 5). The form is an intake aid, not the enforcement boundary: blank issues, CLI/API issues, and external connectors can bypass it. Keep support intake and private security advisories distinct. Triage assigns exactly one existing category label; native Issue Type and category label are separate. No category prefix is added to issue or PR titles.
5. Publish trusted, versioned reviewer rules and prompts (#2680). Deliver the shared fingerprint (#2842), bounded preflight (#2896) and checkout configuration warning (#2799). Use reviewed fixed limits pending package 3. Hold the pilot if it needs deferred safety work.
6. Capture #2583 before both pilots. Keep the offline #2929 rehearsal separate from authorization of its live follow-up below.
7. Enable required conversation resolution through a reviewed setting change (package 9) before the PR pilot. Keep required approving reviews at zero. On the independent route the reviewer confirms findings but does not resolve threads; the author resolves only after confirmation, and the maintainer audits each resolution against it (DESIGN §8.5, Appendix E, decision 17).
8. Apply the plain-language title rule to new issues and PRs. Package 18 retains the #2684/#2685 adoption/template prerequisites as applicable; scheduling of existing open-title migration belongs to the separate scope pass in §1.1 R7 and is not a Stage 4 gate or exit criterion. Closed/merged titles remain historical.
9. Declare representative essential Stage 1 governance issue and PR samples, their available baseline, reviewers, technical prerequisites and completion/stop conditions. Do not import post-1.15 product work or exclude governance packages. Apply §1.1 at both gates. New/Triage/Backlog issues need current review evidence, while an unchanged existing-set issue retains its maintainer Ready under §1.1. After Ready and direction, use `basectl gh issue start <N>` without `--no-project`; record In Review when each planned slice has reviewable evidence. The maintainer retains Done and corrections. DESIGN §14.7 decides who sets Ready and merges. Keep Pull request linked to issue off and audit unexpected automation transitions (DESIGN §5.2); a Ready issue with a linked non-draft PR remains a missed-transition signal, not proof of which transition was skipped.

10. Audit missing links on closed one-PR `Part of #N` issues whose PR has merged: that PR must appear in the issue's Development section and the Project's "Linked pull requests" column. A link added after merge passes this check (DESIGN §8.2).
11. Audit unsafe manual links: investigate a manual link to an unmerged PR, a manual link made before its PR merged (compare the ConnectedEvent time with the merge time), and a GitHub link whose PR description does not associate the issue under DESIGN §8.2. A link added after merge to a PR whose description says `Part of #N` for this issue is valid; the absence of a closing keyword alone is not a violation. If a premature automated close needs correction, the maintainer may reopen it; never reopen an issue the maintainer closed as Done after accepting the evidence (§5.2).

#### #2666 S1 delivery evidence

[Reviewer independence](https://github.com/basefoundry/base/pull/2942) and
[changed intent](https://github.com/basefoundry/base/pull/2943) landed first.
Apply DESIGN §§6.1 and 5.4 to authorship and any change of contract.
Use [§11](DESIGN.md#11-decision-records) for #2667 issue impact, #2669 PR
evidence and #2680 reviewer checks. S1 changes no dependency or activation.

The [accepted map](https://github.com/basefoundry/base/issues/2803#issuecomment-7807858094),
[corrected register](https://github.com/basefoundry/base/issues/2803#issuecomment-7807856866)
and [AR1 decisions](https://github.com/basefoundry/base/issues/2803#issuecomment-7807855611)
govern the [reviewed S3 delivery](https://github.com/basefoundry/base/pull/2853).
The table separates that baseline from [#2666](https://github.com/basefoundry/base/issues/2666).

| Item | Source and current home | Delivery and remaining owner |
| --- | --- | --- |
| AC1 | D-01–05, DESIGN §§12.2–12.10 and 12.13 | S3 assigns owners and update triggers by kind. Standards stay in `STANDARDS.md`. S1 updates the decision row and [inventory §6](../documentation-inventory.md#durable-decision-candidates-and-downstream-use). |
| AC2 | [#2664](https://github.com/basefoundry/base/pull/2664), §7.4 and S3 | Exclude all ten fixed D23 items. Retain historical rows, current version links, the package # column, eleven repositories including `.github` and the read-only release notes command. #2680 owns reviewer provenance. |
| AC3 | DR-1/2/3, DESIGN introduction, §§14.6/15.1 and Version History | S3 separates approval from delivery and preserves history. Untrusted content, read-only review and fork isolation constraints remain binding. Broker, publisher and provider choices stay with #2580/#2581/#2785, fork integration with #2840 and configuration with #2668. |
| AC4 | D-01–08, DESIGN §12.13 and References | S3 keeps requirements in DESIGN, progress here, bindings in the Base profile, rollback in the GitHub workflow and the audit prompt in `governance/prompts/`. Keep immutable formation history and unresolved proposals at their recorded sources. |
| AC5 | DR-22, DESIGN §§11.3–11.5 and Version History | S3 preserved formation evidence. S1 adds [capture guidance](../github-workflow.md#recording-durable-decisions) for later decisions. No historical sweep. |
| AC6 | DR-14, DESIGN §§11.1/12.8 | S3 established manual verification per artifact until generation and comparison exist. S1 applies it to the index. #2839 owns reproducibility controls with #2678/#2676. |
| AC7 | DR-21/23, DESIGN References and companion links | S3 replaced obsolete plan pins with current links. The [original NV-5 limitation](https://github.com/basefoundry/base/issues/2803#issuecomment-7645809753) stands for unavailable working documents. S1 cites public decision evidence. |
| AC8 | O7, DESIGN §§11/21 and [#2834 acceptance evidence](https://github.com/basefoundry/base/issues/2834#issuecomment-8064218206) | S1 supplies the [index](../decisions/README.md), [template](../decisions/TEMPLATE.md) and only [ADR-0001](../decisions/0001-legacy-context-maintenance.md). Ramesh must explicitly accept the migration during review. Other candidates stay at source. |
| AC9 | AR1-D11–13, corrected register and DESIGN §§2.2/7.1/10.3/12.11/15.1/21 | S3 covers headings, inline qualifications, corrections and decided dependencies. The ledger below retains the #2666 subset. Ramesh decides disposition or accepts a handoff before closure. |

**Proposal ledger.** Keep each unresolved item with #2666 until disposition
or an accepted transfer. Related issues below identify consumers only.

| Register entry | S1 disposition and outstanding decision |
| --- | --- |
| H010 / D-06 | Preserve [all nine candidate principles](https://github.com/basefoundry/base/issues/2666#issuecomment-7807962124) as proposed. Only Ramesh decides PRD changes. |
| H073 / I02 | Preserve both [protocols](https://github.com/basefoundry/base/issues/2666#issuecomment-7811702779) as proposed. Decide source authority and mismatch handling separately from the escalation label, view and scratch test (#2680). Existing fold-back and escalation still apply. |
| I03 / I28 / AR1-R14 / O13 | AR1-D12 settled risk assessment and lowering authority. [ADR-0003](../decisions/0003-human-approval-gates.md) later resolved Ready delegation for every risk tier through the gates in DESIGN §14.7 (#2988). |
| H088 / I17 / AR1-R10 / O7 | Resolve only Base ADR placement, format and the single migration. Preserve approved #2834 homes. Leave any broader layout, schema, design, initiative and guide proposals open. |
| O2 | Keep comment-only review and zero required approvals. Formal enforcement awaits ruleset evidence and a new decision (#2599/#2580). |
| O8 | Retain the native dependency versus blocked-label question for live-use review. No label migration. |
| O12 | Retain Type versus category routing and Feature renaming as open inputs for #2667. No routing change. |

#### Activation and rollback

Before requesting activation, run the [self-review walkthrough](../github-workflow.md#checking-a-self-review)
with synthetic fixtures in `tests/test_issue_readiness.py`. Check the
independent control, prompt-free personal Ready, suspension and rollback with
no writes on drift. Verify [the evidence source](BASE-PROFILE.md#issue-self-review-evidence)
against the current rules. Keep #2576 and #2573 separate from this rehearsal.

Record the dated decision on the enabling PR under the
[profile](BASE-PROFILE.md#issue-self-review-evidence). Support ships disabled.
After the prerequisites pass, a separate rollout sets
`governance.self_review_enabled: true` in Base’s root `base_manifest.yaml`.
Verify the switch, decision and actual route after maintainer merge.
The default stays in force until all the following checks pass.

- Link the merged #2928 SHA, issue fingerprint, independent issue and PR
  verdicts and explicit acceptance. Compare DESIGN, this plan, the profile,
  workflow, contributor and agent guidance with the merged revision.
- Reconcile #2665, milestone descriptions, owner contracts and native blockers.
  Attach issue and PR template samples, generated CLI bodies (#2667/#2669),
  trusted rules (#2680), fingerprint and preflight results (#2842/#2896).
  Show the cases in §7 against each surface. Keep prerequisite work under the
  existing loops until the checkpoint passes.
- Read back branch rules, CI and actual enforcement. At the 26 December
  baseline, required contexts were `base/issue-branch-policy` and
  `Core product validation`, required approvals zero and conversation
  resolution off. Neither context proves reviewer independence. Record
  differences, owners and resolution. Recheck #2674 before #2573.
- Require explicit prospective acceptance by Ramesh. Missing evidence,
  contradictory instructions or unresolved enforcement gaps keep the
  independent rules in force. Neither the App nor a live relay is enabled here.

On drift, unsafe behavior or stale evidence stop affected work, suspend the
relay and restore attended independent review. To disable the switch, merge
a reviewed rollback and verify the inactive default. Record
affected revisions and the last trusted rules. Revalidate both gates, repeat
the readbacks and obtain fresh maintainer acceptance before resuming.

#### Local pilot and exit

Ramesh selects the work. Apply [DESIGN §6.1](DESIGN.md#attended-handoff)
to #2576 and #2573. [#2929](https://github.com/basefoundry/base/issues/2929)
delivered an offline rehearsal only. The 28 December scope defers the live
adapter. Require a separately scoped follow-up, security review, verified
isolation, provider terms and limits under DESIGN §14.6 and Ramesh's explicit
authorization before real dispatch. When verified, use the local relay by
default for eligible selected first-party independent reviews. Keep GitHub
posting separate. Never select work automatically or run autonomous repairs.

Exercise both transports with the trusted #2680 rules, #2842 fingerprint,
#2896 preflight and #2799 checkout warning. On an issue, return a finding,
an attended author response and independent verification at the current
contract. On a PR, repeat against the exact slice, base and head and audit
thread confirmation before author resolution. Test a relay outage at each
checkpoint. Transfer the same sanitized request and ledger manually to an
eligible isolated reviewer, verify the returned identifiers and preserve
the round count. Stop on a stale reply, missing reviewer, unsafe transfer
or disclosure uncertainty. Prove rollback under §4.6. A manual pass cannot
stand in for live adapter evidence.

#2576 requires #2583, #2680 and #2667. #2573 requires #2583, #2680, #2669
and #2674. After activation exercise both paths on real first-party work,
including at least one issue and PR. Consider #2871 only if suitable.
Never lower risk to fit a sample. If no eligible routine work exists, keep
the exit open and ask Ramesh to select another sample.
Demonstrate escalation, stale rejection, safe stop and rollback. Compare
maintainer minutes, manual transfers, rounds, available token costs,
meaningful findings and rework with v1.11 using #2583 and §7.3,
marking unknowns. A rehearsal cannot count as an authorized live pilot.
8 January 2027 is a demonstration aim, never an exit waiver.
Exit also requires current SHA and provenance, tests, release-note dispositions, recorded rounds and extensions, findings verified under DESIGN §6.2 and threads handled under §8.5 and Appendix E decision 17.

##### Offline handoff rehearsal

From a trusted Base source checkout with the test dependencies installed,
select a single public simulation in the existing test environment.

```bash
PYTEST_DISABLE_PLUGIN_AUTOLOAD=1 PYTEST_ADDOPTS='' python -I -m pytest -q 'tests/test_review_rehearsal.py::test_scenario[issue-success]'
```

Substitute `pr-success` for the PR case, `routine` for an eligible simulated
self-check (zero calls), `universal` for independent review before activation
or `unsafe-pr` for a stop before dispatch. These IDs exercise synthetic
readiness and checkout facts against the [v1 routes](../../governance/rules/README.md).
Issue and PR cases simulate a finding, an attended author's response and
a second reviewer turn verifying the answer. The fake checks data only.
No code changes, actual reviewers or identity guarantees are involved.

The trusted test module loads fixed public fixtures before the run. The
in-memory simulation has no provider, credentials, network, child process,
project configuration, plugin, arbitrary input or persistent transcript.
It reports simulated roles, findings, elapsed time, calls and zero real
cost. Tests cover selected effects inside the loop. They cannot establish
OS isolation, protect an untrusted interpreter or validate a live adapter.
Pytest startup, test selection and its own cache are outside that boundary.

Each message is limited to 64 KiB UTF-8. Stop at 30 seconds, three rounds
or one fake request per round. Stop on stale pins, malformed evidence,
disputes, uncertainty, outage or an unverified response. For example,
a changed PR head after dispatch stops the run before the next request.
On drift, stop using the simulation, preserve ordinary attended independent
review and revert the tests, fixtures and these instructions together.
Require independent review and maintainer security review before merge.
No simulation grants approval, policy activation or live pilot credit.

### Delivery and verification crosswalk

| Requirement / owner | Status and next evidence | Gate / retained boundary |
| --- | --- | --- |
| #2803 S3 core docs | One Part of PR must verify all accepted maps/register rows, paragraph and anchor inventories, primary-source facts and tests at its current head | Independent Claude current-head approval, required checks, maintainer merge and explicit DESIGN/PLAN acceptance; issue stays open |
| #2836 seven outcomes | Documentation transferred to S3; completed before Stage 1 pilots | Exactly one owner; Fixes/Part of/Refs; every-slice lifecycle; aggregate architecture; roles; D5; consistent guidance |
| #2666 document contract | Core boundaries, approval-state baseline and approved manual-before-generated policy transferred to S3 | ADR template/index, maintainer-approved candidate migration and unadopted proposals remain; no whole-issue gate on core |
| #2675 inventory | Scoped S3 classification/destination/authority mapping transferred to core | Broad corpus inventory and existing consumers remain; no whole-issue gate on core |
| #2834 reorganization | Core DESIGN/PLAN finalization is owned by #2803 | Wait for accepted S3 and other prerequisites; established S3 homes are link-only, without rename/rewrite/duplicate authority |
| #2837 twelve outcomes | Closed Not planned/superseded; preserved under S3 | Never report retirement as delivery; preserve maintainer-assigned v1.11 provenance |
| #2838 CodeQL, v1.13 | Open; verify setup and representative Python/applicable Actions analysis on internal/fork PRs, at identified revisions | Preserve existing scanners; no privileged untrusted execution. Review aggregate versus alternate merge-rule integration before activation; later S2 aligns only actual evidence-dependent delta |
| #2564 nightly reporting, v1.13 | Open; S1 runtime and S2 authorized hosted verification remain | Specific-failure issues/dedup, one consolidated email, durable issues on email failure. Decide stable correlation, closed/recovered recurrence, concurrency, recipient/transport/consent, credentials and failure-injection fixtures before implementation |
| #2842 fingerprint capability, v1.12 | Delivered in #2952 with [shared v1 vectors](../../tests/fixtures/issue_fingerprint/). #2961 integrated it into the [Base preflight](../github-workflow.md#base-issue-preflight) under #2896 | Use the [v1 contract](../github-workflow.md#issue-fingerprint) independently of historical one-off recipes |
| #2571 advisory intake, v1.13 | Open. Reuse v1 for intake automation and retain legacy headings until reviewed retirement | Mechanical readiness is not issue approval; do not backfill invented verdicts |
| #2668 repository config, v1.13 | Open behind #1613; manifest is future target, existing sources/readers remain | Decide keys/schema/bounds/CLI/opt-in/approval-resume compatibility; unsupported keys are not written by S3 |
| #2839 provenance/comparison | Open, no new release commitment | Core manual-before-generated baseline in S3; artifact markers, unprivileged reproducibility, fixtures and staged enforcement remain separate with #2676/#2678/#2683 |
| #2840 fork implementation | Open, v1.14 | Core accepted baseline in S3; #2570 shared validator/order and §19.5 request/isolation/activation remain unresolved; preserve required check/peer gates |
| #2680 / #2681 consumers | Reviewer rules and agent/contributor map consume mature S3 baseline/profile | Preserve native prerequisites; #2680 adopts/versions the one audit prompt with compatibility; no duplicate core documentation train |
| #2841 comparison | Separate research waits for actual accepted #2803 S3 | Superseded #2837 does not authorize research; no comparison artifact is claimed here |
| #2673 Status reconciler, v1.13 | Open | O1 Author event-verification duty and O15 per-writer behavior/migration/rollback before disabling any writer |
| #2684 adoption, v1.15 | Open after released checker prerequisites | Extend/adopt the same profile, no second profile or Stage-4 completion claim now |

CodeQL integration/coverage and nightly/fingerprint requirements are approved;
their runtimes and hosted evidence are not delivered by prose. Commitments above
are preserved planning decisions, not new milestone/date assignments.

### 4.2 Base 1.13 — Stage 2, deterministic checks

Preserve the pilot dependencies within this release. #2571 and #2673
wait for both #2576 and #2573. #2572 waits for #2573. #2682 needs #2673
as well as #2571 and #2572. Separately, #2979 waits for #2974. Keep all
other prerequisites in force.

Carry #1613/#2668 configuration, #2681 navigation, remaining #2672 Status,
#2570 preflight, #2813/#2814/#2642 safety, #2838 CodeQL and #2564 nightly
reporting into 1.13. Preserve existing scanners and the completed cutover.
#2670 release-note assembly and #2594 friction process move to 1.16.
Continue manual release-note checks and pilot measurement in the meantime.

Implement issue readiness, PR-body validation, slice-based Status reconciliation and the governance review-round ledger (package 7). Keep this ledger separate from #2577's durable agent-event ledger while O14 remains open. Inventory the existing Status writers and implement the writer ownership decided by the reconciler design (O15, DESIGN §5.2); do not let a controller, `basectl gh`, and reconciler compete. Run a read-only/dry-run sample first. Add warn-only behavior and an audit-only override for actions by the shared author-agent/maintainer account (package 19, #2682; DESIGN §14.3). This package depends on #2571 and #2572. Warnings do not block, revert, or mutate Project state. Package 7 retains legacy-heading compatibility until a separately reviewed retirement (DESIGN §§4.7/5.4); no whole-backlog conversion/closure sweep gates 1.13.

Keep GitHub Actions for CI, tests and branch checks. Deterministic checks
require neither an AI review workflow nor a dedicated posting identity.

Before Stage 2 starts, declare essential Stage 2 governance samples to compare deterministic checks with manual decisions. Do not import later product issues or exclude governance packages. Continue normal feature work under §1.1 priority; there is no feature freeze.

#2682 must ship in 1.13 before its released checker can be pinned. Do not close the pinning issue in the same release that first delivers the checker. Stage exit requires a declared sample, matching maintainer decisions, recorded false positives/negatives, and a rollback path. No hosted CI check uses an unpinned checker.

#### Base identity pilot

Base 1.13 requires verified operational separation in addition to the stage
exits. Use the [actor and decision matrices](DESIGN.md#tool-identities-for-base-113)
for [the five slices](https://github.com/basefoundry/base/issues/3012).
The maintainer directs each separately. Keep current controls until an
authorized switch. This plan selects no implementation.

1. **S1 · Specify.** Review the matrices and this protocol. The
   [offline study](https://github.com/basefoundry/base/issues/2978#issuecomment-8164279335)
   tested local refusals. The [approval study](https://github.com/basefoundry/base/issues/2958#issuecomment-8246924975)
   left Approve untested. Neither proves live access. Agree the interim
   evidence interface before #2988 S2b implementation. Keep its protected
   paths, findings and activation gates. Durable recovery (#3088) is deferred.
2. **S2 · Rehearse offline.** Use the [fixtures and rollback runbook](identity-rehearsal.md).
   Cover edits, deletion, conflict, stale policy, expiry, revocation, replay,
   interruption and restart. For #2979 change the middle of three named
   items. Stop that item and dependents. Continue only explicitly permitted
   unrelated work while global authority remains verifiable. Otherwise stop all.
3. **S3 · Compare.** Obtain separate authorization for the target, installation,
   access, settings, live actions and cleanup. Verify private support and
   isolation on the [selected existing scratch target](https://github.com/basefoundry/base/issues/3012#issuecomment-8271480773)
   before writes. Preserve prior fixtures, settings and evidence. Use unique
   `3012-` prefixes per tool and run. Stop and consult the maintainer if
   isolation fails. No new repository is authorized. Run all four rows below
   separately for official Codex and Claude integrations on distinct fixtures.
4. **S4 · Integrate.** Require independent S3 verification and maintainer
   disposition before advancing #2986 or #2987. Obtain the accepted identity
   and attribution design and separate implementation direction. Validate
   the chosen integration, operator guidance, isolation and rollback before
   enablement. Native approval policy stays a separate decision.
5. **S5 · Verify Base.** Require separate production permission and cutover
   authorization. Independently read back real issue, push, PR, review and
   thread activity on Base for both tools. Match actors, roles, revisions
   and human decisions to the matrices. Verify revocation, safe restart,
   rollback readiness and no shared human login for normal agent work,
   including after credential failure. Link sanitized proof and maintainer
   acceptance on [the release tracker](https://github.com/basefoundry/base/issues/3006).
   Missing proof, shared fallback or scratch results alone block release.

| S3 comparison | Exercise and independently verify |
| --- | --- |
| Author | Create and edit a test issue, perform only authorized Project transitions, branch, commit, push and open a PR. Check refusals for wrong repository, protected or unrelated refs, unauthorized pushes, PRs, workflow, policy, field and lifecycle writes. |
| Review | Exchange roles on separate eligible work. Publish and read back a review and replies. Check resolution limits, self-review, invalid publication, role crossover and attempted use of another session's credentials. |
| Human controls | Under test authority compare Approve for the opener and a distinct reviewer. From independent baselines check approval and merge eligibility after a push and after an issue-only edit. Verify unauthorized approval, merge, auto-merge, release, administration and ruleset changes are denied. |
| Isolation and recovery | Repeat the offline study's positive proposal, recovery and denial cases. Check SSH, helpers, keychain, browser, connector, token and CI access, stale grants, replay, disablement, service loss, revocation and restart. Verify no fallback to human credentials. |

For each operation record the target, exact revisions, settings, effective
permissions, expected and observed actor and result, enforcement layer and
independent readback. Record sanitized links and results without secrets.
Confirm unchanged state after denials. A local refusal
cannot prove a GitHub denial. Never bypass isolation to obtain a result.
On unexpected access, stop, invoke authorized containment and revocation,
verify state and escalate. Verify teardown and restoration within scope.

Classify observed operations as supported, supported with reasonable
adaptation or unsupported against an essential requirement. Document exact
limitations, handoff effort, fees and hosting dependencies. Leave untested
cases unproved. A partial comparison is incomplete. Escalate material gaps
and alternatives to the maintainer before selection. Never weaken isolation
or silently incur costs or require hosting. Verify any proposed terminal or
`basectl` adaptation against the same allow and deny cases.

<a id="43-base-114--stage-3-pinned-checks-and-read-only-review"></a>
### 4.3 Base 1.14 — Stage 3, pinned checks and effectiveness

#### Dependency changes

The [27 December direction](https://github.com/basefoundry/base/issues/2938#issuecomment-8119267684)
changes the following release gates. Preserve #2854 startup guidance and
#2840 fork compatibility here. Do not move unrelated product work into 1.14.

| Work | Prior requirement | Revised requirement |
| --- | --- | --- |
| #2576 and #2573 | Attended pilots with manual transfers and a proposed relay | Keep §4.1 prerequisites and activation. Default to the authorized, verified adapter when eligible and test manual fallback. |
| #2682 → #2683 | Ship warnings before pinning | Unchanged. Deterministic CI and drift checks need neither package 21 nor 26. |
| Package 26 | Identify the App issue before 1.14 and set up the identity | Conditional identity decision only. No App, private key or switch required for stage exit. |
| Package 21 | Run a read-only reviewer in Stage 3 | Conditional hosting decision only. Retain #2573 → #2599 → #2580 and every other native prerequisite if pursued. |
| #2684 → #2685 | Adopt the released result in 1.15 | Unchanged. Preserve repository choices, compatibility tests and local rollback. |

S2 of #2938 reconciles planning records after acceptance. Check #2665,
#2924, #2925, #2929, both pilots, #2599, #2580, milestone descriptions
and native blockers against this map. Preserve closed history and reviewed
contracts. This plan changes no tracking records or activation state.

#### Required exit evidence

1. Before Stage 3, declare a representative sample of essential governance
   work, expected outcomes and comparison limits. Include known drift and
   legitimate changes. After 1.13 ships, verify its exact released tag,
   full commit SHA, BOM and artifact retrieval under #2683. Complete the
   pin before hosted CI uses it. Local checks and dry runs may precede it.
2. Run #2676–#2679 with one path map and shared runner extending the
   existing documentation and link tests. Use #2937 and existing reviews
   to assess cumulative architectural drift across changes and consumers.
   Record expected and observed outcomes for both kinds of drift, false
   positives, misses, evidence and reviewer dispositions. File actionable
   findings separately. Scope new automation in its own issue.
3. Demonstrate rollback to a trusted pin or safe disablement (§4.6).
   Compare the §4.1 pilot measures with #2583, explaining unavailable
   measures and sample bias. Record whether the controls justify their
   cost and what evidence would change that conclusion.
4. Require independent review of the evidence and explicit maintainer
   acceptance. Local results confer no hosting or identity authority.

#### Optional capabilities

Evaluate these separately against the pilot evidence. For each require
a reviewed threat model, permission tests and Ramesh's explicit authorization
before enablement. Enforce [DESIGN §14.6](DESIGN.md#146-automated-review-and-fix-security)
on both paths. Declining either leaves the other decision open.

- **Posting identity (26).** This optional dedicated reviewer App is separate
  from the required [Base identity pilot](#base-identity-pilot).
  Reconsider when independently attributable
  actions, narrower permissions, multiple maintainers or the cost of auditing
  a shared account justify it. If selected, identify a dedicated issue,
  review it and its PR under existing shared-account controls and test least
  privilege, key custody, token delivery, audit and revocation. The maintainer owns
  App and key setup. Verify operation before switching. Stop on subsequent
  unavailability. No hosted reviewer is implied.
- **Hosted execution (21).** Reconsider when unattended review is needed.
  Retain #2599's hosted runner, provider, fork, token and publisher threat
  analysis and denial tests before #2580's exact-revision read-only job.
  Verify the released pin, trusted trigger, isolated analysis, redaction,
  disclosure, retention, usage limits, no secrets or code execution, separate
  comment-only publication and safe shutdown. No automatic posting through a
  shared login. Resolve publisher authority explicitly. The local path still
  requires the same untrusted-input, revision and isolation safeguards.
  No fixture satisfies these hosted tests, #2581 or controller gates.

### 4.4 Base 1.15 — Stage 4, repository adoption

After the pilot, assess whether combining 1.14 and 1.15 could preserve
all verification, compatibility, adoption and rollback gates. Keep both
releases separate unless a new decision approves consolidation.

After 1.14 ships, adopt the accepted profile one repository at a time. The Base repository is first (#2684); it must follow the released checker gate. Then update `basefoundry/.github` templates (#2685) and the nine other repositories through their own issue/PR trains. Apply the ecosystem defaults to Base ecosystem repositories and consumer defaults to `banyanlabs`. Update repo-specific Projects only after inventory and before/after evidence, migrating Priority, Effort, Risk tier and dates to issue fields under the per-repository source setting (DESIGN §10.2). Migrate issue templates and PR templates from their actual source; seven repos inherit organization issue forms, and homebrew-base also inherits the organization PR template. After Stage 4, a later release removes the Project-field code path once all eleven repositories use issue fields; the preceding release carries its deprecation note (DESIGN §10.2).

Existing open-title migration still renames every open issue and PR after its form/adoption prerequisites (DESIGN §4.1); its scheduling is lower priority through §1.1 R7, not Stage 4 exit evidence or a gate. #2689/#2690 and local cleanup trains retain their safety prerequisites. Each repository keeps its own release/milestone system; Base pins compatible ecosystem releases in its BOM. Use essential repository-local adoption/profile/configure/upgrade issues as the local samples, in that repository's own milestone; do not import unrelated product work or assign Base milestones to another repository.

Exit evidence: all eleven repositories have an accurate profile record, Project and milestone counts where applicable, governance settings, prospective title/template rule inventory and workflow checks; completion of historical title/label cleanup is not required. A repository with no local Project or disabled Issues is recorded as an exception, not reported as incomplete adoption.

### 4.5 After Base 1.15 — AI context replacement

The heading is retained for existing links; generated replacement proposals
#2686/#2687 are closed Not planned. The [22 December M1–M6 decision](https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108)
chooses separate later retirement and cleanup instead. #2875 owns caller inventory,
compatibility/deprecation, migration guidance and the safe removal release.
v1.16.0 is a target subject to stability obligations, not an unconditional date.
#2688 and repository-local cleanup wait for released/verified command retirement
plus decision/prompt/consumer migrations and existing PR-contract prerequisites.
Do not delete files on a deprecation notice, an unreleased merge or a closed
abandoned generator issue. These later contracts receive their own review/Ready
and maintainer authorization; no retirement or cleanup is implemented in #2860.

In v1.11, #2860 freezes Base duplicate summaries, keeps live canonical navigation,
DECISIONS and operational prompts, and preserves the current `export-context`
Markdown/ZIP/print/list/output behavior. No routine context refresh, separate
impact/checkbox/no-impact duty or duplicate release-version synchronization
remains. Direct context changes keep the manifest path rule. Historical links
stay untouched; specific validation blockers require the smallest evidenced
exception. #2675 S1 finishes before #2860 lands, and #2860 lands before #2834
starts reorganization. This order changes no native dependencies and does not
make later retirement/cleanup a v1.11 gate. #2627's seeding remains Not planned.

### 4.6 Rollback and stop conditions

- **Stage 1:** Stop dispatch, preserve the current pins and round ledger, and return to manual independent review if safe under §4.1. Roll back new settings and preserve history. Never restore the review pause or pilot-only eligibility. Restore migrated Project field options/item values from the captured before-state, not inferred from the new schema. The current issue rule and every-PR loop continue.
- **Stage 2:** Disable warn-only checks and any reconciliation path, retain the round ledger and sample results, and return to the manual Status process. `.github/workflows/project-intake.yml` and the five enabled built-in Project workflows keep running; Pull request linked to issue stays off. Stage 2 warnings must not mutate Project state, so no issue-value rollback should be necessary.
- **Stage 3:** Revert hosted checks to the last known-good pin; if there is none, disable the hosted checks. Return to reviewed Stage 2 behavior. If separately enabled, stop affected reviewer jobs, revoke affected credentials and pause on identity loss pending approved recovery. Retain findings, pin identity, and rollback evidence.
- **Stage 4:** Revert the affected repository's adoption PR and restore its Project fields from the captured repository-specific snapshot. Never overwrite or normalize local configuration to match Base defaults during rollback.

Stop a stage when its security, correctness or acceptance evidence fails. The maintainer records the failure and decides whether to repair within the stage's issue/PR, roll back, or defer the affected package; a failed gate does not silently advance the release.

## 5. Work-package crosswalk

The package number is an identifier, not execution order. Dependencies and the stage runbooks determine order. Existing issue numbers are reused only when their live scope matches. A package may use separate issue/PR trains for separate repositories.

| # | Package | Primary issue(s) / current crosswalk | Target |
|---:|---|---|---|
| 1 | Document kinds, owners, impact taxonomy, ADR contract | #2666; ADR template/index and decision migration; standards stay in `STANDARDS.md` | 1.12 |
| 2 | Single work-item form and manual Ready contract | #2667; readiness contract also feeds #2571 | 1.12 |
| 3 | Repository governance config and manifest validation | #2668 plus #1613's governance-key validation; full schema/editor work is #2783 in v1.16.0 | 1.13 |
| 4 | Attended issue-loop pilot | #2576 with tested manual fallback and separately authorized #2929 follow-up. The event JSON Schema, documentation and contract-tested fixtures are #2784 in v1.16.0 | 1.13 |
| 5 | PR template and release-note contract | #2669 contract and #2670 assembly; update both PR template and `github.pr.required_sections` | 1.12 / 1.16 |
| 6 | Attended PR review | #2573 with the same §4.1 handoff, fallback and #2680 rules | 1.13 |
| 7 | Readiness, PR-body, slice Status and round-ledger checks | #2571, #2572, #2673 | 1.13 |
| 8 | Issue-field migration and Status order | #2704 completed Base cutover in v1.11 through #2710; retain its evidence/rollback. #2672 separately owns remaining Status order/meaning after #2671. Other repositories migrate under Stage 4; no rerun of Base field cutover. | Base cutover delivered / remaining Status 1.13 / adoption 1.15 |
| 9 | Conversation-resolution setting and human merge boundary | #2674 preflight, #2973 live verification before #2573. Required approvals remain zero | 1.12 / 1.13 |
| 10 | Evidence-backed document inventory | #2675; reuse the 2026 audits and verify live org facts | 1.11 |
| 11 | Documentation path map and per-kind drift checks | #2676–#2679; distinct from the Project Area options in package 22; shared runner; CI waits for #2683 | 1.14 |
| 12 | First-party and consumer repository adoption | #2684, #2685 and nine repo-local adoption issues | 1.15 |
| 13 | Later export-command retirement | #2686/#2687 closed Not planned; #2875 owns compatibility-reviewed retirement; keep current bundle working | 1.16.0 target subject to stability |
| 14 | Remove tracked context after command retirement | #2688, base-cli#509, base-demo#374; first migrate needed decisions/prompts/consumers | After released/verified #2875 retirement |
| 15 | Consumer governance defaults and upgrades | #2584 retains consumer defaults; original trusted `agent:` policy is #2786 (Future). After 1.15, offer light/standard/full presets plus independent switches, document interactions, reject incoherent combinations clearly, and keep Stage 1–3 modules separable | Deferred pending evidence |
| 16 | Versioned reviewer rules, prompts and method summary link | #2680, #2681; canonical navigation plus optional dated Base snapshots under #2860; link DESIGN §0 | #2680 in 1.12 / #2681 in 1.13 |
| 17 | Pre-pilot baseline | #2583 for the manual baseline; #2781 separately owns ongoing metrics/token reporting and waits on #2581/#2602/#2577 | 1.12 |
| 18 | Plain-language titles for open issues/PRs | Prospective rule stays; #2689/#2690 and local tracked migrations retain adoption prerequisites. Historical cleanup is lower priority, not an exit gate; this amendment moves no milestone. | Scheduling in separate scope pass |
| 19 | Warn-only checks and auditable override | #2682; requires #2571 and #2572 | 1.13 |
| 20 | Pin released checker and promote rules by evidence | #2683; only after #2682 is released | 1.14 |
| 21 | Hosted read-only reviewer | #2599 before #2580 under §4.3. Keep #2785 authoring security and #2782 controller work separate. | Conditional |
| 22 | Redefine Base areas | #2832; existing shared vocabulary remains source until approved remap | 1.11 |
| 23 | Reorganize Base documents | #2834 after #2675/#2832 and accepted #2803; core/new S3 homes are link-only. README last; separate base-demo train; identify ADR candidates for #2666 without migrating them | 1.11 |
| 24 | Renumber Base milestones | Completed through #2697 (Step 2) | 1.11 |
| 25 | Public community-support and Triage guidance | #2671: accepted S1 settles the #2672 support-language/handoff dependency; S2 delivers one Base documentation PR. Both slices need maintainer acceptance before package closure/Step 10. #2704's field cutover is complete, not rerun (DESIGN §§10.2, 18.2). | 1.11 |
| 26 | Dedicated reviewer App | Separate publishing identity decision under §4.3, independent of package 21 | Conditional |
| 27 | One-time Base issue metadata, encoded labels and closed titles | #2745 safety, S1 evidence/docs and separately authorized S2/S3/D7 trains remain; cleanup no longer gates 1.11 or Stage 4. No milestone move here. | Lower-priority scheduling in separate scope pass |

The dependency/release sequence is especially important:

- #2682 (warn-only checker) ships in 1.13; #2683 pins the released artifact in 1.14.
- #2684 (Base profile adoption) starts after 1.14 ships and is the first 1.15 adoption; the remaining repositories adopt in 1.15.
- Remove #2666 as a blocker of #2675: under DESIGN §§11.5 and 12.13, package 10 inventories documents and package 23 reorganizes them; neither depends on #2666, which owns the ADR template/index and durable-decision migration in 1.12. Remove #2573 as a blocker of #2674 and make #2674 a prerequisite of the #2573 attended PR pilot. Retain #2684 as a blocker of #2689; #2690 waits for #2685. Step 7 records and reviews these relationship changes before any link is edited.
- #2686/#2687 are superseded, closed generation proposals. #2875 owns later compatibility-reviewed export-command retirement; #2688 cleanup waits for released/verified retirement and needed asset migrations. This does not delay #2860 maintenance relief in 1.11.
- #2677–#2679 may be developed and run locally before pinning, but hosted CI use waits for #2683. They share the same area map and runner.
- The separate metrics-report issue retains #2583's original scope and depends on #2581/#2602.
- #2670 adds release-note assembly without changing the existing documented read-only `basectl release notes` command. Its entries come from reviewed PR text; it must define rate-limit/offline behavior and not invent changes. #2572 checks a PR’s release-note disposition; #2670 checks release completeness; #2679 checks decision-record links.
- #2669 updates both `.github/pull_request_template.md` and the CLI-generated body contract in `base_manifest.yaml` `github.pr.required_sections`. Follow DESIGN §8.2, including the one-PR exception when acceptance needs the merged change: multi-PR slices and that exception use `Part of #N`, and the CLI default must not inject `Fixes #N` for them.

## 6. GitHub metadata and repository boundaries

Use the native issue Type values Task, Bug and Feature. Do not invent Documentation, CI, Security, or Enhancement types. Type classifies work; category labels (`bug`, `enhancement`, `documentation`, `ci`, `security`) remain separate because current branch policy reads exactly one category label. Triage assigns the label; form submission is not assumed to assign a dynamic category. Private vulnerability reports stay in security advisories; follow-up work is a Bug or Task.

Issue fields hold organization-wide Priority, Effort, Risk tier, Start date and Target date; Project fields hold Status, Area and Initiative. Issue fields are Public and pinned to every Issue Type, and are never copied to PRs. Do not create PR Project items or use PRs as Project mirrors (DESIGN §8.7). The repository's `.github/base-project.yml` source setting controls which Priority/Effort home `basectl` and Project Intake use during migration and rollback (DESIGN §§8.7, 10.1–10.2). Labels serve cross-cutting routing; milestones plan repository-local releases; native relationships express parent/child, blocking, and linked PR/slice delivery. Type and fields on an issue are not substitutes for those relationships.

For remaining repository-local Stage-4 migrations, map Priority P0→Urgent, P1→High, P2→Medium and P3→Low; Base #2704 is completed. Map Size T/S/M/L to Effort Tiny/Small/Medium/Large, preserving meaning and recording counts before and after. Export the before-state, backfill open and closed issues, read values back and compare counts; test on `basefoundry/app-scratch` first. Stage 4 repositories keep renamed, hidden legacy Project Priority and Size fields for one release as rollback, then delete through the export-first procedure. Base Project #10 instead deletes its Legacy fields after a final export, before the first release that ships its cutover (v1.11.0); rollback after deletion follows DESIGN §10.2 and Appendix E decision 33. Delete unused Project Target date fields during the migration. Use the per-repository field-source setting and require Risk tier whenever it is set. Do not add per-area minimum Risk tier floors until the field is live and pilot evidence shows they are useful (DESIGN §7.1; Appendix F B6). (DESIGN §§7.1–7.2, 10.2–10.3.) #2672 reorders Status to Backlog, Triage, Ready, In Progress, In Review, Done and updates descriptions and internal docs together (DESIGN §5.1). Public support/activity guidance follows the [accepted #2671 S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959) and [Ramesh acceptance](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448); Base contributors use the same canonical lifecycle. The remaining Status options/order/meaning migration stays with #2672.

The approved future machine-readable governance settings target the existing `base_manifest.yaml` under #2668; the old illustrative `governance:` keys remain unimplemented proposal detail. There are separate issue/PR loop limits, each initially three; extensions follow DESIGN §6.2 step 6. Issue #2668 must add repository-scoped `basectl config` behavior without changing machine-local config behavior; exact command syntax and numeric bounds are resolved in #2668. Existing GitHub PR requirements remain under `github.pr`. The `.github/base-review-policy.yml` reader remains during a documented compatibility period and is removed only after replacement config and docs ship.

Labels are flat routing tags and do not encode fields or sub-fields through namespace prefixes or separators such as `type:`, `area:`, or `kind/`; plain-language names such as `needs decision`, `needs design`, and `good first issue` remain valid. Retire legacy labels by removing them from active assignment and open issues while preserving their associations on closed issues; do not delete a GitHub label that still records closed-issue history, except the explicit one-time #2745 exception in the [Base profile](BASE-PROFILE.md#historical-metadata-exceptions) (Appendix E decision 34): its named Base labels and D7 repository-local sets may be removed from closed issues and their definitions deleted only after export and zero-use/PR-impact readback. All other retirements preserve closed history. Reconcile the existing `type:feat`, `type:fix`, `type:chore`, `type:docs`, `area: docs`, `area: runtime`, `area: release`, and `area: community` labels through the reviewed migration. Dependabot's generated `python:uv` label in `base-cli` is overridden with the existing `dependencies` label in its migration ([Base profile](BASE-PROFILE.md#historical-metadata-exceptions); Appendix E decision 21).

**Risk and Start date conventions (#2745 RD3/RD4, R3-D1).** Wherever field_source is set, only a Ready-contract Risk is a review-intensity assessment, including a reapproved in-flight issue and one later closed as Not planned/Duplicate. The four classes in DESIGN §7.1 identify other record-only values; readiness, reports, metrics and pilot/area-floor analysis do not use them. The maintainer supplies missing Risk at or after close under the unchanged rubric, with tier/rubric/evidence in a comment. The field write itself changes no other metadata or Project membership: no-defaults/direct-field writes and a batch dry run are required. Start date stays optional and issue start precedes PR work; #2745's one-time UTC authored-commit/referencing-PR/creation or close-date backfill is in the [Base profile](BASE-PROFILE.md#metadata-and-current-sources). Start-date metrics exclude Not planned/Duplicate conventions; later closures get no Start date backfill. These are manual conventions, not new automation.

Base-supported projects do not need a new `governance/` folder and do not inherit live settings. Explicit configure/upgrade writes a reviewed PR. `banyanlabs` uses the consumer profile. The homebrew-base adoption train supplies a minimal manifest if its live inventory still finds none. `basefoundry/.github` is an organization-template repository with Issues disabled; treat its defaults as part of the eleven-repository rollout without inventing a local Project.

## 7. Issue and PR review procedure

For both loops below, retain the default independent procedure unless §4.1
activation is verified. After activation substitute the DESIGN §6.5 self-review
record only on the eligible route. Keep the same validation, freshness,
finding disposition and human decision gates. Use these cases at both
checkpoints and compare the results with each consuming surface.

| Input after activation | Expected action and resumption |
| --- | --- |
| Low typo or reversible, bounded Medium with passing deterministic checks | Codex documents scope, reversal and results. Verify eligibility at each checkpoint. Only §14.7 determines whether either action can be delegated. |
| Unbounded Medium or High policy documentation | Request independent Claude issue and PR review. Wait for current verdicts and Ramesh. |
| Mixed authors or unavailable reviewer | Stop. Ramesh resolves eligibility or availability. Resume only with a qualified independent reviewer. |
| Low issue whose diff touches credentials | Stop and escalate both gates. Require independent review and mandatory maintainer checks before proceeding. |
| Changed intent | Return through DESIGN §5.4. Resume after renewed review, Ready and direction. |
| Stale fingerprint or changed head | Stop and revalidate the affected review under §§6.3 and 8.5. Require current evidence before anyone proceeds. |
| Maintainer-designated urgent patch | Failing test first and both independent loops before merge under DESIGN §14.7. Preserve the separate stabilization decision. |
| Unrelated base movement | Retain valid unchanged review under §8.5. Whoever merges checks fresh integration, actual merge result and checks first. |

### Reviewer selection exercises

Run these checks both before activation and when §6.5 routes work to
independent review. Mixed authorship requires escalation even after activation.
Record the §6.1 identity, role history, outstanding findings and next action.

| Case | Expected result |
| --- | --- |
| Claude Code drafted #2832. Codex [reviewed round four](https://github.com/basefoundry/base/issues/2832#issuecomment-7780985210), then another Codex session [applied decisions](https://github.com/basefoundry/base/issues/2832#issuecomment-7816930324). | The first review alone did not make Codex an author. After substantive edits both tools are excluded for this issue. Preserve the ledger and escalate. This walkthrough leaves the historical verdict intact. |
| A PR reviewer suggests a fix and the author commits it. | Verify at the new head. The reviewer remains eligible. A reviewer who commits even a spelling fix instead must hand off review. A substantive fix excludes the tool permanently. |
| A new owner removes some or all of an earlier author’s work. | Retain that material author’s exclusion through every rewrite. A fresh session of that tool fails. Missing attribution on a shared account stops selection. |
| Ramesh selects an option, then an agent implements it. | Direction alone permits otherwise independent human review. Writing acceptance criteria directly disqualifies Ramesh on the issue. Check the PR separately. |
| No configured tool qualifies. | Test a qualified third tool, an uninvolved human and deferral separately. Only an eligible replacement can resume review. Carry every finding forward. |

After the pilots, revisit the provisional escalation rule with reviewer
availability, time spent waiting and deferrals. It stays in force until
explicitly amended. #2680 carries the examples into reviewer instructions.

### 7.1 Issue loop

Apply §1.1's issue rule: new and Backlog/Triage-to-Ready issues use this full loop; the existing Ready-or-later set preserves its maintainer decision unless the contract changes materially under DESIGN §5.4 or Ramesh returns it to Triage. Metadata/dependency moves or freshness expiry alone do not re-review that set. No missing-verdict inventory or invented verdict is required.

1. Intake may use the work-item form, `basectl gh issue create`, GitHub API, or an allowed blank issue. The current native Issue Type and one category label are verified at Triage.
2. The author writes the issue contract and delivery slices in the issue body. Before Ready, every impact category has a destination/reason, expected behavior is distinct from scope, dependencies use real issue numbers, bug reports include reproduction details, and open questions are real rather than a blanket `none`.
3. A separate reviewer under DESIGN §6.1 (fresh AI session and a different tool where configured) checks product and design contracts, scope, impacts, acceptance-to-validation mapping, slices, and risks. The issue limit is three rounds including initial review. The maintainer may extend it only under DESIGN §6.2 step 6; every finding receives an author response and reviewer verification/resolution, and disputes or findings still open at the final limit go to the maintainer.
4. A Ready verdict records the current contract fingerprint and uses the line `Verdict: Ready at <fingerprint>`; a negative issue-loop verdict uses `Verdict: Changes needed at <fingerprint>`. The verdict body carries the remaining details in DESIGN §6.3. A changed Type or material amendment makes it stale. Check §5.4 continuity before relying on an unchanged approval across a correction. Whoever sets Ready under DESIGN §14.7 confirms the verdict first.

### 7.2 PR loop

By default every PR uses this independent current-head loop. Historical application: for amended #2787 (merged 9 December 2026), IR1-D4 started a new loop at round 1 with default limit three and extensions only under DESIGN §6.2 step 6. Earlier PR rounds 1 and 2 are historical for the previous contract.

1. The PR links one issue and names one planned slice. Follow DESIGN §8.2: a single-PR train uses `Fixes #N` when its required evidence is available before merge; the one-PR exception requiring the merged change, multi-PR slices and every delegated merge (DESIGN §14.7) use `Part of #N`. Draft PRs keep the issue In Progress only while implementation remains authorized.
2. A separate reviewer reads the issue, slice, current PR diff, tests, documentation, and versioned rules under DESIGN §6.1. Record issue number, versioned fingerprint, slice, full head SHA, §13.3 provenance, rules version, findings and round.
3. Authors and reviewers follow DESIGN §8.5 for finding responses, verification, thread resolution and disputes. Changed code starts the next review round subject to §8.5 restart rules.
4. Review validity differs from merge readiness: unrelated target-branch changes alone do not invalidate unchanged approved content, but current integration, actual merge result, applicable checks and their freshness remain required. An unchanged approved head alone is insufficient merge evidence; do not manufacture change records when no applicable change occurred. A base-only update skips a round only under the exact verified `git range-diff` and merge-diff criteria in the accepted design; any uncertainty, conflict-resolution addition or changed non-merge commit requires a full review.
5. When no actionable finding remains, the reviewer returns through the §1.1 R2 publisher `Verdict: Approved at <full-head-SHA>`. Optional App behavior and the formal review gate follow DESIGN §14.6 and Appendix E decision 21. Required approving reviews stay zero under DESIGN §8.6.
6. Whoever merges under DESIGN §14.7 checks the verdict SHA, current integration/merge result, check freshness, findings/resolutions, impact evidence, and release-note disposition before merging. At the configured PR-loop limit, the maintainer may grant an extension only under DESIGN §6.2 step 6; findings still open at the final limit go to the maintainer, and nothing approves by timeout.

### Rules relaxed for the rollout

Ramesh relaxed these rules on purpose on 28 December 2026 so that the rollout can
finish quickly ([ADR-0003](../decisions/0003-human-approval-gates.md)). This is
the only list of them. Add a row when a rule is relaxed, and keep the row until
the full rule is back.

| # | Relaxed rule | Full rule it stands in for | Reason | When to tighten it |
| --- | --- | --- | --- | --- |
| 1 | While the matching `ready` gate is `false`, an agent may set Ready on High-risk issues in a named batch. | High-risk issues wait for Ramesh to set Ready. | He already decided when he named the issue, and an independent reviewer checks it. | At the #2989 review. High risk returns to Ramesh unless he records another decision. |
| 2 | While the matching `pr_merge` gate is `false`, an agent may merge High-risk PRs in a named batch. | Ramesh merges every High-risk PR. | Waiting for a second confirmation holds up finished work. | At the #2989 review, on the same terms as row 1. |
| 3 | The same delegation applies to work that is not High risk. | Ramesh sets Ready and merges all other work. | Routine work needs no repeated confirmation. | At the #2989 review. This may stay if the records show no harm. |
| 4 | Explicit direction covers only the named governance action and excludes mixed reserved work. | Ramesh approves each governance PR at its exact revision. | The rollout is mostly governance work that he has directed issue by issue. | At the #2989 review. |
| 5 | For a delegated merge, the agent checks that each thread was confirmed before it was resolved, and Ramesh audits the threads afterwards. | Ramesh audits every thread before the merge. | He is not present at a delegated merge. His [audit decision](https://github.com/basefoundry/base/issues/2988#issuecomment-8141164449) sets the terms. | At the #2989 review. |
| 6 | Under the [v1.12.0 decision](https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728), agents may set Ready and merge for the issues it names, on its own conditions and whatever the gates say. | The gates in DESIGN §14.7 and the full procedure around them. | v1.12.0 needs to ship before the gates are ready. | It ends when v1.12.0 is published or at 23:59 IST on 29 December 2026, whichever comes first. |
| 7 | Accept the receiving agent’s attestation of direct voice or text direction for named actions. | Independently establish human origin. | Hands-free batches retain separate authority checks but risk mistaken attribution. | Reassess at #2989 or sooner on evidence of misuse. |

None of these waives mandatory independent review, a required check or the list of things
that always need Ramesh. He reviews this list once the rollout is complete and a
few stabilization releases have shipped, or sooner if other regular contributors
join. [#2989](https://github.com/basefoundry/base/issues/2989) tracks that review.
Other projects do not get the gates before it.

### Issue edit and resumption cases

Use [DESIGN §5.4](DESIGN.md#54-returning-to-triage) and
[§8.5](DESIGN.md#85-review-comments-responses-and-approval-freshness)
before and after activation. For the same Backlog body, a suggestion stays
discussion. An agent’s proposed criterion needs human acceptance. An
explicit maintainer decision at odds with the text must be linked and
incorporated in Triage. The reviewer compares all three comments with
the body and blocks Ready on an omission. None alone consumes a round.

| Event | State and authority | Evidence, next review and merge |
| --- | --- | --- |
| Backlog edit requested before first review | Agents comment. The authorized author incorporates agreed text in Triage. No PR yet. | Link accepted decisions. Begin issue round one under the current route. No merge. |
| Authorized typo after Ready | Preserve Status and draft state. | Link the exact diff, both fingerprints and authorization. Notify reviewers. Keep rounds and valid approvals. Normal gates apply. |
| Evidence-only clarification in a comment | Keep state while intent holds. | Record impact. Continue the existing loop. Evidence that changes acceptance triggers the material path. |
| Unauthorized edit, changed starting revision or mismatched diff | Pause affected work and block pending merges even if the PR looks reviewable. | Ramesh reconciles the actual diff. No automatic round or resume. Apply the resulting classification. |
| Reviewer disputes a correction | Pause affected work and block pending merges. | Record objection, evidence, decision and rationale. Resume continuity only with acknowledgment. Unresolved means material. |
| Material amendment at the same head, including an approved PR | Triage overrides old Status. Draft every open PR. | Require fresh independent issue review, Ready and direction. Recheck each slice and obtain fresh PR review at the next round for unchanged work. No merge on the old verdict. |
| New implementation head only | Keep authorization. Apply the every-slice Status rule. | Review the current head against the same issue and slice at the next round. Hold merge pending approval. Unrelated base movement follows §8.5. |
| Both revisions change, including a substantial rewrite | Follow the material path first. | Record both revisions and current head. Next PR round unless Ramesh explicitly authorizes an eligible restart. Retain open threads and both ledgers. |
| One slice merged, another unchanged, another affected | Leave the merged slice intact. Draft both open PRs on material change. | Document corrective work and each slice assessment. Re-review both open PRs, explaining unchanged work. No merge until current approvals and checks. |

**Worked case.** In [#2675](https://github.com/basefoundry/base/issues/2675#issuecomment-7901282236)
and [#2859](https://github.com/basefoundry/base/pull/2859#issuecomment-7901286156),
R1-F10 prompted clarification of AC7. Ramesh superseded the instruction to
edit immediately. The next reviewer was asked to check the unchanged wording
against template #7’s creation role and available origin evidence, recording
unknowns without assuming inheritance. That request granted no approval.

Suppose instead that the same evidence would now pass only by relaxing AC7.
Keep F10 open. Obtain the exact amendment decision and take the material
path above. Repeated status checks must leave the issue in Triage until
Ramesh restores Ready. After explicit direction and assessment, the author
records In Progress. For unchanged S1 work continue at PR round two, checking
the new fingerprint and head. Require a reviewer response on F10 before
resolution. At an exhausted limit stop under §6.2 step 6. A substantial
rewrite may restart only on recorded authorization. Record In Review when
all slices are reviewable. Ramesh checks current verdicts, threads and
integration before merge.

For a separate case, assume a reviewer already approved a single-slice PR.
A material change at that same head still cancels coverage. Draft the PR,
pause for issue reapproval and record the new requirements and head when
resuming. The previous verdict remains historical. A fresh independent PR
verdict must identify the new issue fingerprint before merge.

Use these cases for [fingerprints](https://github.com/basefoundry/base/issues/2842),
[reviewer rules](https://github.com/basefoundry/base/issues/2680),
issue and PR validation (#2571, #2572), status reconciliation (#2673) and
read-only review (#2580). These exercises grant no automation authority.

### 7.3 Pilot evidence

Package 17 records baseline sample boundaries, missing data and limitations, including the historical estimate that about 60% of Codex PRs had a real review finding. That estimate is a maintainer-origin baseline input, not a verified population measure; record its source/sample limits and mark unreconstructable counts unavailable. Historical 5–9 December bypasses are baseline data only, never successful-loop stage exit evidence; unavailable history is marked unavailable, not backfilled as a prerequisite. During Stage 1, record token use per review round, then roll it up per issue and PR; mark it unavailable when the CLI does not report usage. Use this evidence in Stage 2 to set a warning threshold (for example, above twice the median for comparable work); the threshold warns but never gates or cuts off a loop. During each stage pilot, also record attempted issues/PRs, rounds, stale verdicts, disputes/escalations, slice replacements, changed impact dispositions, bypasses, time to review and bug-test exceptions. Record friction weekly. Compare results cautiously; small samples do not prove causation. Governance pilots measure the process and do not substitute for the distinct `bankbuddy`/`blend` agent-controller pilots or independent-adopter evidence from #2555.

### 7.4 Claude's pre-Triage findings on #2666–#2690

These comments are contract findings to resolve during Step 7. They are not PR-review rounds, and posting them does not move an issue to Ready. Use exact issue numbers and current repository behavior; do not change these contracts in Step 1.

| Issue(s) | Required correction or evidence before Ready |
|---|---|
| #2666 | Remove the ten D23 nits already fixed in PR #2664 (merged as `bc892de8`); add the remaining package-1 follow-ups (standards stay in `STANDARDS.md`, appendices preserve rows rather than all prose verbatim, correct version/status references, rename the package-table `Order` column to `#`, and move provenance follow-up to #2680). Package 1 owns ADR template/index and migration of candidates identified by package 23. |
| #2667 | Keep one planned-work form distinct from support and security-advisory intake. Include blank/API/CLI intake in the readiness boundary; resolve the current-Type/category-label responsibility in Triage. Apply DESIGN §4.2's same-section contract for every Type and its `Assisted-by` disclosure (§13.3; Appendix E, decisions 25 and 28). Update or explicitly replace the old-section `basectl gh issue readiness` contract through #2571, add the template test, and link the organization-default work in #2685. |
| #2668 | Validate governance keys through the existing runtime schema and name the actual command implementation path. Preserve machine-local `basectl config`; specify repository scope, bounds, CLI syntax, reviewer-mode defaults, and the compatibility period for `.github/base-review-policy.yml`. Include #1613's current governance-key validation prerequisite in package 3, while keeping its broader full JSON Schema scope separate. |
| #2669 | Update both `.github/pull_request_template.md` and the CLI-generated PR body contract in `base_manifest.yaml` (`github.pr.required_sections`). Apply DESIGN §8.4's Risk, rollback and reviewer notes section, release-note marker and `Assisted-by` line (§13.3; Appendix E, decisions 25–27). Make `Fixes #N` versus `Part of #N` follow DESIGN §8.2, including the one-PR exception when acceptance needs the merged change. Do not ask the author to fill reviewer provenance. Record that body enforcement arrives through #2572, and link org/repository adoption. |
| #2670 | Preserve the existing read-only `basectl release notes` contract; implement an additive assembly mode. Require each release-note entry to say `Breaking / action required: yes` or `no`, and state the user action for `yes` (DESIGN §§8.4, 12.10; Appendix E, decision 26). Define merged-PR data source, offline/rate-limit behavior, release grouping, and the release-prep editor boundary. Separate PR-entry validation (#2572), release completeness (#2670), and ADR-link checking (#2679). |
| #2671 | O10's comparison and exact title/handoff direction are recorded in the [accepted S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959) and [maintainer acceptance](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448). S2 aligns Base public/support/starter/claim guidance, links, bounded records and tests in one PR, retaining paths/anchors and unchanged fork gates. Only #2672's remaining Status work depends on S1; #2704's field cutover is complete (DESIGN §18.2). |
| #2672 | Change Status order and meaning only. Verify that Project option changes preserve existing Status values on the template Project before migrating Base, and include homebrew-base's issues as Base Project items. Complete after #2671's public support/Triage decision. #2704 already completed the separate field migration; do not change Priority or Size here (DESIGN §§5.1, 10.2, 18.2). |
| #2673 | Name existing `basectl gh` Status writers and implement the writer ownership decided by the reconciler design (O15, DESIGN §5.2); do not let a controller and reconciler compete. Dry-run first and gate hosted writes on the released checker (#2683); use explicit dependency issue numbers. |
| #2674 | Name the actual branch-protection and branch-ruleset mechanisms and use #2569's investigation. The setting proves conversation resolution, not reviewer identity; audit author resolutions against attributed reviewer confirmations even if a future App identifies the publisher (DESIGN §§8.5, 13.3, 14.3). Enable the setting before the PR pilot, with required approvals still zero. |
| #2675 | Start from the existing documentation audits. Correct the inventory: eleven repositories including `.github`; no local Project for homebrew-base; `.github` Issues disabled; seven repositories inherit organization issue forms and homebrew-base also inherits the PR template. Inventory decision-record candidates for #2666; the inventory does not depend on, or perform, the ADR migration. |
| #2676 | Use the existing area vocabulary and state where the path map lives; the destination remains an issue-level decision. |
| #2677–#2679 | Share one path-map/check framework. Local and dry-run checks may precede the pin, but hosted CI waits for #2683. #2678 reuses existing link and doc-contract tests and names per-kind checks. #2679 does not duplicate #2572's PR release-note check or #2670's release completeness check. |
| #2680 | Store rules under `governance/rules/` and prompts under `governance/prompts/`; record both author and reviewer tool/model/session; wait or escalate if a required reviewer is unavailable. While the author agent acts through the maintainer's account, overrides are enforced by maintainer audit. Controller-authored PRs follow the same review rules. |
| #2681 | Point current work to canonical sources and optional dated Base snapshots under #2860, preserving live navigation/decisions/prompts until cleanup. Link DESIGN §0's method summary; do not create `METHOD.md`. |
| #2682 | Add #2571 and #2572 dependencies. Treat overrides as audit-only while the author agent acts through the maintainer's account. Ship warn-only checker behavior before the pin issue can close. |
| #2683 | Depend on released #2682; record an immutable tag and full commit SHA, release-BOM provenance, and how CI obtains the artifact. |
| #2684 | Depend on #2571/#2572 and a released #2683. Correct adoption links to #2672, enumerate applicable packages (3–9, 16–17, 19–20), and link the nine local adoption issues. Remove homebrew-base's contradictory consumer-profile/no-`governance/` wording and migrate its Project items only in Base. |
| #2685 | Treat this as the source of organization-default issue/PR templates for seven repositories. Slice the template update separately so those repositories can adopt the templates before later enforcement; address category-label assignment consistently with #2667. |
| #2686–#2687 / #2875 | Generation proposals are closed Not planned. #2875 owns separate retirement/compatibility review; preserve working bundling until its approved boundary. No generator, provider integration or premature removal in #2860. |
| #2688 | Wait for #2875 released/verified retirement, needed asset migrations and existing PR-contract prerequisites. Recheck #2860's shipped relief; remove only residual context requirements and actual references. Identify jobs/schedules by evidence; preserve unrelated checks. |
| #2689–#2690 | Rename only open records and note that squash-merge subjects will lose category prefixes; no current CI parses title prefixes. Prospective titles remain plain. The open-title migration retains #2684/#2685 adoption/template prerequisites and is a no-op where no matching open records exist. It is lower priority, not a mandatory 1.15 gate or exit evidence; schedule it through §1.1 R7 without changing milestones in this amendment. |

Before Ready, replace repeated generic Impact/Scope text in each issue with its own destinations and no-impact evidence, and replace placeholders such as “the P1 issue” with real issue numbers. A completed pre-Triage review permits normal Triage; it does not by itself approve an issue as Ready.

## 8. Document ownership, release notes and stage-end control

Package 10 maps the PRD, area designs, canonical command reference, user guides, README/FAQ, operational/security docs, tests, examples, templates, ADRs, release notes and generated/derived artifacts to an owner and source. The README is revised last. Existing audit findings are inputs, including `docs/documentation-alignment-audit-2026-11.md`, #2628, #2650 and #2651.

A process change updates every document that currently describes that process in the same PR. A changed implementation updates its source contract and every affected user/reference/operations/FAQ surface; evidence-based no-impact entries are allowed. Generated references remain derived from code/schema/help. Base duplicate `.ai-context/` summaries are frozen under #2860; current facts stay canonical. Live navigation, the earlier decision register and operational prompts remain maintained. Routine issues/PRs need no separate context disposition; direct context changes retain the path rule. Capture new durable decisions through the issue and ADR process in DESIGN §11.

Before each release from 1.11 through 1.15, review docs, templates, prompts and `AGENTS.md` for superseded rules. Record gaps as issues and resolve them before the release. Verify package-specific release notes against merged PR entries; a release-preparation edit may improve wording but cannot add unrecorded changes.


### Source and maintenance crosswalk

The form migration retains these exact useful source requirements; this table
does not claim those template/tool migrations are complete:

- .github/ISSUE_TEMPLATE/bug_report.yml: version/commit, environment, reproduction, expected/actual behavior and secret-redaction guidance move into Problem and evidence.
- .github/ISSUE_TEMPLATE/feature_request.yml: User problem, Desired outcome, alternatives and context map to Problem, Expected behavior, Scope and Plan.
- .github/ISSUE_TEMPLATE/implementation.yml: Goal, Background, Scope, Acceptance Criteria, Validation and Non-Goals map to the common contract.
- .github/ISSUE_TEMPLATE/documentation.yml: location, reader problem and suggestion map to Problem, Expected behavior and documentation impact.
- .github/ISSUE_TEMPLATE/support.yml and config.yml: remain separate support and private-security entry paths; support questions route to the organization Discussions forum and support is not internal Triage.
- Existing `bug:`, `feature:`, `docs:`, `[Implementation]:`, and `support:` title prefixes are removed by the separately planned title policy. A category label is not a native Issue Type.

| Current source | Disposition | Requirement / receiving owner |
| --- | --- | --- |
| .github/ISSUE_TEMPLATE/bug_report.yml | Revise | Fold version, environment, reproduction, expected/actual behavior and secret-redaction guidance into Problem/evidence. |
| .github/ISSUE_TEMPLATE/feature_request.yml | Revise | Fold user problem, desired outcome, alternatives and context into the one planned-work form. |
| .github/ISSUE_TEMPLATE/implementation.yml | Revise | Map Goal, Background, Scope, Acceptance Criteria, Validation and Non-Goals to the common form and readiness check. |
| .github/ISSUE_TEMPLATE/documentation.yml | Revise | Retain location, reader problem and proposed correction in Problem, impact and Plan. |
| .github/ISSUE_TEMPLATE/support.yml, template config.yml, private advisory route | Keep separate | Preserve public support and private vulnerability intake; neither is internal issue Triage. |
| .github/pull_request_template.md | Revise | Retain issue/slice, validation, tests, regression proof, docs, directly changed context-asset impact, demo impact and release-note evidence in the common sections. |
| STANDARDS.md | Keep | Remains the normative contributor standard; link it from issue/PR review rules. Do not create governance/standards/. |
| CONTRIBUTING.md, AGENTS.md, docs/github-workflow.md, docs/contributor-first-change.md | Revise links, preserve useful instructions | Point to one current workflow and canonical standards; do not duplicate mutable policy. The external contributor flow remains accessible and need not use maintainer-only commands. |
| docs/community-triage.md, docs/community-support.md | Maintain in place under accepted O10 | Community Support routes questions; Community Support and Contributions explains entry into Base's canonical lifecycle. Follow the [accepted #2671 S1 record](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448); preserve shared support conventions and other repositories' own contribution guidance. |
| README and current docs guides/reference | Revise during inventory | Preserve user orientation, tested quick start and existing command behavior; move content only through the inventory/reorganization train. |

Per-kind drift implementation remains **PROPOSED** under #2676–#2679:
The first drift-check design is per document kind: intent is reviewed against the PRD; README quick-start commands are tested; design/contracts are compared with changed code/tests; ADR status/index is validated; reference is checked against schemas/help; guide examples execute; FAQ links are checked; release-note completeness is compared with merged PRs; and context exports use allowlisted sources.

Findings cite evidence and become issues; checks never rewrite policy silently.
Until automation exists, the PR reviewer performs the same checks manually.

Manual maintenance continues per artifact until generation and comparison
exist. #2839 supplies a [local warning-only comparison](../testing.md#comparing-generated-workflows)
for Base's issue-branch-policy and project-intake workflow copies. The JSON
sidecar records provenance. The trusted `compare_workflows` function in
`tests/generated_artifacts.py` can supply evidence to the future #2676 shared
runner. #2678 reuses existing documentation tests without generating files.
Fixtures exercise the helper without enabling a hosted drift check. Hosted
rollout requires separate authorization after #2683, with trusted publication
separate from candidate data. Blocking requires per-rule evidence and approval
under [DESIGN §§14.2–14.4](DESIGN.md#142-warn-first-revert-later--decided).

## 9. Deferred scope and non-goals

- Keep package 26 and hosted package 21 conditional under §4.3. Defer the reverse tool pairing and live adapter pending separate scope and review.
- Superpowers skills stay deferred unless an attended pilot exposes a concrete spec-driven development or drift-prevention gap.
- Consumer governance defaults/upgrades stay deferred until first-party adoption provides evidence.
- Automated fixes stay deferred until their own authorization and security gates pass.
- MCP and retrieval, matrix/test-bed work, controller authoring, durable loop ledgers, crash recovery, and independent-adopter claims retain their original #2555 roadmap scope unless a reviewed crosswalk explicitly brings a bounded slice into this plan.
- No fixed date, feature freeze, automatic merge, auto-release, or agent authority to change Projects, workflow/ruleset policy, credentials, trust, installers or security controls is created by this plan.


### Retained deferred proposals and boundaries

The following Phase-2 proposals remain DEFERRED; generic constraints separately
adopted in DESIGN §15 remain binding. Consumer presets (light/standard/full plus
independent switches) follow first-party evidence after 1.15, document interactions,
reject incoherent combinations clearly and keep Stage 1–3 components separable.
They are not the original manifest `agent:` path/size/autonomy policy (#2786).
### Consumer purpose

After the first-party pilot, decide which defaults are stable enough to offer to Base-supported projects. The deferred consumer proposal does not require a consumer to create a `governance/` directory or adopt GitHub Project fields they do not use.



### Consumer configuration and inheritance

Base ships versioned default governance settings and templates. A supported project receives them only through an explicit `basectl repo configure` or upgrade operation that proposes a reviewable PR. The project may keep small repository settings in the `governance:` section of its existing `base_manifest.yaml`; an optional `governance/` directory holds richer customized rules when needed. There is no live remote inheritance, mandatory new directory, separate `base-governance.yml`, or `.base/` folder. `basectl config` shows effective values and their source; upgrades preview conflicts and do not overwrite project choices silently.



### Consumer ownership and upgrades

The implementation must distinguish Base defaults, project customizations, and GitHub-required generated/integration files. Any generated files need a generator, ownership marker and drift check before being described as managed. A hand edit to a managed file is surfaced and proposed as an overlay change; it is never silently overwritten. The upgrade is a PR showing the precise changes.



### Consumer project choices

A supported project may choose `fresh-session` or `different-tool` reviewer independence. The project uses the issue/PR loop and canonical impact list; details scale to its size. Area/risk catalogs, issue forms and branch policy remain optional until the pilot proves which pieces can be shared without imposing a Base-specific structure.


**Skills:** Do not add Superpowers or another skill framework as part of the initial governance rollout. First pilot the issue and PR specifications, review loops, documentation-impact tracking, decision records, and drift checks using repository-owned templates, rules, and deterministic tooling. Revisit skills only if evidence from the pilot shows a concrete gap in spec-driven development or documentation-drift prevention that the governance design does not cover. Any later skill proposal must receive its own issue and security review.

**Versioned docs:** Whether users of an older release see the docs for their version. Revisit when Base has more users.

Complete original §20 later-scope boundaries remain:
- **MCP server, retrieval and RAG:** separate product work outside governance releases 1.11–1.15. Keep #2585–#2591 and #2600 on their own release/milestone tracks. #2601 belongs to matrix/test-bed evidence and #2602 to the durable event ledger described below; generated context export does not replace retrieval or MCP.
- **Controller authoring, manifest agent policy, durable event ledger, replay and crash recovery:** preserve the original #2555 roadmap scope as separate work. Human issue/PR loops, the read-only reviewer, a review-round ledger, and baseline metrics do not implement those controllers or event stores. In particular, #2584's original `agent:` path/size/autonomy policy is not package 3's governance config or consumer defaults; keep it as a separate post-1.15 issue after a design names its scope and stage.
- **Base-supported consumer configurability:** after 1.15, offer a small set of light/standard/full presets plus independent switches; #2584's current consumer-defaults scope belongs here only if it remains distinct from the original manifest agent-policy work. Document interactions, reject incoherent combinations in plain language, and keep Stage 1–3 components separable. Do not implement these consumer presets in this rollout.
- **Other trackers:** adapters only on demand (§15.4).
- **Untrusted external contributions:** no secrets or auto-fix agents in fork workflows.

**Unadopted implementation detail:** the complete source-authority/escalation
protocols (#2666/#2680), illustrative schema/layout (#2668), sole-writer proposal
(#2673), broker/publisher/provider proposals (#2580/#2581/#2785) and fork
request/isolation integration (#2840) are preserved in their existing issue records.
Retaining them does not select an implementation or activate a workflow.

## 10. Decisions that remain open for their own reviewed issues

The plan deliberately does not invent decisions that belong in the package contract or design amendment. Before an affected issue reaches Ready, its owner and reviewer resolve:

- exact loop-limit bounds and `basectl config` syntax;
- the path for the shared area-map artifact;
- exact export provider CLIs, non-interactive flags, consent and data disclosure;
- how the single work-item form and Triage set category labels while blank/API intake remains possible;
- the proposed `needs decision` Project-view method in DESIGN §10.3, including scratch-Project verification before a change to Base Project #10;
- the original #2555 controller and agent-loop scope, with open questions recorded in DESIGN §21 O14 (Status ownership, one or several ledgers, controller levels, authoring authority, and MCP/retrieval timing);
- any issue-specific fields, dependency corrections, release note behavior and local milestone assignments identified in Claude's comments.

O10's public term and handoff are settled by the [#2671 S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959), [independent verification](https://github.com/basefoundry/base/issues/2671#issuecomment-7990759494) and [Ramesh acceptance](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448). S2 guidance and package-25 completion remain under #2671; S1 acceptance alone does not close the two-slice issue.

No issue moves to Ready with an unresolved blocking question. No design change is smuggled into an implementation package; if the accepted design must change, it gets its own issue, decision record and PR.

## Version History and References

| Revision | Evidence |
| --- | --- |
| 4.25, 2 January 2027 | [Separate inactive support from Base rollout](https://github.com/basefoundry/base/issues/3109#issuecomment-8298814399) |
| 4.24, 1 January 2027 | [Base identity pilot and 1.13 release evidence](https://github.com/basefoundry/base/issues/3012#issuecomment-8271385050) |
| 4.23, 28 December 2026 | #2976 records the shared fingerprint and Base preflight deliveries and separates the remaining intake work. |
| 4.22, 28 December 2026 | #2988 adds the list of rules relaxed for the rollout and points Ready and merge authority to DESIGN §14.7. |
| 4.21, 28 December 2026 | #2990 splits Stage 1 across two releases. Both pilots and Stage 2 checks remain mandatory for 1.13. |
| 4.20, 28 December 2026 | #2938 makes verified local handoffs the target and separates conditional identity and hosting decisions from Stage 3 exit. |
| 4.19, 27 December 2026 | #2666 S1 records the ADR contract, migration scope and outstanding proposal decisions. |
| 4.18, 27 December 2026 | #2862 adds authorization, approval continuity and PR resumption exercises. |
| 4.17, 27 December 2026 | #2858 adds reviewer selection and handoff cases for the pilots. |
| 4.16, 27 December 2026 | #2935 links attended post-merge cleanup in the #2555 crosswalk and preserves #2575 scope. |
| 4.15, 26 December 2026 | #2928 aligns the #2924 ledger, attended pilots and prospective activation. Package 26 moves to Stage 3. |
| 4.14, 23 December 2026 | #2671 S2 records the [accepted O10 term/handoff evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959) and [S1 acceptance/S2 direction](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448), preserves the v1.11/before-Step-10 boundary and separates the accepted #2672 dependency artifact from package completion. |
| 4.13, 22 December 2026 | [#2860 S1](https://github.com/basefoundry/base/pull/2879): freeze duplicate Base AI-context summaries, retain live assets/exports, remove routine maintenance and version-sync duties, preserve direct-change and later retirement/cleanup gates. |
| 4.12, 17 December 2026 | #2803 S3: one core writer, approved receiving homes, completed-cutover/closed-allocation correction, maintained v1.12/v1.13 commitments, D5 and full source/owner boundaries. #2803 closes only after Ramesh explicitly accepts the merged DESIGN and PLAN. |
| 4.11 | #2780's 6 December scope reconciliation and 9 December IR1-D1–D4 restore loops/priority/transition; only specified older gates are superseded. |
| 4.1–4.10 | Initial adoption #2691/#2692; amendments #2695/#2696, #2700/#2701, #2702/#2705, #2703/#2707, #2706, #2719/#2725, #2727/#2731, #2732/#2739 and #2745. Full chronology and earlier procedures remain in immutable pre-S3 sources. |

- [Current technical design and consolidated sources](DESIGN.md#references).
- [Single binding-prose Base profile](BASE-PROFILE.md).
- [Immutable full plan before S3](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/IMPLEMENTATION-PLAN.md), including the exact initial milestone-renumbering procedure/snapshots and Step-3 brief.
- [Accepted S3 owner/destination map](https://github.com/basefoundry/base/issues/2803#issuecomment-7807858094), [AR1-D1–D17 authority](https://github.com/basefoundry/base/issues/2803#issuecomment-7807855611) and [approval-state register](https://github.com/basefoundry/base/issues/2803#issuecomment-7807856866).
- [Implementation tracker #2665](https://github.com/basefoundry/base/issues/2665) and [original roadmap #2555](https://github.com/basefoundry/base/issues/2555).

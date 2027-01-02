# Base Governance Design

Version 1.38 · 2 January 2027 · Owner: maintainer.

This document defines approved governance requirements. Approval of a rule does
not mean its tooling is implemented or activated. The [implementation plan](IMPLEMENTATION-PLAN.md)
owns delivery status, packages, release order and verification; the
[Base profile](BASE-PROFILE.md) owns binding Base-specific configuration and exceptions.
New work still requires its own reviewed issue and maintainer direction.

### How to read this document

Start with the [work loop](#0-summary) or the [contributor and agent map](../README.md#contributor-and-agent-map).

| Task | Where to go |
| --- | --- |
| Plan work | Write the [issue contract](#42-single-issue-form-and-ready-contract), divide it into [slices](#43-the-plan-and-delivery-slices) (units of completion) and [assess risk](#71-risk-tiers). For urgent work or undisclosed vulnerabilities, check [timing and privacy](#urgent-and-private-work) first. |
| Review an issue | Check [activation](IMPLEMENTATION-PLAN.md#activation-and-rollback) and [routing](#65-base-review-routing) before choosing an [independent reviewer](#61-roles-and-reviewer-independence). Follow the [issue loop](#62-issue-loop). |
| Start work | Distinguish a [current verdict](#63-verdicts-and-staleness) from [setting Ready](#64-ready-approval) and [direction to implement](#52-status-derivation-and-ownership). Check [amendments](#54-returning-to-triage) before relying on approval. |
| Open a PR | Choose the [owning association](#82-linking) and [record the evidence](#84-pull-request-template). |
| Merge | Verify [findings and approval](#85-review-comments-responses-and-approval-freshness), [integration](#86-merge-gate) and [human decisions and delegation](#147-human-approval-gates). |
| Finish work | Check [every slice](#52-status-derivation-and-ownership), including work without a PR, before [closure](#53-completion-and-later-work). |

See §§10–12 for metadata and document authority and §§14–15 for security and configuration constraints.

Explicit **PROPOSED**, **OPEN** and **DEFERRED** blocks are unadopted unless a
separately identified invariant is already approved. A cross-reference or
acceptance of proposal retention does not approve its content. §21 preserves
the open-question identifiers and owners. Historical appendices point to
immutable evidence; current requirements remain in the technical sections or
the profile, never solely in history.

Contents

- [0. Summary](#0-summary)
- [1. Purpose and scope](#1-purpose-and-scope)
- [2. Principles](#2-principles)
- [3. The flow](#3-the-flow)
- [4. Issues](#4-issues)
- [5. Lifecycle](#5-lifecycle)
- [6. Issue review loop](#6-issue-review-loop)
- [7. Risk tiers and priority](#7-risk-tiers-and-priority)
- [8. Pull requests](#8-pull-requests)
- [9. Reviewer rule sets](#9-reviewer-rule-sets)
- [10. Metadata: fields, areas, initiatives, labels and relationships](#10-metadata-fields-areas-initiatives-labels-and-relationships)
- [11. Decision records](#11-decision-records)
- [12. Documentation design](#12-documentation-design)
- [13. Identities and attribution](#13-identities-and-attribution)
- [14. Enforcement](#14-enforcement)
- [15. Governance as code](#15-governance-as-code)
- [16. Skills](#16-skills)
- [17. Testing and proof](#17-testing-and-proof)
- [18. Rollout](#18-rollout)
- [19. Phase 2: governance as a product](#19-phase-2-governance-as-a-product)
  - [19.5 Approved safeguards for external contributors](#195-external-contributors)
- [20. Later and out of scope](#20-later-and-out-of-scope)
- [21. Decision status and open questions](#21-open-questions)
- [Appendix A. Superseded positions](#appendix-a-superseded-positions)
- [Appendix B. Reconciliations made during consolidation](#appendix-b-reconciliations-made-during-consolidation)
- [Appendix C. Issue-history drift audit prompt](#appendix-c-issue-history-drift-audit-prompt)
- [Appendix D. References](#appendix-d-references)
- [Appendix E. Maintainer clarifications recorded 8 November–9 December 2026](#appendix-e-maintainer-clarifications-recorded-8-november9-december-2026)
- [Appendix F. Disposition of original B1–B18 items](#appendix-f-disposition-of-original-b1b18-items)
- [Appendix G. Current disposition of the historical A1–A36 positions](#appendix-g-current-disposition-of-the-historical-a1a36-positions)
- [Version History](#version-history)
- [References](#references)

## 0. Summary

For Base, check [§6.5](#65-base-review-routing) before choosing a reviewer.
The independent loops described throughout this design remain the default.
Only a recorded activation can change which work enters those loops.

An Author plans and implements work; an independent Reviewer checks the issue
contract and the resulting change; the Maintainer decides disputes, directs
work, accepts completion and approves releases. Ready and merge belong to the
Maintainer, who can delegate them for a named batch as far as the gates in
[§14.7](#147-human-approval-gates) allow. These are accountable roles, not a limit
on supported vendors. Begin with one author/implementer and one independent
reviewer. A reviewer starts a new session without the author's transcript,
session state or persistent authoring memory (§6.1).

1. Plan the work in the issue body, including impacts, risk and slices.
   The [fingerprint](#44-readiness-and-issue-approval) identifies the reviewed
   contract text and Type. Declare tools, models, sessions and the reviewed
   fingerprint or PR head. Account attribution alone proves neither independence
   nor model identity (§13).
2. Complete the applicable issue review. A verdict does not set Ready.
   Check the [existing set](#existing-set) (open issues already at Ready or
   later at the 9 December 2026 decision). Start through the issue workflow
   only after Ready and maintainer direction (§5.2).
3. Keep planning metadata on the issue (§10). Each PR names one owning issue
   and one planned slice and carries review and validation evidence.
   [Fold-back](#34-fold-back) means updating the canonical homes of lasting
   behavior, contracts, rationale, tests and guidance in the same PR.
   Check all ten impacts (§12.10).
4. Respond to every finding. For PR threads, wait for reviewer verification
   or withdrawal at the full head SHA before resolving (§8.5). Issue and PR
   rounds have separate limits and bounded [extensions](#round-limit).
   No timeout implies approval.
5. Check [merge readiness](#86-merge-gate) even if approval remains valid.
   For mixed or evidence-only work, follow [§5.2](#52-status-derivation-and-ownership).
   In Review requires reviewable evidence for every slice. Done requires
   accepted terminal evidence for every slice.

The contributor/agent [map](../README.md#contributor-and-agent-map) links to this summary; no separate METHOD.md
is planned. Post-reconciler Status ownership remains OPEN in [O15](#21-open-questions).

## 1. Purpose and scope

<a id="11-problems-this-solves--decided"></a>
### 1.1 Problems this solves

The system addresses review gaps, implementation/specification mismatches,
documentation drift, incomplete metadata, decisions lost in conversation and
manual handoffs without durable evidence. Cross-command conventions must be
written once and tested: for example, a workspace command must preflight the
whole selected set before executing, identify each project and report results.
Historical incident counts and estimates belong to the declared pre-pilot
baseline, with source/sample limits and unavailable values recorded honestly
(PLAN package 17).

<a id="12-scope--decided"></a>
### 1.2 Scope

Phase 1 covers the first-party governance rollout and its declared supported
consumer pilot. [BASE-PROFILE.md](BASE-PROFILE.md#repository-scope) names the
repositories, role defaults and exceptions. Governance adoption is opt-in in
principle: using Base tooling, its environment or its manifest does not adopt
governance. Exact opt-in mechanics remain OPEN under [package 3](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk).

GitHub is the current tracker adapter. The method contracts are tracker-neutral
(§15.4). Offering governance as a supported-project product is DEFERRED (§19);
it does not impose a governance directory or unused Project fields on consumers.

<a id="13-base-case-for-the-recursion--decided"></a>
### 1.3 Base case for the recursion

The minimal system is sufficient when the template, six statuses, independent
issue loop and fold-back work end to end on one real feature. Use that evidence
to refine it; do not make broader product work a prerequisite for this proof.

## 2. Principles

<a id="21-governance-principles--decided"></a>
### 2.1 Governance principles

Keep the workflow simple. Prefer native GitHub features and avoid elaborate
temporary workarounds. Describe what to do first. Explain a choice briefly
where it helps the reader follow the workflow.

**Conventions, planning and prevention**

1. Write cross-cutting conventions once; commands inherit them.
2. Turn a demonstrated incident into a convention, test, lint or checklist
   that detects that class of failure.
3. Prefer mechanical drift detection where practical: generated artifacts,
   tested documentation, then explicit review checklists (§12.8).
4. Approve the plan before implementation.
5. Bound blast radius and provide clear diagnostics when mistakes ship.

**Planning, evidence and checks**

6. Use the issue for planning and the PR for a change.
7. Drive metadata and agent work from observable events and verified evidence.
8. Define reviewer automation through repository-owned rules, prompts and triggers.
9. Use deterministic gates for routing; reserve judgment and risk acceptance for humans.
10. Preserve manual discoveries with automated regression coverage.

**Deterministic verification.** Base code checks explicit, structured facts
and validated fields against trusted sources. It never infers authority,
approval, risk or a fix from prose or Markdown in issues, PRs or comments.
Validate defined records separately from surrounding text. Agents assess
substance. Reviewers verify fixes against the actual revision. A closed
thread alone does not prove a fix. Humans retain reserved decisions and
risk acceptance.

An agent report cannot prove human origin. Where v1.13 policy permits,
accept a scoped attestation of direct, explicit maintainer direction for
named actions without requiring proof of human origin. Check the directing
person’s and executing agent’s effective privileges separately. An agent
relay cannot create a grant.

**Configuration, contribution and metadata**

11. Version configuration; retire values through the preservation rules in §10.3.
12. Migrate vocabulary deliberately. Native Type and category labels stay distinct
    while current branch policy reads labels; O12 owns any convergence.
13. Preserve internal controls while keeping external contribution accessible (§13).
14. Give Types, fields, labels, milestones and relationships their distinct roles (§10).
15. Materialize consumer defaults through explicit versioned, reviewed changes;
    never follow moving remote settings at runtime.

**Decision records and shared structure**

16. Record durable decisions outside chat in their canonical repository home.
17. Keep one authoritative home per fact: behavior in code, rationale in decision
    records and product intent in the maintainer-owned PRD.
18. Add moving parts only when they serve a demonstrated need.
19. Keep the same templates, statuses, gates and document kinds across project
    sizes; scale detail and review intensity rather than removing checks.
20. Keep common sections and order consistent for humans and agents.

**Discussion and review**

21. Apply structure when discussion produces an issue, decision or PRD proposal;
    do not impose forms on exploratory conversation.
22. Adapt tool workflows to the human's task and dialogue.
23. Make self-assessment and proposed corrections visible and reviewed through
    the same issue/PR gates as other changes.
24. Review rules that catch nothing or only add friction for possible retirement.
25. A lighter path reduces writing, never required checking.

**Enforcement and automation**

26. Run enforcement from a pinned, released checker independent of the change
    being checked (§14.4).
27. Before adding or expanding a control, name the failure it should prevent.
    Consider simplifying or combining existing checks first. Weigh the cost
    in maintainer attention, elapsed time and compute (§17.5).
28. When a procedure is predictable, testable and repeated often enough to
    justify maintenance, provide one tested operation that people, agents
    and automation can use. Governance defines when it is authorized. The
    tool enforces scope, ordering, safeguards and reporting. Escalate
    ambiguous cases for judgment.

<a id="22-candidate-product-principles-for-the-prd--proposed"></a>
### 2.2 Candidate product principles for the PRD

**PROPOSED; not adopted.** All nine original candidate principles are preserved
in the [PRD proposal record](#proposals-and-authority),
under exclusive maintainer PRD authority. The [document-contract owner](#delivery-owners) must dispose of or transfer that
record before terminal closure. Retention does not edit or adopt the PRD.

## 3. The flow

<a id="31-one-path-for-every-change--decided"></a>
### 3.1 One path for every change

The normal path applies to behavior, public contracts, architecture, security, releases and workflow policy:

1. **Conversation (free).** Ideas form in conversation. No form is imposed here.
2. **Issue.** Start with **Problem** on the [planned-work form](../../.github/ISSUE_TEMPLATE/planned_work.yml). Complete the issue body during Triage (§4.2), including the **Plan** and its delivery slices, **Impact and evidence**, and the Authorship block under **Assisted-by**.
3. **Triage.** The author agent records Triage when starting the plan. Check [routing](#65-base-review-routing) first. On the default route a separate reviewer checks the contract against relevant code, docs and standards. The maintainer resolves disputes. Check [verdict freshness](#63-verdicts-and-staleness) and the [existing-set exception](#existing-set) before [Ready approval](#64-ready-approval).
4. **Implementation.** After Ready and maintainer direction, the author agent runs `basectl gh issue start <N>` without `--no-project`. For repository changes, [associate each PR](#82-linking) with its issue and slice. Otherwise attach the planned evidence to the issue. For either path or a mix, apply [§5.4](#54-returning-to-triage) before deriving [Status across all slices](#52-status-derivation-and-ownership).
5. **Review.** On the independent route a separate reviewer examines the diff and relevant rules, tests, docs and decisions. For [work without a PR](#52-status-derivation-and-ownership), review the evidence on the issue. The author responds to every finding. Follow [§6.2 step 6](#round-limit) for limits, extensions and escalation.
6. **Merge.** For each PR apply the [merge gate](#86-merge-gate) and [§14.7](#147-human-approval-gates). If acceptance depends on the merged change, [record the evidence after merge](#82-linking).
7. **Completion.** The maintainer accepts non-PR evidence separately and closes as Done only under [§5.2](#52-status-derivation-and-ownership). Check [later work](#53-completion-and-later-work) separately.

**Release.** The maintainer approves every release. The release process assembles reviewed PR release-note entries and checks completeness.

For urgent work or an undisclosed vulnerability, follow [§4.5](#urgent-and-private-work).

<a id="light-path"></a>

**Light path.** A typo, wording correction, or comment-only change may use one review pass and reduced issue/impact detail only when it changes no behavior, architecture, safety property, or public contract. It remains issue-first. The reviewer decides whether it qualifies and whether it stays light; a finding alone does not promote it. Fix in-scope findings in the same change. Security, trust, credentials, installers, workflows or rulesets, releases, and MCP are never light-path work. This path does not depend on the Risk field.
The light path controls detail. It never selects the review route or waives a gate.

Templates on this path: planned-work issue form and readiness contract (§4.2), plan (§4.3), PR template (§8.4), reviewer rules (§9), decision record (§11), and area design doc (§12.6).

<a id="32-the-issue-is-the-top-of-the-flow--decided"></a>
### 3.2 The issue is the top of the flow

Every piece of work starts with an issue. It provides the contract, discussion,
plan, approval and delivery navigation for that work. After completion it is
historical evidence; current behavior, contracts and rationale must already be
folded into the repository (§3.4).

<a id="33-the-spec-and-plan-live-in-the-issue-body--decided"></a>
### 3.3 The spec and plan live in the issue body

The specification and plan are first-class sections of the issue body. The
plan is never maintained only in a comment. Keep discussion, plan, findings and
approval together without accumulating per-feature repository specifications
that can be mistaken for current requirements after merge.

This accepts tracker/network dependence while work is active and limited issue
versioning, provided all lasting facts reach canonical repository documents in
the same PR. Completed behavior must not depend on access to historical issues.
Tracker-specific access belongs to the adapter (§15.4).

<a id="34-fold-back--decided"></a>
### 3.4 Fold-back

- If the work was done properly, losing the issue loses nothing. Everything lasting reaches the repo **in the same PR**: behavior into user docs and tests, rules and contracts into the area design doc, and decisions into the destination in §11.
- **The test question:** "If this issue vanished tomorrow, would anything be lost?" If yes, the PR isn't done.
- **Destinations are decided up front, not inferred.** Agents write an update well once told where it goes, and decide unreliably where it belongs. So:
  1. The issue names a destination for each lasting fact in **Impact and evidence**.
  2. The **Plan** names exact files and sections.
  3. The reviewer follows **Plan and acceptance trace** to the changes and checks each destination against the PR’s **Impact and evidence**.
- Expected-behavior items that became lasting promises move into the area design doc's **Contracts** section, keeping the "When …, then …" wording (§12.6).
- When §11 calls for an ADR, link the record and [decision index](../decisions/README.md) in category 9 of the PR (§8.4).

<a id="35-relationship-to-spec-kit-and-kiro--decided"></a>
<a id="35-relationship-to-spec-kit-and-kiro"></a>
### 3.5 Base requirements and separate comparative research

The technical requirements are an independent issue review, a plan in the issue
body, permanent area contracts, numbered observable acceptance criteria,
test-to-criterion traceability and fold-back in every implementation PR.
Repository-owned instructions and rules keep agents consistent without imposing
a fixed sequence of conversational commands. The pilot must verify these
requirements and the affected-area checks with evidence. Native issue/Project
boundaries remain intact; issue metadata is not mirrored onto PRs.

The [delivery crosswalk](IMPLEMENTATION-PLAN.md#delivery-and-verification-crosswalk) separates comparison with Spec Kit and Kiro from these requirements. Acceptance of the [governance consolidation](#consolidation-and-transition-decisions) was a prerequisite for that research. It supplies no comparative findings.
This section makes no claim about another tool's current capabilities.

## 4. Issues

<a id="41-titles--decided"></a>
### 4.1 Titles

Issue and PR titles describe the problem or requested change in plain language;
they do not repeat category, Type, Area, Priority or workflow metadata. Apply the
prospective rule to new work. Historical open-title migration has separate
adoption prerequisites and maintainer authorization; closed/merged titles remain
history except the bounded [Base exceptions](BASE-PROFILE.md#historical-metadata-exceptions).
Squash subjects follow the plain title. Historical cleanup is lower priority,
not a governance-stage exit gate.

<a id="42-single-issue-form-and-ready-contract--decided"></a>
### 4.2 Single issue form and Ready contract

Use the [planned-work form](../../.github/ISSUE_TEMPLATE/planned_work.yml) for every Type and size. It collects five fields. Only **Problem** is mandatory at submission. A dash in the **At intake** column means the planner adds that section during Triage. Blank issues, CLI/API submissions and connectors can bypass the form, so readiness checks the completed body in this order, the current native Type and required metadata. Keep public support intake and private security advisories separate.

| Section | At intake (reporter) | At Ready (planner) | Type-specific content |
|---|---|---|---|
| **Problem** | Required | What is missing or wrong, who is affected, and supporting evidence. | **Bug:** version or commit, environment, reproduction steps, and actual versus expected behavior, all required at intake. **Feature:** who needs it and why. |
| **Expected behavior** | Optional | Numbered, observable acceptance criteria; use “When …, then …” where it clarifies the contract. | **Bug:** running the reproduction gives the expected result, and the regression test is named. |
| **Scope and non-goals** | Optional | Intended boundaries and explicit exclusions. | — |
| **Affected areas** | — | Each product area touched, with a short explanation. | — |
| **Impact and evidence** | — | For every §12.10 category, the expected file or section, or “No impact” with an evidence-based reason. Keep all ten in order. Map tests and acceptance checks to criteria and explain exclusions in 6, identify decision records in 9 and include the release entry or reasoned none with the action marker in 10. “Unknown: reason” is allowed in Backlog and Triage, not at Ready. | The light path keeps its reduced detail. |
| **Open questions** | Optional | Required; “None” allowed, nothing blocking. Do not guess. | — |
| **Plan** | — | Fixed subheadings Approach, Rejected alternative and Risks, plus delivery slices, exact file/section changes, decision impact and validation. | **Bug:** failing-test-first evidence, or why a test can't capture the bug. **Feature:** a real rejected alternative. Bug and Task may write “None: reason” under Rejected alternative. |
| **Assisted-by** | Optional | Required | One line per AI assistant, or `Assisted-by: none` for human-only work (§13.3). |

Keep the §13.3 Authorship block in the existing Assisted-by section at Ready. Include one `Author:` line before the assistant credits. The issue body has no separate **Project Fields** or **Agent Assignment** sections. At Ready, the checker reads the current native Type, Priority and Effort from the repository's configured source, Area, the native assignee, and the Assisted-by line. It also requires Risk tier whenever the repository's field-source setting is set (§§4.4, 10.2).

At Ready, the checker evaluates the issue's current native Type. Changing Type after Ready is a substantive contract edit and makes the verdict stale. Every user-found bug gets a failing test before its fix unless a test genuinely cannot capture it; the implementation PR explains why, and the pilot counts these exceptions.

Use the common form for new planned work. The [Base issue preflight](../github-workflow.md#base-issue-preflight)
checks its structure and metadata. Support for legacy fingerprints does
not make legacy headings valid for new work. Preserve the existing-set
transition and legacy compatibility under §4.7. A passing check grants neither an
independent verdict nor Ready authority (§14.7).

<a id="43-the-plan-and-delivery-slices--decided"></a>
### 4.3 The plan and delivery slices

During Triage, write **Plan** in the issue body. A comment alone does not satisfy this requirement. Specify the scope, exact files and sections, confirmed documentation and decision impacts, and how to validate each criterion. Use `### Approach` with `#### Delivery slices` beneath it, followed by `### Rejected alternative` and `### Risks`. Include rollback as described in the [Manual Ready checklist](../github-workflow.md#manual-ready-checklist). Identify maintainer questions in the plan and track their answers under **Open questions**. Keep the plan consistent with **Scope and non-goals** and **Impact and evidence**, including the category 6 validation mapping. Those sections cannot substitute for the plan.

The plan names delivery slices `S1`, `S2`, … and the outcome of each. A slice is the unit of completion; it does not name a permanent PR number. Each PR declares its slice. One PR per issue is the default. A slice may omit a PR only if it changes no repository content; the plan names its reviewable completion evidence and the maintainer who will accept it. For evidence attachment, separate maintainer acceptance and issue-wide transitions, follow [§5.2](#52-status-derivation-and-ownership).

A replacement PR may deliver the same slice after the earlier PR is explicitly marked superseded; changing a slice's identifier, outcome or acceptance criteria is a material plan change and returns the issue to [Triage](#54-returning-to-triage).

<a id="44-readiness-and-issue-approval--proposed"></a>
### 4.4 Readiness and issue approval

Check the completed issue body against §4.2, including the Authorship block under **Assisted-by**. A PR has its own **Authorship** section (§8.4).

The approved readiness contract requires validation of the common section order, non-empty Problem and Expected behavior, current Type-specific requirements, affected areas, every impact disposition, test/acceptance mapping in category 6, delivery slices, open questions and required native metadata. It reads Priority and Effort from the repository's configured field source, Area from its Project field, the native assignee, and the Assisted-by line. Risk tier is required whenever the repository's field-source setting is set (§10.2). Only a value assessed for the current Ready contract is a review-intensity assessment; record-only values defined in §7.1 do not satisfy that assessment or supply readiness/pilot evidence. Reassess a record-only value when preparing the issue for Ready, including an in-flight issue returning to Triage. A Bug always requires reproduction steps in the issue. The test-impossibility exception applies only to the failing-test rule for implementation PRs (§17.2); area floors remain deferred until the field and pilot exist.

For the common form, the shared v1 fingerprint covers the exact text of:
- Problem;
- Expected behavior;
- Scope and non-goals;
- the Plan's fixed Approach, Rejected alternative and Risks subheadings;
- each delivery-slice identifier and outcome; and
- the current native Issue Type.

Use the [shared fingerprint contract](../github-workflow.md#issue-fingerprint)
for supported common and legacy layouts. Authors and reviewers call
`base_github_projects.issue_fingerprint.fingerprint(issue_type, body)` on
the same revision. Keep the one-off governance consolidation recipe separate. A digest alone
does not establish readiness. Within protected text, v1 keeps inline paths,
commands and Markdown comments. It excludes the named H4 blocks
`File lists`, `Validation commands` and `Machine-owned metadata`.
GitHub discussion comments and external fields other than Type are
outside the input.

The [Base preflight](../github-workflow.md#base-issue-preflight) already
uses v1. Advisory intake automation remains with [package 7](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk).

A change to any input, including Rejected alternative, triggers the §5.4 check. Only verified lightweight continuity can preserve prior coverage across changed fingerprints. The verdict line is exactly `Verdict: Ready at <fingerprint>` or `Verdict: Changes needed at <fingerprint>`; the verdict body records reviewer evidence, findings, Type, author/reviewer provenance and date (§6.3).

Check [freshness](#63-verdicts-and-staleness) and [expiry consequences](#64-ready-approval) before relying on the verdict. The [light path](#light-path) changes detail, not routing.

The Risk field exists, and [§14.7](#147-human-approval-gates) decides who may set Ready for each tier. New affected areas or document destinations discovered during implementation are recorded in the PR's actual-impact matrix and verified by its reviewer; they do not stale the issue fingerprint by themselves. A maintainer returns an issue to Triage when new evidence materially changes a fingerprinted contract or its assumptions.

<a id="45-issue-type-category-labels-and-branch-policy--decided"></a>
### 4.5 Issue Type, category labels, and branch policy

The [Base profile](BASE-PROFILE.md#metadata-and-current-sources) defines three native Issue Types for classifying work (§10.1). Choose **Task**, **Bug** or **Feature**. Separately, choose exactly one category label from `bug`, `enhancement`, `documentation`, `ci` and `security`. That label selects the branch prefix.

For example, a **Bug** labeled `bug` uses `bug/`. A **Bug** for a safe public security follow-up labeled only `security` uses `security/`. The native Type stays the same. O12 tracks possible changes.

<a id="urgent-and-private-work"></a>

Vulnerability reports go through private advisories, not public issues. Follow-up work is tracked as a Bug or Task. Whether `Feature` should be renamed/replaced by `Enhancement`, and whether branch policy should read Type instead of category labels, remains an implementation decision for a dedicated migration issue.

**Narrow urgent path — IR1-D1.** The narrow urgent path covers only issues the maintainer explicitly designates as a security vulnerability, data loss/destructive behavior, or an availability regression in a shipped release (install, setup or a core command broken). Ordinary bugs are not urgent by default. It stays issue-first with a Bug or Task, follows failing-test-first and completes both independent loops before merge. Urgency shortens waiting, not loops; an unavailable reviewer means wait or ask the maintainer, never waive a loop. An existing-set Ready-or-later issue enters this path only with a current independent `Verdict: Ready at <current fingerprint>`; otherwise the maintainer returns it to Triage or opens a separately scoped new Bug/Task, and that issue completes the issue loop. The maintainer decides release timing. Shortened bake applies only where the stabilization policy's existing security-or-availability urgent class permits it; data-loss fixes use its other release classes unless the maintainer separately extends the class. This amendment designates no issue urgent.

For an undisclosed vulnerability, the sensitive issue contract, failing regression test, fix, issue-loop findings/verdict and private-fork PR review stay in the advisory's private collaboration space until disclosure; the public Bug/Task contains only safe tracking information. The maintainer adds authorized independent reviewers as advisory collaborators so they can inspect the private evidence ([GitHub collaborator access](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/fix-reported-vulnerabilities/add-collaborators)). Collaborators have write permissions to the advisory and can commit changes and open PRs in its temporary private fork; keeping reviewers out of the fix is a policy restraint, not a permission limit. Reviewer independence, provenance and disclosure/credential controls still apply.

GitHub documents private-fork commits/PRs, advisory-level merge of open PRs, and no integration/CI access or PR status checks; it says that "protection rules" are not enforced there ([GitHub private-fork mechanics](https://docs.github.com/en/code-security/tutorials/fix-reported-vulnerabilities/collaborate-in-a-fork), rechecked 17 December 2026). Run the failing test and required validation privately with authorized collaborators and retain private evidence; do not claim hosted checks ran or publish the fix for CI before disclosure. Both loops finish before maintainer advisory merge. **Not verified:** no private-advisory rehearsal or configured reviewer-tool/App access was tested. GitHub's documentation names only "protection rules"; whether Base's main ruleset is bypassed by an advisory merge has not been rehearsed; the current required-context readback is in the Base profile. If required identity/tool access is unavailable, pause for the maintainer without leaking details or waiving review.

Release-class review under the [stabilization policy](../release-stabilization-policy.md) is a separate compatibility/operational judgment. Its waivers and post-release review never replace the issue or PR loop.

<a id="46-creating-issues--decided"></a>
### 4.6 Creating issues

Conversation may produce an issue through the chosen AI tool or `basectl gh issue create`. Repository issue/PR operations do not invoke AI services. Under §12.9, `basectl export-context` bundles retained files. The retired proposals grant no authority to invoke a provider CLI. Keep the bundler working pending the compatibility review and retirement under [package 13](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). The issue creator proposes no undocumented policy; the independent reviewer checks the issue against current docs and decisions.

<a id="47-existing-issues--decided"></a>
### 4.7 Existing issues

- **Closed issues** keep their bodies. Their field values are copied once as part of the migration in §10.2.
- **Open issues** convert to the §4.2 form when they are next prepared for Ready. Before rewriting a body, post the original text as a comment.
- **Existing Ready-or-later issues:** preserve the contract under which the maintainer set Ready; apply the [9 December transition](#existing-set) without implying an independent verdict. A material fingerprint-equivalent edit or form conversion triggers §5.4.
- **No blanket conversion gate:** do not convert or close the remaining backlog merely to ship 1.13. [Package 7](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) retains legacy-heading compatibility until a separately reviewed retirement. Conversion on next preparation for Ready remains; historical cleanup is lower priority, not prohibited.
- **Historical transition:** Before the common issue form shipped, 1.11 issues kept the headings required by the readiness check at the time, plus §4.2’s content.

## 5. Lifecycle

<a id="51-statuses--decided"></a>
### 5.1 Statuses

The intended order is **Backlog → Triage → Ready → In Progress → In Review → Done**. Backlog is queued work. Triage covers internal analysis and readiness. Ready identifies an approved, current contract. For implementation, review and completion use the [owners and evidence table](#52-status-derivation-and-ownership) after checking [authorization](#54-returning-to-triage).

Public support is an activity; Triage is Base's internal planning stage. [Community Support and Contributions](../community-triage.md) describes entry into this same Base lifecycle with the same readiness/start requirements; other repositories retain their own contribution guidance until adoption. The [S1 evidence](#support-and-handoff), accepted by Ramesh, resolves O10's support-language/handoff dependency for [package 8](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). Inventory existing Project values before its separate Status-order migration. No transition is inferred from silence.

<a id="52-status-derivation-and-ownership--decided"></a>
### 5.2 Status derivation and ownership

Use the named, required slices in the approved issue plan. A single PR
can be ready while other work remains. Whether delivery is sequential or
parallel, the authoring agent checks each slice against its latest
non-superseded [owning PR](#82-linking--decided) and the live evidence.
A draft, abandoned, superseded or closed-unmerged PR alone never counts.

Keep Ready until the maintainer directs implementation and the authoring
agent starts the issue. Check the current contract, authority and dependencies
first. Recheck coverage when evidence changes and verify Status after each
write. Reviewer agents never write Status. Stop and refer ambiguous links,
conflicting writers, manual corrections and unclear authority to the
maintainer. Never reverse a maintainer decision. During Stage 1 the maintainer
audits agent transitions.

Current Base writers, observed transitions and audit limitations are maintained
in the [profile](BASE-PROFILE.md#status-writers-and-audit). Record unexpected
automation changes during the pilot; do not infer authorization from them.

The owner of each transition is:

| Status | Owner and authorization |
|---|---|
| **Backlog** | Project Intake sets it on opened or reopened issues. In the lifecycle, only a Triage issue may return to Backlog, when the maintainer defers its analysis; it never returns from Ready, In Progress or In Review. A reopen-triggered write from another status is automation behavior, not authorization, and the maintainer corrects it under this rule. |
| **Triage** | The author agent records it with `basectl gh project issue set-fields --status` when it starts the issue plan. The maintainer resolves disputes and owns any manual correction. |
| **Ready** | For new and Backlog/Triage issues, whoever sets Ready first requires a current reviewer Ready verdict, answered blocking questions, resolved findings and a matching fingerprint or verified §5.4 continuity to that fingerprint. The [existing set](#existing-set) keeps its maintainer Ready under that transition, without an invented independent verdict. The maintainer sets Ready. An agent may do so only for an issue in a named batch, when the gate in §14.7 allows it. The Risk field alone delegates nothing. |
| **In Progress** | After Ready is set and the maintainer has directed work, the author agent runs `basectl gh issue start <N>` without `--no-project`. If evidence later regresses while that work remains authorized (for example, a PR returns to draft), the author agent records In Progress with the manual `set-fields --status` command. An issue still at Ready while a linked non-draft PR exists (linked as defined in §8.2) is a Stage 1 process-miss signal: a Status transition was skipped, but the signal does not establish whether issue start, In Review, or both were missed. |
| **In Review** | The authoring agent uses `basectl gh project issue set-fields --status` when every required slice has a current open non-draft or merged PR. This includes all PRs merged pending acceptance. Only the maintainer may advance a non-PR exception as described below. If automation moves the issue despite continued coverage, the maintainer restores In Review. |
| **Done** | The maintainer closes the issue only after every slice is merged or has an explicitly approved terminal disposition and required evidence is recorded. Since close-trigger automation can set Done regardless of close reason, the maintainer verifies the reason and resulting Status. |

**Precedence.** Apply [§5.4](#54-returning-to-triage) before deriving Status from slices. While
Ready is invalid, a draft, an old review request or repeated reconciliation
cannot advance the issue or restore authorization. After renewed Ready
wait for explicit resumption authority, even if old PRs still exist.

**Work without a PR.** Every repository change requires a PR. For other
work without a PR the plan must name reviewable evidence and its acceptance owner.
After the usual authorized start, attach the evidence to the issue and
answer findings through the same bounded independent review loop.

Keep In Progress while any required work lacks reviewable evidence. When
one or more legitimate non-PR slices are the sole obstacle, the authoring
agent asks the maintainer on the issue whether to move it to In Review.
Name each exception, link its evidence and identify its acceptance owner.
Stay In Progress pending that decision. Refer ambiguous or decision-only
cases to the maintainer. The move grants no acceptance. The maintainer
accepts the evidence separately.

**OPEN — [O15](#21-open-questions).** Future per-transition writer ownership, migration,
rollback and manual overrides require an accepted reconciler design and
behavior-tested current writers before any writer is disabled. The sole-writer
proposal is preserved in the [Status proposal record](#proposals-and-authority); it is not active policy.

**Regression and completion.** Keep In Progress after start until the
In Review rule is met. For a closed-unmerged PR the maintainer records
whether the work is superseded, replanned or cancelled. If replacement
work is owed, the authoring agent uses `basectl gh issue start <N>` for the
replacement only while authorization remains current. Outstanding replacement
work prevents completion. Present evidence for every slice. Only the maintainer
accepts Done and verifies the close reason and resulting Status. Neither
a merge nor an automated update establishes acceptance.

An issue may return to Backlog only from Triage when the maintainer defers analysis; it never returns from Ready, In Progress or In Review. Abandoned work is closed as Not planned. A Done issue whose PRs merged is never reopened or moved back; later work gets a new linked issue.

**Risk at closure and Start date — RD3–RD4.** Wherever the repository's field-source setting is set, every issue ends with a Risk tier: assess it for Ready, or the maintainer supplies a missing tier when or after closing an issue that never reached Ready or was in flight at cutover, using §7.1's rubric. Record the closure-time tier, rubric row and evidence in a comment; IssueFieldAddedEvent and ClosedEvent timestamps can corroborate it, including automatic closes. This is a manual convention, not a new automatic writer. A closed issue's Risk or Start date write changes only that issue field: Status, native state, Area, Initiative, Priority and Effort stay, and no Project item is added. Use `basectl gh project issue set-fields ... --no-defaults` or a direct issue-field write; each batch's dry run must show only the intended field. `basectl gh issue start` fills an empty Start date before PR work; Start date remains optional and has no backfill after the [one-time sweep](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). Its Not planned/Duplicate close-date convention is excluded from Start-date metrics (§10.2).

<a id="53-completion-and-later-work--decided"></a>
### 5.3 Completion and later work

An issue is closed as completed only after every slice meets §5.2. New work discovered during implementation is a new issue unless it is a necessary correction to approved acceptance criteria; material corrections return the issue to Triage. GitHub close reasons are Completed, Not planned and Duplicate; cancelled is a slice disposition, not a GitHub close reason.

<a id="54-returning-to-triage--decided"></a>
### 5.4 Returning to Triage

**Authorize the edit first.** In Backlog, agents propose changes in comments.
Comments alone do not change scope, Status or authorization and ordinary
discussion consumes no review round. During Triage the authorized issue
author may correct wording and incorporate findings and agreed decisions
within approved scope. Only the human maintainer can approve changed intent,
scope, acceptance requirements, review expectations or unresolved design
choices. Link those decisions and reconcile material discrepancies before
review and again before Ready. Preserve original bodies under §4.7.

From Ready through In Review, obtain explicit human authorization for every
body edit, even a typo. Show the starting revision and Type, exact diff,
reason, expected impact and all affected PRs. Record the maintainer's choice
of edit and review path together or separately. Check the starting revision
again before editing and verify the applied diff and resulting revision.
If attribution is uncertain, authorization is missing, or either comparison
fails, stop for reconciliation. Returning to Triage does not authorize the
edit. Preserve Done contracts and follow §5.3 for later work.

**Classify the effect.** Could identical work and evidence pass one reading
and fail the other? Check authority, risk, approach, scope, acceptance,
slice outcomes and evidence even outside fingerprinted text. Any change in what passes, or uncertainty about the effect, means a
material change. A Type change is always material.

- **Lightweight.** For a meaning-preserving correction retain Status, PR
  states, approvals and round counts. Record the exact diff, reason, human
  authorization, original verdict or existing-set decision, and old and new
  fingerprints. Keep the original verdict bound to what was reviewed. Verify
  every link in a sequence of corrections. Notify reviewers. This cannot
  create Ready, renew expired evidence or replace a missing required review.
- **Challenged.** A reviewer identifies the disputed requirement and potential
  change in behavior. Pause affected work and block all affected merges.
  The author responds with evidence. The maintainer records the disposition and rationale. Restoring
  challenged continuity requires reviewer acknowledgment. If disagreement
  persists, treat it as material and obtain fresh review. Neither author nor
  maintainer may dismiss unresolved independence or validity concerns.
- **Material.** Invalidate affected approvals. After Ready the maintainer
  returns the issue to Triage. Stop implementation and PR review across all
  slices. The author drafts every associated open PR, including approved or
  apparently unaffected slices. Preserve merged history and account for any
  corrective work under §5.3. Require fresh independent issue review, renewed
  Ready under §14.7 and explicit direction to resume. Assess each PR under
  §8.5 before resuming. The author records In Progress on resumption. Record In Review
  only when every slice qualifies under §5.2.

Apply these rules to Problem, Expected behavior, Scope and non-goals, Approach,
Rejected alternative, Risks, each delivery-slice identifier and outcome and
current Type (§4.4). This includes the existing set in §6. For legacy-form issues its fingerprint-equivalent inputs are Goal, Scope, Acceptance Criteria, Non-Goals, any plan or slice sections, and current Type. Background and Validation are evidence/validation outside the fingerprint (§§4.4/6.3); §5.3 still returns material corrections to Triage. Governance-driven trimming, re-scoping or form conversion can change these inputs. For the two triggers that require a fresh loop for the existing set, see the [transition](#existing-set).

New affected areas/document destinations go in the PR impact matrix without themselves staling the fingerprint. Comments and machine-owned metadata do not change it; the maintainer assesses whether new evidence materially changes the contract.

## 6. Issue review loop

Check [routing](#65-base-review-routing) before selecting a reviewer. On the
ordinary independent route, verify [eligibility](#61-roles-and-reviewer-independence),
run the [issue loop](#62-issue-loop), then check [freshness](#63-verdicts-and-staleness)
and [Ready authority](#64-ready-approval).

- For reduced detail, check the [light path](#light-path).
- For urgent work or confidential evidence, follow [§4.5](#urgent-and-private-work).
- For edits, check [authorization and materiality](#54-returning-to-triage).

<a id="existing-set"></a>

**9 December transition — IR1-D3.** The existing set is open issues already at Ready, In Progress or In Review when [Ramesh's decisions were recorded on 9 December 2026 at 12:10:52 UTC](#proposals-and-authority). They keep Status and may start or continue without a fresh issue loop. Their Ready is a maintainer decision, not an independent verdict; never invent a verdict or describe that decision as independent review. A fresh issue loop is required for this set only when §5.4 identifies a material change, including governance-driven trimming, re-scoping or form conversion, or when the maintainer returns the issue to Triage. Milestone, field or dependency moves alone and freshness expiry alone do not trigger one. Do not require a missing-verdict inventory, change Status in bulk or reopen closed work. New issues and Backlog/Triage issues being prepared for Ready use the full independent issue loop. Every PR receives independent current-head review before merge; mechanical readiness is never a verdict.

The 5–9 December pause and bounded-pilot eligibility are historical, superseded by Appendix E decision 38. The [plan §1.1](IMPLEMENTATION-PLAN.md#11-review-loops-priority-and-transition-rules) gives the current priority, urgent-path and rollout rules; all other independence, verification, round-limit and maintainer-ownership requirements remain.

<a id="61-roles-and-reviewer-independence--decided"></a>
### 6.1 Roles and reviewer independence

**Who owns the work?** The human assignee is accountable for delivery.
The issue author owns the requirements. The implementer carries them out and
normally owns the PR body and changes as PR author. Each issue and each PR
has one accountable author at a time. Humans and agents may fill those roles
and review within the profile and reserved human decisions.

**Who can review?** Check each artifact separately before assignment and
again before relying on a verdict. Use its entire history, including previous
owners, edits, commits and handoffs. A last editor can hide earlier work.
Even a complete rewrite cannot establish that the underlying reasoning was
independent. An issue author may review its implementing PR if eligible on
the PR itself.

| Evidence on this artifact | Independent review decision |
| --- | --- |
| A person or AI tool materially authored requirements, design, implementation or other substantive content | Permanently exclude that person or tool, even after removal, reassignment, rewrite or a model or session change. |
| A maintainer chose an alternative, gave direction, approved or offered feedback | Retain eligibility subject to the other checks. Direct substantive authorship still excludes the maintainer. |
| A reviewer suggested a change in a comment | The author applies it. The reviewer may verify the result. |
| A reviewer directly edited the issue, PR body or files, even for a typo | End that role, record the transition and obtain a fresh eligible reviewer. Discard reliance on the prior verdict and preserve all findings. Material contributions also incur permanent exclusion. |
| History is ambiguous or all configured reviewers are excluded | Stop. Record exclusions and missing evidence. Escalate to the maintainer. |

On escalation the maintainer may select a qualified uninvolved third AI
tool meeting the isolation and tool rules, select a qualified independent
human (including the maintainer if eligible), or defer. No one may waive
required independence. Resolve uncertainty before proceeding.

**Missing legacy history only.** After checking all available revisions,
if incomplete legacy contributor history is the sole uncertainty, the
maintainer’s explicit selection of a reviewer for that artifact is sufficient
and final. Preserve the gap and selection in the existing attended handoff.
Selection establishes eligibility for this review without establishing past
non-involvement. Otherwise keep the hold. Never clear a known contributor,
an unresolved alias, self-review, compromised isolation or another blocker.
If later evidence establishes involvement, stop relying on that review.
Apply the [tool families](../../governance/tool-families.v1.json) across
all contributions. Reviewers comment and the author edits.

**Selected prior author (Base issues only).** After a documented author
transfer, the maintainer may explicitly select an earlier AI author for
one revised issue. That tool remains excluded from ordinary independent
review. Its isolated review may satisfy the issue checkpoint by exception
only under the [selection procedure](../github-workflow.md#selected-prior-author).
The tool must belong to a different family from the current author and
must have neither contributed to nor edited this revision. Preserve the
full history and every finding. Unknown aliases and missing history
cannot establish this exception. Never apply it to a PR or self-approval.

This is a separate route through §§6.2–6.4, not an override under §14.3.
The same review loop, budget, freshness, findings and authorization rules
apply. Record the decision before review and the actual result separately
under §13.3. Verify both before personal Ready and again at directed
start. Stop on doubt, changed inputs, revocation or expiry. Neither
selection nor an earlier advisory assessment grants approval.

**AI isolation.** An AI reviewer must be separate from the author and planner. It starts a genuinely new session with no access to the author's transcript, session state, or persistent authoring memory. It reads only the issue, the repository and code relevant to the issue, the active decisions, and the repository's review rules. A fork or subagent inheriting the author's context is not independent.

The approved repository-configuration requirement supports `fresh-session` and `different-tool`; exact future keys/interfaces belong to [package 3](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). The Base profile states actual role bindings and defaults. Other supported projects may reverse/select supported author/reviewer tools subject to their independence policy; no architectural two-vendor ceiling is imposed. Every verdict identifies the people involved and records tool, model and session identifiers for AI participants. If `different-tool` is configured and that tool is unavailable, the review waits or escalates to a maintainer; it never falls back to the same tool. A fresh session reduces anchoring on the author's reasoning; a different model can also reduce shared model blind spots.

Record the date, contributor identities, contributions, exclusions, handoff
decision and outstanding findings with the eligibility check. Bind it to
issue Type and fingerprint for issue review, or the full PR head, owning
issue number, contract fingerprint and slice for PR review. An ownership
transfer requires explicit maintainer approval. Preserve attribution and
comment with the previous and new authors, reason and authorization.

#### Attended handoff

The maintainer selects eligible first-party work. Decide whether independent
review is required under §6.5 before choosing how to exchange evidence.
For those independent reviews, default to a verified local relay only after
its own authorization and safety checks under [PLAN §4.1](IMPLEMENTATION-PLAN.md#local-pilot-and-exit).
Until then, or during an outage, use the tested manual handoff when safe.
Both transports follow the same contract.

| Participant | What crosses the handoff |
| --- | --- |
| Author requesting review | Repository, issue number, current Type, versioned fingerprint and exact revision, discussion, risk, authorization, eligibility history, applicable decisions, round and trusted rules at a full base SHA. For a PR include the slice, base and full head, diff and check evidence. |
| Independent reviewer | Return the same identifiers, date, §13.3 provenance, evidence and limits. Give each finding an ID, severity (blocker or optional suggestion under §9), location, rule, consequence and requested outcome. Return the applicable verdict (§§6.3 and 8.5), or state the reason to stop. |
| Attended author and returning reviewer | The author answers each ID with an authorized scoped correction and evidence or a reasoned challenge. Supply current revisions and prior findings to a fresh eligible reviewer for verification. Preserve unresolved items and require explicit dispositions. |

Use fresh isolated sessions under §14.6. Never transfer an author transcript.
A trusted operator checks the result against the current inputs and records
the review through §13.1. Preserve separate issue and PR counts starting at
one, each with a three-round default and only §6.2 step 6 extensions.
A transport change neither consumes a review by itself nor resets its count.
Stop at a valid verdict or escalate on dispute, changed scope, stale or
malformed evidence, exhausted limits or an unavailable qualified reviewer.
Recheck eligibility and pins before resuming. A verdict cannot confer Ready
or merge authority.

<a id="62-issue-loop--decided"></a>
### 6.2 Issue loop

1. The planner reconciles discussion and maintainer decisions under §5.4 and completes the issue contract and slice plan in Triage. The reviewer checks for omissions and contradictory instructions, including comments added before Ready.
2. Check and record §6.1 eligibility. A separate reviewer evaluates scope, acceptance criteria, impact map, evidence, security, risk, existing decisions, and contradictions.
3. The author replies to every finding with a fix/evidence or a challenge and rationale.
4. The reviewer verifies each response. It marks a finding addressed only when its evidence is sufficient; disputed findings go to the maintainer.
5. The reviewer posts new findings discovered during revision. The author responds and the loop continues.
6. <a id="round-limit"></a>Count the initial evaluation as round one. The repository-configured limit (default three) remains the default. When that limit is reached with findings open, the maintainer may extend the loop only if every open finding is a bounded correction or evidence check the reviewer can recheck within the granted rounds; if any finding needs a contract or scope change, do not extend and let the maintainer decide the findings. Grant one or two rounds at a time, up to two extra rounds per loop in total, and apply the eligibility test to every extension. An extended round checks only the recorded findings and the edits that address them, not the whole issue. Before the next round starts, record on the issue or PR the rounds granted, the new limit, and why each open finding is bounded. Disputes still go to the maintainer. Findings still open at the final limit go to the maintainer; no extension, timeout or exhausted limit implies approval.
7. New and Backlog/Triage issues require a current independent Ready verdict. Apply the [existing-set transition](#existing-set) and [amendment rules](#54-returning-to-triage). Every PR still completes its independent loop.

<a id="63-verdicts-and-staleness--decided"></a>
### 6.3 Verdicts and staleness

Verify the §6.1 role record against the current author and history. A reviewer who became a contributor must be replaced under §6.1. For a §6.1 selection, recheck the exact body and decision as well. The verdict names the contract fingerprint, reviewed issue Type, result, findings, author/reviewer provenance, and date. A changed fingerprint stops reliance on the verdict unless every intervening edit has verified §5.4 continuity. Material changes and Type changes always stale it. Source evidence is not part of the fingerprint: a reviewer or maintainer records whether new evidence materially changes the approved contract or plan, and §5.4 governs a return to Triage. **Freshness.** The Ready freshness period defaults to 30 days and must be repository-configurable under [package 3](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). This is a target capability, not a shipped manifest-key claim. Pure metadata/comment edits do not stale a verdict. For expiry and the [existing set](#existing-set), see [§6.4](#64-ready-approval).

<a id="64-ready-approval--decided"></a>
### 6.4 Ready approval

The maintainer owns the Ready transition. An agent may set Ready only for an issue in a named batch, when the gate in [§14.7](#147-human-approval-gates) allows it and every condition there holds. Agents record Triage, In Progress and In Review only as authorized by §5.2. They never set Done or post overrides. Later automation may apply the same deterministic gate after its writer is decided. A materially changed contract returns to Triage under §5.4.

**Expiry.** Expired approval requires renewed review for issues outside §6's existing set; expiry alone does not re-review that set. Its maintainer Ready is preserved only under the stated transition, never inferred from silence or relabelled an independent verdict.

For the §5.2 transition, [ADR-0004](../decisions/0004-personal-ready.md)
preserves separate implementation direction. An eligible personal Ready
needs no repeat confirmation. Delegated or uncertain evidence needs the
[attended procedure](BASE-PROFILE.md#attended-confirmation-for-issue-start).
The §13 record distinguishes reliance on policy from an attended answer
and identifies the event, contract, review basis and any delegation record.

### 6.5 Base review routing

The [routing decision](#proposals-and-authority)
changes Base only. Until [activation](IMPLEMENTATION-PLAN.md#activation-and-rollback),
apply §§5–6 and 8 as written, including the existing-set transition and
independent review of every PR. This includes the [policy bootstrap](IMPLEMENTATION-PLAN.md#activation-and-rollback) and the prerequisites for activation.
Merge, a calendar date or an available tool cannot activate routing.

After activation, the following rule replaces only the universal requirement
for an independent verdict in §§0, 3–6, 8–9 and 13 for eligible Base work.
Retain the two issue and PR checkpoints. Apply the rule at each checkpoint
and before merge. Keep already required reviews in flight. Never backfill a
verdict or use this change to waive a finding.

1. The author plans, implements, validates and self-reviews every issue and PR.
   For issue review record Type and contract fingerprint. For PR review
   record the issue number, versioned issue fingerprint, delivery slice and
   full head SHA. At both checkpoints record risk and rationale, rule
   version, checks and results,
   open findings, tool, model, session and date. Link the evidence in a short
   summary. Reassess the actual diff, including paths and behavior.
2. **Mandatory independent review.** Automatically request fresh independent review
   of both issue and PR for High risk or any change to policy, enforcement,
   security, credentials, trust, installers, release integrity, workflows or
   rulesets, destructive behavior or breaking contracts. Preserve both urgent
   loops (§4), external review (§19.5) and all mandatory maintainer reviews
   for security, trust, credentials, installers, workflows, rulesets, release
   and MCP paths. Required reviewers follow §§6.1–6.3 and
   8.5–9 with separate three-round defaults and bounded extensions. The author
   answers every finding and requests verification. Use attended requests if
   the relay is unavailable or not authorized. Stop if a required reviewer
   is unavailable.
3. **Self-review alone** suffices for Low or bounded, reversible Medium work
   with passing deterministic checks and no stricter trigger. Explain the
   boundary, reversal and why the checks cover the change. Record an explicit
   self-review result in place of the independent verdict at each eligible
   gate. Never use the independent verdict format or invent reviewer identity.
   Before activation, delegation requires independent review. After verified
   activation, the operator checks the applicable review at each checkpoint.
   Eligible self-review satisfies only that review requirement. Apply every
   separate direction, permission and protection in §14.7.
4. For other Medium work require independent review. Stop on missing evidence,
   stale inputs, mixed authorship or uncertain eligibility. Resolve authorship
   under §6.1 before independent review, including its limited rule for missing legacy history. No contributor can review
   their own work independently. Escalate ambiguity and disputes to the
   maintainer. Only the maintainer can lower risk or grant an exception within policy. Required independence cannot be waived.
5. If scope or risk grows, pause implementation or merge, escalate and
   obtain any missing independent issue review before proceeding to PR review.
   Changed intent returns through §5.4 for a new contract and renewed Ready.
   Material amendments require independent reapproval under §5.4 even
   after activation. Resume only after explicit direction. Recheck current inputs under §§6.3 and 8.5.
   Refresh integration and check evidence even when the reviewed content holds.

#### Starting work after issue self-review

Keep independent review until activation. For an eligible issue start,
verify the [reviewed switch and decision](BASE-PROFILE.md#issue-self-review-evidence)
on trusted main. Only an eligible case with current rules, approval and
expiry can use self-review. Enablement and suspension take effect on merge
so the review route follows the same boundary as the other settings.
The switch grants no authority to set Ready, start work or merge.

For a new, unchanged issue with one author and one current self-review,
the maintainer checks eligibility, identity, scope, reversal, findings and
passing deterministic evidence before personally setting Ready. A shared
login cannot establish identity. The maintainer directs implementation
once in interactive chat for the named issue. The agent verifies that
direction and the discussion, [checks readiness](../github-workflow.md#checking-a-self-review)
and runs `basectl gh issue start <number>`. The command rechecks evidence
before writing. Verify the result and record public evidence on the issue.
Keep chat private. An unambiguous personal Ready needs no terminal step.
When the gate permits delegation and the personal event is uncertain,
only the maintainer may confirm that personal event at a trusted terminal.
For delegated Ready apply §14.7 as well. Exclude only the one verified
action receipt from discussion. Never use confirmation to repair a
missing or invalid delegation record. Start still needs separate direction.

Stop on drift, holds or later discussion. Ask the maintainer in chat only
about the exception and recheck before proceeding. Require independent
review for uncertain eligibility, additional comments or stricter triggers.
Preserve independent and historical procedures. Assess the PR separately.

## 7. Risk tiers and priority

<a id="71-risk-tiers--proposed"></a>
### 7.1 Risk tiers

Use **Low, Medium, High** to choose review intensity and maintainer involvement. Risk tier is an organization-wide issue field, required at Ready in every repository whose field-source setting is set (§10.2). The field has plain-language descriptions and examples; the author/planner proposes a tier from blast radius and reversibility. The independent reviewer may raise it; only a maintainer may lower it. The tier selects the gate that applies in §14.7, where an unknown or disputed tier counts as High. **DEFERRED:** per-area minimum tiers require pilot evidence that they are useful; the live field alone does not adopt floors.

**Decided field conventions — RD3–RD4 and R3-D1.** These apply wherever the repository's field-source setting is set, including rollback mode. Risk is required at Ready. A value set for an issue's Ready contract is a review-intensity assessment, including an in-flight issue approved again after returning to Triage and an issue later closed as Not planned or Duplicate. The following classes identify the *other*, record-only values, which readiness, reports, metrics and pilot analysis (including area-floor evidence) do not use:
- issues closed before the repository's cutover; the exact Base cutoff is in the profile;
- the documented in-flight cutover population (Base's 26-issue record is linked from the profile);
- issues closed as Not planned or Duplicate;
- other values set when or after close, identified by the cleanup evidence or the closing assessment comment.

A genuine Ready-contract assessment remains usable after later closure; being in one of those issue groups does not override that assessment. Preserve the value's source, assessment/closure times and Ready-versus-record-only provenance.

For a missing tier on a closed issue, assess the merged PRs' changed scope under blast radius and reversibility, highest applicable tier first:

| Tier | Scope |
|---|---|
| High | Trust, secrets or security behavior; release/publish/signing automation; install/upgrade/bootstrap paths; one-way GitHub-metadata or file-format migrations; a breaking change. |
| Medium | Other shipped product code or CI gates. |
| Low | Documentation, tests, comments, other non-release CI, or an assessed issue that shipped no change (Not planned/Duplicate). |

A missing value never defaults to Low. [Package 27](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) applies this once to its closed population; thereafter the maintainer assesses missing Risk at close under §5.2. Path classification also checks explicit breaking/release-note, migration/rollback and security-behavior evidence; unavailable/conflicting evidence needs judgment. The cleanup owner publishes every High, every judgment/conflict and a recorded Medium/Low sample for the maintainer's check before writes. Historical assessments are record completeness, not evidence of review intensity before implementation.

<a id="72-priority--decided"></a>
### 7.2 Priority

Use **Urgent, High, Medium, Low** only for scheduling urgency; these values create no response-time or service-level promise. Package 8 maps the current Project values P0→Urgent, P1→High, P2→Medium and P3→Low, preserving meaning and recording before/after counts. The issue field is authoritative after a repository's migration; the repository's field-source setting governs the transition and rollback (§10.2).

<a id="73-priority-and-risk-are-independent--decided"></a>
### 7.3 Priority and risk are independent

Priority describes when work should happen; Risk describes review and safety treatment. Low priority may still be High risk, and Urgent priority may be Low risk. Neither field is copied to PRs.

## 8. Pull requests

<a id="81-issue-to-pr-relationship--decided"></a>
### 8.1 Issue-to-PR relationship

Every PR has exactly one owning issue and declares one planned slice. One PR per issue remains the normal case. An approved issue may have several PRs when its plan enumerates the slices and evidence. A PR must not silently introduce unplanned scope. Other resolved or duplicate issues receive non-owning traceability and explanatory cross-links; close them only after verified resolution, never as additional owning associations.

<a id="82-linking--decided"></a>
### 8.2 Linking

Use exactly one owning association in the PR description. Check all applicable exceptions before using the default.

1. **Delegated merge.** A PR that an agent will merge under [§14.7](#147-human-approval-gates) always uses `Part of #N`, even for a single-PR issue. `Fixes` would close the issue and set Done, which stays with the maintainer.
2. **Multiple PRs.** For a multi-PR issue, every PR, including the last, uses `Part of #N`. None uses `Fixes` because an early merge must not close the issue while other slices remain. The maintainer closes it when all slices satisfy [§5.2](#52-status-derivation-and-ownership). Later automation may do so.
3. **After-merge acceptance.** If acceptance needs the merged change, use `Part of #N`. The maintainer closes the issue after accepting that evidence (decision of 27 November 2026).
4. **Single PR by default.** With all required evidence available before merge and no exception above, use `Fixes #N`.

**Replacement and references.** A superseding PR links the same issue and slice and states which earlier PR it replaces. `Refs #N` provides non-owning traceability only. It counts toward neither delivery, closure nor Status and cannot indicate partial delivery of the owning issue.

**Native linkage after merge.** After a one-PR `Part of #N` PR merges, whoever records the after-merge evidence links the merged PR to the issue in its Development section or with `addCloseIssueReferences`, and confirms that the issue is still open. Never link an open PR for this step: merging a linked PR into the default branch closes the issue before the maintainer can accept that evidence. Linking does not authorize the evidence agent to close the issue or change Status.

**Finding associated PRs.** In this design, a PR is linked to an issue when its description declares the sole owner with `Fixes #N` or `Part of #N`. A `Part of` reference alone creates no GitHub link: it appears as a cross-reference in the issue's timeline, not in the Development section or the Project's "Linked pull requests" field. A check that uses linked PRs reads both kinds. A timeline cross-reference only finds candidate PRs; the PR's description decides whether it is linked.

<a id="83-draft-and-review-state--decided"></a>
### 8.3 Draft and review state

Individual PR reviews can start before the issue reaches In Review.
Apply the [whole-issue rule](#52-status-derivation-and-ownership) to all
required slices. If a PR returns to draft or coverage otherwise regresses,
the authoring agent records In Progress while work remains authorized.
The separate Project queue remains the canonical maintainer view; PRs are not Project items.

<a id="84-pull-request-template--decided"></a>
### 8.4 Pull request template

The [PR template](../../.github/pull_request_template.md) and [manifest](../../base_manifest.yaml) define six default headings. Follow [PR Body Sections](../github-workflow.md#pr-body-sections) when preparing a body.

1. **Summary** explains the change and why it matters.
2. **Issue** names one owner and the planned slice. Apply all [§8.2 association rules](#82-linking), including the exceptions to automatic closure. Leave Project fields on the issue.
3. **Plan and acceptance trace** maps the slice to the criteria and explains deviations and decisions.
4. **Impact and evidence** covers all ten §12.10 categories in order. Give destinations and evidence or explain each absence of impact. Keep validation commands, results, acceptance mapping, bug regression proof and justified exclusions together in category 6. Identify demos and examples in 7, link applicable decision records and their index in 9, and put the release entry or reasoned `none` and the breaking/action-required marker in 10.
5. **Risk, rollback and reviewer notes** covers mitigations, rollback, where to start, what remains unverified and the link to author review evidence. Use `Not verified: nothing` when all relevant behavior was checked.
6. **Authorship** identifies one accountable author and includes one `Assisted-by` line per AI assistant or `Assisted-by: none` for human-only work (§13.3).

For direct `.ai-context/**` changes, the manifest also requires **AI Context Impact**. Include conditional sections yourself in an explicit body. Routine issues and PRs need no separate AI-context assessment, checkbox or no-impact explanation. Keep normal documentation and governance evidence. §12.9 governs retained files pending separate retirement or cleanup.

<a id="85-review-comments-responses-and-approval-freshness--decided"></a>
### 8.5 Review comments, responses and approval freshness

1. **Select the reviewer.** Check [routing](#65-base-review-routing) for the PR first. Apply [§6.1](#61-roles-and-reviewer-independence) to the PR independently of issue authorship. Reviewers comment only and never push fixes or edit the body.
2. **Discuss.** The reviewer posts actionable findings as review threads. The author responds to every thread with a fix/evidence or a challenge and rationale.
3. **Confirmed fix.** Once the reviewer verifies a fix, the reviewer replies exactly: `Fixed at <full-head-SHA>`. Only after that confirmation may the author agent resolve the thread; the author agent then resolves it. The author must not resolve an unconfirmed finding.
4. **Withdrawal.** If the reviewer withdraws a finding, the reviewer replies: `Withdrawn at <full-head-SHA>: <reason>`. The author may resolve it after that explicit withdrawal.
5. **Escalation.** The maintainer resolves directly only when overriding a finding and records the rationale. Resolution is not a substitute for evidence. Unresolved disputes go to the maintainer, as do findings still unresolved at the final round limit. PR loops may be extended only under the eligibility, cap, scope and recording rules in §6.2 step 6; an extended PR round checks the recorded findings and their fixes, not the whole PR.

When author and maintainer share an account, the maintainer audits resolution
evidence. Before a delegated merge, the merging agent makes this check and lists
the threads, and the maintainer audits them afterwards (§14.7). Account identity cannot distinguish an author action from an override.
The configured reviewer identity changes only after verified configuration and
operation readback (§13.1; actual Base bindings are in the profile).

**Check the head.** The reviewer verdict includes `Verdict: Approved at <full-head-SHA>` and §13.3 provenance. A new code push needs fresh review at the new head. A base-only update may get full-head re-verification without consuming a round only when all three tests below pass.

1. `git range-diff`, using recorded old/new base and head SHAs, shows each non-merge PR commit unchanged.
2. Each introduced merge commit is a base-update merge on the PR's first-parent chain and its second parent is an ancestor of the updated base.
3. The patch emitted by `git show --format= --remerge-diff <merge-commit>` is empty for each such merge.

Any other merge, uncertainty, hand-written conflict resolution or code change requires a full review round. Record re-verification and evidence separately from the round ledger.

**Which requirements were reviewed?** Bind every PR verdict to the owning
issue number, versioned issue fingerprint, delivery slice and full PR head
SHA. On each affected PR record the human decision link, prior and current
issue revisions, chosen path, slice, head and follow-up. List changes needed
to code, tests and evidence or justify no change. Check all four identifiers
before reliance and merge. Missing or unverifiable evidence blocks merge.

An unchallenged lightweight correction preserves prior coverage through
§5.4. Record the continuity chain on the PR and keep its prior review
linked to the original fingerprint. Notification alone never establishes review of new requirements.
Require the reviewer to acknowledge the applicable revision when reviewing
amended requirements. A material amendment requires fresh independent PR
review even for a previously approved, unchanged head. When both change,
review the revised issue first and then the current head. Apply the head
rules above independently to code changes.

**Which round comes next?** Keep issue and PR counters separate. Continue
with the next PR round for the same slice and substantially unchanged
implementation. Only a materially changed delivery outcome or substantial
rework permits a restart at round one, and only with explicit maintainer
authorization for that restart. Preserve all ledgers, responses, open
findings and threads. Editing alone never resets a counter. At an exhausted
limit stop for §6.2 step 6 unless an eligible restart is expressly granted.
A restart never closes a finding or grants extra rounds on the old review.

**Review validity (D5).** Unrelated target-branch changes alone do not invalidate
independent review of unchanged approved PR content. Verify the actual current
head and reviewed content under the exact-head/base-only rules above; material
changes require re-review. Do not manufacture a change record when no applicable
change occurred. Still record every mandatory verification, review, provenance
and non-PR acceptance item truthfully. Review validity does not establish merge
readiness: current integration, merge-result/check freshness and applicable
validation remain required under §8.6. An unchanged approved head alone does
not establish a valid fresh merge result.

<a id="86-merge-gate--decided"></a>
### 8.6 Merge gate

1. **Review.** Unless [§6.5](#65-base-review-routing) authorizes a recorded self-review, every PR requires an independent current-head `Verdict: Approved at <full-head-SHA>` before merge. The existing-set issue transition in §6 never waives the PR loop. Extensions follow [§6.2 step 6](#round-limit).
2. **Integration.** Before merging, the maintainer checks the current-head verdict or eligible §6.5 self-review, every finding response/resolution, current integration, the actual merge result and check freshness, required validation, documentation impact and any escalations. Unchanged approved content does not excuse stale merge/check evidence.
3. **Authority.** An agent may merge only for an issue in a named batch, when the gate in [§14.7](#147-human-approval-gates) allows it. It makes the same checks and meets every condition there. No agent enables auto-merge.

**GitHub enforcement.** Required approving reviews remain **0** during Stage 1 and through the later comment-only App pilot. Do not use formal App APPROVE or REQUEST_CHANGES reviews until a ruleset test and a new maintainer decision establish their behavior. Required conversation resolution should be enabled through a separate, reviewed branch-policy change. Until that change is live, it is a manual gate rather than an asserted GitHub enforcement. The required approval count must not be raised as a substitute.

For Base, the agent verifying each merge owns the
[attended cleanup attempt](../github-workflow.md#cleaning-up-one-pr), even
when other slices remain open (§8.3). If no agent handled the merge, the
next attended session checks outstanding cleanup before handoff. This duty
grants no merge or issue-completion authority. The
[Base profile](BASE-PROFILE.md#current-command-and-platform-boundaries)
controls when verified removals may proceed without separate approval.

<a id="87-project-fields-and-linked-prs--decided"></a>
### 8.7 Project fields and linked PRs

Issues are the canonical records. Priority, Effort, Risk tier, Start date and Target date live in issue fields; Status, Area and Initiative remain Project fields. During migration or rollback, the repository's field-source setting controls which Priority and Effort values `basectl` and Project Intake use (§10.2). Milestone is native issue metadata, not a Project field to copy. Do not create PR Project items or copy issue fields onto PRs. Use GitHub's native linked-pull-request view and issue relationships. A PR retains its title, author, branch, checks, review state, slice identifier and release evidence.

`Part of` association is description-based, even before native Development or
Project-column visibility exists (§8.2). The profile records Base's accepted
multi-PR dashboard gap and one-PR after-merge-link requirements.

## 9. Reviewer rule sets

The [v1 reviewer map](../../governance/rules/README.md)
pairs each review with its rules and prompt. Use one trusted base
revision for the whole set. For both issue and PR reviews, R4 requires
finding IDs and a distinction between blockers and optional suggestions.
Any finer severity scale remains a proposal.

<a id="91-issue-reviewer--proposed"></a>
### 9.1 Issue reviewer

The issue reviewer checks the current Type and contract, testability, delivery slices, documentation dispositions, security/privacy, risk, current docs and decisions, and consistency with the repository's product principles. It cites evidence.

Compare the proposed approach with the affected area boundaries, active
[decisions](../decisions/README.md) and relevant existing implementations.
Would the change add another place to maintain the same rule? For example,
a command that copies a shared validation check can miss the next correction.
Identify which callers would then accept different inputs. Check whether
a distinct contract justifies a separate path.

These duties apply to both §6.1 transports. Use the trusted base's
[versioned rules and prompts](../../governance/rules/README.md).
They grant no authority to run a hosted reviewer or additional agent.

Keep finding identifiers stable across author responses and manual transfers.

<a id="92-pr-reviewer--proposed"></a>
### 9.2 PR reviewer

The PR reviewer checks the issue and slice, changed code and tests, documentation and decision fold-back, release-note line, security, and validation evidence. Changed paths may trigger specialist passes, but they produce one consolidated review and share one round count. There is no separate AI-context reviewer pass (Appendix F B11). The verdict must include the reviewed head SHA and provenance. Apply §6.1 to every reviewer. AI reviewers need a fresh session and `different-tool` where configured.

Check the actual diff against those boundaries and decisions. Trace effects
on affected consumers, including callers outside the changed files. Check the rationale
and consumer impact of an approved boundary change before treating a
difference as drift. If the diff broadens scope or raises risk, pause and
reassess under §§5.4 and 6.5.
Until §6.5 activation, every PR requires independent review. Preserve all
applicable maintainer decisions.

These duties apply to both §6.1 transports. Use the trusted base's
[versioned rules and prompts](../../governance/rules/README.md).
They grant no authority to run a hosted reviewer or additional agent.

<a id="93-review-discipline--decided"></a>
### 9.3 Review discipline

Apply the architectural checks at both checkpoints in self-review and
independent review wherever each applies. Cite specific repeated
logic, competing abstractions or new coupling and explain the cumulative
effect. Check for documented reasons to depart from an existing approach.

For consequential changes, the author challenges the proposed solution
using existing review evidence.
What simpler approach or shared implementation could work? What could
fail outside this change? Explain what was checked and what evidence
would change the conclusion. Reviewers test those assumptions against
the affected code, decisions and consumers. Keep the check proportionate.
A typo needs no invented alternative. This adds no field, review round
or repository-wide scan.

Before adding procedural instructions to a prompt, check whether an
existing command can be reused or extended. Consider frequency, the
consequences of failure and the cost of maintenance (§2.1). Prefer a
compact result with details on demand. Keep judgment and authorization
with the responsible person. A one-off task needs no new tool.

Findings state the observed condition, evidence, consequence and requested outcome. Follow §8.5 for the complete thread-response, verification, withdrawal, resolution, override and escalation procedure, including its evidence requirements and round limits.

<a id="94-coding-and-architecture-standards--decided"></a>
### 9.4 Coding and architecture standards

Existing language-specific and architectural rules remain in their canonical standards documents. Review prompts link to those sources; they do not copy mutable standards into every issue or PR.

## 10. Metadata: fields, areas, initiatives, labels and relationships

<a id="101-github-metadata-responsibilities--decided"></a>
### 10.1 GitHub metadata responsibilities

| GitHub feature | Canonical purpose | Base use |
|---|---|---|
| **Issue Type** | Classifies the kind of work | Native `Task`, `Bug`, `Feature` today; assess any additional types only through a separate migration. |
| **Project fields** | Operational tracking and per-repository workflow | Status, Area and Initiative. Priority and Size remain here while a repository's source setting is unset or as rollback fields under §10.2: Stage 4 repositories keep them for one release, while Base Project #10 deletes them before the first release that ships its cutover. |
| **Issue Fields** | Organization-wide structured metadata on issues | Priority, Effort, Risk tier, Start date and Target date. All five fields are Public and pinned to every Issue Type. Each repository's `.github/base-project.yml` selects which source `basectl` and Project Intake use; see §10.2. |
| **Labels** | Cross-cutting tags and repository workflow signals | Exactly one category label selects the branch prefix (§4.5). Other labels such as `good first issue` and `help wanted` remain plain labels. |
| **Milestone** | Release planning | Native issue milestone; not copied to PR Project fields. |
| **Relationships** | Work hierarchy and dependencies | Use sub-issues for real decomposition and native blocked-by relationships for dependencies; do not use labels as a substitute when native relationships fit. |
| **Linked PRs** | Delivery navigation | Native issue-to-PR relationship; no issue fields copied onto the PR. |

<a id="102-field-meanings-and-current-schema--decided"></a>
### 10.2 Field meanings and current schema

| Field | Home and source | Values and meaning | Required |
|---|---|---|---|
| **Priority** | Issue field after the repository selects it; Project field while unset or in rollback | Urgent, High, Medium, Low. Scheduling urgency, independent of risk. Migration: P0→Urgent, P1→High, P2→Medium, P3→Low. | At Ready, from the repository's configured source (§4.4). |
| **Effort** (replaces Size) | Issue field after the repository selects it; legacy Project field while unset or in rollback | Tiny, Small, Medium, Large. Relative implementation effort. Migration: T→Tiny, S→Small, M→Medium, L→Large. | At Ready, from the repository's configured source (§4.4). |
| **Risk tier** | Issue field | Low, Medium, High; Ready-contract assessments versus record-only values follow §7.1. | At Ready; the maintainer supplies a missing tier at closure in configured repositories (§5.2). |
| **Start date** | Issue field | Optional date; `basectl gh issue start` fills it only when empty, before PR work. One-time historical conventions below. | No. |
| **Target date** | Issue field | Date for a real commitment only. | No. |
| **Status** | Project field | Work lifecycle and ownership defined in §5. | Per §5. |
| **Area** | Project field | Responsibility classification defined in [§10.3](#103-areas-labels-and-views). Shared defaults are in `cli/python/base_github_projects/project_model.py`; repository-specific additions and issue defaults are in `.github/base-project.yml`. | At Ready. |
| **Initiative** | Project field | A multi-milestone effort with a durable initiative document. | No. |
| **Milestone** | Native issue milestone | Repository-local release or planning window. | No. |
| **Issue Type** | Native issue Type: Task, Bug, Feature | Classifies work; it is not a category label. | At Ready. |


The per-repository source transition is explicit: an unset source keeps legacy
Project Priority/Size and reads no Risk/dates; issue-field mode reads Priority,
Effort, Risk and dates from issues; rollback mode reads Priority/Effort from
Project fields while Risk/dates remain issue fields. Only Priority/Effort have
two possible homes. Do not auto-detect, write both homes or switch repositories
in bulk. Require Risk at Ready in either configured mode.

Migration exports a reversible before-state, copies mapped values for open and
closed items, reads back every result and compares counts before switching
sources. Stage 4 repositories retain hidden renamed Legacy fields for one
release, then use export-first retirement. Base's completed cutover and special
Legacy deletion condition are in the profile/PLAN; do not rerun them. The full
authorized rollback recipe has one operational home:
[Rollback after issue-field migration](../github-workflow.md#rollback-after-issue-field-migration).

Start date stays optional and issue start fills it only when empty before PR
work. The one-time [Start date backfill](BASE-PROFILE.md#metadata-and-current-sources) and its metric exclusions are in the profile;
later closures receive no Start date backfill. Closed-issue field writes retain
§5.2's no-defaults/direct-field restriction. Future removal of the legacy source
path waits for all migrations and the prior release's deprecation note (PLAN).
Status-order work remains separate from issue-field migration.

<a id="103-areas-labels-and-views--decided"></a>
### 10.3 Areas, labels, and views

An **Area** is a cohesive, relatively enduring logical responsibility within the
product or engineering system. This definition governs the Project Area field
and the responsibility boundary it represents. Unlike an Initiative (§10.2),
which groups work toward an objective across milestones, an Area identifies a
lasting responsibility. It connects issue classification, architectural
decomposition, design-document ownership (§12), agent context selection and
impact analysis/review. Before changing work within an Area, read its active
decisions and current design (§11.4); the Area thus guides context selection.
Informal or documentation uses of “area” (§§4.2, 7.1 and 12.2) remain descriptive;
they need not name a configured option or create a new classification field.
A primary Area never limits impact analysis to that Area.

**Qualification.** An Area must meet all five criteria:

- **Coherence:** its constituent responsibilities serve a recognizable common
  purpose.
- **Distinctness:** its primary responsibility does not substantially overlap
  another Area's primary responsibility.
- **Appropriate granularity:** do not elevate a subordinate concern into a peer
  Area when an existing Area adequately covers it. Split only when independently
  coherent boundaries materially improve understanding, change management or
  governance.
- **Clear boundaries:** state scope and exclusions in the current
  [architecture boundary record](../design/development-governance.md#area-path-map) or its
  approved successor, following §12.6's Purpose/Boundaries content. The
  [Area designs](../architecture.md#area-designs) use that template. [Package 11](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk)
  retains ownership of the shared path-map implementation.
- **Explicit relationships:** identify dependencies and interactions with other
  Areas.

Conceptual independence does not require operational independence: logical
parts can depend on each other. Legitimate interaction differs from overlapping
primary ownership. Connectivity alone does not establish cross-cutting scope;
a narrow provider may have many consumers. Horizontal responsibilities can
span several Areas: Security & Trust can qualify when its primary responsibility
is distinct from neighbouring Areas, even though its requirements and
interactions reach them. Vertical/horizontal characteristics are a spectrum,
not an axis, score or additional metadata.

**Vocabulary-change dispositions.** For later proposals, use the qualification
criteria to justify each affected existing option and proposed target, without
requiring dispositions for the unaffected catalog:

| Disposition | Required justification and handling |
| --- | --- |
| **Keep** | The existing name and purpose still represent a qualified, coherent responsibility. |
| **Clarify** | Improve wording or exclusions without changing meaning; show that previously classified work still fits. A description clarification alone needs no new option. |
| **Add** | An enduring responsibility meets all five criteria and is not adequately covered by existing Areas. A new command, language, directory, tool or initiative alone is insufficient. |
| **Rename/replace** | Use a clearer name when the current name is misleading or ambiguous. A substantial boundary or meaning change is a replacement, not a clarification. Apply add-and-retire, never an in-place rename or semantic repurposing; explicitly map open items and preserve closed history under the approved migration contract and the safeguards below. |
| **Merge or split** | Merge when distinctness is no longer justified; split only when independently coherent boundaries materially improve understanding, change management or governance. Represent the change using keep/add and retire dispositions with explicit remapping, never silent repurposing. |
| **Retire** | The responsibility no longer exists as a distinct Area, is redundant or is adequately absorbed elsewhere. Approve and apply open-item mappings before retirement; preserve historical classifications and retain the old option by default. Exceptional physical deletion requires explicit authorization and the export/backup/rollback safeguards below. |

Every later proposal to add, split, merge, replace or retire an Area explains
purpose, scope/exclusions, why existing Areas are insufficient where applicable,
overlap/subordination, dependencies or cross-cutting effects, and relevant
mapping, documentation and migration implications. Independent reviewers
evaluate that justification against these criteria. Normally, maintainer
Ready on an independently reviewed issue contract containing the justification
accepts the proposal (§6.4). If the contract explicitly defers concrete choices,
those choices require the prior-approval checkpoint defined in that issue's own
contract and recorded on the issue before implementation. Neither path replaces
Ready, independent PR review, the merge gate (§§8.6 and 14.7) or operational
authorization gates; no new approval mechanism is introduced.

These prospective rules apply to proposals outside the [Base Area remap](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) (package 22). They do not requalify
the current vocabulary, alter classifications or add gates to that remap's proposal
approval, renewed approvals or implementation. Its
[effective vocabulary and boundaries](../design/development-governance.md#effective-vocabulary-and-boundaries),
[historical options and replacement rules](../design/development-governance.md#historical-options-and-replacement)
and approved order of Area options remain unchanged, as do shared purposes and
[definition propagation](../repo-baseline.md#area-definitions-and-propagation).

Keep the existing shared/repository field catalogs until a reviewed migration;
do not duplicate them in new area/initiative files. The profile names current
machine-read sources. Package 22 owns the Base Area vocabulary and remap. Package 11 owns
the shared path-map implementation. Final catalog and initiative document
homes remain OPEN under O6/O7.

Labels are flat cross-cutting tags, not encoded fields: do not use namespace
prefixes/separators such as `type:`, `area:` or `kind/`. Keep GitHub's exact
`good first issue` and `help wanted` names. A migration first gives each open
issue an appropriate active native field. Conflicting Type values require human
Triage, not an automatic overwrite; unmatched labels/Areas remain until an
approved mapping exists. Stop assigning retired labels and remove them from
open issues while preserving closed history. Do not delete a label that would
erase historical associations, except the explicit bounded Base exceptions in
the profile.

For Project-option retirement, first move every open item to an active option.
Prefer retaining unused options as retired; if deletion is necessary, export
the complete item/value mapping and verify backup/rollback first. GitHub clears
deleted-option values on both open and closed items. A value remap is migration,
not retirement. Preserve per-repository Legacy retention and Base's specific
exception (§10.2/profile).

Use native blocked-by links for dependencies and sub-issues for real
decomposition. Do not create initiative parent issues as a retirement workaround.
An optional Initiative spans milestones and has a durable initiative document;
retire its value when that document is marked done. First-party hierarchy limits
and label mappings are in the profile. Public support is distinct from internal
Triage. O10 is resolved by the [accepted support record](#support-and-handoff).
[Community Support and Contributions](../community-triage.md) describes the
handoff into Base's canonical lifecycle without adopting it in other repositories.

**PROPOSED.** The [document and review owners](#delivery-owners) retain the `needs decision` escalation label/view and scratch
verification method as proposals only.
Disputes and loop exhaustion still require maintainer escalation (§6.2).

## 11. Decision records

**Development Governance.** Keep current behavior in this design while the
workflow is experimental. Create no new governance ADRs, skip capture prompts
and require no separate ADR acceptance, including for pending proposals such
as ADR-0006. Leave accepted records untouched pending reassessment.

The pause covers the v1.15 rollout and experience using it afterward. It has
no automatic end. Only an explicit maintainer decision after reassessment
can resume governance ADRs. Ready, start direction, review, safety and merge
controls remain in force.

The ADR procedures below and references to them elsewhere still apply to
other areas.

<a id="111-format-and-ownership--decided"></a>
### 11.1 Format and ownership

Use lightweight Architecture Decision Records (ADRs): one durable decision per record, with context, decision, rationale, serious alternatives, consequences, status, area, date, originating issue/PR and affected design documents.

For Base, use one Markdown file per decision in `docs/decisions/`. Assign
immutable sequential numbers across the repository. Use the
[template](../decisions/TEMPLATE.md) with both supersession fields and no
minimum length. The [chronological index](../decisions/README.md) links
active and historical records by number, title, date, area and status.
Verify and maintain it manually until a generator and comparison exist,
then edit the authoritative inputs and regenerate (§12.8).

<a id="112-lifecycle--decided"></a>
### 11.2 Lifecycle

- A new record starts as **Proposed** and does not authorize implementation.
- A maintainer explicitly accepts it during review. The same PR changes it to **Accepted** before merge; merge activates the decision.
- Accepted content is immutable. Correct a typo without changing meaning; a substantive change creates a new record linked to the prior one. Mark the prior record **Superseded** and link its successor. Only its status and successor link may change apart from meaning-preserving typos.
- A rejected or abandoned proposal is preserved as **Rejected** only if a maintainer accepts that historical record in a merged PR. An unmerged PR is not an archival record.
- If a decision must be settled before implementation, use a decision-only issue/PR first. Generating the index remains the automation target.

Explicit maintainer acceptance in the same PR makes the human decision
reviewable. This is the chosen lifecycle; it makes no universal-practice claim.

<a id="113-decisiondocument-impact-gate--decided"></a>
### 11.3 Decision/document impact gate

The issue plan says whether the change introduces, alters, or supersedes a durable decision. The PR includes the record when acceptance and implementation are coupled, or links the earlier accepted record when implementation follows. The reviewer checks its status and all affected documentation categories. An ADR explains why; area design and user docs state current behavior.

<a id="114-decision-capture--decided"></a>
### 11.4 Decision capture

When a conversation reaches a durable product, architecture or governance decision, the agent asks: **“This looks like a decision. Should I record it in [document]?”** At the end of a session that produced durable decisions, list any that remain unrecorded and the reason. Before changing an area, read its active decision records and current design document. The issue/PR train remains the approval path; the prompt is a capture aid, not authority to commit policy.

<a id="115-existing-decision-material--decided"></a>
### 11.5 Existing decision material

Record new consequential decisions under §11.1. Keep the
[earlier register](../../.ai-context/DECISIONS.md) live. Only its 22 December
context transition moves into [ADR-0001](../decisions/0001-legacy-context-maintenance.md).
Retain the source entry and reciprocal link. Revisit other candidates when
their area changes substantially and migrate only with maintainer approval.
Preserve source evidence and prior status. Initial governance formation
remains traceable through issues, PRs, Git and Version History. Apply §11 to
later consequential changes. Transient discussion does not become policy. Other tracked Base context remains
as frozen summaries or live navigation/prompts under §12.9; retention does not
require refreshing duplicate prose. Later removal follows the [retirement and cleanup gates](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk).

The three document transfers in §12.13 do not authorize a formation-history ADR sweep or
the broader corpus reorganization. PLAN assigns residual work and dependencies.

## 12. Documentation design

<a id="121-why-this-shape--decided"></a>
### 12.1 Why this shape

Separate content by authority and maintenance trigger. The PRD holds product
intent; area designs hold implemented architecture and contracts; code, types,
tests and comments hold implementation detail; decision records preserve why;
reference documents exact interfaces; guides support tasks. Release notes and
context exports are derived artifacts with different lifecycles (§12.2).

The integration to prove is the shared Area/path map and fold-back in each PR.
Keep conventional documentation usable if those automation mechanisms fail.

<a id="122-kinds-of-documents--decided"></a>
### 12.2 Kinds of documents

Sorted by **who may change it** and **how it stays true**. Adapted from Diátaxis (tutorials, how-to guides, reference, explanation).

| # | Kind | What it holds | Who changes it | How it stays true |
|---|---|---|---|---|
| 1 | **Intent (PRD)** | Problem, who it's for and not for, principles, non-goals, major capabilities, success measures. One per product. | Maintainer only. Agents propose. | Maintainer review; High risk; size check |
| 2 | **Design docs** | How one area works and what it promises. One per area, common template. | Agents draft; maintainer approves. | Fold-back in every PR; reviewer; drift check |
| 3 | **Decision records** | Why a choice was made. Short, numbered, frozen once merged. | Agents draft in the same PR; frozen on merge. | Check immutability and the manual index until generation (§11.1) |
| 4 | **Reference** | Commands, options, manifest fields, config samples. | Authors maintain it manually until that artifact has a verified generator/comparison path. | Verify against shipped help/schema/code; generate where practical (§12.8). |
| 5 | **User guides** | Getting started and task how-tos, by area. | Agents write. | Examples are tested |
| 6 | **Derived artifacts** | Release notes in `CHANGELOG.md`; context exports. | Maintain current release notes through their shipped/manual process. Base context summaries are frozen; only navigation, decisions and prompts stay live. | Review PR release lines; preserve current bundling and the §12.9 transition. |

**Outside the six:**

- **README:** the front door (§12.4).
- **Process docs** (GitHub workflow, release process, testing policy): belong to the governance area.
- **Code comments:** the non-obvious "why" at that spot only.
- **Issues and PRs:** the history of the work, never the source of current truth.

<a id="123-what-links-to-what--decided"></a>
### 12.3 What links to what

**Links point up, toward the why, and down, toward the details. Each fact lives in one place.**

- **PRD** (top): links down to each area's design doc.
- **Design doc:** links up to the PRD lines it serves, sideways to the decision records that shaped it, down to the reference for its commands.
- **Decision record:** links to the design doc it affects and the PR that made it.
- **User guide:** links to the reference for exact details instead of repeating them. Rarely links to design docs; users want how, not why.
- **Reference:** the bottom layer, generated where supported and otherwise verified manually (§12.8). Links to nothing.

Two paths: the **user path** is guide → reference; the **builder path** is PRD → design doc → decision records. The area ties both together.

<a id="124-readme--decided"></a>
### 12.4 README

**Its job is to orient and route, not to explain.** Four questions, in order:

1. **What problem does this solve?** Problem first, before any install command.
2. **Is it for me?** Who it's for and not for. Non-goals help.
3. **How do I try it?** The shortest path to a first success; points to the installation chooser.
4. **Where do I go next?** User guide, reference, design docs and PRD, release notes, contributing.

- **Must not contain:** full command lists, architecture explanations or feature tours; link to their canonical homes.
- **Protection:** belongs to the intent layer with the PRD; owned by the maintainer; any change is High risk. Small parts are generated (current version, latest release link). Quick-start commands are tested.

<a id="125-prd--decided"></a>
### 12.5 PRD

- **One PRD per product, a single short document** (about four to six pages, readable in fifteen minutes). No hierarchy: the area design docs already are the hierarchy below it.
- **Fixed sections:** the problem; who it's for and not for; principles; non-goals; major capabilities (roughly one per area); how success is measured.
- **What vs how:** the PRD says what and why at product level ("workspace commands never run untrusted code"). The design doc says how one area achieves it ("the trust preflight checks every selected project before running any") and links up to the PRD line instead of restating it. The reviewer flags restated PRD statements.
- **Safety valve:** a check flags the PRD if it passes the size limit. The first response is to move detail down into design docs. Only if it is genuinely all intent and still too long does it become a small folder, one file per section.
- The maintainer compares the current PRD with product intent before migration; code alignment alone does not establish intent alignment.

<a id="126-area-design-doc-template--decided-to-revisit-in-use"></a>
### 12.6 Area design doc template

Living documents: they describe **how an area works today**, only what is implemented. Based on **arc42**, trimmed to eight sections. Every section is always present, with "None" plus a reason where it doesn't apply.

| # | Section | Content |
|---|---|---|
| 1 | **Purpose** | What the area is responsible for; links up to the PRD lines it serves. |
| 2 | **Boundaries** | What is in and explicitly not in the area; which neighbouring areas own the rest. |
| 3 | **Concepts** | Key terms and ideas needed to understand the area. |
| 4 | **How it works** | Main flow and important parts, at design level, not code. |
| 5 | **Contracts** | What other areas and users rely on: commands, file formats, outputs, exit codes. Lasting "When …, then …" promises land here. Links to the reference instead of repeating it. |
| 6 | **Decisions** | Links to the decision records that shaped the area, each with a one-line summary. |
| 7 | **Known limits and open questions** | What doesn't work yet; what's undecided. |
| 8 | **Testing** | How the area's behavior is verified and where the tests live. |

- **No "alternatives considered" section.** Rejected alternatives live permanently in decision records. That's the improvement over the Google-style design doc, which describes a proposal and goes stale.
- **The key line is between How it works and Contracts.** "How it works" may change freely during refactors. A change to "Contracts" means something others depend on is changing: at least Medium risk. That lets risk tiers tell a refactor from a breaking change.
- The same template serves a small area and a large product; only the depth changes.
- Base retains [the architecture overview](../architecture.md) for interactions
  across Areas. It links to all fourteen [Area designs](../architecture.md#area-designs)
  in `docs/design/<area>.md`, each using the eight sections above.

<a id="127-user-guides-installation-and-faq--decided"></a>
### 12.7 User guides, installation and FAQ

- **User guides** are organized by area: getting started and task how-tos. Their examples are tested.
- **Installation** is the first section of the user guide. A short chooser at the top, then one page per path:
  - **Cold start:** the bootstrap script on a brand-new machine.
  - **Homebrew:** for machines already set up.
  - **Source checkout:** for contributors.
  The README's quick start points to the chooser, so install commands live in one place.
- **FAQ:** The [documentation index](../README.md) links to the root
  [FAQ.md](../../FAQ.md). Answer each question in one or two sentences
  and link to the topic guide that owns the details.
  - Audience: people **using or choosing** Base. If only a contributor would ask it, it belongs in a design doc or decision record.
  - Two kinds: user questions (link to the user guide); evaluator questions such as how Base differs from adjacent tools (link to the why-Base page).
  - A recurring question is a signal the guide is unclear: fix the guide, keep the FAQ pointing there.

<a id="128-reference-and-release-notes--decided"></a>
### 12.8 Reference and release notes

Command, option, manifest, configuration and JSON reference should be generated from authoritative help, schemas or code where practical. Until a generator and comparison check exist for that specific artifact, authors maintain it manually and each PR verifies changes against shipped implementation. A genuine generated artifact identifies its generator/version, inputs/schema or source revision, and a reproducible comparison method; do not claim ownership or prohibit hand edits before that path exists. Preserve existing manual and machine-read sources until reviewed replacements ship. The [generation work](#delivery-owners) covers markers, unprivileged reproducibility fixtures and staged enforcement. The [work-package crosswalk](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) keeps path mapping and drift checks separate from enforcement with a released pin.

Release-note assembly must consume reviewed PR entries and preserve the existing read-only extraction contract, whose shipped behavior is recorded in the profile. [Package 5](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) owns additive assembly. Keep PR-entry validation (package 7), release completeness (package 5) and decision-link checking (package 11) distinct. Release preparation may improve wording but cannot invent unrecorded changes. Every implementation PR supplies a user-facing release-note line or a reasoned none.

<a id="129-ai-context--decided"></a>
### 12.9 AI context

Base retains its tracked directory and current bundler, but duplicate summaries
are dated historical snapshots. PROJECT, STATUS, ARCHITECTURE and COMMANDS are
frozen. README and INDEX are live navigation; WORKFLOWS has live canonical
pointers and marked frozen prose. Keep DECISIONS live for earlier decisions (§11.5) and operational prompts tied to current canonical evidence.

Routine Base issues and PRs do not update frozen summaries, separately assess
AI-context impact, tick a context checkbox or explain no impact. Keep ordinary
documentation, decision, testing and review duties. The manifest's direct
`.ai-context/**` impact requirement remains, including for the transition PR.
Canonical sources win; frozen snapshots are not refreshed; correct live assets
only. Leave existing historical links untouched. A particular validation blocker
needs evidence and the smallest proposed exception; never exclude the directory.

Each file and exported Markdown/printed bundle/ZIP member carries a dated notice
that identifies its historical versus live content, source commit and current
canonical routes. Preserve unique material and the current export formats,
options, ordering, output selection and safety; list-files stays paths only.
Release preparation maintains canonical versions without synchronizing the two
frozen PROJECT/STATUS copies. No date/version boundary restarts that work.

[The Base profile](BASE-PROFILE.md#current-command-and-platform-boundaries) owns
this Base-specific interim split; it does not change other repositories' adopted
contracts. The decision to end routine context maintenance
is recorded in [Version History](#version-history) and the live decision register.

The earlier generated-export [proposals](#delivery-owners) are closed Not planned.
Their former installed-CLI, allowlisted-source, external-output and privacy/failure
constraints remain historical design evidence in those proposals and Git history,
not permission to implement a generator. The [retirement plan](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) covers dependency/compatibility
review and command retirement, targeting v1.16.0 only where stability obligations
permit. Keep the command working through the governance rollout. Repository and local
cleanup efforts wait for released and verified retirement plus migration of needed
decisions, prompts and consumers; a deprecation notice or merged/unreleased change
is insufficient. Ending routine maintenance neither retires the command nor removes retained files.
Retirement and cleanup each require separate approval.

<a id="1210-documentation-impact-and-drift-checks--proposed"></a>
### 12.10 Documentation impact and drift checks

The issue and PR use one ordered list. Each category names canonical destinations or states No impact with an evidence-based reason. These are impact categories, not a demand that each change edits every document.

1. **Product intent:** PRD, principles and non-goals.
2. **Architecture and contracts:** area designs and behavior promises.
3. **User guidance:** README, getting-started guide, FAQ and task guides.
4. **CLI/API and reference:** commands, options, manifest/config schemas, generated reference and compatibility notes.
5. **Operations and safety:** security, privacy, trust, release, migration, support and rollback.
6. **Validation and testing:** tests/fixtures, acceptance-to-test mapping, test/CI policy, commands/results and evidence-based exclusions.
7. **Examples and downstream use:** demos, samples and Base-supported consumer guidance.
8. **Governance and contributor process:** issue/PR templates, contribution/review instructions and maintainer procedure. Direct changes to Base context assets retain their path-specific impact; routine issues/PRs need no separate AI-context disposition (§12.9).
9. **Decision records:** follow §11 for the applicable area.
10. **Release notes:** a user-facing PR line or reasoned none; every entry states `Breaking / action required: yes` or `no`, and a `yes` entry names the user action. Accepted lines are checked and assembled during release preparation.


The source/form migration crosswalk is in PLAN §8. Per-kind drift automation is
**PROPOSED** under [package 11](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). Until automation ships, reviewers perform the
applicable manual checks; findings cite evidence and become issues. Checks
never silently rewrite policy and retain §14's read-only/warn-first/pin gates.

<a id="1211-when-code-and-docs-disagree--proposed-from-codexs-111-draft"></a>
### 12.11 When code and docs disagree

**PROPOSED.** The complete source-authority/mismatch protocol remains
unadopted in the [preservation record](#proposals-and-authority). Separately adopted duties
still apply: fold lasting facts into their canonical homes (§3.4), verify
reference against shipped behavior (§12.8), and distinguish approved requirements
from shipped capabilities. Do not promote the proposed protocol by removing its
old label.

<a id="1212-versioned-docs--deferred"></a>
### 12.12 Versioned docs

**DEFERRED.** PLAN §9 retains the question of release-specific documentation and
the revisit condition: a larger user population. No implementation or new
release commitment is made.

<a id="1213-interim-document-homes-and-ownership--decided"></a>
### 12.13 Interim document homes and ownership

The [accepted reorganization](#proposals-and-authority)
retained the architecture overview and FAQ index and published the Area designs.
Update the current home in the same PR. A proposed location alone does not
authorize moving or duplicating content.

The [maintainer’s consolidation decision](#consolidation-and-transition-decisions) authorized exactly three transfers ahead of the wider inventory and reorganization. Each required an atomic transfer to its replacement. Keep these homes intact.

- The [Base profile](BASE-PROFILE.md) is the single source for binding Base prose. Future profile adoption extends or adopts that file.
- The [rollback procedure](../github-workflow.md#rollback-after-issue-field-migration) stays together in the GitHub workflow.
- The [complete governance audit prompt](../../governance/prompts/governance-design-audit.md) has one home. The [reviewer rules](../../governance/rules/README.md) point to it for separately commissioned audits. Preserve compatibility if a later version moves it.

The [delivery plan](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) owns follow-up work. These transfers authorize no wider relocation, Stage 4 adoption, second profile, unsupported manifest key or new schema.

| Document kind | Current/interim home | Ownership and next step |
|---|---|---|
| Product intent | docs/product-requirements.md | Maintainer owns intent; reviewers check changes against it. |
| Architecture overview and current contracts | [docs/architecture.md](../architecture.md) and [fourteen Area designs](../architecture.md#area-designs) in `docs/design/` | The overview connects Areas. Each Area owner maintains implemented behavior and contracts in the corresponding design (§12.6). |
| Governance design/plan | docs/governance/DESIGN.md and IMPLEMENTATION-PLAN.md | Maintainer owns governance decisions; each change has its own issue/PR. |
| Normative contributor rules | STANDARDS.md, CONTRIBUTING.md, AGENTS.md | STANDARDS.md remains normative; the other files link to the canonical rule and workflow. |
| Contributor/agent map | [Contributor map](../README.md#contributor-and-agent-map) and this §0 summary | Keep the existing map linked to the work loop here. Maintain that route without adding a separate METHOD.md. |
| User guides and public support | README.md, docs/* guides, docs/community-support.md, docs/community-triage.md | Area owner maintains tested guidance; [Community Support and Contributions](../community-triage.md) follows the [accepted support record](#support-and-handoff) and canonical §5 lifecycle. |
| Command/config reference | docs/command-reference.md and authoritative CLI/schema | Code/schema is exact behavior; reference is verified/generated as described in §12.8. |
| FAQ | [FAQ.md](../../FAQ.md) at the repository root | Keep answers brief and link to the owning topic guides for details (§12.7). |
| Decision records | [ADR index](../decisions/README.md) and live earlier register (§11.5) | Authors update the record and index together. The maintainer accepts each migration. |
| Release notes | CHANGELOG.md and PR release-note entries | PR line is reviewed evidence; [planned assembly](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) adds release notes without changing the current read-only command. |
| Retained AI context | Base tracked .ai-context/ contains frozen snapshots and live navigation/decisions/prompts | No routine summary/version-sync/checklist duty. Preserve bundling. Follow the [compatibility and retirement plan](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk), then cleanup after released/verified retirement and needed migrations. |

## 13. Identities and attribution

<a id="131-human-operated-pilot--decided"></a>
### 13.1 Human-operated pilot

Keep review transport (§6.1), GitHub posting identity and execution location
independent. A trusted operator relays attributable comments through the
[profile account](BASE-PROFILE.md#roles-and-identity). The local reviewer
has no posting credentials. Preserve §13.3 provenance and §14.3 audits.

A dedicated reviewer App is optional. Switch only after separate approval,
configuration and verified operation. Review the change itself under the
existing account controls. Keep comment-only review and zero required
approvals. Formal reviews need ruleset tests and a new maintainer decision.
A local review can use an authorized separate publisher. Hosted execution
requires its own approval even if the App exists. Neither option establishes
independence or exempts a reviewer from §6.1.

#### Tool identities for Base 1.13

Base must verify separate Codex and Claude identities in normal use before
releasing 1.13. The [pilot and cutover plan](IMPLEMENTATION-PLAN.md#base-identity-pilot)
does not change today's account bindings. A tool keeps its identity when
it changes roles on a different artifact. Generic author and reviewer
accounts would hide which tool acted. A separate login alone cannot prove
independence, restrict a session or identify a human decision.

Evaluate both official integrations first. Prefer an existing facility or
a small terminal handoff change over operating an identity service. Only
a demonstrated essential gap after reasonable adaptation and a separate
maintainer decision can justify custom identity work. Adopters choose
their own supported identities without trusting Base-operated accounts.

**Actor and action matrix.** These are requirements to prove before use.
For each assignment, controls outside the worker must limit the tool to
the authorized repository, object, revision, actions and lifetime. Deny
everything else, including access to human and other-role credentials.

| Actor in this assignment | Permitted within scope | Boundary to verify |
| --- | --- | --- |
| Author using either tool | Read the contract, create or edit an assigned issue, propose a branch, commit, push and open a PR. Reply to feedback. | No independent verdict on own work. Resolve a thread only after reviewer confirmation or withdrawal (§8.5). Push access must not confer usable merge authority. |
| Independent reviewer using the other tool | Inspect the exact revision in a fresh session and return findings, replies and verdict. | Check full contribution history (§6.1). No edits, resolution, lifecycle writes or posting credentials in the analysis session. |
| Authorized publisher | Relay the exact review and read back its actor, content, target and revision. | Record the reviewer separately. Refuse substitution, changed content or a stale target. The author cannot issue a verdict for the reviewer. |
| Authorized operator | Perform only the named Project or issue-field transition under §§5 and 14.7 and verify the result. | No authority from a tool name, a switch alone or possession of write access. |
| Maintainer | Decide reserved actions, access and cutover through the human account. | Neither tool may impersonate the maintainer or approve its own access. |

Record the actual GitHub actor and publisher alongside the tool, model,
session, role and target. Attribute Git author, committer and any genuine
co-authors separately. Neither Git credit nor shared-account history
authenticates a human. Preserve historical attribution as recorded.

**Interim decision evidence.** The maintainer grants, narrows or revokes
each authority below. Use GitHub comments in good faith where decisions
are recorded there. Retain the personal Ready event and attended paths
under §§6.4 and 14.7. No additional comment is required for an eligible
personal Ready. Editing or deletion can obscure history, including a
withdrawal. Base cannot guarantee recovery.

| Decision | Evidence to check immediately before use |
| --- | --- |
| Ready | Exact Type, fingerprint and body, risk, current review, resolved findings and eligible actor. Verify the resulting Project event before relying on it. |
| Start | Verify that event, separate named direction, worker, slices, dependencies, stopping point and continuation limits. Ready alone grants no start. |
| Delegation | Check the named items, action, current trusted settings, permitted risk and required unedited records. Verify expiry and revocation. Never issue a grant whose revocation cannot be verified. |
| Merge | Recheck actual scope, protected effects, exact head, review, thread order, current merge result, checks and applicable human or delegated authority. |
| Extra review rounds | Verify loop, open findings, bounded reasons, grant and remaining count under §6.2. |
| Exception or override | Verify the maintainer's scope, rationale, expiry or recheck condition and linked artifact. Preserve mandatory reviews. |
| Release | Verify the exact candidate, exit evidence and separate publication decision. |

For each, verify actor and provenance, repository, target, action, exact
contract or revision, applicable review and risk, trusted policy revision,
time, bounds, freshness, holds and revocation. Distinguish a past decision
from current authority. Never infer a deleted revocation or its absence.
If required evidence is missing, changed, ambiguous, stale or unverifiable,
stop before writing. Obtain fresh attended confirmation and valid evidence
under the existing rules. A replay, archive or restart cannot renew a grant.

**Formal approvals (O2).** Keep comment reviews and zero required native
approvals. Approval can survive a push, GitHub review does not track an
issue-only edit, and a shared PR opener cannot self-approve. Separating
actors addresses only the last obstacle. Keep exact-revision review and
require separate ruleset proof and a new decision before changing enforcement.

<a id="132-git-history-and-github-activity--decided"></a>
### 13.2 Git history and GitHub activity

Git author/committer identity follows repository contribution rules. GitHub comments and verdicts show the account or App. Do not imply that an account name proves which model or session produced a review.

<a id="133-verdict-provenance--decided"></a>
### 13.3 Verdict provenance

Label the §6.1 prior-author route as an exception in the handoff and
verdict. Retain the raw names, prior advice and original review times.

In each issue and PR body, group a single `Author:` line and the contribution
credits under **Authorship**. Name the accountable human or AI tool and
model on the Author line. Preserve earlier credits on transfer. A credit
alone establishes neither ownership nor reviewer eligibility. Use §6.1
and the recorded history.

For legacy issues and PRs, honor a clear Author and documented transfers.
Without a clear Author, use the first original signature in recorded order,
including Assisted-by, only to identify the original owner. Never infer order
from a rewritten copy. Later credits cannot transfer ownership. If signatures
are missing, the maintainer may designate a current author. Retain the raw
record, order, tool, model, session and unknowns. Use the same versioned
[alias list](../../governance/tool-families.v1.json) for attribution and
§6.1 exclusions. Flag unknown or ambiguous tools and stop until clarified.

Every issue and PR body carries one `Assisted-by: AGENT_NAME:MODEL_VERSION` line per AI assistant, or `Assisted-by: none` for human-only work.

| Element | Rule | Example |
|---|---|---|
| `AGENT_NAME` | The assistant's product name, hyphenated | `Claude-Code`, `Codex` |
| `MODEL_VERSION` | The exact model ID the tool reports or is configured with | `claude-opus-5-5` |
| Optional tools | Space-separated analysis tools | `Assisted-by: Claude-Code:claude-opus-5-5 shellcheck` |
| Several assistants | One line per AI assistant | — |
| Human-only work | Use `none` | `Assisted-by: none` |
| Location | Issue body and PR body | — |

Session IDs belong in verdicts and handoffs, outside the body line. Commit trailers remain as each tool adds them. The reviewer checks the verdict's author tool and model against the line. The line and verdict are declared evidence, not cryptographic proof.

Every verdict record includes author and reviewer identities (tool/model/session for AI, attributable identity for humans), date, reviewed issue Type and fingerprint or all four PR identifiers in §8.5, result and findings. An AI reviewer starts a new session without author transcript or persistent authoring memory. Configured different-tool policy adds a distinct-tool requirement. Verdicts are declared evidence, not cryptographic attestation. Before verified reviewer-identity configuration/readback, the maintainer audits shared-account provenance and the thread-resolution sequence. After the switch, the reviewer identity separates that role, while a shared author/maintainer account still cannot distinguish those two roles. Actual account bindings are in the profile.

## 14. Enforcement

<a id="141-detect-and-correct-never-silent--decided"></a>
### 14.1 Detect and correct, never silent

GitHub cannot prevent every manual issue or Project edit. The following design describes how to detect violations. Check the [current writers](BASE-PROFILE.md#status-writers-and-audit) and [rollout plan](IMPLEMENTATION-PLAN.md#4-governance-stage-runbooks) before relying on automation. Closing a delivery issue does not activate a control.

1. **Event-triggered Action:** runs right after a change it can observe (issue closed, reopened, edited; PR events). If the change breaks a rule, it comments with the rule and the fix.
2. **Scheduled Action** (for example hourly): for changes Actions can't trigger on, likely Project field edits such as Status. Sweeps for violations and comments the same way.
3. The Author verifies which events GitHub Actions can trigger on for an organization Project, to decide what is instant and what is swept.

Check for Done with an open linked PR; a Done issue with merged PRs reopened or moved back; a Status move with no matching signal; retired values on open items; a PR linked to zero or several issues.

<a id="142-warn-first-revert-later--decided"></a>
### 14.2 Warn first, revert later

- The first automated enforcement rollout is **warn only**: the Action reports a rule violation and records the evidence; it does not revert or block.
- A rule may be promoted **per rule** only after its warnings prove accurate and the check runs from a pinned, released Base version (§14.4). A noisy rule stays warn-only until fixed.
- Promotion requires evidence because automatic reversal can overwrite a person's intended change.

<a id="143-override--decided"></a>
### 14.3 Override

The §6.1 prior-author selection preserves the issue loop and cannot grant a general independence waiver.

An override is an explicit maintainer decision with a reason, scope, expiry or recheck condition, and linked issue/PR. During the manual stage the maintainer records it in the review thread or issue. Agents may explain a proposed exception but must not create, approve, or post an override as if it were a maintainer decision. When the author agent and maintainer share an account, GitHub cannot distinguish author-thread resolutions from maintainer overrides; the maintainer audits the actor sequence and evidence. After verified configuration/readback, the reviewer App is the separate reviewer identity. No override waives a required issue or PR loop; the existing-set transition is the explicit decision in §6. Do not use an `override` label.

**Timing only.** The [Base timing exception](../release-stabilization-policy.md#base-timing-exception) affects elapsed time only. Every required review and check still applies.

**Expired at Base 1.11.0 publication.** Ramesh’s [explicit release direction](#release-authority)
superseded the ordinary loop and bake requirements only for the remaining
named 1.11.0 work. It retained final automated, artifact and compatibility
checks. This release-specific decision gives no authority to waive a
required loop for new work. The [release-train exception](../release-train.md#base-1110-legacy-carry-25-december-2026)
records the exact scope, evidence and expiry. Subsequent work follows the
ordinary review rules.

**Expired at Base 1.12.0 publication.** Ramesh’s [release decision](#release-authority)
allowed agents to set Ready and merge only for the named issues under its own
conditions, independently of §14.7. It ended at publication on 28 December 2026,
before the fallback deadline of 23:59 IST on 29 December 2026. It waived
no independent review or required check.

<a id="144-pinned-enforcement--decided-stage-2"></a>
### 14.4 Pinned enforcement

- Enforcement checks (readiness, PR checks, status rules) run a **pinned, released** version of Base from their first automated use, not whatever just merged to `main`. A bad merge can't break its own gate. The first rollout remains warn-only; blocking or reverting is a separate, evidence-backed promotion for each rule under §14.2.
- The pin is upgraded deliberately, after a release proves itself.

Check the released pin and rule-specific promotion evidence before relying on a blocking check.

<a id="145-branch-protection--decided"></a>
### 14.5 Branch protection

Maintain stable required contexts and explicit mandatory validation lanes.
The [Base profile](BASE-PROFILE.md#required-checks-and-security-evidence) records the verified contexts `base/issue-branch-policy` and
`Core product validation`; the profile pins the ruleset and aggregate inventory.
Tests/scanners are mandatory underlying validation, not automatically separate
required contexts. Future mandatory lanes must be represented in the aggregate;
changing that public gate architecture requires a reviewed decision.

**Base documentation exception.** The default is full validation.
Only verified prose edits under the [Base lane contract](../testing.md#documentation-only-pull-requests)
may substitute focused documentation tests for the Python product matrix,
BATS and integration and omit the separate platform jobs named there.
Require trusted classification, independent recomputation of any exemption,
exact expected job results, stable compatibility and security scans.
Never accept an unexpected skip, cancellation or failure as success.
Keep the [profile](BASE-PROFILE.md) and workflow aligned through reviewed
changes. This exception changes neither review intensity nor release gates.

On the default branch require reviewed PRs, no direct pushes, squash merge and
the applicable checks. Required approving reviews remain zero during Stage 1
and later comment-only App operation. **Conversation resolution remains a manual merge gate**
until the setting is enabled and verified on the default branch. The completed preflight
found it off. The [live exercise](#delivery-owners) must verify the setting before the pilot under [package 9](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk). Formal App reviews require a ruleset test and new decision.
Whoever merges under §14.7 verifies the current-head review record and §8.6 merge evidence.
This documentation changes no ruleset.

<a id="146-automated-review-and-fix-security--decided-baseline-proposed-implementation-architecture"></a>
### 14.6 Automated review and fix security

Treat issue/PR text, comments, diffs, test output, artifacts and generated context
as untrusted input, including prompt injection. Reviewer jobs never execute
PR-controlled code or give the model general-purpose credentials. Never use
`pull_request_target` or another privileged event to check out, execute, install
or evaluate untrusted PR content. Fork workflows receive no secrets and run no
auto-fix agents. Security-sensitive changes and disputed findings require
maintainer review; round extensions/escalation follow §6.2.

Keep repository Contents read-only for the reviewer App. Reviewer credentials
must not push code, change protection, approve their own work, merge, release or
access deployment secrets. The App must not resolve findings; §8.5 owns that
procedure. Technical permission and policy authorization are distinct: the
[profile](BASE-PROFILE.md#required-checks-and-security-evidence) records what the scratch installation did and did not prove.
The reviewer must not edit issue/PR bodies, other users' comments, arbitrary
labels, or open/close work items merely because its technical permissions permit
them. Proposed brokers and escalation-label mechanics do not grant that authority.

For either local handoff, start the reviewer outside untrusted trees with
no inherited author state, persistent memory, repository startup hooks,
GitHub credentials, writes or code execution. Separate trusted instructions
from redacted evidence. Require approved provider disclosure and retention,
time and cost limits and a safe cancellation path. Stop on isolation failure,
unexpected disclosure or a limit breach. Never use manual transfer to evade
these controls. Keep private advisory data in its authorized space.

For either optional capability require a reviewed threat model, permission
tests and explicit maintainer authorization before enabling it.
Until verified configuration/readback, retain declared shared-account review.
After the switch an unavailable configured App/tool means pause or escalation.
Do not substitute an author session, general workflow token or shared machine-user
credential. Use short-lived repository-scoped credentials without Contents write.
Comment-only mode and zero required approvals continue until tested/new approval.

Keep App private keys out of the model/analysis job, repository, PR-controlled
code, prompts, output and logs. Provider credentials are distinct from GitHub/App
credentials and must not reach PR code, arbitrary tools, test commands, artifacts
or logs. If a provider cannot serve a fork without exposing credentials, skip
automated review and wait for maintainer review or a safe explicitly configured
provider. Do not select a provider or weaken isolation to avoid delay.

**PROPOSED architecture:** action broker, local minting/publisher/key storage and
provider gateway designs are retained in the [security proposal record](#proposals-and-authority), with the [automation and authoring work](#delivery-owners) retaining their gates. Their existence as
proposals does not establish implementation, production permissions or security.
Before hosted review, verify the threat model, publisher permissions, token
delivery and no-code-execution controls. Pin actions/tools where possible, cap
usage and record actor, tool/model, commit, prompt/rule version and outcome
without secrets or unnecessary private data. The profile lists all untested gates.

Automated fixes remain DEFERRED under the [automation and authoring work](#delivery-owners). A future fix agent must never
approve its PR, resolve its own threads, merge or release. Every patched head
requires independent exact-head review. Before any fix runs, separately approve
the trusted trigger, isolated environment, no-secret/no-network policy (unless
reviewed), patch validation and maintainer gate.

<a id="147-human-approval-gates"></a>
### 14.7 Human approval gates

The maintainer can hand two actions to an agent: setting Ready and merging a
pull request. Each action has two modes. This section defines the modes. It
never says which one is in force, because a repository setting decides that.

| Mode | Ready | Merge |
|---|---|---|
| **Maintainer only** | Reserved for the maintainer. | Reserved for the maintainer. |
| **Delegated** | An agent may set Ready on an issue in a named batch. | An agent may merge a PR whose issue is in a named batch. |

A **named batch** is a current direction in which the maintainer names each
issue. "Everything in the milestone" is not a named batch, and an agent never
adds to one. A direction ends when its named work is done, when its stated
expiry passes or when the maintainer stops it.

**Which mode applies.** `governance.human_approval_required` in
`base_manifest.yaml` holds four gates: `ready` and `pr_merge`, once under
`non_high_risk` and once under `high_risk`. `true` means maintainer only.
`false` means the action can be delegated. It gives no authority without a named batch.

- A gate that is missing, invalid, repeated or unreadable counts as `true`. With
  no `governance` section, both actions stay with the maintainer.
- High, unknown and disputed risk use the `high_risk` gates. For a merge, use the
  risk of the actual diff. Only the maintainer may lower a risk tier (§7.1).
- A manifest is invalid if it needs approval for other work but not for High-risk
  work on the same action.
- Read the gates from the current main branch, never from the PR under review.

Apply the [delegation procedure](../github-workflow.md#delegated-ready-and-merge) using current gates. The release route there is historical. Check [Base’s binding procedure](BASE-PROFILE.md#human-approval-gates) before acting.

**Historical wording — expired at publication on 28 December 2026 (§14.3).**

> The Base 1.12.0 decision in §14.3 is separate from the
> gates. Until it ends, it lets agents act on the issues it names, on its own
> conditions, whatever the gates say. It does not cover a PR that creates or changes
> the protected paths list, which needs the maintainer's own approval. Where a Base
> governance document says that Ready or merge follows §14.7, that includes this
> decision.


**What always needs the maintainer.** No gate or batch delegates these:

- changes to workflows, rulesets, credentials, security, trust, installers and MCP paths;
- changes to the gates or to the protected paths list, which protects itself: the
  maintainer explicitly approves the exact PR that changes it;
- acceptance of a decision record (§11.2), though an agent may prepare one;
- every release, Done, overrides, exceptions and lowering risk; and
- the merge of an external contribution (§19.5).

Governance changes also need the maintainer's approval, with one exception. Until
the maintainer completes the review of the
[relaxed rules list](IMPLEMENTATION-PLAN.md#rules-relaxed-for-the-rollout),
explicit direction for a named governance issue counts only for the specified
action once the conditions below are met. The exception never covers work
that also touches anything in the list above. For such mixed work, and for all
governance work after that review, Ready and merge stay with the maintainer.

**Authority for each action.** Require direct, explicit maintainer direction
naming the action and frozen items. In this phase the receiving agent attests
to voice or text direction. Human origin remains unproved. Agent relays
cannot create, renew or widen authority. Verify effective GitHub rights for
both the directing person and executing agent on the Project for Ready or
the repository and target branch for merge. Verify trusted current settings
and the original structured record immediately before use. Stop on unknown
revocation, disputed authority or missing evidence. Verify the resulting
event. Implementation direction grants neither Ready nor merge.

**Delegated Ready.** An agent may set Ready only when all of these are true:

1. The `ready` gate for the issue's risk is `false`.
2. The maintainer named the issue in a current batch.
3. Verify §6.5 review at the live Type, fingerprint and body. Require independent
   review until activation and on every mandatory trigger thereafter.
4. No finding, question or human decision is open.
5. The planned work changes nothing that the list above reserves. A planned
   decision record does not block Ready, because the maintainer accepts it in the PR.

**Delegated merge.** An agent may merge only when all of these are true:

1. The `pr_merge` gate for the actual risk is `false`.
2. The maintainer named the PR's issue in a current batch.
3. Verify current issue review and §6.5 review of the exact current head and
   actual diff. On increased scope or risk, obtain missing independent issue
   review before PR review. Stop on lost activation or uncertain eligibility.
4. No finding or thread is open. For each resolved thread, the reviewer's
   confirmation or withdrawal came before the resolution (§8.5).
5. Required checks pass on the current merge result, and no hold exists. The gate
   values, the protected paths result and the checks all cover the same main, head
   and merge revisions. If one has moved, the agent repeats the affected checks.
6. The PR uses `Part of #N`. Nothing in its body, commits or linked issues would
   close an issue, so Done stays with the maintainer (§8.2).
7. The protected paths check below found no match, except a governance path that
   the batch covers.
8. The maintainer has explicitly accepted any decision record required by §11 in the PR,
   and has approved the exact PR if it creates or changes the protected paths list.

The other checks in §8.6 still apply. If any condition fails or cannot be
verified, the agent stops and asks the maintainer.

**Protected paths check.** Before a delegated merge the agent runs a local check
that compares every changed path with the protected paths list on current main.
It covers deleted files and both names of a renamed file. It compares the PR's own
changes and also the changes from current main to the merge result, because a
file that main has since moved into a protected folder shows only there. The
merge result is GitHub's current merge revision, the one the required checks ran
on, and its parents must be the current main and head. It runs from a trusted
checkout of main, never from the PR. Its result names the repository, the PR, the
base, head and merge revisions and the main revision of the list, and the agent merges
that same head. A match, a missing list, an incomplete list of changed files, a
merge revision that is missing or does not match the required checks, a revision
that moves during the check or a failed check stops the merge. The only exception
is a match on governance paths alone, when the governance exception above covers
the issue. A match on the protected paths list itself, or on governance paths
together with any other protected path, still stops the merge. A clean result does
not prove that a change is safe. Reviewers still judge protected effects that no path shows, such as credential handling added to an ordinary
file. Until the list and the check exist, no gate may be set to `false`.

**Record.** Each delegated Ready or merge leaves one comment that is not edited
afterwards. It links the batch direction, the main revision the gates were read
from, the verdict and the checks. For Ready it names the issue, Type, fingerprint
and Ready event. For a merge it also links the protected paths result, names any
governance match that the exception allowed and lists the resolved threads. Until
the review of the relaxed rules, the maintainer audits them after the merge. If a
thread was resolved too early or evidence is missing, delegation stops at once,
and a fresh independent review advises the maintainer whether to keep or revert
the change. Identify and pause dependent work. Report it with the assessment
and await the maintainer's decision before resuming or reverting anything.

**Changing a mode.** The PR edits the gates in the manifest and no governance
document. It needs an independent verdict at its exact revision, which is not the
approval. The maintainer separately approves that same revision and merges it,
whatever the current mode. The change alters the manifest digest, so each user must
review the manifest and approve it again under [manifest command trust](../manifest-command-trust.md).

**Stopping.** The maintainer can stop delegation at any time by saying so. Agents
stop at once, leave unfinished work as it is and report it. A PR then sets the
gates back to `true`.

**Limits.** Agents share the maintainer's GitHub account, so GitHub does not
enforce these rules. They limit what an agent is authorized to do. They cannot
stop an agent that ignores them. [ADR-0003](../decisions/0003-human-approval-gates.md)
records why this risk was accepted and when it is reviewed.

## 15. Governance as code

<a id="151-repository-layout--decided-details-proposed"></a>
### 15.1 Repository layout

Keep one authoritative source per setting. `base_manifest.yaml` is the approved
future structured-settings target under [package 3](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk); rich first-party rules may remain
modular in `governance/`. GitHub-required intake files keep their fixed paths.
The single binding-prose Base profile is [BASE-PROFILE.md](BASE-PROFILE.md).
Do not create `base-profile.yaml`, `base-governance.yml`, `.base/` or duplicate
area/initiative catalogs. No unsupported manifest key is introduced by this design.

The profile identifies current machine-read sources and the existing review-policy
reader. Preserve those sources/behavior until reviewed replacements and a
documented compatibility/deprecation window ship. Existing `github.pr` remains
the GitHub PR contract; it is not moved into general governance settings.

For first-party repositories, rich policy may use `governance/`. Consumers may
keep small settings in their existing manifest without creating that directory.
Defaults arrive through explicit versioned configure/upgrade PRs, never live
inheritance. Base uses §11.1 for ADRs and retains §12.13's three approved document homes.
The remaining illustrative schema, layout and broader design destinations
stay PROPOSED under packages 3, 10 and 16.
Environment/tooling use does not itself opt a project into governance; exact
opt-in remains OPEN. Homebrew adoption stays in its own repository train.

<a id="152-phase-1-habits--decided"></a>
### 15.2 Phase-1 habits

1. Keep one canonical source for each value; do not create a second catalog while migrating.
2. Treat the manifest as the stable machine-readable entry point and keep rich rules in separate first-party files where that improves reviewability.
3. Do not call `.github/` files generated or forbid hand edits until a generator and drift check are implemented.
4. Keep Base-specific examples separate from defaults intended for consumers.
5. Document compatibility and deprecation before removing an existing config reader.
6. Keep method prose tracker-neutral; put GitHub endpoint details in the adapter and GitHub-specific docs.

<a id="153-agentsmd--decided"></a>
### 15.3 AGENTS.md

AGENTS.md is a map, not a manual. It points to the issue-first process, plain titles, the active area design and decisions, the documentation-impact categories, coding standards, issue/PR reviewer rules, and the decision-capture prompt (§11.4). It states that agents record Triage, In Progress and In Review only as authorized in §5.2. It states that agents set Ready or merge only for a named batch, when the gates in §14.7 allow it. They never set Done, post overrides or silently choose an AI provider. It does not rely on a provenance footer.

<a id="154-tracker-neutrality--decided"></a>
### 15.4 Tracker neutrality

The §6.1 handoff defines roles and evidence. Keep tool-specific adapters
separate from the [versioned review prompts](../../governance/rules/README.md) and from the credentialed publication step.
Reversing roles requires a reviewed profile change and fresh eligibility
checks for both artifacts. It creates no new tracker or configuration keys.

The issue contract, review loop, document-impact categories and decision lifecycle are tracker-neutral. GitHub-specific templates, fields, linked PRs and branch settings belong in an adapter. Other trackers are deferred until requested.

<a id="155-repository-owned-loop-configuration--decided"></a>
### 15.5 Repository-owned loop configuration

Repository configuration must read and write the tracked `base_manifest.yaml`.
Changes must produce an ordinary reviewable diff and preserve existing machine-local
`basectl config` behavior. Support separate issue and PR round limits, each
initially three, Ready freshness initially 30 days, reviewer independence and
review policy. The human approval gates in §14.7 are the first part of the
`governance` section, and the [gate contract](#147-human-approval-gates) fixes their keys and schema version. All other
keys, numeric bounds and CLI/API syntax remain OPEN under [O4](#21-open-questions); validate versions/ranges and reject invalid input clearly.

Consumers receive then-current defaults only through an explicit versioned
configure/upgrade PR, preserving project choices. No moving runtime inheritance
or unsupported schema write is authorized. The original illustrative YAML remains
[proposal evidence](#proposals-and-authority), not a claim the repository configuration CLI ships.

<a id="16-skills--deferred"></a>
## 16. Skills

**DEFERRED.** Do not add a skill framework during the initial rollout. [PLAN §9](IMPLEMENTATION-PLAN.md#9-deferred-scope-and-non-goals)
retains the complete evidence/independent-security-review trigger for reconsideration.

## 17. Testing and proof

<a id="171-test-types--decided"></a>
### 17.1 Test types

Unit; integration (`tests/integration/`, temporary homes and fake projects); contract and golden output; end-to-end (Base Demo E2E on macOS); acceptance and dogfooding. The approved requirement is static checking on every PR (ShellCheck, Bandit, pip-audit, Gitleaks, CodeQL and applicable linters). This is not a claim that every lane or CodeQL coverage ships today. The [CodeQL work](#delivery-owners) owns verified Python/Actions coverage, fork limits and integration; the profile/PLAN distinguish current evidence from that requirement. Fast small tests on every PR; slower ones on `main` and nightly.

<a id="172-testing-rules--decided-from-memo-13"></a>
### 17.2 Testing rules

1. **Bug-first:** every bug a user found gets a failing test before the fix. If a test genuinely cannot capture the bug, the PR explains why; count such exceptions during the pilot for later review.
2. **Journey tests:** real demo flows end to end, plus failure journeys (untrusted project, invalid manifest, missing repo).
3. **Nightly reporting:** run on a clean macOS runner. Track each distinct specific failure in a new issue or append occurrence evidence to its existing open issue; deduplicate without collapsing unrelated failures into a generic/run-wide catch-all. Record run/log links, owner triage and exact available ecosystem revisions; report missing reads honestly. After issue operations send one consolidated email per failing run to the verified designated maintainer, with issue links, created/updated outcomes and reporting errors. Notification failure must not undo durable issue records; report filing and email failures separately and never claim success without evidence/readback. The [nightly reporting work](#delivery-owners) owns implementation/hosted verification and unresolved correlation, race/idempotency, closed-recurrence/recovery, recipient/transport and credential choices; this rule does not activate reporting.
4. **Coverage audit** against the command surface and journeys.
5. **Intentional dogfooding:** exercise real selected consumers and retain their distinct target/environment/trust constraints in the Base profile; deferred consumers are not claimed as completed.
6. **Demo readiness:** the nightly journey suite is green before any demo.
7. **Workspace command contract:** fan-out workspace commands preflight the whole selection (trust, manifest validity, eligibility) before running anything, announce each project, and end with a summary, through one shared preflight helper, with a contract test.

<a id="173-the-dogfooding-machine--decided"></a>
### 17.3 The dogfooding machine

The binding released-only Homebrew environment, exact targets and trust preflight
are maintained in [the Base profile](BASE-PROFILE.md#dogfooding-and-trust-preflight).
Use the [stage runbooks](IMPLEMENTATION-PLAN.md#4-governance-stage-runbooks) to find the required runs
and evidence. Listing a consumer target does not show that it was tested.

<a id="174-proof-plan-and-metrics--decided"></a>
### 17.4 Proof plan and metrics

- Prove Base through essential governance work and repository-local adoption; record duration, friction and limitations. There is no feature freeze or fixed calendar duration. Governance takes priority. Other permitted work supplies no stage exit evidence (§18.1).
- **Metrics:** drift incidents per month; post-merge rework; follow-up issues linked to Done issues; spec-gap rate; small-change misclassification; maintainer interventions; share of PRs with real findings; reviewer/author tools and outcomes; user-found bug fixes using the test-impossibility exception and reasons; and rules that never caught anything.
- **Token economy:** use deterministic scripts and linters for mechanical checks. Reviewers inspect the diff and only relevant rules/standards. Loops stay capped. Eligible base-only updates are re-verified without another full round; light-path changes use one pass and less impact detail. Stage 1 records reported token use per issue/PR and per review round; if a CLI does not report it, mark it unavailable rather than estimate. Keep [ongoing metrics reporting](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk), the pre-pilot sample below and the retrieval evaluation baseline separate.
- Stage 2 derives a comparable-work warning threshold from Stage 1 observations (for example, above twice the median). It warns only; it never gates, cuts off or changes the review loop.
- **Pre-pilot baseline:** the [baseline owner](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) records available measures from a declared historical sample before pilots, including the source/sample limits, the historical review-finding estimate and its attribution in PLAN package 17, and counts of disconnects found by hand testing and docs-vs-code drift audits. If a historical count cannot be reconstructed from source records, mark it unavailable rather than estimate it.

<a id="175-self-assessment-and-self-healing--decided"></a>
### 17.5 Self-assessment and self-healing

Gate checks detect immediate violations. Periodic audits identify recurring
patterns and propose new checks. Every correction becomes an issue and passes
the same analysis/approval gates as other work; no process silently rewrites its
own rules. Review monthly which rules caught nothing and may merit retirement.
Separately, the [Base Release Checklist](../release-process.md#base-release-checklist)
includes a post-rollout review of product capabilities.

For each proposed or expanded control, compare the failure it addresses
with what existing checks already catch. Could a simpler or combined check
prevent it? Use available pilot evidence (§17.4) to weigh the benefit
against maintainer attention, elapsed time and compute. Label missing cost
data as unknown.

## 18. Rollout

<a id="181-foundation-and-staged-releases--decided"></a>
### 18.1 Foundation and staged releases

The [implementation plan §2](IMPLEMENTATION-PLAN.md#2-release-sequence) is the
single release/stage source. There is no feature freeze or fixed calendar
schedule. Governance has priority; maintainer-permitted lower-priority work is
neither a governance gate nor exit evidence. Every stage needs verified exit
evidence and maintainer authorization. Repository-local work keeps local milestones.

<a id="182-four-governance-stages-and-implementation-plan-mapping--decided"></a>
### 18.2 Four governance stages and implementation-plan mapping

The [PLAN stage runbooks](IMPLEMENTATION-PLAN.md#4-governance-stage-runbooks)
sequence attended pilots, deterministic checks, pinned drift checks and
effectiveness assessment, then repository adoption. Neither a dedicated
identity nor hosted AI review is a stage prerequisite. Base 1.13 separately
requires [operational identity separation](#tool-identities-for-base-113) for release. See
[ADR-0002](../decisions/0002-attended-review-handoffs.md). The plan distinguishes the completed Base field cutover from
remaining Status work and later repository migrations. The former generated
AI-context replacement gave way to command retirement. Cleanup waits for released
and verified command retirement and asset migration (§12.9). Local checks may
precede a pin; hosted enforcement waits for its released artifact. Each package
still needs its own reviewed issue/PR and maintainer direction.

<a id="19-phase-2-governance-as-a-product--deferred"></a>
## 19. Phase 2: governance as a product

The consumer product in §§19.1–19.4 is deferred. The [external-contributor safeguards](#195-external-contributors) already apply to Base.

### 19.1 Purpose

**DEFERRED.** The full Phase-2 scope is retained in
[PLAN §9](IMPLEMENTATION-PLAN.md#9-deferred-scope-and-non-goals). Current separately
approved optional-directory, explicit versioned-inheritance and compatibility
constraints remain in §15; this pointer does not activate consumer product work.

### 19.2 Configuration and inheritance

**DEFERRED.** See [PLAN §9, Consumer configuration and inheritance](IMPLEMENTATION-PLAN.md#consumer-configuration-and-inheritance).

### 19.3 Ownership and upgrades

**DEFERRED.** See [PLAN §9, Consumer ownership and upgrades](IMPLEMENTATION-PLAN.md#consumer-ownership-and-upgrades).

### 19.4 Per-project choices

**DEFERRED.** See [PLAN §9, Consumer project choices](IMPLEMENTATION-PLAN.md#consumer-project-choices).

### 19.5 External contributors

**Approved safeguards.** The fork baseline requires an accountable human contributor, exactly
one owning issue, applicable validation, Assisted-by disclosure (including `none`)
and the same independent-review/security/human-merge gates; Base supplies the
independent reviewer. Distinguish forks using trusted head/base repository
identity, never branch spelling, actor name or model output. Internal branch/worktree
conventions remain; external contributors need no Base CLI, local worktree or
particular AI vendor/two-tool ownership. Remote metadata cannot prove worktree use.

Fork workflows receive no secrets and run no auto-fix agents (§14.6). Preserve
the required branch-policy check and its SHA-scoped peer aggregation/revalidation,
trusted default-branch reads and all non-naming gates. Never execute untrusted
fork code with privileged credentials.

**Implementation to verify.** The [fork and preflight owners](#delivery-owners) cover shared association parsing,
fork validator/CI implementation and activation/compatibility choices. Until they
ship, describe current check limitations rather than claiming the fork policy is
implemented.

**Open integration decision.** The fork owner still needs to settle maintainer requests, isolation and activation. The [fork proposal record](#proposals-and-authority) preserves the full deferred wording. This section makes no
additional activation decision or release assignment.

## 20. Later and out of scope

The profile records current command/platform evidence. In particular, CodeQL
is an approved requirement, not a verified enabled/covered capability; the [CodeQL work](#delivery-owners)
owns that verification. [PLAN §§9–10](IMPLEMENTATION-PLAN.md#9-deferred-scope-and-non-goals)
retain later MCP/retrieval, matrix, controller authoring, agent policy, event
ledger, recovery, consumer presets and other-tracker work under their distinct
owners. Human review loops, the round ledger and a pre-pilot baseline do not
implement controllers, durable event stores or adoption evidence. Deferral leaves
[fork safeguards](#195-external-contributors) and [secret isolation](#146-automated-review-and-fix-security) in force.

## 21. Open questions

| ID | Status | Question or disposition | Authority and next step |
|---|---|---|---|
| O1 | Open | Which GitHub events expose Project field changes reliably, and which require scheduled reconciliation? | [§14.1](#141-detect-and-correct-never-silent). Read-only implementation spike before lifecycle automation. |
| O2 | Open | Can GitHub rulesets safely enforce formal reviews from the reviewer App while preserving current-head freshness? | [§14.5](#145-branch-protection). Stage 1 remains comment-only with zero required approvals. Test formal review/ruleset behavior and obtain a new maintainer decision before enabling it. |
| O3 | Open | Which hosted AI providers, credentials, data-retention terms and network controls are acceptable for automated review/fixes? | [§14.6](#146-automated-review-and-fix-security). Security review before any hosted-model workflow. |
| O4 | Open | What exact `basectl config` syntax and schema bounds should expose the repository governance settings? | [§15.5](#155-repository-owned-loop-configuration). Config implementation issue; preserve current local config behavior. |
| O5 | Awaiting maintainer decision | [PLAN §10](IMPLEMENTATION-PLAN.md#10-decisions-that-remain-open-for-their-own-reviewed-issues) still lists provider CLIs, flags, consent and disclosure. Should the earlier provider and privacy/offline question be retired or revived? | Under [§4.6](#46-creating-issues) and [§12.9](#129-ai-context), `export-context` bundles retained files pending retirement and must never invoke a provider CLI. [ADR-0001](../decisions/0001-legacy-context-maintenance.md) preserves the bundler. No provider work is authorized. Either disposition requires a separate maintainer decision. |
| O6 | Open | What is the final area list, ownership map and path mapping? | [§10.3](#103-areas-labels-and-views). Inventory issue; preserve the shared defaults in `project_model.py` and repository-specific area/initiative extras and issue defaults in `.github/base-project.yml` until migration. |
| O7 | Partial | [Base ADR](#11-decision-records) home, format and initial migration resolved by the ADR decision in §11. Which initiative documents, wider designs and guides should Base adopt? | Base retained its architecture overview and FAQ index and published its [Area designs](#1213-interim-document-homes-and-ownership) (§§12.6–12.7, 12.13). Initiative documents, wider design and guide choices still require separate approval against the inventory. See [Documentation](../design/documentation.md#known-limits-and-open-questions) for installation layout and README reconciliation. |
| O8 | Open | Should the `blocked` label be replaced by native issue dependency relationships? | [§10.1](#101-github-metadata-responsibilities). Metadata migration issue after live-use review. |
| O9 | Open | Which governance defaults are stable enough for Base-supported projects? | [§19.1](#191-purpose). Phase 2 design after first-party evidence. |
| O10 | Resolved | Which public wording distinguishes support activity from internal Triage? The alternatives were retain public “triage”, “community support” plus a handoff (recommended), or another plain-language term with that handoff. | [Q1–Q5](#support-and-handoff) select **Community Support and Contributions**, support as activity, one Base lifecycle, retained paths/anchors and Base-only edits. The same record preserves fork direction, independent verification and Ramesh’s acceptance. No community-specific state/approval or early downstream adoption. |
| O11 | Retired | There is no 1.x freeze. The schedule is flexible. | The maintainer settled this in [Appendix E](#appendix-e-maintainer-clarifications-recorded-8-november9-december-2026), decision 13. Do not reuse this ID. |
| O12 | Open | Should native Issue Types replace any current category-label branch routing, and should `Feature` become `Enhancement`? | [§4.5](#45-issue-type-category-labels-and-branch-policy). Dedicated migration decision; no type or branch-policy migration is implied here. |
| O13 | Resolved | After the Risk field exists, may an author agent set Ready for a Low-risk issue after a current Ready verdict, or does the maintainer retain every Ready transition? | Resolved by [ADR-0003](../decisions/0003-human-approval-gates.md). The gates in §14.7 decide it for each risk set, for issues in a named batch. |
| O14 | Open | How should the original [controller](IMPLEMENTATION-PLAN.md#10-decisions-that-remain-open-for-their-own-reviewed-issues) work assign Status ownership, choose one or several ledgers, define controller levels and authoring authority, and stage MCP/retrieval? | Resolve each question in a reviewed issue/design amendment before assigning the affected original work to a release; see implementation plan §10. |
| O15 | Open | After the Status reconciler is introduced, which component owns each Status transition, and which current Project Intake or built-in Project writers remain enabled? | [Writer proposal](#proposals-and-authority) and §5.2. Decide in the reconciler design after every current writer has been behavior-tested; specify migration, rollback and manual override behavior before disabling any writer. |

## Appendix A. Superseded positions

The [complete historical record](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-a-superseded-positions) remains immutable. Current binding obligations are in the technical sections/profile; [Version History](#version-history) records authority and partial supersession.

## Appendix B. Reconciliations made during consolidation

The [complete historical record](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-b-reconciliations-made-during-consolidation) remains immutable. Current binding obligations are in the technical sections/profile; [Version History](#version-history) records authority and partial supersession.

## Appendix C. Issue-history drift audit prompt

The complete read-only prompt and its provenance have one repository-owned
home: [governance-design-audit.md](../../governance/prompts/governance-design-audit.md).
The [v1 reviewer map](../../governance/rules/README.md) links that same prompt for separately commissioned audits.
This transfer does not execute the audit or implement a new reviewer.

## Appendix D. References

Current source links are consolidated in [References](#references).
The [immutable appendix](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-d-references) preserves the original
public-source list and attribution. Private historical sources were not independently
available in S1 (NV-5); consequential current rules use the accepted public records
in [Version History](#version-history), without claiming those unavailable originals were verified.

## Appendix E. Maintainer clarifications recorded 8 November–9 December 2026

The [complete historical record](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-e-maintainer-clarifications-recorded-8-november9-december-2026) remains immutable. Current binding obligations are in the technical sections/profile; [Version History](#version-history) records authority and partial supersession.

## Appendix F. Disposition of original B1–B18 items

The [complete historical record](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-f-disposition-of-original-b1b18-items) remains immutable. Current binding obligations are in the technical sections/profile; [Version History](#version-history) records authority and partial supersession.

## Appendix G. Current disposition of the historical A1–A36 positions

The [complete historical record](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md#appendix-g-current-disposition-of-the-historical-a1a36-positions) remains immutable. Current binding obligations are in the technical sections/profile; [Version History](#version-history) records authority and partial supersession. Current A8 is the absolute sole-owner rule (§8.1); A18/A29 point to the current companion PLAN, not a frozen historical version.

## Version History

Keep issue, pull request and comment citations here. Link each source by its
full URL. The revision table records changes to this document. The evidence
groups below identify decisions and delivery owners without assigning them
to a revision they did not introduce.

| Revision | Change | Evidence |
| --- | --- | --- |
| 1.39, 2 January 2027 | Bind each delegated action to current authority and applicable review. | [Scope](https://github.com/basefoundry/base/issues/2988) |
| 1.38, 2 January 2027 | Use a merged switch and bounded evidence for eligible self-review. | [Decision](https://github.com/basefoundry/base/issues/3109#issuecomment-8298814399) |
| 1.37, 2 January 2027 | Distinguish a selected prior author from independent issue review. | [Scope](https://github.com/basefoundry/base/issues/3106) |
| 1.36, 2 January 2027 | Separate legacy ownership from eligibility and bound reviewer selection for missing history. | [Issue](https://github.com/basefoundry/base/issues/3102) · [Decision](https://github.com/basefoundry/base/issues/3102#issuecomment-8288818730) |
| 1.35, 2 January 2027 | Clarify deterministic checks and reviewer judgment. | [Scope](https://github.com/basefoundry/base/issues/3105) |
| 1.34, 1 January 2027 | Define tool identities, interim authority checks and the Base release boundary. | [Scope](https://github.com/basefoundry/base/issues/3012#issuecomment-8271385050), [approval study](https://github.com/basefoundry/base/issues/2958#issuecomment-8246924975) |
| 1.33, 1 January 2027 | Define safeguards for starting work after eligible issue self-review. | [#2974](https://github.com/basefoundry/base/issues/2974) · [#3093](https://github.com/basefoundry/base/pull/3093) |
| 1.32, 1 January 2027 | Link contributor tasks and put review, merge and completion in order. | [#3016](https://github.com/basefoundry/base/issues/3016) |
| 1.31, 1 January 2027 | Align issue classification, planning and PR evidence with the shipped forms. | [#3015](https://github.com/basefoundry/base/issues/3015) |
| 1.30, 1 January 2027 | Separate binding rules from rollout evidence, expired exceptions and open decisions. | [#3017](https://github.com/basefoundry/base/issues/3017) |
| 1.29, 31 December 2026 | Show the fingerprint, commit ID and withdrawal reason in rendered review examples. | [#3014](https://github.com/basefoundry/base/issues/3014) |
| 1.28, 31 December 2026 | Separate the rules from their sources and restore links to unnumbered changes. | [#3013](https://github.com/basefoundry/base/issues/3013), [placement direction](https://github.com/basefoundry/base/issues/3013#issuecomment-8195255194) |
| 1.27, 28 December 2026 | Record the accepted architecture overview, Area designs and FAQ index. | [#2963](https://github.com/basefoundry/base/issues/2963), [#2834](https://github.com/basefoundry/base/issues/2834), [PR #3005](https://github.com/basefoundry/base/pull/3005) |
| 1.26, 28 December 2026 | Reconcile preflight, reviewer evidence, provider limits and expiry of the 1.11.0 exception. | [#2976](https://github.com/basefoundry/base/issues/2976), [PR #2996](https://github.com/basefoundry/base/pull/2996) |
| 1.25, 28 December 2026 | Define the gates for delegating Ready and merge in §14.7. | [#2988](https://github.com/basefoundry/base/issues/2988), [PR #2993](https://github.com/basefoundry/base/pull/2993) |
| 1.24, 28 December 2026 | Separate attended handoff, posting identity and execution location. | [#2938](https://github.com/basefoundry/base/issues/2938), [PR #2985](https://github.com/basefoundry/base/pull/2985) |
| 1.23, 27 December 2026 | Add architectural fit, assumption checks, tested operations and control costs to reviews. | [#2937](https://github.com/basefoundry/base/issues/2937), [PR #2968](https://github.com/basefoundry/base/pull/2968). [Prompt sequencing](https://github.com/basefoundry/base/issues/2937#issuecomment-8119231142) stays with [#2680](https://github.com/basefoundry/base/issues/2680). |
| 1.22, 27 December 2026 | Select the Base ADR home, manual index and one migration in §11. | [#2666](https://github.com/basefoundry/base/issues/2666), [PR #2949](https://github.com/basefoundry/base/pull/2949) |
| 1.21, 27 December 2026 | Separate change detection from approval continuity and bind reviews to both revisions. | [Issue amendments](https://github.com/basefoundry/base/issues/2862#issuecomment-8118439011), [PR #2943](https://github.com/basefoundry/base/pull/2943) |
| 1.20, 27 December 2026 | Assess independence across each artifact’s authorship history. | [Reviewer independence](https://github.com/basefoundry/base/issues/2858#issuecomment-8118437905), [PR #2942](https://github.com/basefoundry/base/pull/2942) |
| 1.19, 27 December 2026 | Require attended post-merge cleanup under §8.6. Expanded authority depends on both profile activation events. | [#2935](https://github.com/basefoundry/base/issues/2935), [PR #2944](https://github.com/basefoundry/base/pull/2944) |
| 1.18, 26 December 2026 | Limit the Base documentation route in §14.5 without changing required contexts or review authority. | [#2932](https://github.com/basefoundry/base/issues/2932), [PR #2933](https://github.com/basefoundry/base/pull/2933) |
| 1.17, 26 December 2026 | Define prospective Base routing in §6.5. Independent review continues pending activation. | [#2928](https://github.com/basefoundry/base/issues/2928), [#2924](https://github.com/basefoundry/base/issues/2924), [PR #2930](https://github.com/basefoundry/base/pull/2930) |
| 1.16, 23 December 2026 | Record the bounded O10 resolution in S2. Preserve one lifecycle, support paths, anchors and fork gates. The maintainer controls slice and package completion. | [#2671](https://github.com/basefoundry/base/issues/2671), [PR #2898](https://github.com/basefoundry/base/pull/2898), [support evidence](#support-and-handoff) |
| 1.15, 23 December 2026 | Define prospective Area qualification and vocabulary changes in §10.3, referenced by §10.2. Exclude the existing remap and preserve migration safeguards and gates. | [#2857](https://github.com/basefoundry/base/issues/2857) (S1), [PR #2897](https://github.com/basefoundry/base/pull/2897), [#2832](https://github.com/basefoundry/base/issues/2832) |
| 1.14, 22 December 2026 | Freeze duplicate summaries and remove routine sync duties. Retain live navigation, decisions, prompts, exporter and checks on canonical sources and direct edits. | [#2860](https://github.com/basefoundry/base/issues/2860) (S1), [PR #2879](https://github.com/basefoundry/base/pull/2879), [M1–M6 decision](https://github.com/basefoundry/base/issues/2860#issuecomment-7935520108). Later retirement and cleanup remain with [#2875](https://github.com/basefoundry/base/issues/2875) and [#2688](https://github.com/basefoundry/base/issues/2688). |
| 1.13, 17 December 2026 | Consolidate AR1-D1–D17, approved homes, role, ownership, lifecycle, D5 and risk authority. Closure requires Ramesh’s explicit acceptance of merged DESIGN and PLAN. | [#2803](https://github.com/basefoundry/base/issues/2803) (S3), [PR #2853](https://github.com/basefoundry/base/pull/2853) |
| 1.12, 17 December 2026 | Bound DR-8/11/12/26/29 wording and F1/N1 qualifications. | S2 [PR #2845](https://github.com/basefoundry/base/pull/2845), final head `9d35d996b16f37e013c72861701449547b8c544b`, merged as `cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4`. |
| Through 1.11 | Preserve the original appendices, formation rationale, partial supersession and restored loops, priorities and transition decisions. | [#2780](https://github.com/basefoundry/base/issues/2780), [immutable sources](#references) |

### Unnumbered changes

These changes have no separate revision number. Dates follow Git commit dates.

- 1 January 2027 — Determine Status across required slices and reserve non-PR exceptions for the maintainer. [Scope decision](https://github.com/basefoundry/base/issues/2673#issuecomment-8285914108).
- 28 December 2026 — Allow an eligible personal Ready to stand without repeat confirmation. Separate direction and attended exceptions remain. [PR #2997](https://github.com/basefoundry/base/pull/2997).
- 28 December 2026 — Add the post-rollout capability review to the release checklist. [PR #2972](https://github.com/basefoundry/base/pull/2972).
- 27 December 2026 — Separate the elapsed-time exception from required checks and reviews. [PR #2945](https://github.com/basefoundry/base/pull/2945).
- 25 December 2026 — Record the limited 1.11.0 release exception, since expired. [PR #2921](https://github.com/basefoundry/base/pull/2921).
- 25 December 2026 — Retarget Area links only. [PR #2901](https://github.com/basefoundry/base/pull/2901).

### Release authority

- §14.3, Base 1.11.0 — [#2876](https://github.com/basefoundry/base/issues/2876), [named release direction](https://github.com/basefoundry/base/issues/2876#issuecomment-8072489544). Expired at publication.
- §14.3, Base 1.12.0 — [#2925](https://github.com/basefoundry/base/issues/2925), [exact batch, conditions and expiry](https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728). Authority ended at publication on 28 December 2026, before the 29 December deadline.
- Timing only — [#2931](https://github.com/basefoundry/base/issues/2931), [PR #2945](https://github.com/basefoundry/base/pull/2945). This changes no review or check.

### Support and handoff

§§5.1, 10 and O10 — [#2671](https://github.com/basefoundry/base/issues/2671) records [Q1–Q5](https://github.com/basefoundry/base/issues/2671#issuecomment-7935044033),
[R3-F1 fork direction](https://github.com/basefoundry/base/issues/2671#issuecomment-7952653036), [S1 evidence](https://github.com/basefoundry/base/issues/2671#issuecomment-7987564959),
[independent verification](https://github.com/basefoundry/base/issues/2671#issuecomment-7990759494) and [Ramesh’s acceptance and direction](https://github.com/basefoundry/base/issues/2671#issuecomment-7991984448).
That resolves the support dependency for [#2672](https://github.com/basefoundry/base/issues/2672). Its Status migration remains separate.

### Proposals and authority

- §§2.2 and 12.11 — [#2666](https://github.com/basefoundry/base/issues/2666) retains the [candidate PRD principles](https://github.com/basefoundry/base/issues/2666#issuecomment-7807962124) and [source mismatch proposal](https://github.com/basefoundry/base/issues/2666#issuecomment-7811702779). Neither is adopted by preservation.
- §5.2, O15 — [#2673](https://github.com/basefoundry/base/issues/2673), [transition writer proposal](https://github.com/basefoundry/base/issues/2673#issuecomment-7811705549). Ownership remains open.
- §6.5 — [Base routing decision](https://github.com/basefoundry/base/issues/2924#issuecomment-8098080069). The bootstrap and activation prerequisites still require independent review.
- §12.13 — [accepted document reorganization](https://github.com/basefoundry/base/issues/2834#issuecomment-8064448624).
- §14.6 — [#2580](https://github.com/basefoundry/base/issues/2580), [preserved provider gateway designs](https://github.com/basefoundry/base/issues/2580#issuecomment-7811706927).
- §15, O4 — [#2668](https://github.com/basefoundry/base/issues/2668), [illustrative configuration proposal](https://github.com/basefoundry/base/issues/2668#issuecomment-7811704090).
- §19.5 — [#2840](https://github.com/basefoundry/base/issues/2840), [deferred fork integration](https://github.com/basefoundry/base/issues/2840#issuecomment-7811708226).

#### Consolidation and transition decisions

- [S1 report and original classifications](https://github.com/basefoundry/base/issues/2803#issuecomment-7645809753).
- [Twenty-nine maintainer dispositions](https://github.com/basefoundry/base/issues/2803#issuecomment-7763000579), [reconciled decisions](https://github.com/basefoundry/base/issues/2803#issuecomment-7775100985), [final planning review](https://github.com/basefoundry/base/issues/2803#issuecomment-7779948976) and [16 December direct decisions](https://github.com/basefoundry/base/issues/2803#issuecomment-7781225378).
- [AR1-D1–D17 authority](https://github.com/basefoundry/base/issues/2803#issuecomment-7807855611), [accepted map](https://github.com/basefoundry/base/issues/2803#issuecomment-7807858094), [corrected approval-state register](https://github.com/basefoundry/base/issues/2803#issuecomment-7807856866) and [independent amended-contract approval](https://github.com/basefoundry/base/issues/2803#issuecomment-7810873848).
- [IR1-D1–D4 maintainer decisions](https://github.com/basefoundry/base/issues/2780#issuecomment-7550552115).

### Delivery owners

Use the [work-package crosswalk](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk)
for sequencing. These are responsibility assignments, not activation records.

| Subject | Work |
| --- | --- |
| §§0, 9 and 12.13 | Reviewer rules and prompts [#2680](https://github.com/basefoundry/base/issues/2680), contributor map [#2681](https://github.com/basefoundry/base/issues/2681). Document contracts [#2666](https://github.com/basefoundry/base/issues/2666) and reviewer rules retain the proposed escalation mechanism. |
| §§3–4 | Comparative research [#2841](https://github.com/basefoundry/base/issues/2841) after accepted S3. One-off consolidation [#2803](https://github.com/basefoundry/base/issues/2803), common form [#2667](https://github.com/basefoundry/base/issues/2667), intake [#2571](https://github.com/basefoundry/base/issues/2571) and PR validation [#2572](https://github.com/basefoundry/base/issues/2572). |
| §§5–7, 10 and 18 | Configuration and freshness [#2668](https://github.com/basefoundry/base/issues/2668), field cutover [#2704](https://github.com/basefoundry/base/issues/2704), Status order [#2672](https://github.com/basefoundry/base/issues/2672), slice Status guidance [#2673](https://github.com/basefoundry/base/issues/2673), RD3–RD4 cleanup [#2745](https://github.com/basefoundry/base/issues/2745) and review bootstrap [#2928](https://github.com/basefoundry/base/issues/2928). |
| §§10 and 12 | Vocabulary and remap [#2832](https://github.com/basefoundry/base/issues/2832), inventory [#2675](https://github.com/basefoundry/base/issues/2675), reorganization [#2834](https://github.com/basefoundry/base/issues/2834), profile adoption [#2684](https://github.com/basefoundry/base/issues/2684). Installation layout and README reconciliation [#2900](https://github.com/basefoundry/base/issues/2900). |
| §§12.8–12.10 | Generation [#2839](https://github.com/basefoundry/base/issues/2839), path map [#2676](https://github.com/basefoundry/base/issues/2676), behavior [#2677](https://github.com/basefoundry/base/issues/2677), guide drift [#2678](https://github.com/basefoundry/base/issues/2678), decision links [#2679](https://github.com/basefoundry/base/issues/2679), pin enforcement [#2683](https://github.com/basefoundry/base/issues/2683). PR entries [#2572](https://github.com/basefoundry/base/issues/2572) and release assembly and completeness [#2670](https://github.com/basefoundry/base/issues/2670). |
| §§12.9 and 18 | Generated export proposals [#2686](https://github.com/basefoundry/base/issues/2686) and [#2687](https://github.com/basefoundry/base/issues/2687) closed as Not planned. Compatibility and retirement [#2875](https://github.com/basefoundry/base/issues/2875) precede cleanup [#2688](https://github.com/basefoundry/base/issues/2688). |
| §§14–15 | Documentation route [#2932](https://github.com/basefoundry/base/issues/2932), conversation resolution [preflight](https://github.com/basefoundry/base/issues/2674) and [live verification](https://github.com/basefoundry/base/issues/2973), repair and authoring gates [#2581](https://github.com/basefoundry/base/issues/2581) and [#2785](https://github.com/basefoundry/base/issues/2785), human approval keys [#2988](https://github.com/basefoundry/base/issues/2988). |
| §§17–21 | CodeQL [#2838](https://github.com/basefoundry/base/issues/2838), nightly reporting [#2564](https://github.com/basefoundry/base/issues/2564), retrieval baseline [#2585](https://github.com/basefoundry/base/issues/2585), fork validation [#2840](https://github.com/basefoundry/base/issues/2840), association preflight [#2570](https://github.com/basefoundry/base/issues/2570) and original controller [#2555](https://github.com/basefoundry/base/issues/2555). |

## References

See [Version History](#version-history) for decision evidence and the owners of delivery work.

- [Companion implementation plan](IMPLEMENTATION-PLAN.md) — delivery/status/verification.
- [Binding Base profile](BASE-PROFILE.md) — actual tool/account defaults, current sources and exceptions.
- [GitHub workflow](../github-workflow.md) — operations, including the full rollback procedure.
- [Normative standards](../../STANDARDS.md) and [contribution guidance](../../CONTRIBUTING.md).
- [Immutable complete DESIGN before S3](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/DESIGN.md) and [PLAN before S3](https://github.com/basefoundry/base/blob/cfdd744c1133a4ad02a3acf89d2cc4b9aefb70d4/docs/governance/IMPLEMENTATION-PLAN.md).
- [ADR guidance](https://adr.github.io/), [Diátaxis](https://diataxis.fr/) and [arc42](https://arc42.org/overview/) explain the document shapes; Base's accepted rules control its choices.
- [GitHub private advisory forks](https://docs.github.com/en/code-security/tutorials/fix-reported-vulnerabilities/collaborate-in-a-fork) and [Actions secure use](https://docs.github.com/en/actions/reference/security/secure-use) support the security boundaries and documented unverified limits.

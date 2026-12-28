# ADR-0003 — Let a repository setting decide when agents may set Ready and merge

- Status: Accepted
- Acceptance: [Ramesh, 28 December 2026](https://github.com/basefoundry/base/pull/2993#issuecomment-8142467271)
- Date: 2026-12-28
- Area: Development Governance
- Originating issue: [#2988](https://github.com/basefoundry/base/issues/2988)
- Originating PR: [#2993](https://github.com/basefoundry/base/pull/2993)
- Affected design documents: [Human approval gates](../governance/DESIGN.md#147-human-approval-gates), [Ready approval](../governance/DESIGN.md#64-ready-approval), [Merge gate](../governance/DESIGN.md#86-merge-gate), [Relaxed rules list](../governance/IMPLEMENTATION-PLAN.md#rules-relaxed-for-the-rollout)
- Supersedes: None. No earlier ADR covers this. It replaces the maintainer-only Ready and merge rules in DESIGN 1.24 (§§5.2, 6.4, 8.6 and 15.3) and open question O13.
- Superseded by: None

## Context

Ramesh maintains Base alone and directs agents to take named issues through
review, implementation and merge. DESIGN reserved Ready and every merge for him.
Each finished piece of work therefore waited for him to repeat a decision that he
had already made when he named the work. Practice and rules had drifted apart.

[#2574](https://github.com/basefoundry/base/issues/2574) proposed classes of pull
request that could merge without human review. It was closed because the design
then required a human to merge every pull request.

## Decision

1. Ready and merge each have two modes: maintainer only, or delegated for a named
   batch. Four gates in `base_manifest.yaml` select the mode, one set for High-risk
   work and one for all other work. A gate that is missing or unclear means
   maintainer only.
2. Delegation needs both a gate set to `false` and a current direction in which
   Ramesh names the issue. It never replaces independent review or required checks.
3. Ramesh always decides on workflows, rulesets, credentials, security, trust,
   installers, MCP paths, the gates, the protected paths list, decision records,
   releases, Done, overrides and lowering risk.
4. Some of this is a deliberate relaxation for the governance rollout. High-risk
   work can be delegated like other work, and naming a governance issue in a batch
   counts as approval to merge its pull request. The stricter target is maintainer
   approval for all High-risk work.
5. Every relaxed rule is on one list, with a reason and a condition for tightening
   it. [#2989](https://github.com/basefoundry/base/issues/2989) tracks the review.
   Other projects do not get the gates before that review.

This reverses the position that closed #2574 and replaces
[#2956](https://github.com/basefoundry/base/issues/2956). Ramesh gave the direction
on 28 December 2026 in #2988 and in his
[v1.12.0 decision](https://github.com/basefoundry/base/issues/2925#issuecomment-8140517728).

## Rationale

Naming the work is the real human decision. Repeating it for each issue and pull
request adds waiting time but no new information once an independent reviewer and
the required checks have passed.

A setting in the manifest can be changed by one small pull request that Ramesh
approves, so a change of mode never needs a design edit. Two risk sets let him
tighten High-risk work later without touching anything else.

## Alternatives considered

- **Keep both actions with the maintainer.** This is the safest option, but he
  would have to confirm every step of work that he already directed.
- **Write the current mode in the design or the Base profile.** Every change of
  mode would then need a governance document edit.
- **Use a label, comment or environment variable.** Any of these can change
  without a reviewed pull request.
- **Use a separate settings file.** Older Base versions would keep reading the
  manifest, but settings that the design assigns to the manifest would have a
  second home.

## Consequences

- Agents can finish routine named work without waiting for a second confirmation.
- A destructive or breaking change outside the protected areas can merge on
  independent review and tests alone, without a second look from Ramesh.
- Agents share Ramesh's GitHub account. The gates limit what agents are authorized
  to do. GitHub does not enforce them until agents have their own identity.
- Once a gate is added to Base's own manifest, Base 1.11.0 can no longer read it.
- Ramesh reviews the relaxed rules once the rollout is complete and a few
  stabilization releases have shipped, or sooner if other regular contributors
  join or a delegated merge causes serious harm.

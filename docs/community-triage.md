<a id="community-triage"></a>
# Community Support and Contributions

Use this guide to ask a question, report an issue or volunteer for Base work.
[Community Support](community-support.md) explains question routing, response
and escalation; this page explains contribution entry and the handoff into
Base's issue lifecycle.

The Discussions front door, community label vocabulary and private-advisory
route are shared by Base, base-cli and base-bash-libs. **Lifecycle, readiness
and start requirements below apply to Base.** Other repositories follow their
own contribution guidance until they adopt the profile. Support is an activity;
Triage is Base's internal planning stage.

## Response target

The shared public-support working target is to acknowledge or assess a clear
question within 7 calendar days when capacity allows, and to provide a
substantive next step, evidence request or honest deferral within 14 calendar
days. These are service targets, not a promise that every issue will be answered.

If a question is unanswered after 14 days, add one concise follow-up with the
missing context. At the next monthly support review, either keep it open with
an explicit next step, request reproduction evidence, request design work or
close it with a human-readable reason. Do not auto-close an issue
solely because it is old.

## Labels

Use the existing repository category label (`bug`, `enhancement`,
`documentation`, `ci`, or `security`) as the primary classification. The shared
community label vocabulary is:

| Label | Meaning | Use it when |
| --- | --- | --- |
| `good first issue` | A narrow task that an outside contributor can complete with public documentation and tools | Acceptance criteria and validation are explicit; no private architecture or cross-repository setup is required |
| `help wanted` | Maintainers welcome an outside contribution | The work is contribution-ready, even when it is not a first issue |
| `needs design` | An explicit design decision is still required | Do not advertise the issue as starter work until the decision is recorded |
| `needs reproduction` | Evidence is insufficient to assess behavior | Request version, environment and minimal reproduction without requesting secrets |
| `adoption support` | The issue concerns onboarding, usage or an adopter-facing support gap | Route broad questions to Discussions first |

In Base, advertise either `good first issue` or `help wanted` only while the
issue is at **Ready**. Maintainers remove advertising labels when an issue
returns to **Triage**. A label on a non-Ready issue grants no start authority.
See [Starter Issues](github-workflow.md#starter-issues) for the additional
first-contribution criteria.

Where the repository uses a Project Area field, use it for ownership rather
than encoded area labels. Repository-specific Project fields and assignment
policies remain authoritative. For a Base fork contributor, an assignment
counts as direction only when a maintainer assigns a Ready issue in a way that
directs that contributor's stated scope; assignment is not itself Ready.

## Issue lifecycle

Community and internal contributors use one Base issue lifecycle:
**Backlog → Triage → Ready → In Progress → In Review → Done**. The canonical
[DESIGN §5 rules](governance/DESIGN.md#5-lifecycle) define readiness, transitions,
slice evidence and maintainer authority; this page adds no community state or
approval step.

Opening a Base issue, including a support-form, blank or API-created issue,
enters Project Intake **Backlog**. Base's author agent records **Triage** when
planning begins. A support conversation or claim does not grant implementation
authority: work starts with a **Ready issue plus maintainer direction**.

### Claiming work

For a fork contributor in Base, maintainer direction is either:

1. A **Ready** issue the maintainer has advertised with `good first issue` or
   `help wanted`. This is standing direction for any outside contributor while
   it remains Ready.
2. For any other Ready issue, a maintainer comment or assignment on the issue
   directing that contributor's stated scope.

An open, unadvertised or non-Ready issue, or a claim comment alone, is not
direction. A label on an issue that is not at Ready does not count. Before
starting, search existing branches and pull requests and comment with your
intended scope to avoid duplicate work. This is coordination, not authorization;
do not create a second PR when one is already active. Do not proceed merely
because no acknowledgement arrives.

Follow [First External Change](contributor-first-change.md) for ordinary fork,
clone, branch and focused-validation commands. Under
[DESIGN §19.5](governance/DESIGN.md#195-external-contributors), external forks
need no `basectl`, local worktree or particular AI vendor/two-tool ownership.
The same validation, independent-review, security and human-merge gates apply;
Base supplies the independent reviewer. Internal implementation keeps the
issue-backed branch/worktree workflow.

## Starter queue baseline

This is the historical **2026-09-14** baseline: eight open, focused issues,
then labeled `documentation`, `good first issue` and `help wanted`. These rows
are not current advertisements, assignments or Ready evidence. For Base work,
check current Ready status and the direction described above; other repositories
retain their own contribution rules. No queue refresh is implied.

| Repository | Issue | Contribution shape | Focused validation |
| --- | --- | --- | --- |
| Base | [#2278](https://github.com/basefoundry/base/issues/2278) | First-run troubleshooting decision tree | Internal-link review and `git diff --check` |
| Base | [#2279](https://github.com/basefoundry/base/issues/2279) | Focused JSON output example | Documented read-only command and link review |
| Base | [#2280](https://github.com/basefoundry/base/issues/2280) | Downstream release smoke test | Public release-doc review and `git diff --check` |
| base-cli | [#344](https://github.com/basefoundry/base-cli/issues/344) | Five-minute `run_app` consumer recipe | Recipe run, focused test, and `git diff --check` |
| base-cli | [#345](https://github.com/basefoundry/base-cli/issues/345) | Strict Node JSON consumer validation | Node contract command and link review |
| base-cli | [#346](https://github.com/basefoundry/base-cli/issues/346) | Optional output-format dependency guide | Metadata/message review and `git diff --check` |
| base-bash-libs | [#491](https://github.com/basefoundry/base-bash-libs/issues/491) | Bash 4.2 support and validation quickstart | Focused help/validation command and link review |
| base-bash-libs | [#492](https://github.com/basefoundry/base-bash-libs/issues/492) | Consumer-kit contribution path | Focused consumer-kit BATS test and link review |

Promote a Base code issue to `good first issue` only when it is at **Ready** and
its acceptance criteria, test fixture and public setup path are equally
explicit. Remove the label if a task needs private architecture knowledge or
cross-repository changes; remove advertising labels on return to Triage.

## Monthly review

The monthly community-support review is a shared support activity, not another
Project lifecycle or a mandate to adopt Base's Status rules in other repositories.
The first review was scheduled for **2026-10-01**; its historical record belongs
on [#2268](https://github.com/basefoundry/base/issues/2268), not on each new
contribution issue. The dated baseline for that review was:

- eight starter issues listed above, all open and unassigned at that time;
- the shared labels present in Base, base-cli and base-bash-libs;
- public Discussions enabled at the organization front door; and
- no response-time promise beyond the 7/14-day working targets.

At each review, record support activity and next actions, remove stale starter
advertisements, and note intentional closure or deferral. Counts such as new,
ready, claimed, blocked, in-review and done are observations, not extra Project
states or approval evidence. Base readiness/review/completion follows DESIGN §5;
other repositories follow their own guidance. A useful review can report that
no change was needed. Do not manufacture prompts, comments or activity to make
the numbers look healthier.

## Discussion handoff

Use the [community support workflow](community-support.md#from-discussion-to-issue)
when a Discussion becomes actionable. Open the issue in the repository owning
the behavior, with a non-sensitive backlink. The issue owns acceptance criteria;
the PR owns implementation and validation; the original discussion remains
linked as design context. Security reports bypass public support and use the
existing private-advisory route.

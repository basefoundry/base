# Pre-pilot governance baseline

Both sampled Base PRs had actionable review findings. One needed two
new approvals as the author changed the head. Both merged with an approval
on the last reviewed head. This is a historical comparison for the
[issue pilot](https://github.com/basefoundry/base/issues/2576) and
[PR pilot](https://github.com/basefoundry/base/issues/2573). Publish it
before either starts. [Ongoing reporting](https://github.com/basefoundry/base/issues/2781)
is separate.

## Sample manifest

On 27 December 2026 we selected one complete UTC day of v1.11.0 history
in `basefoundry/base` before counting outcomes. The interval is
12 December 2026 00:00 UTC inclusive to 13 December 00:00 UTC exclusive.
Include every first-parent squash merge in that interval and its owning
issue. This bounds manual verification while keeping all outcomes on the
chosen day. For each pair read the public issue comments, PR discussion,
reviews and inline threads through its merge, including earlier rounds.
Later comments and unrelated linked work are outside the observation window.

Run from a clone with the [release commit](https://github.com/basefoundry/base/commit/1128f767332b87167e9381daf91a48b671372573).
The filter uses committer time in Unix seconds so local timezone cannot
move a merge across the boundary.

```sh
git log --first-parent --format='%ct %H %s' 1128f767332b87167e9381daf91a48b671372573 |
  awk '$1 >= 1797033600 && $1 < 1797120000'
```

| Merge UTC | Commit | PR and owning issue | Public records |
| --- | --- | --- | --- |
| 06:46:09 | `7e6607d6` | [#2800](https://github.com/basefoundry/base/pull/2800) and [#2761](https://github.com/basefoundry/base/issues/2761) | Checkout refresh. Issue and PR reviews in comments. |
| 07:08:18 | `43fb628a` | [#2804](https://github.com/basefoundry/base/pull/2804) and [#2569](https://github.com/basefoundry/base/issues/2569) | Branch enforcement. Issue investigation and PR review threads. |

No in-window exclusions. The nearest excluded merges are
[#2797](https://github.com/basefoundry/base/pull/2797) on 11 December UTC
and [#2798](https://github.com/basefoundry/base/pull/2798) on 13 December UTC.
The former is dated 12 December in India. Each included issue belongs to
the v1.11.0 milestone. The cohort excludes unmerged and abandoned work.

## Measures and calculations

### Evidence ledger

- **Issue #2761.** [Round 1](https://github.com/basefoundry/base/issues/2761#issuecomment-7443352473)
  and its [addendum](https://github.com/basefoundry/base/issues/2761#issuecomment-7443369486)
  prompted [one revision](https://github.com/basefoundry/base/issues/2761#issuecomment-7463502507)
  including impact rows 2 and 6. [Round 2](https://github.com/basefoundry/base/issues/2761#issuecomment-7490233272)
  rechecked the same fingerprint. The [Ready direction](https://github.com/basefoundry/base/issues/2761#issuecomment-7490550362)
  and [correction](https://github.com/basefoundry/base/issues/2761#issuecomment-7553088913)
  add no rounds.
- **PR #2800.** [Round 1](https://github.com/basefoundry/base/pull/2800#issuecomment-7556596895)
  approved `c7f0fbf7` with N1–N5. The maintainer
  [selected all five fixes](https://github.com/basefoundry/base/pull/2800#issuecomment-7560630227).
  [Round 2](https://github.com/basefoundry/base/pull/2800#issuecomment-7619135420)
  approved `a3deb640` with R2-N1–N3. The maintainer
  [selected N2 and deferred N1 and N3](https://github.com/basefoundry/base/pull/2800#issuecomment-7645560078).
  [Round 3](https://github.com/basefoundry/base/pull/2800#issuecomment-7646481747)
  approved `78cd58c2` with R3-N1, leading to a
  [body-only correction](https://github.com/basefoundry/base/pull/2800#issuecomment-7646574901)
  of the help change in category 4.
- **Issue #2569.** The [investigation](https://github.com/basefoundry/base/issues/2569#issuecomment-7630203234)
  and [corroboration](https://github.com/basefoundry/base/issues/2569#issuecomment-7631914974)
  supply implementation evidence. Neither gives an issue verdict.
- **PR #2804.** [Round 1](https://github.com/basefoundry/base/pull/2804#pullrequestreview-6304329857)
  requested changes at `bc0ae4ad` for F1 and F2. The
  [revision](https://github.com/basefoundry/base/pull/2804#issuecomment-7631999338)
  updated documentation, help and impact statements.
  [Round 2](https://github.com/basefoundry/base/pull/2804#pullrequestreview-6310979042)
  approved `36197761` with both fixed and no new findings.

### Recount

Each sum below follows the ledger in pair order, #2761/#2800 then
#2569/#2804. A zero counts verified absence within the specified records.
Off-platform activity is unavailable.

| Measure | Counting rule | Result |
| --- | --- | --- |
| Review rounds | One numbered independent evaluation with verdict per item and round, including rechecks. Exclude addenda, replies, duplicate threads and corrections. | Issues 2 + 0 = 2 recorded. PRs 3 + 2 = 5. |
| Stale verdicts | Count a Ready or Approved superseded by a changed contract fingerprint or PR head before merge. | Issues 0 among two recorded Ready verdicts. PRs 2 + 0 = 2 among four approvals. Both earlier #2800 approvals went stale. The #2804 negative verdict was never an approval. |
| Real PR findings | One distinct reviewer-labelled defect or correction per PR, round and finding ID, including actionable nits and deferrals. Exclude optional suggestions, observations and repeats. | (5 + 3 + 1) + (2 + 0) = 11. Both Codex-authored PRs had at least one, 2/2. The two #2804 inline threads restate F1 and F2. |
| Rework | Count author responses recording a revision after review, once per round regardless of file count. | Issue bodies 1 + 0 = 1. PRs 3 + 1 = 4, including three changed heads and one body-only fix. |
| Changed documentation impact | Count PRs whose response explicitly revised Docs Impact at least once. | 1 + 1 = 2. See #2800 round 3 and #2804 round 1. |
| Disputes and escalations | Count findings explicitly contested by the author and findings explicitly referred for adjudication, separately. | 0 disputes and 0 escalations recorded across both pairs. Agreed deferrals are separate. |
| Manual interventions | Count rounds with explicit maintainer selection of which PR findings to fix or defer. Exclude routine Ready and merge actions. | 2 + 0 = 2 selection decisions, both on #2800. |
| Bypasses | Count sampled PRs merged without an approval on the final head. | 0/2. See both final verdicts and the last author changes. Issue review bypass status for #2569 is unavailable from absence of a verdict alone. |
| Escapes | Count defects introduced by a sampled PR and first confirmed after merge. | Unavailable for both. Observation ends at merge. Known deferrals precede merge. |
| Human minutes | Sum recorded active human review and intervention minutes per pair. | Unavailable for both. Comment timestamps include waiting. |
| Historical tokens | Sum reported model token use by round, then by item. | Unavailable for both. The ledger lacks usage totals. |

### Detection sources

Classify the 11 PR findings above by the evidence used to show the
disconnect. Count each ID once. Prefer a direct behavioral reproduction
when the same finding also cites documentation. Exclude the original issue
investigations and subsequent verification of fixes.

- **Hand testing, 6.** Count reviewer-run probes on the actual reviewed
  behavior, including locally simulated conditions. #2800 round 1 N1,
  N2, N3 and N5 reproduce a race, failed retry, empty diagnostic and
  incorrect first-fetch message. Round 2 N1 and N3 reproduce a ref-only
  retry failure and a tagged-ref mismatch. These are manual review probes.
  The time spent by a human running tests separately is unavailable.
- **Documentation drift audits, 3.** Count written claims contradicted by
  the implementation or configured enforcement. #2800 R3-N1 compares the
  impact statement with changed help. #2804 F1 and F2 compare enforcement
  claims with actual ruleset capabilities and the default-branch gate.
- **Test coverage gaps, 2.** #2800 round 1 N4 and round 2 N2 concern
  unreachable assertions or missing regression coverage. Exclude these
  from both disconnect counts even where a mutation demonstrated the gap.
  The cross-check is 6 + 3 + 2 = 11.

## Sources and limits

Public records retrieved 27 December 2026 can be edited or removed. Use
the linked comment and review IDs and commit prefixes to check for drift.
No private transcripts, advisory content or credentials enter this report.

[PLAN §7.3](IMPLEMENTATION-PLAN.md#73-pilot-evidence) attributes the estimate
that about **60% of Codex PRs** had a real finding to the maintainer.
Its original sample boundaries, numerator and denominator are unavailable
from that record. Keep it separate from this two-PR count. The historical
5–9 December 2026 bypasses are baseline context only. Their count is
unavailable here. Those dates fall outside the merge interval even though
some review activity overlaps. No bypass provides successful-loop stage
exit evidence.

This single day favors completed changes, includes only two kinds of work
and misses private or undocumented findings. It cannot establish a population
rate, a trend or a causal effect. Preserve the manifest and definitions for
later comparisons under [DESIGN §17.4](DESIGN.md#174-proof-plan-and-metrics--decided).

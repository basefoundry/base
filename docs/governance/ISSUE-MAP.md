# Governance issue map — 23 December 2026

Base main pinned for this read: `6f08b4ba8dc0e3290068a38f4add6e7ffed876a3` (plan v4.13). Live read: **2026-12-23T09:40:58.545703+00:00 → 2026-12-23T09:41:36.170295+00:00 (UTC)**.
This is a dated, manual snapshot, not continuously maintained. [Live issues](https://github.com/basefoundry/base/issues) and the [plan](IMPLEMENTATION-PLAN.md) are authoritative.
**This page authorizes no work. Starting requires Ramesh’s Ready and direction; native unblock, plan gates and Project Status are separate questions.**
Scope and destination: [#2835](https://github.com/basefoundry/base/issues/2835), [D1](https://github.com/basefoundry/base/issues/2835#issuecomment-7758870295); local identities: [accepted Step 8 map](https://github.com/basefoundry/base/issues/2665#repository-rollout-issues).

## Package coverage

The [§5 crosswalk](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) supplies these 17 packages: 27 Base issues and nine local adoption issues. References to another package are not duplicate ownership.
Excluded later work: #2781–#2785; prerequisite references (#2671, #2581/#2602/#2577) and PR #2710 are not package rows. Package 8’s adoption part belongs to package 12: [§5, package 8](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk) sends other repositories to Stage 4; [§4.4](IMPLEMENTATION-PLAN.md#44-base-115--stage-4-repository-adoption) puts their Project-field migration in each adoption train.

| Package | Plan target | Owning row issues / gap |
| --- | --- | --- |
| 1 | 1.12 | [#2666](https://github.com/basefoundry/base/issues/2666) |
| 2 | 1.12 | [#2667](https://github.com/basefoundry/base/issues/2667) |
| 3 | 1.12 | [#1613](https://github.com/basefoundry/base/issues/1613), [#2668](https://github.com/basefoundry/base/issues/2668) |
| 4 | 1.12 | [#2576](https://github.com/basefoundry/base/issues/2576) |
| 5 | 1.12 | [#2669](https://github.com/basefoundry/base/issues/2669), [#2670](https://github.com/basefoundry/base/issues/2670) |
| 6 | 1.12 | [#2573](https://github.com/basefoundry/base/issues/2573) |
| 7 | 1.13 | [#2571](https://github.com/basefoundry/base/issues/2571), [#2572](https://github.com/basefoundry/base/issues/2572), [#2673](https://github.com/basefoundry/base/issues/2673) |
| 8 | cutover delivered; Status 1.12; adoption 1.15 | [#2704](https://github.com/basefoundry/base/issues/2704), [#2672](https://github.com/basefoundry/base/issues/2672) |
| 9 | 1.12 | [#2674](https://github.com/basefoundry/base/issues/2674) |
| 11 | 1.14 | [#2676](https://github.com/basefoundry/base/issues/2676), [#2677](https://github.com/basefoundry/base/issues/2677), [#2678](https://github.com/basefoundry/base/issues/2678), [#2679](https://github.com/basefoundry/base/issues/2679) |
| 12 | 1.15 | [#2684](https://github.com/basefoundry/base/issues/2684), [#2685](https://github.com/basefoundry/base/issues/2685); nine local rows below |
| 16 | 1.12 | [#2680](https://github.com/basefoundry/base/issues/2680), [#2681](https://github.com/basefoundry/base/issues/2681) |
| 17 | 1.12 | [#2583](https://github.com/basefoundry/base/issues/2583) |
| 19 | 1.13 | [#2682](https://github.com/basefoundry/base/issues/2682) |
| 20 | 1.14 | [#2683](https://github.com/basefoundry/base/issues/2683) |
| 21 | 1.14 | [#2599](https://github.com/basefoundry/base/issues/2599), [#2580](https://github.com/basefoundry/base/issues/2580) |
| 26 | 1.12 tooling | **Gap: no dedicated issue assigned** ([§4.1 item 1](IMPLEMENTATION-PLAN.md#41-base-112--stage-1-manual-loops)) |

## Row issues: live state, native blockers, plan gates and authorization

All Project identifiers below belong to `basefoundry`; every returned Project item is shown. Gate IDs refer to the next section; `?` means applicability: **Ramesh decides**. Only G7 has an explicit pre-pin development/local-run allowance for #2677–#2679 ([§4.3](IMPLEMENTATION-PLAN.md#43-base-114--stage-3-pinned-checks-and-read-only-review), [§5](IMPLEMENTATION-PLAN.md#5-work-package-crosswalk)).

| Base issue | State / close evidence | Owning milestone | Project Status | Open native blockers | Plan gates |
| --- | --- | --- | --- | --- | --- |
| [#1613](https://github.com/basefoundry/base/issues/1613) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#2666](https://github.com/basefoundry/base/issues/2666) | G1, G2, G5 |
| [#2571](https://github.com/basefoundry/base/issues/2571) | Open | base:v1.13.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#2842](https://github.com/basefoundry/base/issues/2842), [#2583](https://github.com/basefoundry/base/issues/2583), [#2576](https://github.com/basefoundry/base/issues/2576), [#2668](https://github.com/basefoundry/base/issues/2668), [#2667](https://github.com/basefoundry/base/issues/2667), [#2573](https://github.com/basefoundry/base/issues/2573) | G5; G6 for release/pin |
| [#2572](https://github.com/basefoundry/base/issues/2572) | Open | base:v1.13.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2680](https://github.com/basefoundry/base/issues/2680), [#2669](https://github.com/basefoundry/base/issues/2669), [#2573](https://github.com/basefoundry/base/issues/2573), [#2570](https://github.com/basefoundry/base/issues/2570) | G5; G6 for release/pin |
| [#2573](https://github.com/basefoundry/base/issues/2573) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#2674](https://github.com/basefoundry/base/issues/2674), [#2583](https://github.com/basefoundry/base/issues/2583), [#2680](https://github.com/basefoundry/base/issues/2680), [#2669](https://github.com/basefoundry/base/issues/2669) | G1?, G2?, G5, G4 |
| [#2576](https://github.com/basefoundry/base/issues/2576) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#2583](https://github.com/basefoundry/base/issues/2583), [#2680](https://github.com/basefoundry/base/issues/2680), [#2667](https://github.com/basefoundry/base/issues/2667) | G1?, G2?, G5, G4 |
| [#2580](https://github.com/basefoundry/base/issues/2580) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2683](https://github.com/basefoundry/base/issues/2683), [#2680](https://github.com/basefoundry/base/issues/2680), [#2679](https://github.com/basefoundry/base/issues/2679), [#2678](https://github.com/basefoundry/base/issues/2678), [#2677](https://github.com/basefoundry/base/issues/2677), [#2599](https://github.com/basefoundry/base/issues/2599), [#2572](https://github.com/basefoundry/base/issues/2572), [#2571](https://github.com/basefoundry/base/issues/2571), [#2570](https://github.com/basefoundry/base/issues/2570) | G5, G6 for released checker, G7 for hosted CI, G8 for runs |
| [#2583](https://github.com/basefoundry/base/issues/2583) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | none | G1?, G2?, G5? |
| [#2599](https://github.com/basefoundry/base/issues/2599) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2680](https://github.com/basefoundry/base/issues/2680), [#2666](https://github.com/basefoundry/base/issues/2666), [#2573](https://github.com/basefoundry/base/issues/2573) | G5, G6?, G7 for hosted CI |
| [#2666](https://github.com/basefoundry/base/issues/2666) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | none | G1?, G2?, G5? |
| [#2667](https://github.com/basefoundry/base/issues/2667) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2666](https://github.com/basefoundry/base/issues/2666) | G1?, G2, G5 |
| [#2668](https://github.com/basefoundry/base/issues/2668) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#1613](https://github.com/basefoundry/base/issues/1613) | G1, G2, G5 |
| [#2669](https://github.com/basefoundry/base/issues/2669) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2666](https://github.com/basefoundry/base/issues/2666) | G1, G2, G5 |
| [#2670](https://github.com/basefoundry/base/issues/2670) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2669](https://github.com/basefoundry/base/issues/2669) | G1, G2, G5 |
| [#2672](https://github.com/basefoundry/base/issues/2672) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2671](https://github.com/basefoundry/base/issues/2671), [#2666](https://github.com/basefoundry/base/issues/2666) | G1?, G2, G5, G3 |
| [#2673](https://github.com/basefoundry/base/issues/2673) | Open | base:v1.13.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2672](https://github.com/basefoundry/base/issues/2672), [#2668](https://github.com/basefoundry/base/issues/2668), [#2667](https://github.com/basefoundry/base/issues/2667), [#2576](https://github.com/basefoundry/base/issues/2576), [#2573](https://github.com/basefoundry/base/issues/2573) | G5; G6 for release/pin |
| [#2674](https://github.com/basefoundry/base/issues/2674) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | none | G1?, G2?, G5? |
| [#2676](https://github.com/basefoundry/base/issues/2676) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | none | G5, G6?, G7 for hosted CI |
| [#2677](https://github.com/basefoundry/base/issues/2677) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2676](https://github.com/basefoundry/base/issues/2676) | G5, G6?, G7 for hosted CI, G8 for runs |
| [#2678](https://github.com/basefoundry/base/issues/2678) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2676](https://github.com/basefoundry/base/issues/2676) | G5, G6?, G7 for hosted CI, G8 for runs |
| [#2679](https://github.com/basefoundry/base/issues/2679) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2676](https://github.com/basefoundry/base/issues/2676), [#2669](https://github.com/basefoundry/base/issues/2669), [#2666](https://github.com/basefoundry/base/issues/2666) | G5, G6?, G7 for hosted CI, G8 for runs |
| [#2680](https://github.com/basefoundry/base/issues/2680) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Triage | [#2666](https://github.com/basefoundry/base/issues/2666) | G1?, G2, G5 |
| [#2681](https://github.com/basefoundry/base/issues/2681) | Open | base:v1.12.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2666](https://github.com/basefoundry/base/issues/2666) | G1?, G2, G5 |
| [#2682](https://github.com/basefoundry/base/issues/2682) | Open | base:v1.13.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2674](https://github.com/basefoundry/base/issues/2674), [#2673](https://github.com/basefoundry/base/issues/2673) | G5; G6 for release/pin |
| [#2683](https://github.com/basefoundry/base/issues/2683) | Open | base:v1.14.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2682](https://github.com/basefoundry/base/issues/2682) | G5, G6 for pinning; G7 own deliverable |
| [#2684](https://github.com/basefoundry/base/issues/2684) | Open | base:v1.15.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2683](https://github.com/basefoundry/base/issues/2683), [#2682](https://github.com/basefoundry/base/issues/2682), [#2681](https://github.com/basefoundry/base/issues/2681), [#2680](https://github.com/basefoundry/base/issues/2680), [#2674](https://github.com/basefoundry/base/issues/2674), [#2672](https://github.com/basefoundry/base/issues/2672), [#2669](https://github.com/basefoundry/base/issues/2669), [#2668](https://github.com/basefoundry/base/issues/2668), [#2667](https://github.com/basefoundry/base/issues/2667), [#2583](https://github.com/basefoundry/base/issues/2583), [#2573](https://github.com/basefoundry/base/issues/2573) | G9 |
| [#2685](https://github.com/basefoundry/base/issues/2685) | Open | base:v1.15.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog | [#2683](https://github.com/basefoundry/base/issues/2683), [#2682](https://github.com/basefoundry/base/issues/2682), [#2680](https://github.com/basefoundry/base/issues/2680), [#2674](https://github.com/basefoundry/base/issues/2674), [#2672](https://github.com/basefoundry/base/issues/2672), [#2669](https://github.com/basefoundry/base/issues/2669), [#2667](https://github.com/basefoundry/base/issues/2667), [#2583](https://github.com/basefoundry/base/issues/2583) | G9 |
| [#2704](https://github.com/basefoundry/base/issues/2704) | Closed completed; 2026-12-03T13:00:30Z | base:v1.11.0 | [P10](https://github.com/orgs/basefoundry/projects/10):Done | none | completed evidence; no start classification |

All nine local adoption issues are **Open**, have **no open native blocker**, and have **unassigned milestones in their own repository**. Each is **natively unblocked, gated by G9**; none is authorized by this map.

| Local adoption issue | Owning milestone | Project Status |
| --- | --- | --- |
| [base-cli#507](https://github.com/basefoundry/base-cli/issues/507) | base-cli:unassigned | [P14](https://github.com/orgs/basefoundry/projects/14):Backlog |
| [base-bash-libs#585](https://github.com/basefoundry/base-bash-libs/issues/585) | base-bash-libs:unassigned | [P8](https://github.com/orgs/basefoundry/projects/8):Backlog |
| [banyanlabs#87](https://github.com/basefoundry/banyanlabs/issues/87) | banyanlabs:unassigned | [P13](https://github.com/orgs/basefoundry/projects/13):Backlog |
| [base-workspace#19](https://github.com/basefoundry/base-workspace/issues/19) | base-workspace:unassigned | [P12](https://github.com/orgs/basefoundry/projects/12):Backlog |
| [base-platform-tools#16](https://github.com/basefoundry/base-platform-tools/issues/16) | base-platform-tools:unassigned | [P11](https://github.com/orgs/basefoundry/projects/11):Backlog |
| [base-demo#372](https://github.com/basefoundry/base-demo/issues/372) | base-demo:unassigned | [P9](https://github.com/orgs/basefoundry/projects/9):Backlog |
| [base-cli-demo#61](https://github.com/basefoundry/base-cli-demo/issues/61) | base-cli-demo:unassigned | [P15](https://github.com/orgs/basefoundry/projects/15):Backlog |
| [base-bash-libs-demo#84](https://github.com/basefoundry/base-bash-libs-demo/issues/84) | base-bash-libs-demo:unassigned | [P16](https://github.com/orgs/basefoundry/projects/16):Backlog |
| [homebrew-base#96](https://github.com/basefoundry/homebrew-base/issues/96) | homebrew-base:unassigned | [P10](https://github.com/orgs/basefoundry/projects/10):Backlog |

## Plan gates and start readiness

**Start candidates — not approved: none established within this read.**
**Natively unblocked, gated:** [#2666](https://github.com/basefoundry/base/issues/2666) (P10:Triage; G1?, G2?, G5?), [#2583](https://github.com/basefoundry/base/issues/2583) (P10:Triage; G1?, G2?, G5?), [#2674](https://github.com/basefoundry/base/issues/2674) (P10:Backlog; G1?, G2?, G5?), [#2676](https://github.com/basefoundry/base/issues/2676) (P10:Backlog; G5, G6?, G7 for hosted CI), plus the nine local rows (all Backlog; G9). Their unsatisfied/unclear gates appear above and below. Closed #2704 is in neither list.

| Gate | Plan citation / restricted work | Status at read time |
| --- | --- | --- |
| G1 | [§3 Step 10](IMPLEMENTATION-PLAN.md#step-10-release-base-111): Stage 1 tooling waits for shipped 1.11 and maintainer direction | **Unmet:** no 1.11 release/tag; latest published release/tag [v1.10.5](https://github.com/basefoundry/base/releases/tag/v1.10.5). Whether manual/document/setting work (#2666/#2583/#2573/#2576/#2667/#2672/#2674/#2680/#2681) is tooling: Ramesh decides. |
| G2 | [§4.1 items 1–2](IMPLEMENTATION-PLAN.md#41-base-112--stage-1-manual-loops): package 26 first tooling; #2666 first document train, before dependent contracts | **Unmet:** App issue unassigned; #2666 open. #2666 is not its own completion prerequisite; applying the tooling order to manual/document preparation or #2674’s setting change: Ramesh decides. |
| G3 | §4.1 item 3: #2671 before #2672’s Status-order slice | **Unmet:** #2671 open; completed #2704 cutover is retained, not rerun. |
| G4 | §4.1 items 6–7: #2583 baseline before either pilot; #2674 before PR pilot #2573 | **Unmet:** both prerequisites open. |
| G5 | [§4.1 item 9](IMPLEMENTATION-PLAN.md#41-base-112--stage-1-manual-loops), [§4.2](IMPLEMENTATION-PLAN.md#42-base-113--stage-2-deterministic-checks), [§4.3](IMPLEMENTATION-PLAN.md#43-base-114--stage-3-pinned-checks-and-read-only-review): declare essential Stage 1–3 samples; §§4.2–4.3 require declaration before their stages | **Not declared** in the sources read. Whether #2666/#2583/#2674 work may precede the Stage 1 declaration, applicability: Ramesh decides. This map supplies no selection. |
| G6 | [§2 released-artifact rule](IMPLEMENTATION-PLAN.md#2-release-sequence), §4.2: ship #2682 in 1.13 before #2683 pins its checker | **Unmet for pinning:** #2682 open; no 1.13 release/tag. §4.2 orders Stage 2 implementation before #2682 ships; applicability to preparatory Stage 3 work: Ramesh decides. |
| G7 | §4.3: #2683 pins released 1.13 tag/SHA/BOM before hosted CI uses it | **Unmet for hosted CI:** #2683 open. #2677–#2679 may be developed/run locally and in dry runs before the pin; #2676 maps paths. #2683 delivers the pin; its completion is not its own prerequisite. |
| G8 | §4.3: per-kind checks and read-only reviewer run only after package 21 threat review, permissions, disclosure and no-execution tests pass | **Unmet for runs:** #2599 open; no passing security evidence recorded in the read sources. Whether implementation may precede package 21’s threat review: Ramesh decides. The pin exception does not waive this security gate. |
| G9 | [§4.4](IMPLEMENTATION-PLAN.md#44-base-115--stage-4-repository-adoption), §2: released 1.14 checker, Base #2684 first, then .github #2685 and nine local trains | **Unmet:** no 1.14 release/tag; #2683/#2684/#2685 open. Local releases stay separate; native-unblocked local rows cannot start adoption. |

Samples: **Stage 1 not declared; Stage 2 not declared; Stage 3 not declared** in plan, #2665 and the baseline/pilot/checker/security issue records read. Historical “may name #2666” wording is not a declaration.
**Stage 4: not declared.** [§4.4](IMPLEMENTATION-PLAN.md#44-base-115--stage-4-repository-adoption) prescribes essential repository-local adoption/profile/configure/upgrade issues as the local-sample category. The nine local adoption rows fall in that category; their local milestones remain unassigned. Historical title/D7 cleanup is not an adoption sample or release gate.

## Native graph and cross-release gates

Read both `blockedBy` and `blocking` for all 36 row issues, with complete pagination, and deduplicate directed blocker → blocked edges. Result: **70 nodes, 113 edges; 34 boundary endpoints**. There are 66 row-to-row edges and 47 boundary edges: four from open boundary blockers into rows; **43 other boundary edges counted**.
**Cycles: none within this graph.** Boundary endpoints are not expanded; cycles through two or more consecutive boundary issues are outside the check.
**Open-edge classes:** 88 ordered Base-release edges (62 cross-release, 26 same-release); **18 not comparable: another repository’s release system**; unassigned Base milestone: 0; unmapped Base milestone: 0. Local unassigned milestones remain separate systems, not “no inversion”.
**Inversions: none within the 88 comparable open edges**, ordered v1.11.0 < … < v1.17.0 < Future. The remaining seven edges have a closed endpoint and are excluded from release comparison.

| Open Base cross-release edge class | Count | Blocker → blocked (Base issue numbers) |
| --- | ---: | --- |
| v1.11.0 → v1.12.0 | 1 | #2671 → #2672 |
| v1.12.0 → v1.13.0 | 16 | #2570,#2573,#2669,#2680 → #2572; #2573,#2576,#2583,#2667,#2668,#2842 → #2571; #2573,#2576,#2667,#2668,#2672 → #2673; #2674 → #2682 |
| v1.12.0 → v1.14.0 | 8 | #2570,#2680 → #2580; #2573,#2666,#2680 → #2599; #2666,#2669 → #2679; #2666 → #2839 |
| v1.12.0 → v1.15.0 | 19 | #2573,#2583,#2667,#2668,#2669,#2672,#2674,#2680,#2681 → #2684; #2583,#2667,#2669,#2672,#2674,#2680 → #2685; #2667,#2669 → #2689; #2667,#2669 → #2690 |
| v1.12.0 → v1.16.0 | 2 | #1613 → #2783; #2666 → #2785 |
| v1.12.0 → v1.17.0 | 1 | #2669 → #2688 |
| v1.12.0 → Future | 2 | #2573,#2576 → #2584 |
| v1.13.0 → v1.14.0 | 3 | #2571,#2572 → #2580; #2682 → #2683 |
| v1.13.0 → v1.15.0 | 2 | #2682 → #2684; #2682 → #2685 |
| v1.13.0 → v1.17.0 | 1 | #2673 → #2688 |
| v1.13.0 → Future | 2 | #2571,#2572 → #2782 |
| v1.14.0 → v1.15.0 | 2 | #2683 → #2684; #2683 → #2685 |
| v1.14.0 → v1.16.0 | 1 | #2599 → #2785 |
| v1.14.0 → Future | 2 | #2580,#2599 → #2581 |

### Boundary endpoints and anomalies

**Open boundary blockers, named:** #2570 PR preflight (base:v1.12.0) → #2572/#2580; #2671 community/Triage guidance (base:v1.11.0) → #2672; #2842 shared fingerprint capability (base:v1.12.0) → #2571. All three are Open. #2675 canonical-document inventory (base:v1.11.0) closed Completed at 2026-12-23T01:46:02Z; its three outgoing edges remain in the graph but are no longer open blockers.

| Base boundary endpoint | State | Owning milestone |
| --- | --- | --- |
| [#2570](https://github.com/basefoundry/base/issues/2570) | Open | base:v1.12.0 |
| [#2574](https://github.com/basefoundry/base/issues/2574) | Closed | base:v1.17.0 |
| [#2581](https://github.com/basefoundry/base/issues/2581) | Open | base:Future |
| [#2584](https://github.com/basefoundry/base/issues/2584) | Open | base:Future |
| [#2671](https://github.com/basefoundry/base/issues/2671) | Open | base:v1.11.0 |
| [#2675](https://github.com/basefoundry/base/issues/2675) | Closed | base:v1.11.0 |
| [#2688](https://github.com/basefoundry/base/issues/2688) | Open | base:v1.17.0 |
| [#2689](https://github.com/basefoundry/base/issues/2689) | Open | base:v1.15.0 |
| [#2690](https://github.com/basefoundry/base/issues/2690) | Open | base:v1.15.0 |
| [#2703](https://github.com/basefoundry/base/issues/2703) | Closed | base:v1.11.0 |
| [#2782](https://github.com/basefoundry/base/issues/2782) | Open | base:Future |
| [#2783](https://github.com/basefoundry/base/issues/2783) | Open | base:v1.16.0 |
| [#2785](https://github.com/basefoundry/base/issues/2785) | Open | base:v1.16.0 |
| [#2837](https://github.com/basefoundry/base/issues/2837) | Closed | base:v1.11.0 |
| [#2839](https://github.com/basefoundry/base/issues/2839) | Open | base:v1.14.0 |
| [#2842](https://github.com/basefoundry/base/issues/2842) | Open | base:v1.12.0 |

Each following pair supplies two **Open boundary endpoints**, each with an **unassigned repository-local milestone**. The displayed adoption → pair edges are all **18 not-comparable edges**; no Base release ordering is applied.

| Repository-local adoption row → boundary endpoints |
| --- |
| [base-cli#507](https://github.com/basefoundry/base-cli/issues/507) → [base-cli#508](https://github.com/basefoundry/base-cli/issues/508), [base-cli#517](https://github.com/basefoundry/base-cli/issues/517) |
| [base-bash-libs#585](https://github.com/basefoundry/base-bash-libs/issues/585) → [base-bash-libs#586](https://github.com/basefoundry/base-bash-libs/issues/586), [base-bash-libs#587](https://github.com/basefoundry/base-bash-libs/issues/587) |
| [banyanlabs#87](https://github.com/basefoundry/banyanlabs/issues/87) → [banyanlabs#88](https://github.com/basefoundry/banyanlabs/issues/88), [banyanlabs#90](https://github.com/basefoundry/banyanlabs/issues/90) |
| [base-workspace#19](https://github.com/basefoundry/base-workspace/issues/19) → [base-workspace#20](https://github.com/basefoundry/base-workspace/issues/20), [base-workspace#22](https://github.com/basefoundry/base-workspace/issues/22) |
| [base-platform-tools#16](https://github.com/basefoundry/base-platform-tools/issues/16) → [base-platform-tools#17](https://github.com/basefoundry/base-platform-tools/issues/17), [base-platform-tools#18](https://github.com/basefoundry/base-platform-tools/issues/18) |
| [base-demo#372](https://github.com/basefoundry/base-demo/issues/372) → [base-demo#373](https://github.com/basefoundry/base-demo/issues/373), [base-demo#375](https://github.com/basefoundry/base-demo/issues/375) |
| [base-cli-demo#61](https://github.com/basefoundry/base-cli-demo/issues/61) → [base-cli-demo#62](https://github.com/basefoundry/base-cli-demo/issues/62), [base-cli-demo#64](https://github.com/basefoundry/base-cli-demo/issues/64) |
| [base-bash-libs-demo#84](https://github.com/basefoundry/base-bash-libs-demo/issues/84) → [base-bash-libs-demo#85](https://github.com/basefoundry/base-bash-libs-demo/issues/85), [base-bash-libs-demo#87](https://github.com/basefoundry/base-bash-libs-demo/issues/87) |
| [homebrew-base#96](https://github.com/basefoundry/homebrew-base/issues/96) → [homebrew-base#97](https://github.com/basefoundry/homebrew-base/issues/97), [homebrew-base#98](https://github.com/basefoundry/homebrew-base/issues/98) |

**Closed-blocked/open-blocker anomalies (3 edges):** Open #2573 → Closed #2574; Open #2599 → Closed #2574; Open #2666 → Closed #2837. #2574 and #2837 are Not planned; retirement is not delivery. No relationship is changed.

## Gaps

- Package 26: no dedicated issue assigned by §4.1 item 1 / §5; none identified in the open-issue read. Filing/selection stays with Ramesh.
- All nine local adoption rows lack local milestones. Base rows have no missing milestone or unexplained target mismatch: #2704’s base:v1.11.0 completion is the package-8 exception; #2571 belongs to package 7 (1.13), not the package-2 source-contract reference.
- Open Base issues outside mapped packages, v1.12.0: [#2564](https://github.com/basefoundry/base/issues/2564), [#2570](https://github.com/basefoundry/base/issues/2570), [#2594](https://github.com/basefoundry/base/issues/2594), [#2642](https://github.com/basefoundry/base/issues/2642), [#2799](https://github.com/basefoundry/base/issues/2799), [#2813](https://github.com/basefoundry/base/issues/2813), [#2814](https://github.com/basefoundry/base/issues/2814), [#2836](https://github.com/basefoundry/base/issues/2836), [#2838](https://github.com/basefoundry/base/issues/2838), [#2840](https://github.com/basefoundry/base/issues/2840), [#2842](https://github.com/basefoundry/base/issues/2842), [#2854](https://github.com/basefoundry/base/issues/2854), [#2858](https://github.com/basefoundry/base/issues/2858), [#2862](https://github.com/basefoundry/base/issues/2862), [#2871](https://github.com/basefoundry/base/issues/2871), [#2896](https://github.com/basefoundry/base/issues/2896).
- Open Base issues outside mapped packages, v1.13.0: [#2852](https://github.com/basefoundry/base/issues/2852).
- Open Base issues outside mapped packages, v1.14.0: [#2839](https://github.com/basefoundry/base/issues/2839).
- Open Base issues outside mapped packages, v1.15.0: [#2689](https://github.com/basefoundry/base/issues/2689), [#2690](https://github.com/basefoundry/base/issues/2690).
- New since the previous read: #2896 was created and milestoned v1.12.0 at **2026-12-23T04:36:19Z** ([dated milestone event](https://api.github.com/repos/basefoundry/base/issues/events/40374384676)); the outside-package gap count is now **20** (16/1/1/2 across 1.12–1.15).
- Undeclared Stage 1–4 samples, unsatisfied/unclear gates, 18 not-comparable edges and three anomaly edges are recorded above. No cycle or inversion was found within the stated boundary.

Read procedure: serialized exact-issue GraphQL queries for metadata, all Project items/Status and both native directions (`first:100`, following every `pageInfo.endCursor` until `hasNextPage:false`); boundary metadata comes from those endpoints, without relationship expansion. REST `--paginate --slurp` reads Base open issues, releases, tags, #2665 comments and #2573/#2576/#2583/#2666/#2682/#2683/#2599/#2580 comments. The S1 PR records the exact commands. No regeneration command or ongoing updater is introduced.

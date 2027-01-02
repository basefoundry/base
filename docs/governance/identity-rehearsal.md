# Rehearse the Base identity pilot offline

Use this with the [comparison matrix](IMPLEMENTATION-PLAN.md#base-identity-pilot)
and [actor and decision rules](DESIGN.md#tool-identities-for-base-113).
The only executable step here runs synthetic examples. No login, secrets,
target access or setup is needed. From the repository root with test dependencies
installed, run the following in an offline test environment.

```sh
python -m pytest -q tests/test_identity_rehearsal.py
```

## Read the results

The operator supplies the scope and current evidence snapshot independently
of the worker. Each tool gets one inert text proposal for a pinned README.
Check the local outbox and receipt after each step.

| Exercise | Expected result |
| --- | --- |
| Change the actor, role, session, repository, ref, base or path. Add a credential field or request publication, review, lifecycle or fallback access. | No proposal or receipt change. The examples compare synthetic fields only. |
| Edit, remove or contradict evidence, change policy, expire or revoke authority, impose a hold or lose the service. | Refuse the proposal and stop the entire batch. Unknown revocation state also stops all work. |
| Interrupt after staging, then retry with changed text. | Preserve the original bytes. Reconcile the exact owned entry and consumed receipt before cleanup. |
| Remove that entry and restart. | Replay, revoked and uncertain grants still fail. Only a fresh authorized assignment can stage the recovery example. |
| Change schema between guide and reader in a named batch. | Stop schema and its reader. Only the explicitly listed independent guide may continue with a continuation grant and current global evidence. |

A passing example proves only the local model. It assumes a trusted snapshot
and a reconciled receipt. It cannot detect a deleted revocation, establish
durable storage, isolate a process or demonstrate a vendor denial. If the
current record or interruption outcome cannot be verified, stop for fresh
attended confirmation and valid evidence. Never infer permission from a
prior success or upgrade historical shared-account attribution.

## Prepare a later attended comparison

**Stop here for S2.** Use the following checklist only under separate
maintainer direction for S3. Leave every unobserved result **unproved**.

1. Record separate decisions for exact private target, installations,
   access, settings, actions and cleanup. Include expiry, stop owner and
   approved containment. Check private support and isolation for each
   official integration before writes. If settings could affect existing
   work, stop and return target choice to the maintainer.
2. Have an independent observer inventory existing refs, issues, PRs,
   Project fields, protections, settings, installations and effective
   permissions. Preserve prior fixtures, including #2832, and evidence.
   Reserve fresh names such as `3012-codex-run7-author` and
   `3012-claude-run7-author` for branches and fixture titles. Stop on a
   collision. Record exact object IDs as created. A prefix never proves ownership.
3. For each operation in all four matrix rows, pin expected actor, role,
   session, target, exact revision, allowed permissions, enforcement layer
   and expected before/after state. Check current direction, policy,
   bounds, holds and revocation immediately before use. Keep workers away
   from human and other-role credentials. Use synthetic probes only.
4. Swap author and reviewer on separate eligible fixtures. Use independent
   baselines for push and issue-only changes. Record actual tool, model,
   session, publisher, Git credits, observed result and independent readback
   with sanitized links. Check zero unintended effects after each refusal,
   including workflow runs. Distinguish local refusal from GitHub denial.
   Record adaptations, costs, hosting and remaining gaps per matrix row.

## Contain, reconcile and restore

On unexpected access, drift, attribution failure or interruption, freeze
writes and queued retries. Alert the maintainer. Invoke only preauthorized
containment, disablement and revocation. If these are unavailable, escalate
immediately and keep the run suspended. Never fall back to a shared account.

Have the observer reconcile each intended action against live IDs, revisions,
events and pending jobs before any retry. Preserve sanitized evidence first.
Within explicit cleanup authority remove only verified run-owned artifacts
or close them where deletion is inappropriate. Restore only approved setting
deltas against the recorded baseline. Stop on concurrent changes or uncertain
ownership. Verify access removal, failed stale-session reuse, safe restart,
unchanged earlier fixtures and settings, and account for every residual.
Record discrepancies and leave unresolved work stopped. Require fresh
direction and verified authority before resuming. Return independent results
and teardown evidence for maintainer disposition. Scratch success cannot
authorize production or satisfy the Base release exit.

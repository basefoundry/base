# Security & Trust Design

Status: implemented architecture

## Purpose

Make local consent for manifest-declared execution explicit and inspectable, while preserving safe inspection and trust-revocation paths.

Requirements: [PRD — Core Jobs](../product-requirements.md#core-jobs) ([S2 input lines 96–110](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L96-L110)).

## Boundaries

Trust approval gates execution of declared project code; it does not sandbox that code or certify its safety. Workspace selection and repository presence do not imply approval. Host provisioning and organizational supply-chain policy remain outside a local approval receipt.

## Concepts

Trust records bind approval to the relevant project identity and declared command inputs. Status, allow and revoke operations expose that state. Changed inputs can invalidate a previous approval; dry-run and inspection boundaries remain explicit in the canonical contract.

## How it works

For tests in linked, detached or stack targets, the trusted controller outside
the target computes the [revision identity](../../cli/python/base_trust/revision.py).
The [launch checks](../../cli/python/base_projects/test_preflight.py) compare that
identity and resolved plan again before execution. See
[ADR-0005](../decisions/0005-test-revision-trust.md) for the compatibility boundary.

[`base_trust/engine.py`](../../cli/python/base_trust/engine.py) exposes status, allow, revoke and require resolution. [`manifest_trust.py`](../../cli/python/base_setup/manifest_trust.py) computes trust identity and owns the local allow-record store; [`trust_store.py`](../../cli/python/base_trust/trust_store.py) provides compatibility re-exports. [Manifest Command Trust](../manifest-command-trust.md) defines the exact hash inputs and command-specific enforcement.

## Contracts

[Manifest Command Trust](../manifest-command-trust.md) is authoritative for consent, identity, invalidation, revocation and inspection behavior. [Workspace Manifest](../workspace-manifest.md) defines repository-set boundaries; [Execution Model](../execution-model.md) defines what environment executes approved commands.

## Decisions

The [trust command-domain boundary](cli-experience.md#command-domain-responsibilities) keeps local consent separate from GitHub authorization. The retained [bootstrap rationale](../architecture.md#mac-bootstrap-sequence) records the distinct Homebrew installer trust choice.

## Known limits and open questions

Approval is local execution consent, not a sandbox, dependency audit or hosted workflow approval. The [trust contract](../manifest-command-trust.md) records current enforcement boundaries; this documentation split expands none of them.

## Testing

[`base_trust/tests/test_engine.py`](../../cli/python/base_trust/tests/test_engine.py) and [`test_revocation.py`](../../cli/python/base_trust/tests/test_revocation.py) cover consent and invalidation behavior. [Testing](../testing.md) identifies the cross-command trust checks.

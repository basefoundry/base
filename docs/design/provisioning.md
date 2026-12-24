# Provisioning Design

Status: implemented architecture

## Purpose

Prepare an explicitly selected project from its declared inputs while keeping underlying package and environment tools visible.

Requirements: [PRD — Tool Integration](../product-requirements.md#tool-integration) ([S2 input lines 169–185](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L169-L185)).

## Boundaries

Base owns reconciliation and diagnostics for its supported declarations. Homebrew, mise and project Python managers own their native configuration models. Project-specific service setup belongs in the owning repository; arbitrary setup hooks remain outside the current contract.

## Concepts

Setup combines project declarations, Base bootstrap defaults and supported artifact adapters. A dry-run explains intended preparation; a readiness check inspects state. Neither is a promise of a hermetic environment or a transaction across repositories.

## How it works

[`setup_reconcile.py`](../../cli/python/base_setup/setup_reconcile.py) sequences manifest-driven preparation; [`manifest_checks.py`](../../cli/python/base_setup/manifest_checks.py) provides inspection of declared requirements. Base delegates Brewfile, mise and Python work according to the [project contract](project-contract.md#project-manifest). Project-facing installers locate or bootstrap Base and then call its public interface, as specified by [Project Installers](../project-installers.md).

## Contracts

[Project Installers](../project-installers.md) defines the installer boundary; [Python Manifest Section](../python-manifest.md) defines environment ownership. [Manifest Command Trust](../manifest-command-trust.md) defines consent and dry-run boundaries. [Command Reference](../command-reference.md) supplies setup invocation rather than a duplicated option list here.

## Decisions

Base delegates tool-native behavior instead of replacing it, following the retained [Core Principles](../architecture.md#core-principles). The [setup no-hooks decision](../setup-hooks.md) records why arbitrary project setup hooks are excluded.

## Known limits and open questions

Supported adapters and version constraints remain explicit. Setup does not promise rollback of external tool side effects. Additional setup hooks require the safety contract recorded in [Setup Hooks](../setup-hooks.md), rather than inference from a repository script.

## Testing

[`test_setup_reconcile.py`](../../cli/python/base_setup/tests/test_setup_reconcile.py) and [`test_manifest_checks.py`](../../cli/python/base_setup/tests/test_manifest_checks.py) cover preparation and inspection. [Testing](../testing.md) documents integration coverage for setup, trust and runtime boundaries.

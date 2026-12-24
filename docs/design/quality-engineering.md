# Quality Engineering Design

Status: implemented architecture

## Purpose

Provide reproducible evidence that Base's declared contracts hold, from focused checks to the full repository and hosted validation suites.

Requirements: [PRD — Success Criteria](../product-requirements.md#success-criteria) ([S2 input lines 230–252](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L230-L252)).

## Boundaries

Validation demonstrates the tested behavior and environment; it does not substitute for independent review or maintainer merge authority. Project-owned tests remain in each project, while Base tests its shared operating contract and delegation.

## Concepts

Focused tests isolate a changed contract. Python, BATS, documentation and integration checks cover different surfaces. Local results and exact-head hosted checks are separate evidence and must retain their revision and environment context.

## How it works

[`base-test`](../../bin/base-test) is the repository test entry point used by `basectl test base`; [`tests`](../../tests/) and command-package test directories supply contract and integration coverage. [Testing](../testing.md) defines providers, environment setup and which integration checks apply to a change.

## Contracts

[Testing](../testing.md) is the canonical command and coverage reference. [STANDARDS](../../STANDARDS.md) defines code expectations and [GitHub Workflow](../github-workflow.md#review-policy) defines review and hosted evidence requirements. This design does not duplicate test invocation or CI configuration.

## Decisions

The retained [Core Principles](../architecture.md#core-principles) motivate incremental, observable changes. Validation starts with the narrow relevant contract and broadens for shared behavior according to repository guidance.

## Known limits and open questions

A passing local suite is evidence for that checkout and environment. Hosted required checks, current merge-result evidence and independent review retain their own gates; unavailable platform or integration validation must be reported explicitly.

## Testing

This Area is exercised by the suites it coordinates: [Testing](../testing.md) lists Python, BATS, shell, documentation and integration coverage. [`test_contract_hardening.py`](../../tests/test_contract_hardening.py) and [`test_documentation_links.py`](../../tests/test_documentation_links.py) provide examples of repository-level contract guards.

# Repository Management Design

Status: implemented architecture

## Purpose

Create, inspect and repair the shared repository baseline while keeping application behavior with the owning project.

Requirements: [PRD — Repository And Release Workflow](../product-requirements.md#repository-and-release-workflow) ([S2 input lines 187–201](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L187-L201)).

## Boundaries

Repository management owns Base-managed baseline files and repository configuration. [Development Governance](development-governance.md) owns issue-to-PR lifecycle rules; [Project Contract](project-contract.md) owns project behavior. GitHub automation remains GitHub-specific.

## Concepts

A repository can participate in the local project loop independently of the hosted forge. Baseline initialization, checking and repair operate on the declared shared contract rather than replacing project source or build systems.

## How it works

[`repo.sh`](../../cli/bash/commands/basectl/subcommands/repo.sh) dispatches repository operations. [Repository Baseline](../repo-baseline.md) specifies the shared files, ownership and repair behavior. Repository release opt-in adds release metadata and guidance according to [Release Process](../release-process.md).

## Contracts

[Repository Baseline](../repo-baseline.md) is the canonical file and operation reference. [GitHub Workflow](../github-workflow.md) defines hosted workflow requirements; [Source Control And Forge Support](../source-control-and-forge-support.md) defines local versus hosted support.

## Decisions

Repository conventions are a supporting workflow pack, as recorded in [Development Governance](development-governance.md#github-and-repository-conventions), rather than a requirement that every local project move to GitHub.

## Known limits and open questions

Baseline repair is bounded by the ownership rules in [Repository Baseline](../repo-baseline.md). It is not application migration or unrestricted replacement of repository-specific content. Non-GitHub local participation does not imply non-GitHub hosted automation.

## Testing

[`repo.bats`](../../cli/bash/commands/basectl/tests/repo.bats) covers repository operations; [Testing](../testing.md) documents baseline and workflow integration checks.

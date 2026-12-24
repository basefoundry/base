# Documentation Design

Status: implemented architecture

## Purpose

Keep current product, architecture, procedure and reference information discoverable, with one authoritative home for each fact and durable navigation from older links.

Requirements: [PRD — Ai Context](../product-requirements.md#ai-context) ([S2 input lines 203–220](https://github.com/basefoundry/base/blob/91e9c073cbf11bd52290d4c9221ac7f2c890d8b8/docs/product-requirements.md?plain=1#L203-L220)).

## Boundaries

Canonical documents own current behavior and decisions. Area designs explain implemented architecture and link to detailed contracts. Procedures and schemas stay in their existing references; historical audits and frozen context summaries retain their dated meaning.

## Concepts

[PRD](../product-requirements.md) states requirements; [architecture overview](../architecture.md) links the Area designs; [documentation index](../README.md) locates references. The accepted S1 inventory is a dated capture and move map, not a continuously refreshed manifest of repository files.

## How it works

[`docs/README.md`](../README.md) indexes maintained documentation and [`test_documentation_links.py`](../../tests/test_documentation_links.py) checks repository-local targets. [Documentation Inventory](../documentation-inventory.md) records the accepted destinations, consumers, coverage and rationale retention for #2834. Compatibility anchors in the architecture overview route older links to their canonical homes.

## Contracts

[Documentation Inventory §8](../documentation-inventory.md#8-proposed-reorganization-map--2834-s1) is the accepted S1 split contract. [STANDARDS](../../STANDARDS.md) defines documentation expectations. [AI Context](../product-requirements.md#ai-context) distinguishes frozen summaries from maintained navigation and operational guidance.

## Decisions

The accepted map keeps rationale candidates at their original architecture anchors until the separately approved [#2666](https://github.com/basefoundry/base/issues/2666) migration. It keeps command/schema details in focused references and uses link-only compatibility routes rather than duplicate current architecture.

## Known limits and open questions

Reader-goal regrouping of the documentation index and FAQ procedure consolidation are tracked by [#2834](https://github.com/basefoundry/base/issues/2834). The accepted installation-chooser departure is tracked in [#2900](https://github.com/basefoundry/base/issues/2900). The S1 inventory remains a dated record; frozen summaries and historical audit prose are not silently rewritten.

## Testing

[`test_documentation_links.py`](../../tests/test_documentation_links.py), [`test_ai_context_transition.py`](../../tests/test_ai_context_transition.py), [`test_windows_support_docs.py`](../../tests/test_windows_support_docs.py) and [`test_area_path_map.py`](../../tests/test_area_path_map.py) guard links, context boundaries, platform claims and all tracked-path classification. [Testing](../testing.md) defines the full validation suite.

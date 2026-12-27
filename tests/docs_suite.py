"""Focused CI entry point. Missing or empty contract modules are failures."""

from pathlib import Path

import pytest

REQUIRED = {
    "test_ai_context_transition.py",
    "test_ci_route.py",
    "test_community_triage_docs.py",
    "test_contract_hardening.py",
    "test_contributor_first_change_docs.py",
    "test_documentation_links.py",
    "test_first_run_troubleshooting_docs.py",
    "test_github_workflows.py",
    "test_governance_docs.py",
}


class RequireModules:
    def pytest_collection_finish(self, session: pytest.Session) -> None:
        missing = REQUIRED - {item.path.name for item in session.items}
        if missing:
            raise pytest.UsageError(f"Missing documentation tests: {sorted(missing)}")


if __name__ == "__main__":
    targets = {Path("tests") / name for name in REQUIRED} | set(Path("tests").glob("test_*docs.py"))
    raise SystemExit(pytest.main(["-q", *sorted(map(str, targets))], plugins=[RequireModules()]))

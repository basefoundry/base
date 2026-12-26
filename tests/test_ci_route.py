"""Exercise the actual classifier, downstream decision table and prose contracts."""

import json
import os
from pathlib import Path
import subprocess
import sys
from types import SimpleNamespace

import pytest

from tests import ci_route, docs_suite
from tests.github_workflow_test_support import load_workflow

ROOT = Path(__file__).resolve().parents[1]
JOBS = load_workflow(ROOT / ".github/workflows/tests.yml")["jobs"]
GUIDE = "docs/first-run-troubleshooting.md"
GOVERNANCE = "docs/governance/"


def commit(*parents):
    tree = ci_route.git("write-tree").decode().strip()
    args = [arg for parent in parents for arg in ("-p", parent)]
    return ci_route.git("commit-tree", tree, *args, "-m", "fixture").decode().strip()


@pytest.fixture(name="base")
def base_revision(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    for role in ("AUTHOR", "COMMITTER"):
        monkeypatch.setenv(f"GIT_{role}_NAME", "CI")
        monkeypatch.setenv(f"GIT_{role}_EMAIL", "ci@example.org")
    ci_route.git("init", "-q")
    for name in ci_route.PROSE:
        path = Path(name.decode())
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("before\n", encoding="utf-8")
    ci_route.git("add", ".")
    return commit()


def edit_guide():
    Path(GUIDE).write_text("updated\n", encoding="utf-8")
    ci_route.git("add", GUIDE)


def test_guide_and_six_governance_files(base):
    edit_guide()
    head = commit(base)
    assert ci_route.compare(base, head, commit(base, head))[0] == "docs"
    for name in ci_route.PROSE - {GUIDE.encode()}:
        Path(name.decode()).write_text("policy\n", encoding="utf-8")
    ci_route.git("add", ".")
    policy = commit(head)
    assert ci_route.compare(head, policy, commit(head, policy))[0] == "docs"
    assert not ci_route.eligible_delta(policy, policy)


@pytest.mark.parametrize("change", [
    "rename", "delete", "copy", "addition", "binary", "mode", "symlink", "gitlink",
    "whitespace", "workflow", "mixed", "invalid", "empty",
])
def test_unsafe_deltas(base, change):
    edit_guide()
    path = Path(GUIDE)
    if change == "rename":
        path.rename("other.md")
    elif change == "delete":
        path.unlink()
    elif change == "copy":
        Path("copy.md").write_bytes(path.read_bytes())
    elif change == "addition":
        assert not ci_route.eligible_delta(commit_without_guide(), base)
        return
    elif change == "mode":
        ci_route.git("update-index", "--chmod=+x", GUIDE)
    elif change == "symlink":
        path.unlink()
        path.symlink_to("../AGENTS.md")
    elif change == "gitlink":
        ci_route.git("update-index", "--add", "--cacheinfo", f"160000,{base},{GUIDE}")
    elif change in {"binary", "invalid", "empty"}:
        path.write_bytes({"binary": b"a\0b", "invalid": b"\xff", "empty": b""}[change])
    else:
        extra = Path({"workflow": ".github/workflows/tests.yml", "mixed": "code.py",
                      "whitespace": "AGENTS.md\nfile with spaces"}[change])
        extra.parent.mkdir(parents=True, exist_ok=True)
        extra.write_text("extra", encoding="utf-8")
    if change not in {"mode", "gitlink"}:
        ci_route.git("add", "-A")
    head = commit(base)
    assert ci_route.compare(base, head, commit(base, head))[0] == "full"


def commit_without_guide():
    ci_route.git("update-index", "--force-remove", GUIDE)
    return commit()


def test_check_both_trees_and_parents(base):
    edit_guide()
    head = commit(base)
    Path("code.py").write_text("code", encoding="utf-8")
    ci_route.git("add", ".")
    mixed = commit(head)
    assert ci_route.compare(base, head, commit(base, head))[0] == "full"
    ci_route.git("read-tree", head)
    assert ci_route.compare(base, mixed, commit(base, mixed))[0] == "full"
    assert ci_route.compare(base, head, commit(head, base))[0] == "full"
    # A shared ancestor is insufficient when history is truncated.
    Path(".git/shallow").write_text(base + "\n", encoding="ascii")
    assert ci_route.compare(base, head, commit(base, head))[0] == "full"


@pytest.mark.parametrize("case", ["valid", "push", "fork", "head", "base", "merge", "unavailable"])
def test_live_binding(base, case, monkeypatch):
    edit_guide()
    head = commit(base)
    merge = commit(base, head)
    ci_route.git("update-ref", "HEAD", base)
    repo = {"full_name": "basefoundry/base"}
    event = {"number": 42, "pull_request": {
        "base": {"ref": "main", "sha": base, "repo": repo},
        "head": {"sha": head, "repo": {"full_name": "other/base"} if case == "fork" else repo},
    }}
    monkeypatch.setenv("GITHUB_EVENT_NAME", "push" if case == "push" else "pull_request")
    monkeypatch.setenv("GITHUB_REPOSITORY", repo["full_name"])
    monkeypatch.setenv("GITHUB_SHA", merge)
    real_git = ci_route.git

    def local_git(*args):
        if args[0] != "fetch":
            return real_git(*args)
        assert case not in {"fork", "push"}
        if case == "unavailable":
            raise OSError("no evidence")
        for key, value in {"base": base, "head": head, "merge": merge}.items():
            real_git("update-ref", "refs/ci/" + key, commit(value) if case == key else value)
        return b""

    monkeypatch.setattr(ci_route, "git", local_git)
    for name in ("GITHUB_EVENT_PATH", "GITHUB_OUTPUT", "GITHUB_STEP_SUMMARY"):
        monkeypatch.setenv(name, name)
    Path("GITHUB_EVENT_PATH").write_text(json.dumps(event), encoding="utf-8")
    ci_route.main()
    route = "docs" if case == "valid" else "full"
    assert Path("GITHUB_OUTPUT").read_text(encoding="utf-8") == f"route={route}\n"


@pytest.mark.parametrize("route", ["docs", "full"])
def test_exact_gate_results(tmp_path, route):
    gate = JOBS["core-product-validation"]["steps"][-1]
    script = tmp_path / "gate.py"
    script.write_text(gate["run"], encoding="utf-8")
    skips = {"python", "bats", "integration"} if route == "docs" else {"documentation"}
    needs = {name: {"result": "skipped" if name in skips else "success"} for name in (
        "classify", "stability-compatibility", "security", "bats", "python", "integration", "documentation",
    )}
    needs["classify"]["outputs"] = {"route": route, "revision": "current"}

    def accepted(results, recheck="docs"):
        env = dict(os.environ, RESULTS=json.dumps(results), CI_REVISION="current", RECHECK=recheck,
                   GITHUB_STEP_SUMMARY=str(tmp_path / "summary"))
        return subprocess.run([sys.executable, "-I", str(script)], env=env, check=False).returncode == 0

    assert accepted(needs)
    if route == "docs":
        assert not accepted(needs, "full")
        assert not accepted(needs, "")
    for name, job in needs.items():
        assert not accepted({k: v for k, v in needs.items() if k != name})
        for result in {"success", "skipped", "cancelled", "failure"} - {job["result"]}:
            assert not accepted({**needs, name: {**job, "result": result}})
    assert not accepted({**needs, "extra": {"result": "success"}})
    needs["classify"]["outputs"]["revision"] = "stale"
    assert not accepted(needs)
    needs["classify"]["outputs"] = {"route": "forged", "revision": "current"}
    assert not accepted(needs)


def check_links(files):
    for target, heading, fragment in [
        ("DESIGN.md", "### 6.5 Base review routing", "65-base-review-routing"),
        ("IMPLEMENTATION-PLAN.md", "#### Activation and rollback", "activation-and-rollback"),
    ]:
        assert heading in files[GOVERNANCE + target].splitlines()
        for source in ("AGENTS.md", "CONTRIBUTING.md", "docs/github-workflow.md", GOVERNANCE + "BASE-PROFILE.md"):
            relative = os.path.relpath(GOVERNANCE + target, Path(source).parent).replace(os.sep, "/")
            assert f"]({relative}#{fragment})" in files[source]


def test_policy_links_and_missing_target():
    files = {p.decode(): (ROOT / p.decode()).read_text(encoding="utf-8") for p in ci_route.PROSE}
    check_links(files)
    with pytest.raises(AssertionError):
        check_links({**files, GOVERNANCE + "DESIGN.md": ""})


def test_empty_collection_rejected():
    with pytest.raises(pytest.UsageError):
        docs_suite.RequireModules().pytest_collection_finish(SimpleNamespace(items=[]))


@pytest.mark.parametrize(("route", "mac", "providers", "success"), [
    ("docs", "skipped", "skipped", True),
    ("docs", "success", "skipped", False),
    ("docs", "skipped", "cancelled", False),
    ("full", "success", "success", True),
    ("full", "skipped", "success", False),
    ("full", "success", "failure", False),
])
def test_platform_reporting(tmp_path, route, mac, providers, success):
    summary = tmp_path / "summary"
    result = subprocess.run(
        ["bash", "-c", JOBS["platform-report"]["steps"][0]["run"]],
        env=dict(os.environ, ROUTE=route, MAC=mac, PROVIDERS=providers, GITHUB_STEP_SUMMARY=str(summary)),
        check=False,
    )
    assert (result.returncode == 0) == success
    if route == "docs" and success:
        text = summary.read_text(encoding="utf-8")
        for variant in JOBS["ubuntu-source-checkout"]["strategy"]["matrix"]["include"]:
            assert f"{variant['name']}: skipped" in text


def test_selector_error_and_bootstrap(tmp_path):
    script = JOBS["classify"]["steps"][-1]["run"]
    output = tmp_path / "output"
    env = dict(os.environ, GITHUB_EVENT_NAME="pull_request", GITHUB_BASE_REF="main",
               GITHUB_REPOSITORY="basefoundry/base", GITHUB_OUTPUT=str(output),
               GITHUB_STEP_SUMMARY=str(tmp_path / "summary"))
    assert subprocess.run(["bash", "-c", script], env=env, cwd=tmp_path, check=False).returncode == 0
    assert output.read_text(encoding="utf-8") == "route=full\n"
    (tmp_path / "tests").mkdir()
    (tmp_path / "tests/ci_route.py").write_text("raise SystemExit(1)", encoding="utf-8")
    assert subprocess.run(["bash", "-c", script], env=env, cwd=tmp_path, check=False).returncode != 0

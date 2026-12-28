"""Offline P3 exercises with local history and public revision pairs."""
from __future__ import annotations

from io import StringIO
import json
from pathlib import Path
import subprocess
import sys

import pytest

from base_github_projects import review_evidence as evidence
from base_github_projects.project_errors import ProjectAuthError, ProjectError, ProjectTransportError


@pytest.fixture(name="case")
def make_case(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    for key in ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE"):
        monkeypatch.delenv(key, raising=False)
    monkeypatch.setenv("GIT_CONFIG_GLOBAL", "/dev/null")
    monkeypatch.setenv("GIT_CONFIG_NOSYSTEM", "1")

    def git(*args):
        return subprocess.check_output(["git", "-c", "user.name=Example", "-c", "user.email=test@example.org",
                                        *args], text=True).strip()

    git("init", "-q", "-b", "main")
    git("commit", "--allow-empty", "-qm", "base")
    base = git("rev-parse", "HEAD")
    git("checkout", "-qb", "work")
    Path("feature").write_text("feature\n", encoding="utf-8")
    git("add", "feature")
    git("commit", "-qm", "feature")
    head = git("rev-parse", "HEAD")
    vector = json.loads((Path(__file__).resolve().parents[4] / "tests/fixtures/issue_fingerprint/common.json")
                        .read_text(encoding="utf-8"))
    record = {
        "repository": evidence.REPO, "pr": 9, "issue": 8, "slice": "S1", "fingerprint": vector["digest"],
        "base": base, "head": head, "review": 12, "updated_at": "2026-12-28T18:00:00Z", "disposition": "reviewed",
    }
    review = {
        "databaseId": 12, "author": {"login": "codeforester"}, "lastEditedAt": None, "state": "COMMENTED",
        "commit": {"oid": head}, "body": f"#8 S1 {base} {vector['digest']}\nVerdict: Approved at {head}",
    }
    pr = {
        "number": 9, "state": "OPEN", "body": "## Issue\n\nPart of #8 — S1\n", "isDraft": False, "reviewDecision": None,
        "updatedAt": record["updated_at"], "baseRefName": "main", "headRefOid": head, "baseRefOid": base,
        "reviews": {"nodes": [review]}, "mergeable": "UNKNOWN", "potentialMergeCommit": None,
        "reviewThreads": {"totalCount": 0, "nodes": []},
    }
    issue = {"number": 8, "state": "OPEN", "body": vector["body"], "issueType": {"name": "Task"}}
    return git, record, {"nameWithOwner": evidence.REPO, "pullRequest": pr, "issue": issue}


def advance(git, pr, branch="main", edit=False):
    git("checkout", "-q", branch)
    path = "base-" + git("rev-parse", "--short", "HEAD")
    Path(path).write_text("base\n", encoding="utf-8")
    git("add", path)
    git("commit", "-qm", "base")
    if branch == "main":
        pr["baseRefOid"] = git("rev-parse", "HEAD")
    git("checkout", "-q", "work")
    git("merge", "--no-ff", "--no-commit", branch)
    if edit:
        Path("feature").write_text("manual resolution\n", encoding="utf-8")
    git("commit", "-qam", "update")
    pr["headRefOid"] = git("rev-parse", "HEAD")


def test_target_movement_and_stacked_merges(case, tmp_path):
    git, record, live = case
    pr = live["pullRequest"]
    git("checkout", "-q", "main")
    git("commit", "--allow-empty", "-qm", "target only")
    pr["baseRefOid"] = git("rev-parse", "HEAD")
    git("checkout", "-q", "work")
    assert evidence.classify(record, live)["result"] == "unchanged_head"
    for _ in range(2):
        advance(git, pr)
    git("config", "diff.external", f"touch {tmp_path}/executed")
    git("config", "merge.default.driver", f"touch {tmp_path}/executed")
    before = git("show-ref")
    data = evidence.classify(record, live)
    assert data["result"] == "pending_reverification" and data["needs_full_head_evidence"]
    assert len(data["merges"]) == 2 and data["range_diff"] == "unchanged"
    assert not Path("executed").exists() and git("show-ref") == before


@pytest.mark.parametrize("mode", ["unrelated", "manual", "rewrite", "missing", "shallow", "unsupported", "change"])
def test_uncertain_content(case, monkeypatch, mode):
    git, record, live = case
    pr = live["pullRequest"]
    if mode == "unrelated":
        git("branch", "other", "main")
        advance(git, pr, "other")
    elif mode == "rewrite":
        git("commit", "--amend", "-qm", "rewritten")
        pr["headRefOid"] = git("rev-parse", "HEAD")
    elif mode == "missing":
        pr["headRefOid"] = "a" * 40
    elif mode == "shallow":
        Path(".git/shallow").write_text(record["base"] + "\n", encoding="utf-8")
    elif mode == "change":
        Path("feature").write_text("changed\n", encoding="utf-8")
        git("commit", "-qam", "patch")
        pr["headRefOid"] = git("rev-parse", "HEAD")
    else:
        advance(git, pr, edit=mode == "manual")
        if mode == "unsupported":
            original = evidence.git

            def failure(env, *args):
                if "--remerge-diff" in args:
                    raise subprocess.CalledProcessError(129, args, output=b"")
                return original(env, *args)
            monkeypatch.setattr(evidence, "git", failure)
    assert evidence.classify(record, live)["result"] == "full_review_required"


@pytest.mark.parametrize(("key", "wrong"), [
    ("repository", "other/base"), ("pr", 10), ("slice", "S2"), ("fingerprint", "v1:sha256:" + "0" * 64),
    ("issue", 10), ("updated_at", "stale"), ("head", "bad"), ("base", ""), ("disposition", "automatic"),
    ("review", True),
])
def test_stale_record(case, key, wrong):
    _, record, live = case
    record[key] = wrong
    with pytest.raises(evidence.EvidenceError):
        evidence.classify(evidence.parse_record(9, json.dumps(record)), live)


@pytest.mark.parametrize(("key", "wrong"), [("review", 21), ("base", "0" * 40), ("head", "0" * 40)])
def test_review_mismatch(case, key, wrong):
    _, record, live = case
    record[key] = wrong
    assert evidence.classify(record, live)["result"] == "no_usable_approval"


def test_missing_verdict_hold_and_stale_checks(case):
    _, record, live = case
    pr = live["pullRequest"]
    pr["reviews"]["nodes"] = []
    pr["potentialMergeCommit"] = {"oid": "a" * 40, "statusCheckRollup": {"state": "SUCCESS"},
                                  "parents": {"totalCount": 2, "nodes": [{"oid": record["base"]}, {"oid": "b" * 40}]}}
    data = evidence.classify(record, live)
    assert data["result"] == "no_usable_approval" and data["integration"]["validation"] == "unavailable"
    pr["potentialMergeCommit"]["parents"]["nodes"][1]["oid"] = record["head"]
    pr["isDraft"] = True
    data = evidence.classify(record, live)
    assert data["result"] == "hold" and data["integration"]["validation"] == "SUCCESS"
    assert data["integration"]["required_check_freshness"] == "unverified"


def test_drift_and_cli(case, monkeypatch, capsys):
    _, record, live = case
    snapshots = iter([live, {}, live, live, live, live])
    monkeypatch.setattr(evidence, "run_graphql", lambda *_: {"data": {"repository": next(snapshots)}})
    monkeypatch.setenv("GH_HOST", "github.com")
    with pytest.raises(evidence.EvidenceError, match="changed"):
        evidence.inspect(record)
    monkeypatch.setattr(sys, "stdin", StringIO(json.dumps(record)))
    assert evidence.main(["9", "--trusted-record", "--format=json"]) == 0
    assert json.loads(capsys.readouterr().out)["data"]["result"] == "unchanged_head"
    record.update(disposition="hold", head=None, base=None, review=None)
    monkeypatch.setattr(sys, "stdin", StringIO(json.dumps(record)))
    assert evidence.main(["9", "--trusted-record"]) == 3
    output = capsys.readouterr().out
    assert "hold (advisory only)" in output
    assert "None" not in output
    assert "Base (no prior)" in output and "Head (no prior)" in output
    assert evidence.main(["9", "--format", "json"]) == 2
    assert json.loads(capsys.readouterr().out)["error"]["type"] == "usage_error"


@pytest.mark.parametrize(("number", "updates"), [("2945", 1), ("2966", 5), ("2811", 0)])
def test_public_p3_replay(monkeypatch, number, updates):
    """Replay the actual comparison outputs, without fetching PR objects or backdating verdicts."""
    fixture = json.loads(Path(__file__).with_name("review_evidence.json").read_text(encoding="utf-8"))[number]
    data = dict(fixture["inputs"], merges=[])

    def replay(_env, *args):
        if args[0] == "cat-file":
            return b"commit\n"
        if args[0] == "merge-base":
            return b"" if "--is-ancestor" in args else b"single-base\n"
        return fixture["git"][" ".join(args)].encode()

    monkeypatch.setattr(evidence, "isolated_git", lambda _directory: {})
    monkeypatch.setattr(evidence, "git", replay)
    if number == "2811":
        with pytest.raises(evidence.EvidenceError, match="Nonempty remerge patch"):
            evidence.history(data)
    else:
        assert evidence.history(data) == "pending_reverification"
    assert data["range_diff"] == "unchanged" and len(data["merges"]) == updates


def test_multiple_owners_and_truncated_threads(case):
    _, record, live = case
    pr = live["pullRequest"]
    pr["reviewThreads"]["totalCount"] = 101
    assert evidence.integration(pr)["unresolved_threads"] is None
    pr["body"] += "Fixes #10\n"
    with pytest.raises(evidence.EvidenceError, match="sole owner"):
        evidence.classify(record, live)


def test_missing_and_duplicate_input():
    with pytest.raises(evidence.EvidenceError, match="Duplicate"):
        evidence.parse_record(9, '{"pr":9,"pr":10}')
    with pytest.raises(evidence.EvidenceError, match="documented"):
        evidence.parse_record(9, '{"pr":9}')


def test_reviewer_metadata_and_disposition(case):
    _, record, live = case
    pr = live["pullRequest"]
    review = pr["reviews"]["nodes"][0]
    for field, value in (("author", {"login": "unknown"}), ("lastEditedAt", "yesterday"),
                         ("body", "Verdict: Approved at " + record["head"]), ("state", "DISMISSED")):
        original = review[field]
        review[field] = value
        assert evidence.classify(record, live)["result"] == "no_usable_approval"
        review[field] = original
    record.update(disposition="none", head=None, base=None, review=None)
    assert evidence.classify(record, live)["result"] == "no_usable_approval"


@pytest.mark.parametrize("error", [ProjectError, ProjectAuthError, ProjectTransportError])
def test_graphql_error_envelope(case, monkeypatch, capsys, error):
    _, record, _ = case

    def failure(*_args):
        raise error("Private upstream diagnostic")

    monkeypatch.setenv("GH_HOST", "github.com")
    monkeypatch.setattr(evidence, "run_graphql", failure)
    monkeypatch.setattr(sys, "stdin", StringIO(json.dumps(record)))
    assert evidence.main(["9", "--trusted-record", "--format", "json"]) == 1
    result = capsys.readouterr()
    assert not result.err and "Private upstream diagnostic" not in result.out
    envelope = json.loads(result.out)
    assert envelope["status"] == "error" and envelope["data"] == {}
    assert envelope["error"]["type"] == "upstream_error"
    assert envelope["error"]["details"] == {}

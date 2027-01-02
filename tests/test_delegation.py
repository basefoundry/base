"""Synthetic observations never enter the CLI. Exercise the actual start gate."""

from __future__ import annotations

from copy import deepcopy
from pathlib import Path

import pytest

from base_github_projects import delegation as d
from base_github_projects import issue_readiness as gate
from base_github_projects import readiness_github as github
from base_setup.manifest_model import ApprovalGates, GovernanceConfig
from tests.test_issue_readiness import body_id, routine_fixture, sample_fixture, stamp, start_fixture

# Register these fixtures locally, independent of pytest module collection order.
__all__ = ["routine_fixture", "sample_fixture", "start_fixture"]

BASE = "a" * 40
HEAD = "b" * 40
MERGE = "c" * 40
LINK = "https://github.com/basefoundry/base/issues/42#issuecomment-"
OPEN = ApprovalGates(False, False)


def checkpoint(revision, result):
    return {
        "revision": revision,
        "result": result,
        "risk": "Medium",
        "eligible": True,
        "current": True,
        "author": "Codex:model-a · " + "11111111-1111-1111-1111-111111111111",
        "reviewer": "Claude:model-b · " + "22222222-2222-2222-2222-222222222222",
        "publisher": "review-publisher",
        "checks": LINK + "4",
        "time": stamp(5 if result == "Ready" else 3),
        "route": "independent",
        "independence_verified": True,
        "bounded_reversible": True,
        "triggers": [],
        "discussion": [],
    }


def comment(row, publisher, days, number):
    when = stamp(days)
    return {
        "body": d.render(row),
        "author": {"login": publisher},
        "createdAt": when,
        "updatedAt": when,
        "isMinimized": False,
        "url": LINK + number,
    }


@pytest.fixture(name="case")
def case_fixture(sample, monkeypatch):
    digest = d.fingerprint("Feature", sample["body"])
    grant = {
        "kind": "direction",
        "repository": d.REPO,
        "batch": "snapshot",
        "person": "codeforester",
        "tool": "Codex",
        "model": "model-a",
        "session": "session",
        "receiver": "operator",
        "channel": "direct-voice",
        "origin": "agent-attested-human-origin-unproved",
        "issued": stamp(9),
        "expires": stamp(-1),
        "revocation": LINK + "1",
        "items": {"42": ["ready", "pr_merge"], "43": ["ready", "pr_merge"], "44": ["ready"]},
    }
    row = {
        "kind": "receipt",
        "repository": d.REPO,
        "action": "ready",
        "batch": "snapshot",
        "direction": LINK + "1",
        "policy": BASE,
        "target": "basefoundry/projects/10",
        "issue": "42",
        "type": "Feature",
        "fingerprint": digest,
        "digest": body_id(sample["body"]),
        "risk": "Medium",
        "person": "codeforester",
        "operator": "operator",
        "tool": "Codex",
        "model": "model-a",
        "session": "session",
        "role": "operator",
        "permissions": LINK + "5",
        "revocation": LINK + "1",
        "review": LINK + "2",
        "checks": LINK + "4",
        "event": "ready",
        "performed": sample["events"][0]["createdAt"],
    }
    sample["events"][0]["actor"]["login"] = "operator"
    sample["comments"][0]["url"] = LINK + "2"
    sample["comments"].append(comment(row, "operator", 3, "3"))
    policy = {"settings": GovernanceConfig(OPEN, OPEN), "oid": BASE}
    sample["approval_policy"] = policy
    live = {
        "observed": row,
        "binding": {k: row[k] for k in ("operator", "tool", "model", "session", "role")},
        "contract": [row[k] for k in ("issue", "type", "fingerprint", "digest")],
        "fresh": True,
        "consumed": False,
        "issue": checkpoint(digest, "Ready"),
        "direction": comment(grant, "operator", 8, "1"),
        "receiver": "operator",
        "frozen": grant,
        "authority": "current",
        "holds": [],
        "findings": [],
        "decisions": [],
        "scope": "ordinary",
        "review_link": LINK + "2",
        "checks_link": LINK + "4",
        "checks_passed": True,
        "activation": None,
        "receipt_url": LINK + "3",
        "rights": {a: ["ready", row["target"], LINK + "5"] for a in ("operator", "codeforester")},
    }
    live["issue"]["time"] = sample["comments"][0]["createdAt"]
    monkeypatch.setattr(d, "observe", lambda *_: live)
    return sample, live, policy


def as_merge(live):
    live["observed"].update(action="pr_merge", target="pull/47/main", head=HEAD, merge=MERGE, audit=LINK + "6")
    live["rights"] = {a: ["pr_merge", "pull/47/main", LINK + "5"] for a in ("operator", "codeforester")}
    threads = {"1": {"disposition": "confirmed", "by_reviewer": True, "decision": stamp(2), "resolved": stamp(1)}}
    live["pr"] = {
        "number": 47,
        "accepted_decisions": True,
        "actual_scope_verified": True,
        "internal": True,
        "association": "Part of",
        "body_closures": [],
        "commit_closures": [],
        "linked_closures": [],
        "open_threads": [],
        "parents": [BASE, HEAD],
        "head": HEAD,
        "merge": MERGE,
        "required_passed_at": MERGE,
        "branch_passed_at": HEAD,
        "paths_at": [BASE, HEAD, MERGE],
        "paths": "clean",
        "audit": LINK + "6",
        "audit_state": "pending",
        "threads": threads,
        "thread_ids": ["1"],
        "audit_threads": deepcopy(threads),
        "review": checkpoint(HEAD, "Approved"),
        "escalated": False,
    }


def change_authority(case, merge, fault):
    _, live, policy = case
    if merge:
        as_merge(live)
    grant = live["frozen"]
    grant["channel"] = "direct-voice" if fault == "voice" else "direct-text"
    if fault == "scope":
        del grant["items"]["42"]
    if fault == "expired":
        grant["expires"] = stamp(1)
    live["direction"]["body"] = d.render(grant)
    if fault == "relay":
        live["direction"]["body"] = live["direction"]["body"].replace("direct-text", "relay")
    if fault in ("person", "agent"):
        del live["rights"]["operator" if fault == "agent" else "codeforester"]
    if fault == "branch":
        live["rights"]["operator"][1] = "other"
    if fault == "settings":
        policy["settings"] = GovernanceConfig()
    if fault in ("unknown", "revoked", "disputed"):
        live["authority"] = fault
    if fault in ("mixed", "governance", "ended"):
        live.update(scope="mixed" if fault == "mixed" else "governance", exception_current=fault != "ended")
    if fault in ("hold", "finding", "decision"):
        live[fault + "s"] = ["open"]


@pytest.mark.parametrize("merge", [False, True])
@pytest.mark.parametrize(
    "fault",
    [
        "none",
        "voice",
        "person",
        "agent",
        "branch",
        "scope",
        "relay",
        "settings",
        "expired",
        "unknown",
        "revoked",
        "disputed",
        "mixed",
        "governance",
        "ended",
        "hold",
        "stale",
        "finding",
        "decision",
        "risk",
        "edited",
        "high",
    ],
)
def test_three_conditions(case, merge, fault):
    change_authority(case, merge, fault)
    _, live, policy = case
    if fault == "stale":
        policy["oid"] = HEAD
    if fault == "risk":
        live["issue"]["risk"] = "unknown"
    if fault == "edited":
        live["direction"]["updatedAt"] = stamp(1)
    if fault == "high":
        live["observed"]["risk"] = live["issue"]["risk"] = "High"
        if merge:
            live["pr"]["review"]["risk"] = "High"
    if fault in ("none", "voice", "governance", "high"):
        assert d.authorize(live, policy) == live["observed"]
    else:
        with pytest.raises(d.EvidenceError):
            d.authorize(live, policy)


@pytest.mark.parametrize(
    ("key", "bad"),
    [
        ("internal", False),
        ("association", "Fixes"),
        ("body_closures", [42]),
        ("commit_closures", [3]),
        ("linked_closures", [1]),
        ("open_threads", ["1"]),
        ("parents", [HEAD, BASE]),
        ("merge", HEAD),
        ("required_passed_at", BASE),
        ("paths", "workflow"),
        ("paths", "switch"),
        ("audit_state", "failed"),
        ("audit_threads", {}),
        ("thread_ids", []),
        ("branch_passed_at", BASE),
        ("escalated", True),
        ("early", True),
        ("unverified", True),
        ("ready_only", True),
    ],
)
def test_merge(case, key, bad):
    _, live, policy = case
    as_merge(live)
    pr = live["pr"]
    if key == "early":
        pr["threads"]["1"]["resolved"] = stamp(4)
        pr["audit_threads"] = deepcopy(pr["threads"])
    elif key == "unverified":
        pr["threads"]["1"]["by_reviewer"] = False
        pr["audit_threads"] = deepcopy(pr["threads"])
    elif key == "ready_only":
        live["observed"]["issue"] = "44"
        live["contract"][0] = "44"
    elif key == "escalated":
        pr["review"]["time"] = stamp(6)
    pr[key] = bad
    with pytest.raises(d.EvidenceError):
        d.authorize(live, policy)


@pytest.mark.parametrize("merge", [False, True])
@pytest.mark.parametrize(
    "fault",
    [
        "none",
        "low",
        "high",
        "unbounded",
        "inactive",
        "expired",
        "stale",
        "forged",
        "policy",
        "security",
        "enforcement",
        "material",
        "in-flight",
        "discussion",
    ],
)
def test_self_review(case, merge, fault):
    _, live, policy = case
    activation = {"since": stamp(12), "until": stamp(-1), "rules": "rules", "decision": LINK + "7"}
    policy["settings"] = GovernanceConfig(OPEN, OPEN, self_review_enabled=True)
    activation["main"] = BASE
    live["activation"] = activation
    if merge:
        as_merge(live)
    for review in [live["issue"]] + ([live["pr"]["review"]] if merge else []):
        review["self"] = {
            "activation": deepcopy(activation),
            "author": review["author"],
            "revision": review["revision"],
            "checks": review["checks"],
            "rationale": "bounded",
            "reversal": "revert",
            "result": "pass",
        }
    check = live["pr"]["review"] if merge else live["issue"]
    check.update(route="self", reviewer=None)
    if fault in ("high", "low"):
        live["observed"]["risk"] = check["risk"] = live["issue"]["risk"] = fault.title()
    if fault == "unbounded":
        check["bounded_reversible"] = False
    if fault == "inactive":
        live["activation"] = None
    if fault == "expired":
        activation["until"] = stamp(1)
    if fault == "stale":
        check["self"]["revision"] = BASE
    if fault == "forged":
        check["self"]["author"] = "other"
    if fault in ("policy", "security", "enforcement", "material", "in-flight"):
        check["triggers"] = [fault]
    if fault == "discussion":
        check["discussion"] = ["later"]
    if fault in ("none", "low"):
        assert d.authorize(live, policy)
    else:
        with pytest.raises(d.EvidenceError):
            d.authorize(live, policy)


def change_record(case, monkeypatch, fault):
    issue, live, policy = case
    receipt = issue["comments"][-1]
    if fault in ("missing", "personal", "prose"):
        issue["comments"].pop()
    if fault in ("personal", "prose"):
        issue["events"][0]["actor"]["login"] = "codeforester"
    if fault == "prose":
        issue["comments"].append({**receipt, "body": "We discussed delegated Ready."})
    if fault == "duplicate":
        issue["comments"].append(receipt)
    if fault in ("linked", "bold"):
        title = "[Delegated Ready](https://example.org)" if fault == "linked" else "**Delegated** Ready"
        issue["comments"].append({**receipt, "body": title + " for Feature #42\nReady event: ready"})
    if fault == "malformed":
        receipt["body"] = receipt["body"].replace("{", '{"kind":"receipt",')
    if fault in ("conflict", "mixed", "copied"):
        policy["settings"] = GovernanceConfig(OPEN, ApprovalGates())
        review = issue["comments"][0]
        prefixes = {
            "conflict": "Feature #42 · High risk\n",
            "mixed": "Feature #42 · High risk\r\nAuthor Other:model\n",
            "copied": review["body"].split("No findings")[0].replace("Medium", "High"),
        }
        review["body"] = prefixes[fault] + review["body"]
    if fault == "edited":
        receipt["updatedAt"] = stamp(1)
    if fault == "actor":
        receipt["author"]["login"] = "other"
    if fault == "stale":
        issue["body"] += "\n"
    if fault == "unknown":
        live["authority"] = "unknown"
    if fault == "unavailable":
        monkeypatch.setattr(d, "observe", lambda *_: {})


@pytest.mark.parametrize(
    "fault",
    [
        "none",
        "personal",
        "missing",
        "malformed",
        "duplicate",
        "linked",
        "bold",
        "conflict",
        "mixed",
        "copied",
        "stale",
        "edited",
        "actor",
        "unknown",
        "policy",
        "revoked",
        "unavailable",
        "prose",
    ],
)
def test_real_start(case, start, monkeypatch, fault):
    change_record(case, monkeypatch, fault)
    issue, live, policy = case
    writes = []
    reads = []

    def collect(*_):
        reads.append(True)
        if len(reads) == 2 and fault == "policy":
            policy["oid"] = HEAD
        if len(reads) == 2 and fault == "revoked":
            live["authority"] = "revoked"
        return deepcopy(issue)

    monkeypatch.setattr(gate, "collect", collect)
    monkeypatch.setattr(gate, "confirm", lambda _: fault in ("personal", "prose"))
    monkeypatch.setattr(gate, "_transition", writes.append)
    if fault in ("revoked", "policy"):
        with pytest.raises(d.EvidenceError):
            gate.run(start)
    else:
        result = gate.run(start)
        assert bool(result["findings"]) == (fault not in ("none", "personal", "prose")), result["findings"]
    assert len(writes) == int(fault in ("none", "personal", "prose"))


def test_current_main(monkeypatch):
    blob = {"text": Path("base_manifest.yaml").read_text(encoding="utf-8"), "isTruncated": False}
    main = {"oid": BASE, "tree": {"entries": [{"name": "base_manifest.yaml", "object": blob}]}}
    monkeypatch.setattr(github, "_repository", lambda *_: {"ref": {"target": main}})
    assert github.approval_policy()["oid"] == BASE
    blob["isTruncated"] = True
    with pytest.raises(d.EvidenceError):
        github.approval_policy()


def test_no_live_observer():
    with pytest.raises(d.EvidenceError, match="revocation"):
        d.observe("ready", 42)


@pytest.mark.parametrize("change", ["replay", "session", "stale", "scope", "input"])
def test_reject_unsafe_snapshot(case, change):
    _, live, policy = case
    if change == "replay":
        live["consumed"] = True
    if change == "session":
        live["binding"]["session"] = "other"
    if change == "stale":
        live["fresh"] = False
    if change == "scope":
        live["contract"][0] = "43"
    if change == "input":
        live["direction"]["body"] += "\nCopied evidence"
    with pytest.raises(d.EvidenceError):
        d.authorize(live, policy)


@pytest.mark.parametrize("extra", [False, True])
def test_delegated_self_start(case, routine, monkeypatch, start, extra):
    issue, live, _ = case
    review = live["issue"]
    issue["approval_policy"]["settings"] = GovernanceConfig(OPEN, OPEN, self_review_enabled=True)
    routine["activation"]["main"] = BASE
    live["activation"] = routine["activation"]
    review.update(route="self", reviewer=None, checks="https://github.com/basefoundry/base/actions/runs/123")
    review["self"] = {
        "activation": live["activation"],
        "author": review["author"],
        "revision": review["revision"],
        "checks": review["checks"],
        "rationale": "bounded reader change",
        "reversal": "revert the reader change",
        "result": "pass",
    }
    issue["comments"][0]["url"] = LINK + "2"
    if extra:
        issue["comments"].append({**issue["comments"][0], "body": "Another discussion"})
    writes = []
    monkeypatch.setattr(gate, "collect", lambda *_: deepcopy(issue))
    monkeypatch.setattr(gate, "_transition", writes.append)
    result = gate.run(start)
    assert bool(result["findings"]) == extra, result["findings"]
    assert len(writes) == int(not extra)

"""Integration tests at the live-evidence boundary, without production writes."""
import io
import sys


from base_github_projects import issue_readiness as gate


class Terminal(io.StringIO):
    def isatty(self):
        return True


def test_declined_or_unattended_never_writes(monkeypatch):
    for answer in (io.StringIO("confirm 42\n"), Terminal(""), Terminal("no\n")):
        monkeypatch.setattr(sys, "stdin", answer)
        monkeypatch.setattr(sys, "stderr", Terminal())
        assert not gate.confirm({"issue_number": 42, "evidence": {"body": "a" * 64}})


def test_mechanical_pass_does_not_grant_authority(monkeypatch):
    monkeypatch.setattr(sys, "stdin", Terminal("yes\n"))
    monkeypatch.setattr(sys, "stderr", Terminal())
    assert not gate.confirm({"issue_number": 42, "evidence": {"body": "b" * 64}})

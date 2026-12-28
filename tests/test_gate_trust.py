"""Changing a gate invalidates an earlier approval of Base's manifest."""
from __future__ import annotations

import hashlib

from base_cli.testing import invoke
from base_trust import engine

TEXT = """schema_version: 2
project:
  name: demo
artifacts: []
test:
  command: pytest tests/
governance:
  human_approval_required:
    non_high_risk:
      ready: true
"""


def test_gate_change_alone_blocks_commands_until_a_new_approval(tmp_path) -> None:
    manifest = tmp_path / "work/demo/base_manifest.yaml"
    manifest.parent.mkdir(parents=True)
    manifest.write_text(TEXT, encoding="utf-8")

    def trust(*arguments: str) -> int:
        return invoke(engine.app, [*arguments, "--workspace", str(tmp_path / "work")], home=tmp_path / "home",
                      env={"BASE_HOME": str(tmp_path / "work/base")}).exit_code

    def digest() -> str:
        return hashlib.sha256(manifest.read_bytes()).hexdigest()

    old = digest()
    assert trust("allow", "demo", "--manifest-sha256", old) == 0
    assert trust("require", "demo") == 0
    manifest.write_text(TEXT.replace("ready: true", "ready: false"), encoding="utf-8")
    assert trust("require", "demo") != 0
    assert trust("allow", "demo", "--manifest-sha256", old) != 0
    assert trust("require", "demo") != 0
    assert trust("allow", "demo", "--manifest-sha256", digest()) == 0
    assert trust("require", "demo") == 0

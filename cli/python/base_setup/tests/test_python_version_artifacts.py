from __future__ import annotations

import os
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from base_setup import artifacts
from base_setup.errors import ArtifactError
from base_setup.python_artifacts import ProjectRuntimeConfig
from base_setup.python_policy import PythonInterpreter
from base_setup.registry import get_artifact_definition
from base_setup.tests.helpers import fake_context


class PythonVersionArtifactTests(unittest.TestCase):

    def test_python_artifact_creates_requested_python_version_venv(self) -> None:
        definition = get_artifact_definition("python-package", "requests")
        self.assertIsNotNone(definition)
        ctx = fake_context()

        with tempfile.TemporaryDirectory() as tmpdir:
            venv_dir = Path(tmpdir) / "demo" / ".venv"
            python_bin = Path(tmpdir) / "python3.12"
            with mock.patch("base_setup.python_artifacts.project_venv_dir", return_value=venv_dir), mock.patch(
                "base_setup.python_artifacts.python_artifact_installed",
                return_value=False,
            ), mock.patch(
                "base_setup.python_artifacts.resolve_python_interpreter",
                return_value=PythonInterpreter(path=python_bin, version=(3, 12)),
            ), mock.patch(
                "base_setup.process.run_command"
            ) as run_command:
                artifacts.reconcile_python_artifact(
                    ctx,
                    definition,
                    "latest",
                    ProjectRuntimeConfig(name="demo", python_requirement="3.12"),
                    dry_run=False,
                )

        self.assertEqual(
            run_command.call_args_list,
            [
                mock.call(ctx, [str(python_bin), "-m", "venv", str(venv_dir)]),
                mock.call(
                    ctx,
                    [
                        str(venv_dir / "bin" / "python"),
                        "-m",
                        "pip",
                        "install",
                        "--disable-pip-version-check",
                        "requests",
                    ],
                    env=mock.ANY,
                ),
            ],
        )
        self.assertNotIn("PYTHONPATH", run_command.call_args_list[1].kwargs["env"])

    def test_python_artifact_rejects_existing_venv_with_wrong_python_version(self) -> None:
        definition = get_artifact_definition("python-package", "requests")
        self.assertIsNotNone(definition)
        ctx = fake_context()

        with tempfile.TemporaryDirectory() as tmpdir:
            venv_dir = Path(tmpdir) / "demo" / ".venv"
            python_bin = venv_dir / "bin" / "python"
            python_bin.parent.mkdir(parents=True)
            python_bin.write_text("#!/bin/sh\nprintf '3.13\\n'\n", encoding="utf-8")
            python_bin.chmod(0o755)

            with mock.patch("base_setup.python_artifacts.project_venv_dir", return_value=venv_dir), mock.patch(
                "base_setup.python_artifacts.python_artifact_installed",
                return_value=False,
            ), mock.patch("base_setup.process.run_command") as run_command:
                with self.assertRaisesRegex(ArtifactError, "uses Python 3.13"):
                    artifacts.reconcile_python_artifact(
                        ctx,
                        definition,
                        "latest",
                        ProjectRuntimeConfig(name="demo", python_requirement="3.12"),
                        dry_run=False,
                    )

        run_command.assert_not_called()


class ProjectVenvPythonChangeTests(unittest.TestCase):
    """A venv whose Python minor changed is rejected before any pip command (#2738)."""

    def setUp(self) -> None:
        self.definition = get_artifact_definition("python-package", "requests")
        self.assertIsNotNone(self.definition)
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.venv_dir = self.root / "demo" / ".venv"
        self.python_bin = self.venv_dir / "bin" / "python"
        self.pip_marker = self.root / "pip-ran"
        self.ran_marker = self.root / "interpreter-ran"

    def make_venv(self, pyvenv_cfg: str, *, runs: str = "3.13", probe_status: int = 0) -> None:
        # Like a venv after a minor-version change: the version probe works, pip doesn't.
        self.python_bin.parent.mkdir(parents=True)
        self.python_bin.write_text(
            "#!/bin/sh\n"
            f"touch '{self.ran_marker}'\n"
            f"if [ \"$1\" = -m ]; then touch '{self.pip_marker}'; echo 'No module named pip' >&2; exit 1; fi\n"
            f"printf '{runs}\\n'\n"
            f"exit {probe_status}\n",
            encoding="utf-8",
        )
        self.python_bin.chmod(0o755)
        (self.venv_dir / "pyvenv.cfg").write_text(pyvenv_cfg, encoding="utf-8")

    def reconcile(self, python_requirement: str | None = None, *, dry_run: bool = False) -> None:
        artifacts.reconcile_python_artifact(
            fake_context(),
            self.definition,
            "latest",
            ProjectRuntimeConfig(name="demo", python_requirement=python_requirement, venv_dir=self.venv_dir),
            dry_run=dry_run,
        )

    def expected_message(self) -> str:
        return (
            f"Virtual environment was created with Python 3.10 but '{self.python_bin}' now runs Python 3.13. "
            "Run 'basectl setup demo --recreate-venv' to back up and recreate the project virtual environment."
        )

    def test_rejects_changed_minor_before_pip_when_requirement_guard_does_not_fire(self) -> None:
        # No requirement skips the requirement guard; '>=3.10' selects 3.13, which the venv now runs.
        for python_requirement in (None, ">=3.10"):
            with self.subTest(python_requirement=python_requirement):
                self.reset_venv()
                self.make_venv("home = /usr/bin\nversion = 3.10.21\n")

                with mock.patch("base_setup.process.run_command") as run_command:
                    with self.assertRaises(ArtifactError) as raised:
                        self.reconcile(python_requirement)

                self.assertEqual(str(raised.exception), self.expected_message())
                self.assertFalse(self.pip_marker.exists())
                run_command.assert_not_called()

    def test_requirement_guard_keeps_its_message_when_both_differ(self) -> None:
        self.make_venv("version = 3.10.21\n")

        with mock.patch("base_setup.process.run_command") as run_command:
            with self.assertRaises(ArtifactError) as raised:
                self.reconcile("3.10")

        self.assertIn("uses Python 3.13, but python.requires_python '3.10' selects Python 3.10", str(raised.exception))
        self.assertNotIn("was created with Python", str(raised.exception))
        run_command.assert_not_called()

    def test_accepts_patch_change_without_modifying_the_venv(self) -> None:
        self.make_venv("home = /usr/bin\nversion = 3.13.1\n")
        before = (self.venv_dir / "pyvenv.cfg").read_bytes()

        with (
            mock.patch("base_setup.python_artifacts.python_artifact_installed", return_value=True),
            mock.patch("base_setup.process.run_command") as run_command,
        ):
            self.reconcile()

        self.assertEqual((self.venv_dir / "pyvenv.cfg").read_bytes(), before)
        run_command.assert_not_called()

    def test_failing_interpreter_keeps_todays_behavior(self) -> None:
        self.make_venv("version = 3.10.21\n", probe_status=1)

        with mock.patch("base_setup.process.run_command") as run_command:
            self.reconcile()

        run_command.assert_called_once()
        self.assertEqual(run_command.call_args.args[1][1:4], ["-m", "pip", "install"])

    def test_missing_interpreter_still_creates_the_venv(self) -> None:
        self.venv_dir.mkdir(parents=True)
        (self.venv_dir / "pyvenv.cfg").write_text("version = 3.10.21\n", encoding="utf-8")

        with (
            mock.patch("base_setup.python_artifacts.venv.create") as create_venv,
            mock.patch("base_setup.process.run_command") as run_command,
        ):
            self.reconcile()

        create_venv.assert_called_once_with(self.venv_dir, with_pip=True)
        run_command.assert_called_once()

    def test_recreate_skips_the_check_and_backs_up_the_venv(self) -> None:
        self.make_venv("version = 3.10.21\n")

        with (
            mock.patch.dict(os.environ, {"BASE_SETUP_RECREATE_PROJECT_VENV": "true"}),
            mock.patch("base_setup.python_artifacts.venv.create") as create_venv,
            mock.patch("base_setup.process.run_command"),
        ):
            self.reconcile()

        self.assertEqual(len(list(self.venv_dir.parent.glob(".venv.backup.*"))), 1)
        self.assertFalse(self.ran_marker.exists())
        create_venv.assert_called_once_with(self.venv_dir, with_pip=True)

    def test_dry_run_reports_the_change_without_modifying_anything(self) -> None:
        self.make_venv("version = 3.10.21\n")
        before = (self.venv_dir / "pyvenv.cfg").read_bytes()

        with (
            mock.patch("base_setup.python_artifacts.venv.create") as create_venv,
            mock.patch("base_setup.process.run_command") as run_command,
        ):
            with self.assertRaises(ArtifactError) as raised:
                self.reconcile(dry_run=True)

        self.assertEqual(str(raised.exception), self.expected_message())
        self.assertEqual((self.venv_dir / "pyvenv.cfg").read_bytes(), before)
        self.assertEqual(list(self.venv_dir.parent.glob(".venv.backup.*")), [])
        self.assertFalse(self.pip_marker.exists())
        create_venv.assert_not_called()
        run_command.assert_not_called()

    def reset_venv(self) -> None:
        if self.venv_dir.exists():
            shutil.rmtree(self.venv_dir)
        self.pip_marker.unlink(missing_ok=True)
        self.ran_marker.unlink(missing_ok=True)

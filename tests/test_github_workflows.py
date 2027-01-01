# pylint: disable=too-many-lines

import json
import re
from pathlib import Path

import yaml

from tests.github_workflow_test_support import load_workflow, workflow_steps


REPO_ROOT = Path(__file__).resolve().parents[1]
WORKFLOW_DIR = REPO_ROOT / ".github" / "workflows"
COPILOT_INSTRUCTIONS = REPO_ROOT / ".github" / "copilot-instructions.md"
COPILOT_SETUP_WORKFLOW = WORKFLOW_DIR / "copilot-setup-steps.yml"
BASE_CHECK_WORKFLOW = WORKFLOW_DIR / "base-check.yml"
ECOSYSTEM_RELEASE_BOM_WORKFLOW = WORKFLOW_DIR / "ecosystem-release-bom.yml"
RELEASE_TRAIN_MANIFEST = REPO_ROOT / ".release" / "release-train.json"
BASE_DEMO_E2E_WORKFLOW = WORKFLOW_DIR / "base-demo-e2e.yml"
DOWNSTREAM_VERSION_BUMPS_WORKFLOW = WORKFLOW_DIR / "downstream-version-bumps.yml"
RELEASE_TRAIN_POLICY_WORKFLOW = WORKFLOW_DIR / "release-train-policy.yml"
TESTS_WORKFLOW = WORKFLOW_DIR / "tests.yml"
BASE_PROJECT_CONFIG = REPO_ROOT / ".github" / "base-project.yml"
PLANNED_WORK_TEMPLATE = REPO_ROOT / ".github" / "ISSUE_TEMPLATE" / "planned_work.yml"
FULL_COMMIT_SHA_ACTION_REF = re.compile(r"^[^@]+@[0-9a-f]{40}$")
BASE_BASH_LIBS_GA_COMMIT = "bad4a77d87750341fd344f660ff155088d40d8b7"


def workflow_files() -> list[Path]:
    return sorted(WORKFLOW_DIR.glob("*.yml"))


def load_yaml_mapping(path: Path) -> dict:
    payload = yaml.safe_load(path.read_text(encoding="utf-8"))
    assert isinstance(payload, dict), f"{path} did not parse as a YAML mapping"
    return payload


def workflow_action_references_without_full_sha() -> list[str]:
    unpinned: list[str] = []
    for path in workflow_files():
        for job_name, index, step in workflow_steps(path):
            uses = step.get("uses")
            if not isinstance(uses, str) or uses.startswith("./"):
                continue
            if not FULL_COMMIT_SHA_ACTION_REF.match(uses):
                unpinned.append(f"{path.name}:{job_name}:steps[{index}] uses {uses}")
    return unpinned


def workflow_step_by_name(job: dict, name: str) -> dict:
    steps = job.get("steps", [])
    assert isinstance(steps, list)
    matches = [step for step in steps if isinstance(step, dict) and step.get("name") == name]
    assert len(matches) == 1, f"Expected exactly one workflow step named {name!r}, found {len(matches)}."
    return matches[0]


def test_all_workflows_cancel_superseded_runs() -> None:
    missing = [path.name for path in workflow_files() if "concurrency" not in load_workflow(path)]

    assert not missing, missing


def test_all_workflows_declare_top_level_permissions() -> None:
    missing = [path.name for path in workflow_files() if "permissions" not in load_workflow(path)]

    assert not missing, missing


def test_all_workflow_jobs_have_timeouts() -> None:
    missing: list[str] = []
    for path in workflow_files():
        jobs = load_workflow(path).get("jobs")
        assert isinstance(jobs, dict), f"{path} jobs did not parse as a YAML mapping"
        for job_name, job in jobs.items():
            assert isinstance(job, dict), f"{path} job {job_name} did not parse as a YAML mapping"
            if "timeout-minutes" not in job:
                missing.append(f"{path.name}:{job_name}")

    assert not missing, missing


def test_all_workflow_action_uses_are_pinned_to_full_commit_sha() -> None:
    unpinned = workflow_action_references_without_full_sha()

    assert not unpinned, unpinned


def test_ecosystem_release_bom_workflow_owns_base_and_required_platform_matrix() -> None:
    workflow = load_workflow(ECOSYSTEM_RELEASE_BOM_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)
    inputs = triggers["workflow_dispatch"]["inputs"]
    compatibility = workflow["jobs"]["compatibility"]
    assemble = workflow["jobs"]["assemble"]
    platforms = {item["platform"] for item in compatibility["strategy"]["matrix"]["include"]}
    runners = {item["platform"]: item["runner"] for item in compatibility["strategy"]["matrix"]["include"]}
    compatibility_commands = "\n".join(
        step.get("run", "")
        for step in compatibility.get("steps", [])
        if isinstance(step, dict)
    )
    run_commands = "\n".join(
        step.get("run", "")
        for job in workflow["jobs"].values()
        for step in job.get("steps", [])
        if isinstance(step, dict)
    )
    verification_step = next(
        step
        for step in assemble["steps"]
        if isinstance(step, dict) and step.get("name") == "Verify release inputs and bind platform evidence"
    )
    verification_command = verification_step["run"]
    expose_step = next(
        step
        for step in compatibility["steps"]
        if isinstance(step, dict) and step.get("name") == "Expose peer checkouts for workspace validation"
    )

    assert workflow["name"] == "Ecosystem Release BOM"
    assert workflow["permissions"] == {"contents": "read"}
    assert platforms == {"ubuntu-24.04", "macos-14"}
    assert runners == {"ubuntu-24.04": "ubuntu-24.04", "macos-14": "macos-15"}
    assert set(inputs) == {
        "base_version",
        "base_ref",
        "base_cli_version",
        "base_cli_ref",
        "base_bash_libs_version",
        "base_bash_libs_ref",
        "base_demo_version",
        "base_demo_ref",
    }
    manifest = json.loads(RELEASE_TRAIN_MANIFEST.read_text(encoding="utf-8"))
    manifest_bom_inputs = manifest["gates"]["release_bom"]["inputs"]
    assert manifest_bom_inputs["base_version"] == manifest["candidate"]["target_version"]
    assert inputs["base_version"]["default"] == manifest_bom_inputs["base_version"]
    assert inputs["base_demo_version"]["default"] == "0.2.1"
    assert inputs["base_demo_ref"]["default"] == "784c8c975fe4954b5274219cb0a86ffec821e029"
    assert assemble["needs"] == "compatibility"
    assert workflow["concurrency"]["group"] == (
        "${{ github.workflow }}-${{ inputs.base_version }}-${{ inputs.base_ref }}"
    )
    assert "base-release-bom assemble" in run_commands
    assert "base-release-inputs-verify" in run_commands
    assert '"runner": $runner' in compatibility_commands
    assert any(
        step.get("name") == "Verify release inputs and bind platform evidence"
        for step in assemble["steps"]
        if isinstance(step, dict)
    )
    assert verification_command.count("--evidence") == 2
    assert verification_command.count("--platform") == 2
    assert run_commands.count("base-release-bom-row") == 4
    assert "--repository basefoundry/base-cli" in run_commands
    assert "--repository basefoundry/base-bash-libs" in run_commands
    assert "--repository basefoundry/base-demo" in run_commands
    assert "release-bom.sha256" in run_commands
    assert "sha256sum -c release-bom.sha256" in run_commands
    assert "printf '%s  release-bom.json" not in run_commands
    assert "^\u005b0-9a-f\u005d{40}$" in run_commands
    assert "awk -F': '" not in run_commands
    assert all(
        any(step.get("with", {}).get("path") == ".dependencies/base-demo" for step in job["steps"])
        for job in (compatibility, assemble)
    )
    assert all(
        command in compatibility_commands
        for command in (
            'git worktree add --detach "$GITHUB_WORKSPACE/.dependencies/base" "$BASE_REF"',
            'ln -s "$GITHUB_WORKSPACE/.dependencies/base-cli" "$GITHUB_WORKSPACE/../base-cli"',
            'ln -s "$GITHUB_WORKSPACE/.dependencies/base-bash-libs" "$GITHUB_WORKSPACE/../base-bash-libs"',
            'ln -s "$GITHUB_WORKSPACE/.dependencies/base-demo" "$GITHUB_WORKSPACE/../base-demo"',
        )
    )
    assert expose_step["env"]["BASE_REF"] == "${{ inputs.base_ref }}"
    assert "yaml.safe_load" in run_commands and "Install BOM YAML parser" in str(assemble["steps"])
    assert "--format json --no-notify --yes" in compatibility_commands
    assert 'base_demo_commit="$(git -C "$GITHUB_WORKSPACE/../base-demo" rev-parse HEAD)"' in compatibility_commands
    assert 'printf \'  root: %s\\n\' "$GITHUB_WORKSPACE/.."' in compatibility_commands


def test_downstream_version_bumps_are_release_triggered_idempotent_and_review_gated() -> None:
    workflow = load_workflow(DOWNSTREAM_VERSION_BUMPS_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)
    job = workflow["jobs"]["bump"]
    run_commands = "\n".join(
        step.get("run", "")
        for step in job.get("steps", [])
        if isinstance(step, dict)
    )

    assert workflow["name"] == "Downstream Version Bumps"
    assert set(triggers) == {"release", "repository_dispatch", "schedule", "workflow_dispatch"}
    assert triggers["release"] == {"types": ["published"]}
    assert triggers["repository_dispatch"] == {"types": ["base-release-published"]}
    assert triggers["schedule"] == [{"cron": "17 * * * *"}]
    assert workflow["permissions"] == {"contents": "read"}
    assert job["timeout-minutes"] == 20
    assert job["permissions"] == {"contents": "read"}
    assert job["env"]["GH_TOKEN"] == "${{ secrets.BASE_DOWNSTREAM_TOKEN }}"
    assert "BASE_DOWNSTREAM_TOKEN is required" in run_commands
    assert "gh auth setup-git" in run_commands
    assert "gh_retry()" in run_commands
    assert 'sleep "$delay"' in run_commands
    assert "Retrying GitHub command after transient failure" in run_commands
    assert "base-release-bump:" in run_commands
    assert "downloaded_installer_sha256=\"$(curl -fsSL" in run_commands
    assert "supplied $supplied_installer_sha256" in run_commands
    assert "installer_sha256=\"$downloaded_installer_sha256\"" in run_commands
    assert 'gh_retry api --method POST "repos/$TARGET_REPOSITORY/issues"' in run_commands
    assert "repos/$TARGET_REPOSITORY/issues?state=all&per_page=100" in run_commands
    assert 'gh_retry api --method PATCH "repos/$TARGET_REPOSITORY/issues/$issue_number"' in run_commands
    assert 'gh_retry api --method POST "repos/$TARGET_REPOSITORY/issues/$issue_number/comments"' in run_commands
    assert "trap cleanup_issue_on_failure EXIT" in run_commands
    assert 'gh_retry api --method POST "repos/$TARGET_REPOSITORY/pulls"' in run_commands
    assert 'pr_body_readback="$(gh_retry api' in run_commands
    assert "gh issue " not in run_commands
    assert "gh pr " not in run_commands
    assert "uv lock --upgrade-package base-cli" in run_commands
    assert 'git -C "$clone_dir" push --set-upstream origin' in run_commands
    assert 'version_slug="${version//./-}"' in run_commands
    assert 'bump-${component}-${version_slug}' in run_commands
    assert "gh pr merge" not in run_commands


def test_release_train_policy_selects_planning_or_release_prep_mode() -> None:
    workflow = load_workflow(RELEASE_TRAIN_POLICY_WORKFLOW)
    job = workflow["jobs"]["local-preflight"]
    steps = job["steps"]
    selector = workflow_step_by_name(job, "Select release-train preflight mode")
    planning = workflow_step_by_name(job, "Run local planning preflight")
    release_prep = workflow_step_by_name(job, "Run local release-prep preflight")

    selector_run = selector["run"]
    assert "candidate.current_version" in selector_run
    assert "candidate.target_version" in selector_run
    assert "actual_version" in selector_run
    assert 'mode=planning' in selector_run
    assert 'mode=release-prep' in selector_run
    assert "matches neither current version" in selector_run
    assert planning["if"] == "steps.release-train-mode.outputs.mode == 'planning'"
    assert release_prep["if"] == "steps.release-train-mode.outputs.mode == 'release-prep'"
    assert planning["run"] == "python tools/release_train_check.py --format json"
    assert release_prep["run"] == "python tools/release_train_check.py --release-prep --format json"
    assert steps.index(selector) < steps.index(planning) < steps.index(release_prep)


def test_release_train_policy_uses_dedicated_hosted_readback_credential() -> None:
    workflow = load_workflow(RELEASE_TRAIN_POLICY_WORKFLOW)
    job = workflow["jobs"]["hosted-preflight"]
    credential = workflow_step_by_name(job, "Check hosted release-train credential")
    selector = workflow_step_by_name(job, "Select hosted release-train preflight mode")
    planning = workflow_step_by_name(job, "Run hosted planning preflight")
    release_prep = workflow_step_by_name(job, "Run hosted release-prep preflight")

    assert credential["env"]["GH_TOKEN"] == "${{ secrets.BASE_RELEASE_TRAIN_TOKEN }}"
    assert "BASE_RELEASE_TRAIN_TOKEN is required" in credential["run"]
    assert "candidate.current_version" in selector["run"]
    assert "candidate.target_version" in selector["run"]
    assert "actual_version" in selector["run"]
    assert "mode=planning" in selector["run"]
    assert "mode=release-prep" in selector["run"]
    assert "matches neither current version" in selector["run"]
    assert planning["if"] == "steps.hosted-release-train-mode.outputs.mode == 'planning'"
    assert release_prep["if"] == "steps.hosted-release-train-mode.outputs.mode == 'release-prep'"
    assert planning["env"]["GH_TOKEN"] == "${{ secrets.BASE_RELEASE_TRAIN_TOKEN }}"
    assert release_prep["env"]["GH_TOKEN"] == "${{ secrets.BASE_RELEASE_TRAIN_TOKEN }}"
    assert planning["run"] == "python tools/release_train_check.py --remote --format json"
    assert release_prep["run"] == "python tools/release_train_check.py --remote --release-prep --format json"


def test_tests_workflow_runs_once_per_pr_commit_and_on_main() -> None:
    workflow = load_workflow(TESTS_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)

    assert triggers == {
        "push": {"branches": ["main"]},
        "pull_request": None,
    }
    assert workflow["concurrency"] == {
        "group": "${{ github.workflow }}-${{ github.event.pull_request.number || github.ref }}",
        "cancel-in-progress": True,
    }
    assert {
        job["name"]
        for job in workflow["jobs"].values()
    } == {
        "Stable compatibility",
        "Python tests (${{ matrix.python-version }})",
        "BATS tests",
        "macOS smoke tests",
        "Integration tests",
        "${{ matrix.name }}",
        "Security scanners",
        "Classify validation scope",
        "Documentation contracts",
        "Report advisory platforms",
        "Core product validation",
    }


def test_core_product_gate_is_always_reported_and_requires_core_lanes() -> None:
    workflow = load_workflow(TESTS_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)
    job = workflow["jobs"]["core-product-validation"]
    assert workflow["name"] == "Tests"
    assert triggers == {"push": {"branches": ["main"]}, "pull_request": None}
    assert workflow["permissions"] == {"contents": "read"}
    assert job["name"] == "Core product validation"
    assert job["if"] == "${{ always() }}"
    assert job["needs"] == [
        "classify", "stability-compatibility", "python", "bats", "integration", "security", "documentation",
    ]
    gate = job["steps"][-1]
    assert gate["if"] == "${{ always() }}"
    assert gate["env"] == {"RESULTS": "${{ toJSON(needs) }}", "RECHECK": "${{ steps.recheck.outputs.route }}"}
    jobs = workflow["jobs"]
    for lane in ("classify", "core-product-validation"):
        checkout = jobs[lane]["steps"][0]["with"]
        assert checkout == {
            "ref": "${{ github.event.pull_request.base.sha || github.sha }}",
            "fetch-depth": 0,
            "persist-credentials": False,
        }
        assert "python3 -I tests/ci_route.py" in jobs[lane]["steps"][-1 if lane == "classify" else 1]["run"]
    for lane in ("python", "bats", "integration", "macos", "ubuntu-source-checkout"):
        assert jobs[lane]["needs"] == "classify"
        assert jobs[lane]["if"] == (
            "${{ !cancelled() && (needs.classify.result != 'success' || needs.classify.outputs.route != 'docs') }}"
        )
    assert jobs["documentation"]["if"] == "${{ needs.classify.outputs.route == 'docs' }}"
    assert jobs["platform-report"]["needs"] == ["classify", "macos", "ubuntu-source-checkout"]
    for lane in ("stability-compatibility", "security"):
        assert "if" not in jobs[lane] and "needs" not in jobs[lane]


def test_tests_workflow_pins_all_base_bash_libs_checkouts_to_ga_revision() -> None:
    refs = [
        step.get("with", {}).get("ref")
        for _, _, step in workflow_steps(TESTS_WORKFLOW)
        if step.get("with", {}).get("repository") == "basefoundry/base-bash-libs"
    ]

    assert refs
    assert refs == [BASE_BASH_LIBS_GA_COMMIT] * len(refs)


def test_component_pins_match_the_release_train_manifest() -> None:
    manifest = json.loads(RELEASE_TRAIN_MANIFEST.read_text(encoding="utf-8"))
    bom_inputs = manifest["gates"]["release_bom"]["inputs"]
    participants = {item["repository"]: item for item in manifest["participants"]}
    workflow = load_workflow(ECOSYSTEM_RELEASE_BOM_WORKFLOW)
    dispatch = (workflow.get("on") or workflow.get(True))["workflow_dispatch"]["inputs"]

    expected = {"base_version": manifest["candidate"]["target_version"]}
    for name in ("base-cli", "base-bash-libs", "base-demo"):
        participant = participants[f"basefoundry/{name}"]
        prefix = name.replace("-", "_")
        expected[f"{prefix}_version"] = participant["version"]
        expected[f"{prefix}_ref"] = participant["resolved_ref"]

    assert bom_inputs == expected
    # base_ref is the reviewed Base commit, so it must not have a default.
    assert "default" not in dispatch["base_ref"]
    assert {name: item["default"] for name, item in dispatch.items() if name != "base_ref"} == expected

    # Defaults prove nothing unless each BOM job checks out the selected input.
    bom_checkouts = sorted(
        (job, step["with"]["repository"], step["with"].get("ref"))
        for job, _, step in workflow_steps(ECOSYSTEM_RELEASE_BOM_WORKFLOW)
        if step.get("with", {}).get("repository")
    )
    assert bom_checkouts == sorted(
        (job, f"basefoundry/{name}", f"${{{{ inputs.{name.replace('-', '_')}_ref }}}}")
        for job in ("compatibility", "assemble")
        for name in ("base-cli", "base-bash-libs", "base-demo")
    )

    libs_commit = participants["basefoundry/base-bash-libs"]["resolved_ref"]
    assert BASE_BASH_LIBS_GA_COMMIT == libs_commit
    installer = (REPO_ROOT / "install.sh").read_text(encoding="utf-8")
    assert re.findall(r"^BASE_INSTALL_BASH_LIBS_COMMIT=([a-f0-9]{40})$", installer, re.MULTILINE) == [libs_commit]
    bootstrap = (REPO_ROOT / "bootstrap.sh").read_text(encoding="utf-8")
    assert f'BASE_BOOTSTRAP_BASH_LIBS_COMMIT="{libs_commit}"' in bootstrap
    checkouts = {
        f"{path.name}:{job}:{index}": step["with"].get("ref")
        for path in workflow_files()
        if path != ECOSYSTEM_RELEASE_BOM_WORKFLOW
        for job, index, step in workflow_steps(path)
        if step.get("with", {}).get("repository") == "basefoundry/base-bash-libs"
    }
    assert checkouts
    assert {name: ref for name, ref in checkouts.items() if ref != libs_commit} == {}

    printed = re.findall(r"base_bash_libs_ref=([^\\\s']+)", BASE_DEMO_E2E_WORKFLOW.read_text(encoding="utf-8"))
    assert printed == [libs_commit]


def test_security_workflow_covers_bash_and_zsh_sources() -> None:
    workflow = load_workflow(TESTS_WORKFLOW)
    job = workflow["jobs"]["security"]
    steps = job["steps"]
    install_dependencies = workflow_step_by_name(job, "Install dependencies")["run"]
    collect_sources = workflow_step_by_name(job, "Collect tracked shell sources")["run"]
    shellcheck = workflow_step_by_name(job, "Run ShellCheck")["run"]
    zsh_check = workflow_step_by_name(job, "Check Zsh syntax")["run"]
    warning_check = workflow_step_by_name(job, "Run ShellCheck warnings")["run"]

    for source_glob in (
        "'*.sh'",
        "'*.bash'",
        "'base_init.sh'",
        "'install.sh'",
        "'lib/bash/runtime/bashrc'",
        "'lib/shell/bash_profile'",
        "'lib/shell/bashrc'",
        "'bin/*'",
    ):
        assert source_glob in collect_sources
    for source_glob in ("'*.zsh'", "'lib/shell/zprofile'", "'lib/shell/zshrc'"):
        assert source_glob in collect_sources
    assert "BATS files are test programs" in shellcheck
    assert 'zsh -n "${zsh_files[@]}"' in zsh_check
    assert 'base-shellcheck-files' in shellcheck
    assert 'base-shellcheck-files' in warning_check
    assert "zsh" in install_dependencies
    step_names = [step.get("name", "") for step in steps]
    assert step_names.index("Install dependencies") < step_names.index("Check Zsh syntax")


def test_reusable_base_check_workflow_contract() -> None:
    workflow = load_workflow(BASE_CHECK_WORKFLOW)
    ci_docs = (REPO_ROOT / "docs" / "basectl-ci.md").read_text(encoding="utf-8")
    triggers = workflow.get("on") or workflow.get(True)
    workflow_call = triggers["workflow_call"]
    inputs = workflow_call["inputs"]
    job = workflow["jobs"]["base-check"]
    steps = job["steps"]
    run_commands = "\n".join(step.get("run", "") for step in steps if isinstance(step, dict))

    assert workflow["name"] == "Reusable Base Check"
    assert workflow["permissions"] == {"contents": "read"}
    assert "concurrency" in workflow
    assert job["runs-on"] == "ubuntu-latest"
    assert job["timeout-minutes"] == 20
    assert inputs["project"] == {
        "description": "Base project name to check.",
        "required": True,
        "type": "string",
    }
    assert inputs["manifest-path"]["default"] == "base_manifest.yaml"
    assert inputs["setup-mode"]["default"] == "source-checkout"
    assert inputs["base-ref"]["default"] == ""
    assert "base-bash-libs-ref" not in inputs
    assert inputs["output-format"]["default"] == "json"
    assert inputs["python-version"]["default"] == "3.13"
    assert "source-checkout|preinstalled" in run_commands
    assert "args=(check --ci \"$BASE_CHECK_PROJECT\" --format \"$BASE_CHECK_OUTPUT_FORMAT\")" in run_commands
    assert "BASE_BASH_LIBS_DIR" in run_commands
    assert "basefoundry/base-bash-libs" in str(steps)
    assert BASE_BASH_LIBS_GA_COMMIT in str(steps)
    assert "${{ inputs.base-ref || github.workflow_sha }}" in str(steps)
    assert "uses: basefoundry/base/.github/workflows/base-check.yml@<base-ref-or-sha>" in ci_docs
    assert "| `setup-mode` | `source-checkout` |" in ci_docs


def test_base_demo_e2e_workflow_covers_the_external_project_loop() -> None:
    workflow = load_workflow(BASE_DEMO_E2E_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)
    job = workflow["jobs"]["base-demo-e2e"]
    steps = job["steps"]
    run_commands = "\n".join(step.get("run", "") for step in steps if isinstance(step, dict))

    assert workflow["name"] == "Base Demo E2E"
    assert triggers["schedule"] == [{"cron": "17 3 * * *"}]
    assert "workflow_dispatch" in triggers
    assert workflow["permissions"] == {"contents": "read"}
    assert "concurrency" in workflow
    assert job["runs-on"] == "macos-15"
    assert job["timeout-minutes"] == 45
    assert job["env"]["BASE_DEMO_ENV"] == "baseline"
    assert job["env"]["BASE_DEMO_FULL_VALIDATION"] == "1"
    assert "runner_image=macos-15" in run_commands
    assert job["env"]["BASE_CLI_SOURCE_DIR"].endswith(".dependencies/base-cli/lib/python")

    install_mise_step_index = next(
        index
        for index, step in enumerate(steps)
        if isinstance(step, dict) and step.get("name") == "Install mise for selected project trust"
    )
    trust_step_index = next(
        index
        for index, step in enumerate(steps)
        if isinstance(step, dict) and step.get("name") == "Trust the selected base-demo mise configuration"
    )
    setup_step_index = next(
        index
        for index, step in enumerate(steps)
        if isinstance(step, dict) and "basectl setup --ci base-demo" in step.get("run", "")
    )
    assert install_mise_step_index < trust_step_index < setup_step_index
    assert "brew install mise" in steps[install_mise_step_index]["run"]
    assert "https://mise.run" in steps[install_mise_step_index]["run"]
    assert "command -v mise" in steps[install_mise_step_index]["run"]
    assert "mise --version" in steps[install_mise_step_index]["run"]
    assert trust_step_index < setup_step_index
    assert 'mise trust "$mise_config"' in steps[trust_step_index]["run"]

    checkout_repositories = [
        step.get("with", {}).get("repository")
        for step in steps
        if isinstance(step, dict) and step.get("uses", "").startswith("actions/checkout@")
        and step.get("with", {}).get("repository")
    ]
    assert checkout_repositories == [
        "basefoundry/base-cli",
        "basefoundry/base-bash-libs",
    ]
    assert BASE_BASH_LIBS_GA_COMMIT in str(steps)
    assert "aa20cfe89bc3568ff19f8cc1414372feadb00fd4" in str(steps)

    for command in (
        "basectl setup --ci base-demo",
        "basectl check --ci base-demo",
        "basectl test base-demo",
        "basectl demo base-demo",
        "brew install go openjdk@17",
        "go version",
        "javac -version",
        "base_demo_commit=",
        "base_cli_commit=",
        "base_bash_libs_commit=",
        "go-api: live HTTP contract passed",
        "python-api: live HTTP contract passed",
        "java-gradle-api: live HTTP contract passed",
        "java-maven-api: live HTTP contract passed",
    ):
        assert command in run_commands
    assert "basefoundry/base-demo.git" in run_commands
    assert "base-demo manifest needs updating" in run_commands
    assert "owner=\"Base bug\"" in run_commands
    assert "BASE_DEMO_ROOT/base_manifest.yaml" in run_commands
    assert "--non-interactive" in run_commands

    bom_workflow = load_workflow(ECOSYSTEM_RELEASE_BOM_WORKFLOW)
    bom_compatibility = bom_workflow["jobs"]["compatibility"]
    bom_steps = bom_compatibility["steps"]
    bom_install_mise_step_index = next(
        index
        for index, step in enumerate(bom_steps)
        if isinstance(step, dict) and step.get("name") == "Install mise for selected project trust"
    )
    bom_trust_step_index = next(
        index
        for index, step in enumerate(bom_steps)
        if isinstance(step, dict) and step.get("name") == "Trust the selected base-demo mise configuration"
    )
    bom_setup_step_index = next(
        index
        for index, step in enumerate(bom_steps)
        if isinstance(step, dict) and "basectl setup --ci base-demo" in step.get("run", "")
    )
    assert bom_install_mise_step_index < bom_trust_step_index < bom_setup_step_index
    assert "brew install mise" in bom_steps[bom_install_mise_step_index]["run"]
    assert "https://mise.run" in bom_steps[bom_install_mise_step_index]["run"]
    assert "command -v mise" in bom_steps[bom_install_mise_step_index]["run"]
    assert "mise --version" in bom_steps[bom_install_mise_step_index]["run"]
    assert bom_trust_step_index < bom_setup_step_index
    assert 'mise trust "$mise_config"' in bom_steps[bom_trust_step_index]["run"]


def test_copilot_repository_instructions_stay_anchored_to_base_guidance() -> None:
    text = COPILOT_INSTRUCTIONS.read_text(encoding="utf-8")

    assert "AGENTS.md" in text
    assert "CONTRIBUTING.md" in text
    assert "STANDARDS.md" in text
    assert ".ai-context/" in text
    assert "issue-backed" in text
    assert "Keep Base focused as the local operating contract for deterministic readiness" in text
    assert "Do not require GitHub Copilot" in text


def test_copilot_setup_steps_are_bounded_to_cloud_agent_setup() -> None:
    workflow = load_workflow(COPILOT_SETUP_WORKFLOW)
    triggers = workflow.get("on") or workflow.get(True)
    jobs = workflow["jobs"]
    setup_job = jobs["copilot-setup-steps"]

    assert workflow["name"] == "Copilot setup steps"
    assert triggers == {
        "workflow_dispatch": None,
        "push": {"paths": [".github/workflows/copilot-setup-steps.yml"]},
        "pull_request": {"paths": [".github/workflows/copilot-setup-steps.yml"]},
    }
    assert workflow["permissions"] == {"contents": "read"}
    assert set(jobs) == {"copilot-setup-steps"}
    assert setup_job["runs-on"] == "ubuntu-latest"
    assert setup_job["timeout-minutes"] == 15
    validation_step = next(
        step
        for step in setup_job["steps"]
        if isinstance(step, dict) and step.get("name") == "Run lightweight Base validation"
    )
    assert validation_step["env"]["PYTHONPATH"] == "cli/python"

    run_commands = "\n".join(
        step.get("run", "")
        for step in setup_job["steps"]
        if isinstance(step, dict)
    )
    assert "python -m pip install -r requirements-dev.txt" in run_commands
    assert "python -m compileall -q cli/python tests" in run_commands
    assert (
        "python -m pytest tests/test_github_workflows.py "
        "tests/test_issue_branch_policy_workflow.py tests/test_bootstrap_docs.py -q"
    ) in run_commands
    assert "BASE_BASH_LIBS_DIR" not in run_commands
    assert "secrets." not in run_commands


def test_planned_work_leaves_category_and_metadata_to_triage() -> None:
    template = load_yaml_mapping(PLANNED_WORK_TEMPLATE)
    assert not {"labels", "assignees", "projects", "type"} & template.keys()
    fields = {field["id"] for field in template["body"] if "id" in field}
    assert not {"priority", "effort", "area", "initiative", "agent_assignment"} & fields


def test_base_project_config_uses_organization_issue_field_defaults() -> None:
    project_config = load_yaml_mapping(BASE_PROJECT_CONFIG)["project"]

    assert project_config["field_source"] == "issue_fields"
    assert project_config["issue_defaults"]["priority"] == "Medium"
    assert project_config["issue_defaults"]["effort"] == "Small"
    assert "size" not in project_config["issue_defaults"]


def test_agentic_coding_platform_initiative_is_documented() -> None:
    project_config = load_yaml_mapping(BASE_PROJECT_CONFIG)["project"]
    workflow_docs = (REPO_ROOT / "docs" / "github-workflow.md").read_text(encoding="utf-8")
    assert "Agentic Coding Platform" in project_config["initiatives"]
    assert "Agentic Coding Platform" in workflow_docs
    assert "agent-ready repo baselines" in workflow_docs


def test_python_tests_run_on_supported_minor_versions() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "tests.yml")
    python_job = workflow["jobs"]["python"]

    assert python_job["strategy"]["matrix"]["python-version"] == [
        "3.10",
        "3.11",
        "3.12",
        "3.13",
    ]
    setup_steps = [
        step
        for step in python_job["steps"]
        if isinstance(step, dict) and step.get("uses", "").startswith("actions/setup-python@")
    ]

    assert len(setup_steps) == 1
    assert setup_steps[0]["name"] == "Set up Python"
    assert setup_steps[0]["with"] == {"python-version": "${{ matrix.python-version }}"}


def test_macos_smoke_tests_cover_shell_compatibility_surfaces() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "tests.yml")
    macos_job = workflow["jobs"]["macos"]
    run_commands = "\n".join(
        step.get("run", "")
        for step in macos_job["steps"]
        if isinstance(step, dict)
    )

    assert "lib/bash/version/tests/lib_version.bats" in run_commands
    assert "lib/shell/completions/tests/completions.bats" in run_commands


def test_macos_smoke_tests_cover_bootstrap_dry_run_routes() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "tests.yml")
    macos_job = workflow["jobs"]["macos"]
    bootstrap_step = workflow_step_by_name(macos_job, "Run bootstrap dry-run install-route checks")
    run_command = bootstrap_step["run"]

    assert "./bootstrap.sh --dry-run --brew" in run_command
    assert './bootstrap.sh --dry-run --source --install-dir "$GITHUB_WORKSPACE"' in run_command
    assert "basectl setup" in run_command
    assert "basectl update-profile" in run_command


def test_ubuntu_source_checkout_consumes_inspection_json() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "tests.yml")
    job = workflow["jobs"]["ubuntu-source-checkout"]
    validation_step = workflow_step_by_name(job, "Run Ubuntu source-checkout validation")
    run_command = validation_step["run"]

    assert './bin/basectl gh branch stale --days 999999 --format json' in run_command
    assert "jq -e" in run_command
    assert '.schema_version == 1' in run_command
    assert '.command == "gh branch stale"' in run_command
    assert '.data.branches == []' in run_command
    assert '.error == null' in run_command


def test_ubuntu_apt_jobs_remove_flaky_runner_third_party_sources() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "tests.yml")
    jobs = workflow["jobs"]

    for job_name in ("bats", "integration", "ubuntu-source-checkout", "security"):
        steps = jobs[job_name]["steps"]
        first_apt_update_index = next(
            index
            for index, step in enumerate(steps)
            if isinstance(step, dict) and "sudo apt-get update" in step.get("run", "")
        )
        setup_commands = "\n".join(
            step.get("run", "")
            for step in steps[:first_apt_update_index]
            if isinstance(step, dict)
        )

        assert "/etc/apt/sources.list.d/azure-cli.sources" in setup_commands
        assert "/etc/apt/sources.list.d/microsoft-prod.list" in setup_commands


def test_skills_workflow_generates_current_guidance_without_indent_stripping() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "skills.yml")
    create_steps = workflow["jobs"]["create"]["steps"]
    run_commands = "\n".join(step.get("run", "") for step in create_steps if isinstance(step, dict))

    assert "AI_CONTEXT.md" not in run_commands
    assert "docs/README.md" in run_commands
    assert "docs/product-requirements.md" in run_commands
    assert "sed -i 's/^" not in run_commands


def test_skills_workflow_create_pr_is_issue_backed() -> None:
    workflow = load_workflow(WORKFLOW_DIR / "skills.yml")
    triggers = workflow.get("on") or workflow.get(True)
    create_job = workflow["jobs"]["create"]
    commit_step = next(
        step for step in create_job["steps"] if step.get("name") == "Commit and push starter file"
    )
    run_commands = "\n".join(
        step.get("run", "")
        for step in create_job["steps"]
        if isinstance(step, dict)
    )

    assert triggers["workflow_dispatch"]["inputs"]["issue_number"] == {
        "description": "Issue number the generated pull request will close (required with create_pr)",
        "required": False,
        "type": "string",
    }
    assert workflow["permissions"] == {"contents": "read"}
    assert create_job["permissions"] == {
        "contents": "write",
        "issues": "read",
        "pull-requests": "write",
    }
    assert create_job["env"]["GH_TOKEN"] == "${{ github.token }}"
    assert create_job["env"]["ISSUE_NUMBER"] == "${{ inputs.issue_number }}"
    assert '[[ ! "$ISSUE_NUMBER" =~ ^[1-9][0-9]*$ ]]' in run_commands
    assert 'gh issue view "$ISSUE_NUMBER"' in run_commands
    assert 'Issue #$ISSUE_NUMBER must have exactly one Base category label.' in run_commands
    assert 'date_stamp="$(date -u +%Y%m%d)"' in run_commands
    assert commit_step["env"]["ISSUE_CATEGORY"] == "${{ steps.issue.outputs.category }}"
    assert 'branch="${ISSUE_CATEGORY}/${ISSUE_NUMBER}-${date_stamp}-create-skills-md"' in run_commands
    assert "codex/create-skills-md" not in run_commands
    assert '"[codex] Add skills.md"' not in run_commands
    assert '--title "Add skills.md"' in run_commands
    assert "printf '\\nCloses #%s\\n' \"$ISSUE_NUMBER\" >> pr-body.md" in run_commands
    assert "${{ inputs.issue_number }}" not in run_commands


def test_source_provider_matrix_keeps_pin_and_exercises_moving_compatibility() -> None:
    job = load_workflow(TESTS_WORKFLOW)["jobs"]["ubuntu-source-checkout"]
    matrix = job["strategy"]["matrix"]["include"]
    assert matrix == [
        {"provider-ref": "aa20cfe89bc3568ff19f8cc1414372feadb00fd4", "name": "Ubuntu source-checkout suite"},
        {"provider-ref": "main", "name": "Moving provider source-checkout suite"},
    ]
    assert job["strategy"]["fail-fast"] is False
    provider_step = next(s for s in job["steps"] if s.get("with", {}).get("repository") == "basefoundry/base-cli")
    assert provider_step["with"]["ref"] == "${{ matrix.provider-ref }}"
    preflight = workflow_step_by_name(job, "Check installed and explicit provider capabilities")["run"]
    assert "BASE_CLI_SOURCE=pip" in preflight
    assert "BASE_CLI_SOURCE=explicit" in preflight
    assert preflight.count("--check-provider") == 2
    validation = workflow_step_by_name(job, "Run Ubuntu source-checkout validation")["run"]
    assert "env -u BASE_HOME -u BASE_CLI_SOURCE_DIR ./bin/base-test" in validation

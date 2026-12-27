from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class SelectOption:
    name: str
    color: str
    description: str
    option_id: str | None = None


@dataclass(frozen=True)
class SelectFieldSpec:
    name: str
    options: tuple[SelectOption, ...]


@dataclass(frozen=True)
class ProjectSchema:
    fields: tuple[SelectFieldSpec, ...]

    def field_by_name(self, name: str) -> SelectFieldSpec:
        for field in self.fields:
            if field.name == name:
                return field
        raise KeyError(name)


@dataclass(frozen=True)
class ProjectField:
    field_id: str
    name: str
    data_type: str
    options: tuple[SelectOption, ...] = ()
    is_issue_field: bool = False
    database_id: int | None = None


@dataclass(frozen=True)
class Finding:
    status: str
    name: str
    message: str


@dataclass(frozen=True)
class ConfigureAction:
    action: str
    name: str
    message: str


@dataclass(frozen=True)
class FieldUpdate:
    field_id: str
    option_id: str
    field_name: str
    option_name: str


@dataclass(frozen=True)
class ProjectItemState:
    item_id: str
    values: dict[str, str]


@dataclass(frozen=True)
class ProjectIssueData:
    item_id: str
    issue_id: str
    repository: str
    number: int
    title: str
    project_values: dict[str, str]
    issue_values: dict[str, str]


@dataclass(frozen=True)
class ProjectInfo:
    project_id: str
    title: str
    project_number: int | None = None
    owner_login: str | None = None
    owner_type: str | None = None
    owner_database_id: str | None = None


@dataclass(frozen=True)
class ProjectWorkflow:
    name: str
    enabled: bool


@dataclass(frozen=True)
class ProjectViewField:
    field_id: str
    name: str
    is_issue_field: bool = False
    data_type: str = ""


@dataclass(frozen=True)
class ProjectViewSort:
    field: ProjectViewField
    direction: str


@dataclass(frozen=True)
class ProjectView:
    name: str
    layout: str
    view_id: str | None = None
    number: int | None = None
    filter: str | None = None
    visible_fields: tuple[ProjectViewField, ...] = ()
    group_by_fields: tuple[ProjectViewField, ...] = ()
    vertical_group_by_fields: tuple[ProjectViewField, ...] = ()
    sort_by_fields: tuple[ProjectViewSort, ...] = ()
    url: str | None = None


@dataclass(frozen=True)
class OwnerInfo:
    owner_id: str
    login: str
    project: ProjectInfo | None


@dataclass(frozen=True)
class ProjectArguments:
    area: str
    command: str
    project_title: str | None = None
    owner: str | None = None
    repo: str | None = None
    schema: str = "base-project"
    config_path: str | None = None
    copy_fields_from_project: str | None = None
    initiative_options: tuple[str, ...] = ()
    replace_project: bool = False
    allow_cross_repo: bool = False
    dry_run: bool = False
    write: bool = False
    recreate: bool = False
    journal_path: str | None = None
    copy_direction: str | None = None
    export_path: str | None = None
    start_date_today_if_empty: bool = False
    no_defaults: bool = False
    issue_number: int | None = None
    field_values: dict[str, str] | None = None


BASE_PROJECT_SCHEMA = ProjectSchema(
    fields=(
        SelectFieldSpec(
            "Status",
            (
                SelectOption("Backlog", "BLUE", "Queued work."),
                SelectOption("Triage", "GRAY", "Internal analysis and readiness work."),
                SelectOption("Ready", "GREEN", "Current issue contract approved by the maintainer."),
                SelectOption(
                    "In Progress", "YELLOW", "Authorized implementation is underway for at least one planned slice."
                ),
                SelectOption(
                    "In Review",
                    "ORANGE",
                    "Every planned slice has a non-draft pull request or other reviewable evidence."
                ),
                SelectOption(
                    "Done", "PURPLE", "Every slice is merged or has a maintainer-approved terminal disposition."
                ),
            ),
        ),
        SelectFieldSpec(
            "Priority",
            (
                SelectOption("P0", "RED", "Urgent or blocking."),
                SelectOption("P1", "ORANGE", "High priority."),
                SelectOption("P2", "YELLOW", "Normal priority."),
                SelectOption("P3", "BLUE", "Low priority or opportunistic."),
            ),
        ),
        SelectFieldSpec(
            "Area",
            (
                SelectOption(
                    "Workspace", "GRAY",
                    "Workspace discovery and workspace-level commands.",
                ),
                SelectOption(
                    "Project Contract", "GRAY",
                    "Project models, manifest declarations and configuration schema contracts.",
                ),
                SelectOption(
                    "Provisioning", "GRAY",
                    "Prepare and verify declared host, dependency and project environments.",
                ),
                SelectOption(
                    "Execution Runtime", "GRAY",
                    "Activation, command execution, shell startup and product-owned runtime integration.",
                ),
                SelectOption(
                    "CLI Experience", "GRAY",
                    "Common command discovery, dispatch interface, help, completion and output conventions.",
                ),
                SelectOption(
                    "Diagnostics & Observability", "GRAY",
                    "Shared finding contracts, inspection evidence, logs, history and operational records.",
                ),
                SelectOption(
                    "Onboarding & Handoff", "GRAY",
                    "Guided first use, context delivery and evidence-rich human or agent handoff.",
                ),
                SelectOption(
                    "Repository Management", "GRAY",
                    "Create, clone, configure and maintain individual repository baselines.",
                ),
                SelectOption(
                    "Development Governance", "GRAY",
                    "Issue and PR lifecycles, independent review, delivery policies and tracking.",
                ),
                SelectOption(
                    "Security & Trust", "GRAY",
                    "Explicit trust, consent, permissions, secrets and shared security policy.",
                ),
                SelectOption(
                    "Release & Distribution", "GRAY",
                    "Package, publish, install, update and remove product distributions and release contents.",
                ),
                SelectOption(
                    "Quality Engineering", "GRAY",
                    "Shared test infrastructure, CI validation strategy and support evidence.",
                ),
                SelectOption(
                    "Documentation", "GRAY",
                    "Documentation structure, publishing, retrieval, ownership and drift control.",
                ),
                SelectOption(
                    "Product", "GRAY",
                    "Product direction, roadmap, and adoption work.",
                ),
            ),
        ),
        SelectFieldSpec(
            "Size",
            (
                SelectOption("T", "BLUE", "Tiny, obvious change with no cross-module behavior."),
                SelectOption("S", "GREEN", "Small, focused change."),
                SelectOption("M", "YELLOW", "Medium change with multiple files or interactions."),
                SelectOption("L", "ORANGE", "Large change that should be split if possible."),
            ),
        ),
        SelectFieldSpec(
            "Initiative",
            (
                SelectOption("BanyanLabs Dogfood", "GRAY", "Dogfood Base through BanyanLabs."),
                SelectOption("Workspace Handling", "GRAY", "Workspace discovery and orchestration."),
                SelectOption("pyproject/uv", "GRAY", "Python packaging and uv integration."),
                SelectOption("v1.0 Readiness", "GRAY", "Stable public release readiness."),
                SelectOption("Adoption Polish", "GRAY", "Install, docs, and adoption polish."),
            ),
        ),
    )
)

DEFAULT_TEMPLATE_PROJECT = "base-project-template"
STANDARD_TEMPLATE_VIEWS = (
    ProjectView("Backlog", "TABLE_LAYOUT"),
    ProjectView("Board", "BOARD_LAYOUT"),
    ProjectView("By Status", "TABLE_LAYOUT"),
    ProjectView("Roadmap", "ROADMAP_LAYOUT"),
)
FIELD_OPTION_TO_PROJECT_FIELD = {
    "status": "Status",
    "priority": "Priority",
    "area": "Area",
    "initiative": "Initiative",
    "size": "Size",
}

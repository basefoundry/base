from __future__ import annotations

from dataclasses import replace
from dataclasses import fields as dataclass_fields
from types import SimpleNamespace

from base_github_projects.project_config import ProjectConfig
from base_github_projects.project_config_resolution import ResolvedProjectConfig
from base_github_projects.project_doctor_command import doctor_command
from base_github_projects.project_model import (
    OwnerInfo, ProjectArguments, ProjectField, ProjectInfo, ProjectView, ProjectViewField, ProjectViewSort,
)
from base_github_projects.project_operations import ProjectOperations
from base_github_projects.project_views import STANDARD_VIEW_SPECS, analyze_project_views, resolve_view_field
from base_github_projects import project_views
from base_github_projects.project_views_command import views_command


def fields_for_all_modes() -> tuple[ProjectField, ...]:
    regular_names = (
        "Title", "Linked pull requests", "Status", "Priority", "Size", "Created", "Milestone",
        "Area", "Initiative", "Updated", "Closed", "Labels", "Assignees", "Sub-issues progress",
        "Reviewers", "Parent issue", "Repository",
    )
    issue_names = ("Priority", "Effort", "Risk tier", "Start date", "Target date")
    data_types = {"Created": "CREATED", "Updated": "UPDATED", "Closed": "CLOSED"}
    return tuple(
        [ProjectField(f"project-{name}", name, data_types.get(name, "TEXT")) for name in regular_names]
        + [ProjectField(f"issue-{name}", name, "SINGLE_SELECT", is_issue_field=True) for name in issue_names]
    )


def manual_messages(analysis, name: str, prefix: str | None = None) -> list[str]:
    return [
        finding.message
        for finding in analysis.findings
        if finding.name == name
        and finding.status == "view-manual"
        and (prefix is None or finding.message.startswith(prefix))
    ]


def view_for_spec(spec, fields, config, view_id: str = "view-id") -> ProjectView:
    def resolved_fields(names):
        return tuple(
            field
            for name in names
            if (field := resolve_view_field(name, fields, config)[0]) is not None
        )

    columns = resolved_fields(spec.columns)
    group_by = resolved_fields(spec.group_by)
    vertical = resolved_fields(spec.vertical_group_by)
    sorts = tuple(
        ProjectViewSort(field, item.direction)
        for item in spec.sort_by
        if (field := resolve_view_field(item.field, fields, config)[0]) is not None
    )
    return ProjectView(
        spec.name, spec.layout, view_id, 1, spec.filter, columns, group_by, vertical, sorts
    )


def test_standard_view_spec_pins_layout_filters_columns_grouping_and_sort() -> None:
    assert [(spec.name, spec.layout, spec.filter) for spec in STANDARD_VIEW_SPECS] == [
        ("Backlog", "TABLE_LAYOUT", 'is:issue is:open status:"Backlog"'),
        ("By Status", "TABLE_LAYOUT", None),
        ("Board", "BOARD_LAYOUT", None),
        ("Roadmap", "ROADMAP_LAYOUT", None),
    ]
    assert STANDARD_VIEW_SPECS[0].columns == (
        "Title", "Priority", "Risk tier", "Effort", "Created", "Target date", "Milestone",
        "Area", "Initiative", "Updated",
    )
    assert STANDARD_VIEW_SPECS[0].group_by == ("Effort",)
    assert [(item.field, item.direction) for item in STANDARD_VIEW_SPECS[0].sort_by] == [("Priority", "ASC")]
    assert STANDARD_VIEW_SPECS[1].columns == (
        "Title", "Linked pull requests", "Status", "Priority", "Effort", "Risk tier",
        "Milestone", "Labels", "Created", "Closed", "Area", "Initiative", "Assignees",
        "Start date", "Target date", "Updated", "Reviewers", "Parent issue",
        "Sub-issues progress", "Repository",
    )
    assert STANDARD_VIEW_SPECS[1].group_by == ("Status",)
    assert [(item.field, item.direction) for item in STANDARD_VIEW_SPECS[1].sort_by] == [("Closed", "DESC")]
    assert STANDARD_VIEW_SPECS[2].columns == (
        "Title", "Assignees", "Status", "Linked pull requests", "Sub-issues progress",
    )
    assert STANDARD_VIEW_SPECS[2].vertical_group_by == ("Status",)
    assert STANDARD_VIEW_SPECS[3].group_by == ("Priority",)
    assert [(item.field, item.direction) for item in STANDARD_VIEW_SPECS[3].sort_by] == [("Target date", "ASC")]


def test_issue_fields_mode_uses_issue_marker_even_when_legacy_project_fields_exist() -> None:
    fields = fields_for_all_modes() + (
        ProjectField("legacy-priority", "Legacy priority", "SINGLE_SELECT"),
        ProjectField("legacy-size", "Legacy size", "SINGLE_SELECT"),
    )
    config = ProjectConfig(field_source="issue_fields")

    assert resolve_view_field("Priority", fields, config)[0].field_id == "issue-Priority"
    assert resolve_view_field("Effort", fields, config)[0].field_id == "issue-Effort"
    assert resolve_view_field("Risk tier", fields, config)[0].field_id == "issue-Risk tier"
    assert resolve_view_field("Start date", fields, config)[0].field_id == "issue-Start date"
    assert resolve_view_field("Target date", fields, config)[0].field_id == "issue-Target date"


def test_project_fields_mode_uses_standard_then_legacy_project_resolution() -> None:
    legacy_only = tuple(
        field for field in fields_for_all_modes()
        if field.name not in {"Priority", "Size"} or field.is_issue_field
    ) + (
        ProjectField("legacy-priority", "Legacy priority", "SINGLE_SELECT"),
        ProjectField("legacy-size", "Legacy size", "SINGLE_SELECT"),
    )
    config = ProjectConfig(field_source="project_fields")

    assert resolve_view_field("Priority", legacy_only, config)[0].field_id == "legacy-priority"
    assert resolve_view_field("Effort", legacy_only, config)[0].field_id == "legacy-size"
    assert resolve_view_field("Risk tier", legacy_only, config)[0].field_id == "issue-Risk tier"
    assert resolve_view_field("Start date", legacy_only, config)[0].field_id == "issue-Start date"
    assert resolve_view_field("Target date", legacy_only, config)[0].field_id == "issue-Target date"


def test_unset_mode_skips_risk_and_dates_without_resolving_them() -> None:
    fields = fields_for_all_modes()
    config = ProjectConfig()

    priority, priority_reason = resolve_view_field("Priority", fields, config)
    effort, effort_reason = resolve_view_field("Effort", fields, config)
    risk, risk_reason = resolve_view_field("Risk tier", fields, config)
    start, start_reason = resolve_view_field("Start date", fields, config)
    target, target_reason = resolve_view_field("Target date", fields, config)

    assert priority is not None and priority.field_id == "project-Priority"
    assert effort is not None and effort.field_id == "project-Size"
    assert priority_reason is effort_reason is None
    assert risk is start is target is None
    assert all("field_source is unset" in reason for reason in (risk_reason, start_reason, target_reason))


def test_view_preview_is_read_only_and_reports_deferred_and_manual_items(capsys) -> None:
    writes: list[str] = []
    ops = SimpleNamespace(
        require_owner=lambda args: "basefoundry",
        find_owner_and_project=lambda owner, title: OwnerInfo(
            "owner-id", owner, ProjectInfo("project-id", title, 10, owner, "Organization")
        ),
        fetch_project_fields=lambda _: fields_for_all_modes(),
        fetch_project_views=lambda _: (
            ProjectView(
                "Backlog",
                "TABLE_LAYOUT",
                "backlog-id",
                1,
                None,
                (),
                (ProjectViewField("wrong-group", "Area"),),
                (),
                (ProjectViewSort(ProjectViewField("wrong-sort", "Closed"), "DESC"),),
            ),
            ProjectView("Notes", "TABLE_LAYOUT"),
        ),
        update_project=lambda *args, **kwargs: writes.append("update_project"),
    )
    args = ProjectArguments(area="project", command="views", project_title="base", owner="basefoundry")

    status = views_command(args, ops, resolved=ResolvedProjectConfig(config=ProjectConfig(field_source="issue_fields")))
    output = capsys.readouterr().out

    assert status == 0
    assert "Preview only: no Project views, fields or items were written." in output
    assert "configuration.visibleFields order" in output
    assert "Would update Backlog in place; its URL stays the same" in output
    assert "Change Backlog grouping, sort by recreating the view" in output
    assert "`basectl gh project views --write --recreate --journal <path>`" in output
    assert "Would create Board (BOARD_LAYOUT); its new view URL would differ." in output
    assert "Leave unmanaged view 'Notes' unchanged." in output
    assert "Manual steps:" in output
    assert "Roadmap date fields Start date and Target date are manual" in output
    assert "View column widths are manual" in output
    assert not writes


def test_doctor_view_findings_do_not_change_schema_exit_code(capsys) -> None:
    owner = "basefoundry"
    rest_calls: list[str] = []
    ops = SimpleNamespace(
        require_owner=lambda args: owner,
        find_owner_and_project=lambda *_: OwnerInfo(
            "owner-id", owner, ProjectInfo("project-id", "base", 10, owner, "Organization")
        ),
        fetch_project_fields=lambda _: fields_for_all_modes(),
        fetch_project_workflows=lambda _: (),
        fetch_project_views=lambda _: (
            ProjectView(
                "Backlog", "TABLE_LAYOUT", "backlog-id", 1, None, (),
                (ProjectViewField("wrong-group", "Area"),),
            ),
            ProjectView(
                "By Status", "TABLE_LAYOUT", "status-id", 2, None,
                sort_by_fields=(ProjectViewSort(ProjectViewField("project-Closed", "Closed"), "DESC"),),
            ),
            ProjectView("Notes", "TABLE_LAYOUT"),
        ),
        fetch_rest_project_fields=lambda *_: rest_calls.append("called"),
        compare_schema=lambda *_: (),
    )
    args = ProjectArguments(area="project", command="doctor", project_title="base", owner=owner)

    status = doctor_command(
        args,
        ops,
        resolved=ResolvedProjectConfig(config=ProjectConfig()),
    )
    output = capsys.readouterr().out

    assert status == 0
    assert "VIEW-MISSING" in output
    assert "VIEW-DRIFT" in output
    assert "VIEW-DEFERRED" in output
    assert "VIEW-SKIPPED" in output
    assert "VIEW-UNMANAGED" in output
    assert "VIEW-MANUAL" in output
    assert any(
        line.startswith("VIEW-MANUAL")
        and "By Status" in line
        and "Sort by Closed DESC is a manual setting; the view already has it." in line
        for line in output.splitlines()
    )
    assert not any("VIEW-DEFERRED     By Status" in line for line in output.splitlines())
    assert output.endswith("OK      Project base\n")
    assert "S1" not in output and "S2" not in output
    assert not rest_calls


def test_graphql_only_grouping_is_manual_and_never_deferred(monkeypatch) -> None:
    spec = replace(STANDARD_VIEW_SPECS[1], group_by=("Closed",), sort_by=())
    monkeypatch.setattr(project_views, "STANDARD_VIEW_SPECS", (spec,))
    fields = fields_for_all_modes()
    view = ProjectView(
        "By Status", "TABLE_LAYOUT", "status-id", 2, None,
        group_by_fields=(ProjectViewField("project-Closed", "Closed"),),
    )

    analysis = analyze_project_views(fields, (view,), ProjectConfig(field_source="issue_fields"))

    assert any(
        finding.status == "view-manual"
        and "Grouping by Closed is a manual setting; the view already has it." in finding.message
        for finding in analysis.findings
    )
    assert not any(finding.status == "view-deferred" for finding in analysis.findings)


def test_manual_sort_finding_describes_only_the_spec_target() -> None:
    fields = fields_for_all_modes()
    created = ProjectViewField("project-Created", "Created", data_type="CREATED")
    closed = ProjectViewField("project-Closed", "Closed", data_type="CLOSED")
    cases = (
        (
            (),
            "Set sort to Closed DESC in the UI; the view has no sort.",
        ),
        (
            (ProjectViewSort(closed, "DESC"), ProjectViewSort(created, "DESC")),
            "Set sort to Closed DESC in the UI; the view currently sorts by Closed DESC, Created DESC.",
        ),
        (
            (ProjectViewSort(created, "DESC"),),
            "Set sort to Closed DESC in the UI; the view currently sorts by Created DESC.",
        ),
    )
    for sorts, expected_message in cases:
        view = ProjectView("By Status", "TABLE_LAYOUT", "status-id", 2, sort_by_fields=sorts)
        analysis = analyze_project_views(fields, (view,), ProjectConfig(field_source="issue_fields"))
        assert manual_messages(analysis, "By Status") == [expected_message]


def test_manual_sort_and_group_not_in_spec_are_reported_for_removal() -> None:
    fields = fields_for_all_modes()
    created = ProjectViewField("project-Created", "Created", data_type="CREATED")
    effort = ProjectViewField("issue-Effort", "Effort", is_issue_field=True)
    backlog = ProjectView("Backlog", "TABLE_LAYOUT", "backlog-id", 1,
                          group_by_fields=(effort,),
                          sort_by_fields=(ProjectViewSort(created, "DESC"),))
    by_status = ProjectView("By Status", "TABLE_LAYOUT", "status-id", 2,
                            group_by_fields=(created,))

    analysis = analyze_project_views(
        fields, (backlog, by_status), ProjectConfig(field_source="issue_fields")
    )

    assert manual_messages(analysis, "Backlog") == [
        "Remove the sort by Created DESC in the UI; the spec doesn't include it. "
        "Then set the sort to Priority ASC in the UI."
    ]
    assert manual_messages(analysis, "By Status", "Remove the grouping") == [
        "Remove the grouping by Created in the UI; the spec doesn't include it. "
        "Then set the grouping to Status in the UI."
    ]
    assert not any(finding.status == "view-deferred" for finding in analysis.findings)


def test_manual_sort_after_removing_date_fields_matches_remaining_spec() -> None:
    fields = fields_for_all_modes()
    config = ProjectConfig(field_source="issue_fields")
    created = ProjectViewField("project-Created", "Created", data_type="CREATED")
    updated = ProjectViewField("project-Updated", "Updated", data_type="UPDATED")
    priority = ProjectViewField("issue-Priority", "Priority", is_issue_field=True)
    view = replace(
        view_for_spec(STANDARD_VIEW_SPECS[0], fields, config, "backlog-id"),
        sort_by_fields=(ProjectViewSort(priority, "ASC"), ProjectViewSort(created, "DESC")),
    )

    analysis = analyze_project_views(fields, (view,), config)

    assert manual_messages(analysis, "Backlog") == [
        "Remove the sort by Created DESC in the UI; the spec doesn't include it."
    ]
    assert not any(
        finding.status == "view-deferred" and finding.name == "Backlog"
        for finding in analysis.findings
    )

    two_dates = replace(
        view_for_spec(STANDARD_VIEW_SPECS[0], fields, config, "backlog-id"),
        sort_by_fields=(ProjectViewSort(created, "DESC"), ProjectViewSort(updated, "DESC")),
    )
    two_date_analysis = analyze_project_views(fields, (two_dates,), config)
    assert manual_messages(two_date_analysis, "Backlog") == [
        "Remove the sort by Created DESC in the UI; the spec doesn't include it.",
        "Remove the sort by Updated DESC in the UI; the spec doesn't include it. "
        "Then set the sort to Priority ASC in the UI.",
    ]


def test_manual_group_and_board_column_messages_cover_spec_targets(monkeypatch) -> None:
    fields = fields_for_all_modes()
    created = ProjectViewField("project-Created", "Created", data_type="CREATED")
    status_spec, board_spec = STANDARD_VIEW_SPECS[1], STANDARD_VIEW_SPECS[2]
    closed = ProjectViewField("project-Closed", "Closed", data_type="CLOSED")
    config = ProjectConfig(field_source="issue_fields")
    by_status = ProjectView(
        "By Status", "TABLE_LAYOUT", "status-id", 2,
        group_by_fields=(created,), sort_by_fields=(ProjectViewSort(closed, "DESC"),),
    )
    board = ProjectView("Board", "BOARD_LAYOUT", "board-id", 3, vertical_group_by_fields=(created,))

    analysis = analyze_project_views(fields, (by_status, board), config)
    assert manual_messages(analysis, "By Status", "Remove the grouping") == [
        "Remove the grouping by Created in the UI; the spec doesn't include it. "
        "Then set the grouping to Status in the UI."
    ]
    assert manual_messages(analysis, "Board", "Remove Created") == [
        "Remove Created from the board columns in the UI; the spec doesn't include it. "
        "Then set the board columns to Status in the UI."
    ]

    monkeypatch.setattr(
        project_views,
        "STANDARD_VIEW_SPECS",
        (replace(status_spec, group_by=("Closed",), sort_by=()),),
    )
    analysis = analyze_project_views(
        fields, (replace(by_status, sort_by_fields=()),), config
    )
    assert manual_messages(analysis, "By Status") == [
        "Set grouping to Closed in the UI; the view currently groups by Created."
    ]

    monkeypatch.setattr(
        project_views,
        "STANDARD_VIEW_SPECS",
        (replace(board_spec, vertical_group_by=("Closed",), group_by=()),),
    )
    analysis = analyze_project_views(fields, (board,), config)
    assert manual_messages(analysis, "Board") == [
        "Set board columns to Closed in the UI; the view currently uses board columns Created."
    ]


def test_manual_settings_without_spec_targets_name_remaining_cleanup() -> None:
    fields = fields_for_all_modes()
    created = ProjectViewField("project-Created", "Created", data_type="CREATED")
    priority = ProjectViewField("issue-Priority", "Priority", is_issue_field=True)
    board = ProjectView("Board", "BOARD_LAYOUT", "board-id", 3, group_by_fields=(created,))
    backlog = ProjectView(
        "Backlog", "TABLE_LAYOUT", "backlog-id", 1,
        vertical_group_by_fields=(created,),
    )
    sorted_board = ProjectView(
        "Board", "BOARD_LAYOUT", "board-id", 3,
        sort_by_fields=(ProjectViewSort(created, "DESC"), ProjectViewSort(priority, "ASC")),
    )
    config = ProjectConfig(field_source="issue_fields")

    analysis = analyze_project_views(fields, (board,), config)
    assert manual_messages(analysis, "Board") == [
        "Remove the grouping by Created in the UI; the spec doesn't include it."
    ]
    analysis = analyze_project_views(fields, (backlog,), config)
    assert manual_messages(analysis, "Backlog") == [
        "Remove Created from the board columns in the UI; the spec doesn't include it."
    ]
    analysis = analyze_project_views(fields, (sorted_board,), config)
    assert manual_messages(analysis, "Board") == [
        "Remove the sort by Created DESC in the UI; the spec doesn't include it. "
        "Then remove the remaining sort in the UI."
    ]


def test_plain_view_preview_names_reserved_replacement_and_write_refusal(capsys) -> None:
    owner = "basefoundry"
    ops = SimpleNamespace(
        require_owner=lambda _args: owner,
        find_owner_and_project=lambda *_: OwnerInfo(
            "owner-id", owner, ProjectInfo("project-id", "base", 10, owner, "Organization")
        ),
        fetch_project_fields=lambda _: fields_for_all_modes(),
        fetch_project_views=lambda _: (
            ProjectView("By Status (basectl replacement)", "TABLE_LAYOUT", "reserved-view", 9),
        ),
    )
    args = ProjectArguments(area="project", command="views", project_title="base", owner=owner)

    status = views_command(args, ops, resolved=ResolvedProjectConfig(config=ProjectConfig(field_source="issue_fields")))
    output = capsys.readouterr().out

    assert status == 0
    assert "Reserved replacement 'By Status (basectl replacement)' exists" in output
    assert "--write will refuse until it is resumed with --write --recreate --journal <path>" in output


def test_unset_mode_preview_reports_unresolved_required_fields() -> None:
    analysis = analyze_project_views(fields_for_all_modes(), (), ProjectConfig())

    assert any(finding.status == "view-skipped" and "Risk tier" in finding.message for finding in analysis.findings)
    assert any(finding.status == "view-skipped" and "Target date" in finding.message for finding in analysis.findings)


def fields_without_project_priority_and_size() -> tuple[ProjectField, ...]:
    return tuple(
        field for field in fields_for_all_modes()
        if field.is_issue_field or field.name not in {"Priority", "Size"}
    )


def test_unset_preview_allows_intentionally_skipped_fields(capsys) -> None:
    ops = SimpleNamespace(
        require_owner=lambda args: "basefoundry",
        find_owner_and_project=lambda owner, title: OwnerInfo(
            "owner-id", owner, ProjectInfo("project-id", title, 8, owner, "Organization")
        ),
        fetch_project_fields=lambda _: fields_for_all_modes(),
        fetch_project_views=lambda _: (),
    )
    args = ProjectArguments(area="project", command="views", project_title="base-bash-libs", owner="basefoundry")

    status = views_command(args, ops, resolved=ResolvedProjectConfig(config=ProjectConfig()))
    output = capsys.readouterr().out

    assert status == 0
    assert "Risk tier: field_source is unset" in output
    assert "Target date: field_source is unset" in output
    assert "ERROR: one or more required fields" not in output


def test_preview_exits_one_when_required_project_fields_cannot_be_resolved(capsys) -> None:
    ops = SimpleNamespace(
        require_owner=lambda args: "basefoundry",
        find_owner_and_project=lambda owner, title: OwnerInfo(
            "owner-id", owner, ProjectInfo("project-id", title, 7, owner, "Organization")
        ),
        fetch_project_fields=lambda _: fields_without_project_priority_and_size(),
        fetch_project_views=lambda _: (),
    )
    args = ProjectArguments(area="project", command="views", project_title="base-project-template", owner="basefoundry")

    status = views_command(args, ops, resolved=ResolvedProjectConfig(config=ProjectConfig()))

    assert status == 1
    output = capsys.readouterr().out
    assert "Priority: Project field Priority is unavailable" in output
    assert "Effort: Project field Size is unavailable" in output
    assert "ERROR: one or more required fields could not be resolved" in output


def test_unset_preview_keeps_visible_issue_fields_when_project_roles_are_missing() -> None:
    fields = fields_without_project_priority_and_size()
    issue_field_names = {"Priority", "Risk tier", "Effort", "Target date"}
    visible_fields = tuple(
        ProjectViewField(
            f"issue-{name}" if name in issue_field_names else f"project-{name}",
            name,
            name in issue_field_names,
        )
        for name in (
            "Title", "Priority", "Risk tier", "Effort", "Created", "Target date", "Milestone",
            "Area", "Initiative", "Updated",
        )
    )
    analysis = analyze_project_views(
        fields,
        (
            ProjectView(
                "Backlog",
                "TABLE_LAYOUT",
                filter='is:issue is:open status:"Backlog"',
                visible_fields=visible_fields,
            ),
        ),
        ProjectConfig(),
    )

    assert not any(finding.status == "view-drift" and finding.name == "Backlog" for finding in analysis.findings)
    skipped = [
        finding.message
        for finding in analysis.findings
        if finding.status == "view-skipped" and finding.name == "Backlog"
    ]
    assert any("Priority:" in message for message in skipped)
    assert any("Effort:" in message for message in skipped)
    assert any("Risk tier:" in message for message in skipped)


def test_s2_view_writes_are_separate_operations_from_project_configure() -> None:
    view_operations = {item.name for item in dataclass_fields(ProjectOperations) if "view" in item.name}

    # Writes are exposed only to the explicit views command. Configure and repo
    # init/configure continue to read or verify copied template views only.
    assert view_operations == {
        "fetch_project_views", "verify_standard_template_views", "create_project_view",
        "update_project_view", "delete_project_view",
    }

from __future__ import annotations

from collections.abc import Iterable, Iterator
from contextlib import contextmanager


class ProjectError(RuntimeError):
    pass


@contextmanager
def guarded_field_update(number: int, fields: Iterable[str]) -> Iterator[None]:
    """Never replay a possible mutation or leak a transport response."""
    names = ", ".join(sorted(fields))
    try:
        yield
    except (ProjectError, KeyError, TypeError, ValueError, AttributeError) as exc:
        # Preserve the CLI auth remedy, but never expose a retryable transport exception.
        error = ProjectAuthError if isinstance(exc, ProjectAuthError) else ProjectError
        raise error(
            f"Unverified update for issue #{number} ({names}). Changes may be partial. "
            "Inspect the issue and Project before retrying outstanding fields."
        ) from None


class ProjectAuthError(ProjectError):
    pass


class ProjectTransportError(ProjectError):
    """A Project API transport condition that may be recovered through REST."""


class ProjectDuplicateItemError(ProjectError):
    """The Project already contains the requested issue item."""


def missing_issue_field_option_message(field_name: str, option_name: str, project_title: str) -> str:
    if field_name == "Initiative":
        return (
            f"Initiative option '{option_name}' was not found in Project '{project_title}'. "
            f'Run `basectl gh project configure --project "{project_title}" '
            f'--initiative-option "{option_name}"` first.'
        )
    if field_name == "Size":
        return (
            f"Size option '{option_name}' was not found in Project '{project_title}'. "
            f'Run `basectl gh project configure --project "{project_title}"` first.'
        )
    return f"{field_name} option '{option_name}' was not found in Project '{project_title}'."

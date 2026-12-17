## Summary

<!-- What changed and why. Focus on decisions and user impact, not just the diff. -->

## Issue

<!-- Name exactly one owning issue and planned slice. Use Fixes #N only for a
single PR with all acceptance evidence before merge. Use Part of #N for every
multi-slice PR (including the last) or merged-change acceptance. Refs is only
non-owning traceability. See docs/github-workflow.md in this repository. -->

## Validation

<!-- Commands run and relevant output. Include narrow checks and any broader suite used. -->

## Demo Impact

<!-- None. / Or: what demo changed or should be updated. -->

## Notes

<!-- Optional: tradeoffs, follow-up work, or reviewer context. -->

## Checklist

- [ ] Internal branch follows `<category>/<issue>-<YYYYMMDD>-<slug>` and the issue category; fork contributors follow the first-change guide and current check compatibility.
- [ ] PR has exactly one owning issue and planned slice; other references are non-owning traceability.
- [ ] PR body explains what changed and how it was validated.
- [ ] Validation commands were run from the current checkout or worktree, or unavailable checks are explained.
- [ ] Relevant BATS and Python tests pass.
- [ ] Bug fixes include regression proof or a documented reproduction when practical.
- [ ] Documentation is updated when behavior or user-facing commands change.
- [ ] AI context is updated in `.ai-context/`, or the PR body explains why it is not applicable.
- [ ] Owning association uses `Fixes` for single-PR acceptance before merge, otherwise `Part of`; every multi-slice PR including the last keeps the issue open for maintainer acceptance.
- [ ] `Demo Impact` is meaningful for `needs-demo` work, or explicitly says `None.`

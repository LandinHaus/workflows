<!-- Title: Conventional Commits, for example `fix(scope): summary`. It becomes the squash commit. Add `!` (`fix(scope)!:`) only when a user's existing config, command, file format, documented interface or the state an installed version left on disk stops working until they change something; an internal refactor or rename, a new required check in the project's own CI and a rename of what no release shipped are not breaking. -->

## Summary

<!-- One or two plain sentences: what changed and why, for someone who does not know the code.
Then a table, one row per behaviour that changes, in what a user saw or did and now sees or does:
| Before | After |
| --- | --- |
A changed view goes in the same table, its before image in the first cell and its after image in the second.
A refactor, CI or docs-only change writes the line "No user-visible change" in place of the table. -->

## Linked issue

<!-- The issue this pull request closes. -->

Closes #

## Done when

<!-- One row per Done when item of the linked issue, in its order: the item, met or not met, and the evidence. A row reads like:
- Exports keep the column order: met, `npm test -- export` passes.
Write None when the issue has no Done when items. -->

## Risk

<!-- What could break and for whom, and how to undo it (usually: revert this pull request). -->

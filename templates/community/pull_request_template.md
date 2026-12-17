<!-- Title: Conventional Commits, for example `fix(scope): summary`. It becomes the squash commit. Add `!` (`fix(scope)!:`) only when a user's existing config, command, file format, documented interface or the state an installed version left on disk stops working until they change something; an internal refactor or rename, a new required check in the project's own CI and a rename of what no release shipped are not breaking. -->

## Summary

<!-- One or two plain sentences: what changed and why. -->

## What changed

<!-- What a user or caller sees before and after, and how the change does it. -->

- **Before:**
- **After:**
- **Mechanism:**

## Why

<!-- Why this approach, and the options not taken with the reason for each. -->

## Linked issue

<!-- The issue this pull request closes. -->

Closes #

## Done when

<!-- One row per Done when item of the linked issue, in its order: the item, met or not met, and the evidence. A row reads like:
- Exports keep the column order: met, `npm test -- export` passes.
Write None when the issue has no Done when items. -->

## Proof

<!-- A screenshot or a preview link, or N/A with the evidence that it works. -->

## Testing

<!-- Tick what holds; below the list, the commands run with their results, or why no test was added. -->

- [ ] Tests added, or the reason none were added is below
- [ ] Each added test fails without this change

## Risk and revert

<!-- What could break and for whom, and how to undo it (usually: revert this pull request). -->
